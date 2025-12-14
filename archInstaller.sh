#!/bin/bash
set -e

# =========================
# Configuración básica
# =========================
loadkeys es

DISK="/dev/sda"

EFI_SIZE="512MiB"
SWAP_SIZE="$(free -m | awk '/^Mem:/ {print int($2/2)}')MiB"
ROOT_SIZE="30GiB"

# =========================
# Mostrar discos
# =========================
lsblk
sleep 3

# =========================
# Tabla GPT
# =========================
parted -s "$DISK" mklabel gpt

# =========================
# Particiones
# =========================

# EFI
parted -s "$DISK" mkpart ESP fat32 1MiB $EFI_SIZE
parted -s "$DISK" set 1 esp on

# Swap
parted -s "$DISK" mkpart primary linux-swap $EFI_SIZE $(( ${SWAP_SIZE%MiB} + 512 ))MiB

# Root
parted -s "$DISK" mkpart primary ext4 $(( ${SWAP_SIZE%MiB} + 512 ))MiB $ROOT_SIZE

# Home
parted -s "$DISK" mkpart primary ext4 $ROOT_SIZE 100%

# =========================
# Formateo
# =========================
mkfs.fat -F32 "${DISK}1"
mkswap "${DISK}2"
swapon "${DISK}2"
mkfs.ext4 "${DISK}3"
mkfs.ext4 "${DISK}4"

# =========================
# Montaje
# =========================
mount "${DISK}3" /mnt

mkdir -p /mnt/boot
mount "${DISK}1" /mnt/boot

mkdir -p /mnt/home
mount "${DISK}4" /mnt/home

# =========================
# Sistema base
# =========================
pacman -Sy --noconfirm archlinux-keyring

pacstrap -K /mnt \
  base linux linux-firmware sof-firmware \
  networkmanager wpa_supplicant \
  sudo nano neovim \
  grub efibootmgr \
  man-db man-pages texinfo

# =========================
# fstab
# =========================
genfstab -U /mnt > /mnt/etc/fstab
cat /mnt/etc/fstab
sleep 3

# =========================
# Chroot
# =========================
cp chroot-commands.sh /mnt/root/chroot-commands.sh
chmod +x /mnt/root/chroot-commands.sh

arch-chroot /mnt /root/chroot-commands.sh

# =========================
# Final
# =========================
umount -R /mnt
reboot
