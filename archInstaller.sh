#!/usr/bin/env bash
# Automatic Arch Linux installer (UEFI + GPT)
# Ejecutar desde el entorno live de Arch Linux como root.

set -Eeuo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CHROOT_SCRIPT="$SCRIPT_DIR/chroot-commands.sh"

# =========================
# Configuración por defecto
# =========================
DISK="/dev/sda"
TARGET_HOSTNAME="archvm"        # No usar HOSTNAME: bash la exporta con el host del live
TARGET_USER="archuser"
TIMEZONE="America/Bogota"
LOCALE="en_US.UTF-8"
KEYMAP="es"
EFI_SIZE_MIB=512
SWAP_MB=""
INCLUDE_FIRMWARE=0
ASSUME_YES=0
DO_REBOOT=1

usage() {
    cat <<'EOF'
Uso: ./archInstaller.sh [opciones]

Opciones:
  --disk DEVICE         Disco destino (por defecto: /dev/sda)
  --hostname NAME       Hostname del sistema (por defecto: archvm)
  --user NAME           Usuario con sudo (por defecto: archuser)
  --timezone ZONE       Zona horaria (por defecto: America/Bogota)
  --locale LOCALE       Locale UTF-8 (por defecto: en_US.UTF-8)
  --keymap MAP          Mapa de teclado de consola (por defecto: es)
  --efi-size MIB        Tamaño de la partición EFI en MiB (por defecto: 512)
  --swap MIB            Tamaño de swap en MiB (por defecto: 1024 si RAM >= 4 GiB, si no 512)
  --with-firmware       Incluir linux-firmware (hardware real o passthrough; por defecto no en VM)
  --no-firmware         No incluir linux-firmware (por defecto)
  --yes, -y             No pedir confirmación antes de borrar el disco
  --no-reboot           No reiniciar al terminar
  --reboot              Reiniciar al terminar (por defecto)
  -h, --help            Mostrar esta ayuda

Ejemplos:
  ./archInstaller.sh
  ./archInstaller.sh --disk /dev/vda --hostname lab01 --user uzer0 --yes
EOF
}

die() {
    echo "ERROR: $*" >&2
    exit 1
}

warn() {
    echo "AVISO: $*" >&2
}

need_arg() {
    (($# >= 2)) || die "Falta el valor para la opción '$1'"
}

partition_dev() {
    local disk="$1" num="$2"
    if [[ "$disk" =~ [0-9]$ ]]; then
        printf '%sp%s\n' "$disk" "$num"
    else
        printf '%s%s\n' "$disk" "$num"
    fi
}

while (($#)); do
    case "$1" in
        --disk)        need_arg "$@"; DISK="$2"; shift 2 ;;
        --disk=*)      DISK="${1#*=}"; shift ;;
        --hostname)    need_arg "$@"; TARGET_HOSTNAME="$2"; shift 2 ;;
        --hostname=*)  TARGET_HOSTNAME="${1#*=}"; shift ;;
        --user)        need_arg "$@"; TARGET_USER="$2"; shift 2 ;;
        --user=*)      TARGET_USER="${1#*=}"; shift ;;
        --timezone)    need_arg "$@"; TIMEZONE="$2"; shift 2 ;;
        --timezone=*)  TIMEZONE="${1#*=}"; shift ;;
        --locale)      need_arg "$@"; LOCALE="$2"; shift 2 ;;
        --locale=*)    LOCALE="${1#*=}"; shift ;;
        --keymap)      need_arg "$@"; KEYMAP="$2"; shift 2 ;;
        --keymap=*)    KEYMAP="${1#*=}"; shift ;;
        --efi-size)    need_arg "$@"; EFI_SIZE_MIB="$2"; shift 2 ;;
        --efi-size=*)  EFI_SIZE_MIB="${1#*=}"; shift ;;
        --swap)        need_arg "$@"; SWAP_MB="$2"; shift 2 ;;
        --swap=*)      SWAP_MB="${1#*=}"; shift ;;
        --with-firmware) INCLUDE_FIRMWARE=1; shift ;;
        --no-firmware) INCLUDE_FIRMWARE=0; shift ;;
        --yes|-y)      ASSUME_YES=1; shift ;;
        --no-reboot)   DO_REBOOT=0; shift ;;
        --reboot)      DO_REBOOT=1; shift ;;
        -h|--help)     usage; exit 0 ;;
        --)            shift; break ;;
        -*)            die "Opción desconocida: $1 (usa --help)" ;;
        *)             die "Argumento inesperado: $1 (usa --help)" ;;
    esac
done

