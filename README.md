# Automatic Arch

Script para instalar automáticamente una base funcional de Arch Linux en una VM con **UEFI + GPT**. Incluye particionado, formateo, sistema base, GRUB UEFI, NetworkManager, usuario con `sudo` y configuración regional.

> ⚠️ **El script borra todo el contenido del disco destino.** Por defecto pide confirmación escribiendo la ruta del disco; usa `--yes` solo en automatización controlada.

---

## Requisitos

* Conexión a internet activa (`ping -c 1 8.8.8.8`)
* Entorno live de Arch Linux arrancado en **modo UEFI**
* Firmware EFI habilitado en la VM (ver `help.txt` para VMware)
* Git instalado para clonar el repositorio
* Ejecutar como `root` (el live de Arch ya lo es)

---

## Instalación

### 1. Preparación

Verifica la red y la configuración de teclado del live:

```bash
ping -c 1 8.8.8.8
loadkeys es   # opcional; el instalador configura el keymap del sistema destino
```

### 2. Clonar el repositorio

```bash
pacman -Sy git
git clone https://github.com/Casey-Lux/automaticArch
cd automaticArch
```

### 3. Ejecutar el instalador

```bash
chmod +x archInstaller.sh
./archInstaller.sh
```

El script muestra el disco objetivo y pide confirmarlo. Durante el `chroot` pedirá las contraseñas de `root` y del usuario creado.

### 4. Finalizar

Al terminar desmonta el sistema, retira el medio de instalación y reinicia. La VM debería arrancar por GRUB en modo UEFI con `NetworkManager` habilitado.

---

## Opciones

```text
Uso: ./archInstaller.sh [opciones]

  --disk DEVICE         Disco destino (por defecto: /dev/sda)
  --hostname NAME       Hostname del sistema (por defecto: archvm)
  --user NAME           Usuario con sudo (por defecto: archuser)
  --timezone ZONE       Zona horaria (por defecto: America/Bogota)
  --locale LOCALE       Locale UTF-8 (por defecto: en_US.UTF-8)
  --keymap MAP          Mapa de teclado de consola (por defecto: es)
  --efi-size MIB        Tamaño de la partición EFI en MiB (por defecto: 512)
  --swap MIB            Swap en MiB (por defecto: 1024 si RAM >= 4 GiB, si no 512)
  --with-firmware       Incluir linux-firmware (hardware real o passthrough; por defecto no)
  --no-firmware         No incluir linux-firmware (por defecto en VM)
  --yes, -y             No pedir confirmación antes de borrar el disco
  --no-reboot           No reiniciar al terminar
  --reboot              Reiniciar al terminar (por defecto)
  -h, --help            Mostrar ayuda
```

Ejemplos:

```bash
# Instalación interactiva en /dev/sda
./archInstaller.sh

# VM con disco virtio (/dev/vda), sin preguntas y sin reiniciar
./archInstaller.sh --disk /dev/vda --hostname lab01 --user uzer0 --yes --no-reboot

# Hardware real o VM con passthrough que necesite firmware
./archInstaller.sh --disk /dev/nvme0n1 --with-firmware
```

---

## Qué instala y configura

* Tabla GPT con particiones EFI (FAT32), swap y root (ext4)
* Sistema base mínimo para VM: `base`, `linux`, `networkmanager`, `grub`, `efibootmgr`, `sudo`, `git`, `zsh`, `tzdata`, `kbd` y microcódigo `intel-ucode`/`amd-ucode` según la CPU
* `linux-firmware` es opcional (`--with-firmware`); no suele hacer falta en VM con virtio/VMware y ahorra espacio/tiempo
* Base compatible con `ArchRice` (necesita red, `sudo` y wheel) y `evilArch` (`zsh`, `sudo`, `pacman`)
* `fstab` generado con UUIDs
* Hostname, `/etc/hosts`, zona horaria, locale y keymap
* `NetworkManager` habilitado
* GRUB UEFI (con fallback `--removable` si falla la entrada NVRAM)
* Usuario en el grupo `wheel` con regla `sudo` validada por `visudo`

---

## Notas

* El disco destino debe estar completamente desmontado.
* Las rutas de particiones se manejan para discos tipo `sda`/`vda` y también `nvme0n1`/`mmcblk0`.
* Ante un error, el script intenta desmontar `/mnt` y desactivar la swap automáticamente.
* Si el arranque UEFI falla, revisa que la VM tenga firmware EFI y Secure Boot desactivado salvo que configures tus propias claves.

---

## Licencia

Este proyecto está licenciado bajo MIT. Puedes usarlo, modificarlo y compartirlo.
