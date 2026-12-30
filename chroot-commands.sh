#!/usr/bin/env bash
# Configura el sistema Arch ya instalado dentro de arch-chroot.

set -Eeuo pipefail
export LC_ALL=C

CONFIG_FILE="${CONFIG_FILE:-/root/install-config.sh}"
if [[ -f "$CONFIG_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$CONFIG_FILE"
fi

TARGET_HOSTNAME="${TARGET_HOSTNAME:-archvm}"
TARGET_USER="${TARGET_USER:-archuser}"
TIMEZONE="${TIMEZONE:-America/Bogota}"
LOCALE="${LOCALE:-en_US.UTF-8}"
KEYMAP="${KEYMAP:-es}"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

warn() {
    echo "AVISO: $*" >&2
}

on_error() {
    local rc=$?
    echo "ERROR: fallo en la línea $1 (código de salida $rc)" >&2
    exit "$rc"
}

trap 'on_error $LINENO' ERR

# -------------------------
# Validación
# -------------------------
[[ "$TARGET_HOSTNAME" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] \
    || die "Hostname inválido: '$TARGET_HOSTNAME'."
[[ "$TARGET_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ && "$TARGET_USER" != "root" ]] \
    || die "Usuario inválido: '$TARGET_USER'."
[[ "$TIMEZONE" =~ ^[A-Za-z0-9_+/-]+$ && "$TIMEZONE" != *..* ]] \
    || die "Zona horaria inválida: '$TIMEZONE'."
[[ -f "/usr/share/zoneinfo/$TIMEZONE" ]] \
    || die "Zona horaria no encontrada: $TIMEZONE (¿falta el paquete tzdata?)."
[[ "$KEYMAP" =~ ^[A-Za-z0-9_.-]+$ ]] \
    || die "Keymap inválido: '$KEYMAP'."
[[ -d /usr/share/kbd/keymaps ]] \
    || die "No existe /usr/share/kbd/keymaps (¿falta el paquete kbd?)."
if [[ -z "$(find /usr/share/kbd/keymaps -type f \
        \( -name "${KEYMAP}.map" -o -name "${KEYMAP}.map.gz" \) \
        -print -quit)" ]]; then
    die "Keymap no encontrado: $KEYMAP"
fi
[[ "$LOCALE" =~ ^[A-Za-z0-9_.@-]+$ ]] \
    || die "Locale inválido: '$LOCALE'."

LOCALE_RE="${LOCALE//./\\.}"
if ! grep -Eq "^#?${LOCALE_RE} UTF-8[[:space:]]*$" /etc/locale.gen; then
    die "Locale no disponible en /etc/locale.gen: $LOCALE"
fi

# -------------------------
# Hostname
# -------------------------
printf '%s\n' "$TARGET_HOSTNAME" > /etc/hostname

cat > /etc/hosts <<EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${TARGET_HOSTNAME}.localdomain ${TARGET_HOSTNAME}
EOF

# -------------------------
# Time
# -------------------------
ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
hwclock --systohc || warn "No se pudo sincronizar el reloj hardware (hwclock)."

# -------------------------
# Locale
# -------------------------
sed -i -E "s/^#?${LOCALE_RE} UTF-8[[:space:]]*$/${LOCALE} UTF-8/" /etc/locale.gen
locale-gen
printf 'LANG=%s\n' "$LOCALE" > /etc/locale.conf

# -------------------------
# Keyboard
# -------------------------
printf 'KEYMAP=%s\n' "$KEYMAP" > /etc/vconsole.conf

# -------------------------
# Network
# -------------------------
systemctl enable NetworkManager.service

# -------------------------
# GRUB (UEFI)
# -------------------------
if ! grub-install \
    --target=x86_64-efi \
    --efi-directory=/boot \
    --bootloader-id=GRUB \
    --recheck; then
    warn "grub-install con NVRAM falló; reintentando con --removable."
    grub-install \
        --target=x86_64-efi \
        --efi-directory=/boot \
        --bootloader-id=GRUB \
        --removable \
        --recheck
fi
grub-mkconfig -o /boot/grub/grub.cfg

# -------------------------
# Users
# -------------------------
echo "Establece la contraseña de root:"
passwd

if ! id -u "$TARGET_USER" >/dev/null 2>&1; then
    useradd -m -G wheel -s /bin/bash "$TARGET_USER"
else
    warn "El usuario $TARGET_USER ya existe; asegurando grupo wheel."
    usermod -aG wheel "$TARGET_USER"
fi

echo "Establece la contraseña de $TARGET_USER:"
passwd "$TARGET_USER"

mkdir -p /etc/sudoers.d
printf '%s\n' '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel
visudo -cf /etc/sudoers >/dev/null

echo "Sistema base configurado correctamente."