(($# == 0)) || die "Argumentos inesperados: $* (usa --help)"

# =========================
# Validaciones previas
# =========================
[[ $EUID -eq 0 ]] || die "Ejecuta este script como root (entorno live de Arch)."
[[ -d /sys/firmware/efi ]] || die "El sistema no arrancó en modo UEFI. Usa firmware EFI en la VM."
[[ -f "$CHROOT_SCRIPT" ]] || die "No se encontró $CHROOT_SCRIPT"

for cmd in parted partprobe wipefs mkfs.fat mkswap mkfs.ext4 \
           pacstrap genfstab arch-chroot lsblk udevadm readlink; do
    command -v "$cmd" >/dev/null 2>&1 || die "Comando requerido no encontrado: $cmd"
done

[[ "$TARGET_HOSTNAME" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] \
    || die "Hostname inválido: '$TARGET_HOSTNAME'. Usa minúsculas, números y guiones."
[[ "$TARGET_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ && "$TARGET_USER" != "root" ]] \
    || die "Usuario inválido: '$TARGET_USER'."
[[ "$TIMEZONE" =~ ^[A-Za-z0-9_+/-]+$ && "$TIMEZONE" != *..* ]] \
    || die "Zona horaria inválida: '$TIMEZONE'."
[[ -f "/usr/share/zoneinfo/$TIMEZONE" ]] \
    || die "Zona horaria no encontrada en el live: $TIMEZONE"
[[ "$LOCALE" =~ ^[A-Za-z0-9_.@-]+$ ]] \
    || die "Locale inválido: '$LOCALE'."
if [[ -f /etc/locale.gen ]]; then
    LOCALE_RE="${LOCALE//./\\.}"
    grep -Eq "^#?${LOCALE_RE} UTF-8[[:space:]]*$" /etc/locale.gen \
        || die "Locale no disponible en el live: $LOCALE"
fi
[[ "$KEYMAP" =~ ^[A-Za-z0-9_.-]+$ ]] \
    || die "Keymap inválido: '$KEYMAP'."
if [[ -d /usr/share/kbd/keymaps ]]; then
    [[ -n "$(find /usr/share/kbd/keymaps -type f \
        \( -name "${KEYMAP}.map" -o -name "${KEYMAP}.map.gz" \) \
        -print -quit)" ]] \
        || die "Keymap no encontrado en el live: $KEYMAP"
fi
[[ "$EFI_SIZE_MIB" =~ ^[0-9]+$ ]] && ((EFI_SIZE_MIB >= 128)) \
    || die "Tamaño EFI inválido (mínimo 128 MiB)."

RAM_MB=$(awk '/^MemTotal:/ {print int($2 / 1024)}' /proc/meminfo)
if [[ -z "$SWAP_MB" ]]; then
    if ((RAM_MB >= 4096)); then
        SWAP_MB=1024
    else
        SWAP_MB=512
    fi
fi
[[ "$SWAP_MB" =~ ^[0-9]+$ ]] && ((SWAP_MB >= 128)) \
    || die "Tamaño de swap inválido (mínimo 128 MiB)."

SWAP_END_MIB=$((EFI_SIZE_MIB + SWAP_MB))

[[ -b "$DISK" ]] || die "No existe el dispositivo de bloque: $DISK"
DISK="$(readlink -f -- "$DISK")"
[[ -b "$DISK" ]] || die "No existe el dispositivo de bloque resuelto: $DISK"
[[ "$(lsblk -dn -o TYPE "$DISK" | tr -d '[:space:]')" == "disk" ]] \
    || die "$DISK no es un disco completo (¿es una partición o un dispositivo loop?)."

if [[ -n "$(lsblk -nr -o MOUNTPOINTS "$DISK" | tr -d '[:space:]')" ]]; then
    die "El disco $DISK tiene particiones montadas. Desmóntalas antes de continuar."
fi

PART_EFI="$(partition_dev "$DISK" 1)"
PART_SWAP="$(partition_dev "$DISK" 2)"
PART_ROOT="$(partition_dev "$DISK" 3)"

# =========================
# Estado para limpieza segura
# =========================
ROOT_MOUNTED=0
EFI_MOUNTED=0
SWAP_ACTIVE=0
INSTALL_OK=0

cleanup() {
    local rc=$?
    trap - EXIT ERR
    set +e
    if (( ! INSTALL_OK )); then
        echo "Limpiando estado tras fallo..." >&2
        if (( EFI_MOUNTED )) && mountpoint -q /mnt/boot; then
            umount /mnt/boot
        fi
        if (( ROOT_MOUNTED )) && mountpoint -q /mnt; then
            umount -R /mnt
        fi
        if (( SWAP_ACTIVE )) && [[ -b "$PART_SWAP" ]]; then
            swapoff "$PART_SWAP"
        fi
    fi
    exit "$rc"
}

on_error() {
    local rc=$?
    echo "ERROR: fallo en la línea $1 (código de salida $rc)" >&2
    exit "$rc"
}

trap cleanup EXIT
trap 'on_error $LINENO' ERR

# =========================
# Confirmación e información del disco
# =========================
echo "===> Disco objetivo: $DISK"
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS "$DISK"
echo
echo "    EFI:  ${EFI_SIZE_MIB} MiB"
echo "    Swap: ${SWAP_MB} MiB"
echo "    Root: resto del disco"
echo "    Hostname: $TARGET_HOSTNAME | Usuario: $TARGET_USER"
echo

if (( ! ASSUME_YES )); then
    [[ -t 0 ]] || die "Sin terminal interactiva: usa --yes para confirmar el borrado de $DISK."
    echo "¡ATENCIÓN! Se borrará TODO el contenido de $DISK."
    read -r -p "Escribe '$DISK' para confirmar: " confirmation
    [[ "$confirmation" == "$DISK" ]] || die "Confirmación cancelada."
fi

# =========================
# Tabla GPT y particiones
# =========================
echo "[1/8] Creando tabla GPT y particiones en $DISK..."
wipefs -a "$DISK" >/dev/null 2>&1 || true

parted -s -a optimal "$DISK" mklabel gpt
parted -s -a optimal "$DISK" mkpart ESP fat32 1MiB "${EFI_SIZE_MIB}MiB"
parted -s -a optimal "$DISK" set 1 esp on
parted -s -a optimal "$DISK" mkpart swap linux-swap "${EFI_SIZE_MIB}MiB" "${SWAP_END_MIB}MiB"
parted -s -a optimal "$DISK" mkpart root ext4 "${SWAP_END_MIB}MiB" 100%

partprobe "$DISK" >/dev/null 2>&1 || true
udevadm settle

wait_for_partition() {
    local dev="$1" i
    for i in {1..15}; do
        if [[ -b "$dev" ]]; then
            return 0
        fi
        sleep 1
    done
    return 1
}

for dev in "$PART_EFI" "$PART_SWAP" "$PART_ROOT"; do
    wait_for_partition "$dev" || die "No apareció la partición $dev tras reparticionar."
done

# =========================
# Formateo
# =========================
echo "[2/8] Formateando particiones..."
for part in "$PART_EFI" "$PART_SWAP" "$PART_ROOT"; do
    wipefs -a "$part" >/dev/null 2>&1 || true
done

mkfs.fat -F32 -n EFI "$PART_EFI"
mkswap -L swap "$PART_SWAP"
swapon "$PART_SWAP"
SWAP_ACTIVE=1
mkfs.ext4 -F -L root "$PART_ROOT"

# =========================
# Montaje
# =========================
echo "[3/8] Montando particiones..."
mkdir -p /mnt
mount "$PART_ROOT" /mnt
ROOT_MOUNTED=1
mkdir -p /mnt/boot
mount "$PART_EFI" /mnt/boot
EFI_MOUNTED=1

# =========================
# Sistema base
# =========================
echo "[4/8] Actualizando keyring del live..."
# En el live ISO es habitual refrescar solo el keyring antes de pacstrap -K.
pacman -Sy --noconfirm --needed archlinux-keyring

echo "[5/8] Instalando sistema base..."
# Base mínima para una VM funcional y compatible con ArchRice/evilArch:
# red (NetworkManager), sudo, git para clonar repos y zsh para evil-zsh-aliases.
PACKAGES=(
    base
    linux
    networkmanager
    grub
    efibootmgr
    sudo
    git
    zsh
    tzdata
    kbd
)

if ((INCLUDE_FIRMWARE)); then
    PACKAGES+=(linux-firmware)
fi

if [[ "$(uname -m)" == "x86_64" ]]; then
    if grep -qi 'GenuineIntel' /proc/cpuinfo; then
        PACKAGES+=(intel-ucode)
    elif grep -qi 'AuthenticAMD' /proc/cpuinfo; then
        PACKAGES+=(amd-ucode)
    fi
fi

pacstrap -K /mnt "${PACKAGES[@]}"

# =========================
# fstab
# =========================
echo "[6/8] Generando fstab..."
genfstab -U /mnt > /mnt/etc/fstab
if ! grep -Eq '^UUID=.*[[:space:]]/[[:space:]]' /mnt/etc/fstab; then
    die "El fstab generado no contiene una entrada válida para '/'."
fi
cat /mnt/etc/fstab

# =========================
# Chroot
# =========================
echo "[7/8] Configurando el sistema dentro de chroot..."
install -m 0755 "$CHROOT_SCRIPT" /mnt/root/chroot-commands.sh
{
    printf 'TARGET_HOSTNAME=%q\n' "$TARGET_HOSTNAME"
    printf 'TARGET_USER=%q\n' "$TARGET_USER"
    printf 'TIMEZONE=%q\n' "$TIMEZONE"
    printf 'LOCALE=%q\n' "$LOCALE"
    printf 'KEYMAP=%q\n' "$KEYMAP"
} > /mnt/root/install-config.sh
chmod 0600 /mnt/root/install-config.sh

arch-chroot /mnt /root/chroot-commands.sh

# No dejar scripts de instalación dentro del sistema destino.
rm -f /mnt/root/chroot-commands.sh /mnt/root/install-config.sh

# =========================
# Final
# =========================
echo "[8/8] Desmontando..."
sync
if (( SWAP_ACTIVE )); then
    swapoff "$PART_SWAP" || warn "No se pudo desactivar swap en $PART_SWAP."
    SWAP_ACTIVE=0
fi
umount -R /mnt
ROOT_MOUNTED=0
EFI_MOUNTED=0
INSTALL_OK=1

echo "Sistema base configurado correctamente."
if (( DO_REBOOT )); then
    echo "Reiniciando en 5 segundos... (retira el medio de instalación si aplica)"
    sleep 5
    reboot
else
    echo "Instalación terminada sin reiniciar (--no-reboot)."
fi
