#!/bin/bash
set -e

# =========================
# Configuración básica
# =========================
loadkeys es

DISK="/dev/sda"          # Cambia si es nvme0n1
EFI_SIZE="512MiB"

# Swap pequeño y predecible (apto para discos chicos)
RAM_MB=$(free -m | awk '/^Mem:/ {print $2}')
SWAP_MB=512
(( RAM_MB >= 4096 )) && SWAP_MB=1024
SWAP_SIZE="${SWAP_MB}MiB"

# =========================
# Info previa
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
parted -s "$DISK" mkpart primary linux-swap \
  $EFI_SIZE $(( ${SWAP_MB} + 512 ))MiB

# Root (todo el resto)
parted -s "$DISK" mkpart primary ext4 \
  $(( ${SWAP_MB} + 512 ))MiB 100%

# =========================
# Formateo
# =========================
mkfs.fat -F32 "${DISK}1"
mkswap "${DISK}2"
swapon "${DISK}2"
mkfs.ext4 "${DISK}3"

# =========================
# Montaje
# =========================
mount "${DISK}3" /mnt
mkdir -p /mnt/boot
mount "${DISK}1" /mnt/boot

# =========================
# Sistema base (mínimo)
# =========================
pacman -Sy --noconfirm archlinux-keyring

pacstrap -K /mnt \
  base linux linux-firmware \
  networkmanager \
  grub efibootmgr \
  sudo nano

# =========================
# fstab
# =========================
genfstab -U /mnt > /mnt/etc/fstab
cat /mnt/etc/fstab
sleep 2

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
