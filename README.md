# Automatic Arch

Script para instalar automáticamente una base funcional de Arch Linux en una VM con **UEFI + GPT**. Incluye particionado, formateo, sistema base, GRUB UEFI, NetworkManager, usuario con `sudo` y configuración regional.

> ⚠️ **El script borra todo el contenido del disco destino.** Por defecto pide confirmación escribiendo la ruta del disco; usa `--yes` solo en automatización controlada.

---

## Cadena de repositorios

Este repositorio es el **primer paso** de una cadena de instalación pensada para levantar un Arch Linux funcional y reproducible:

```text
automaticArch  →  ArchRice  →  evilArch
```

* **`automaticArch` (este repositorio):** instala la base Arch Linux con UEFI + GPT, red, `sudo`, `zsh` y usuario normal.
* **Siguiente paso — [ArchRice](https://github.com/Casey-Lux/ArchRice):** despliega el entorno gráfico y la configuración de escritorio (Qtile, Zsh, terminales, etc.) sobre la base creada aquí.
* **Paso opcional posterior:** `evilArch` añade herramientas de seguridad ofensiva seleccionadas sobre un sistema ya instalado. Consulta su uso en el README de ArchRice o en el repositorio `evilArch`.

La base que genera este script es compatible con ambos repositorios: incluye red (`NetworkManager`), `sudo` con grupo `wheel`, `git`, `zsh` y `pacman`.

---

## Requisitos

* Conexión a internet activa (`ping -c 1 8.8.8.8`)
* Entorno live de Arch Linux arrancado en **modo UEFI**
* Firmware EFI habilitado en la VM (ver `help.txt` para VMware)
* Git en el live para clonar el repositorio (`pacman -Sy git`)
* Ejecutar como `root` (el live de Arch ya lo es)

---

## Instalación completa desde el live de Arch

### 1. Arrancar el live en modo UEFI

Inicia la ISO de Arch Linux en la VM con firmware EFI habilitado. Comprueba que el sistema arrancó en UEFI:

```bash
ls /sys/firmware/efi
```

Si el directorio no existe, la VM arrancó en modo BIOS/Legacy y el instalador se detendrá.

### 2. Conectar la red y ajustar el teclado

```bash
ping -c 1 8.8.8.8
loadkeys es   # opcional; el instalador configura el keymap del sistema destino
```

Si necesitas Wi-Fi en el live, puedes usar `iwctl` antes de continuar.

### 3. Clonar el repositorio

```bash
pacman -Sy git
git clone https://github.com/Casey-Lux/automaticArch
cd automaticArch
```

### 4. Ejecutar el instalador

```bash
chmod +x archInstaller.sh
./archInstaller.sh
```

El script:

1. Valida que se ejecuta como root, en UEFI y con las herramientas necesarias.
2. Muestra el disco objetivo y pide confirmarlo escribiendo su ruta.
3. Crea una tabla GPT con particiones EFI (FAT32), swap y root (ext4).
4. Instala el sistema base, `GRUB` UEFI y el resto de paquetes mínimos.
5. Configura hostname, `/etc/hosts`, zona horaria, locale, keymap, `NetworkManager` y `sudo` para `wheel`.
6. Durante el `chroot` pedirá las contraseñas de `root` y del usuario creado.

También puedes pasar las opciones por línea de comandos (ver más abajo) para evitar preguntas interactivas.

### 5. Reiniciar y comprobar la base

Al terminar, el script desmonta el sistema y reinicia por defecto. Retira el medio de instalación si es necesario. La VM debería arrancar por GRUB en modo UEFI.

Inicia sesión con el usuario creado y verifica:

```bash
ping -c 1 8.8.8.8
sudo -v
zsh --version
systemctl status NetworkManager --no-pager
```

### 6. Siguiente paso: instalar ArchRice

Con la base funcionando, continúa con **[ArchRice](https://github.com/Casey-Lux/ArchRice)**. Desde el usuario normal:

```bash
git clone https://github.com/Casey-Lux/ArchRice.git
cd ArchRice
chmod +x autoinstall.sh
./autoinstall.sh
```

El instalador de ArchRice se ejecuta **sin `sudo`** y usa `sudo` internamente para instalar paquetes. Al terminar, reinicia la sesión/shell y ejecuta `startx` para entrar en Qtile. Para los pasos detallados, consulta el README de ArchRice.

---

## Opciones de `archInstaller.sh`

```text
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
* `linux-firmware` es opcional (`--with-firmware`); no suele hacer falta en VM con virtio/VMware y ahorra espacio/tiempo. Úsalo en hardware real o con passthrough.
* Base compatible con [ArchRice](https://github.com/Casey-Lux/ArchRice) (necesita red, `sudo` y `wheel`) y con `evilArch` (`zsh`, `sudo`, `pacman`, `git`)
* `fstab` generado con UUIDs
* Hostname, `/etc/hosts`, zona horaria, locale y keymap
* `NetworkManager` habilitado
* GRUB UEFI (con fallback `--removable` si falla la entrada NVRAM)
* Usuario en el grupo `wheel` con regla `sudo` validada por `visudo`

---

## Compatibilidad con ArchRice y evilArch

* **ArchRice** solo necesita una base Arch con red, `sudo` y `git`; este instalador ya deja todo lo necesario. Tras reiniciar, ejecuta `./autoinstall.sh` como usuario normal y luego `startx`.
* **evilArch** está pensado para ejecutarse sobre un Arch ya instalado y con `zsh`; la base de `automaticArch` cumple esos requisitos. Se recomienda completar primero ArchRice si quieres el entorno gráfico, aunque no es obligatorio para `evilArch`.

---

## Notas

* El disco destino debe estar completamente desmontado.
* Las rutas de particiones se manejan para discos tipo `sda`/`vda` y también `nvme0n1`/`mmcblk0`.
* Ante un error, el script intenta desmontar `/mnt` y desactivar la swap automáticamente.
* Si el arranque UEFI falla, revisa que la VM tenga firmware EFI y Secure Boot desactivado salvo que configures tus propias claves.
* Revisa siempre `help.txt` para la configuración EFI de VMware.

---

## Licencia

Este proyecto está licenciado bajo MIT. Puedes usarlo, modificarlo y compartirlo.
