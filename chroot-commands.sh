#!/bin/bash
set -e

HOSTNAME="yourhostname"
TIMEZONE="America/Bogota"
KEYMAP="es"
LOCALE="en_US.UTF-8"
NEW_USER="yourusername"

# -------------------------
# Hostname
# -------------------------
echo "$HOSTNAME" > /etc/hostname

cat <<EOF > /etc/hosts
127.0.0.1   localhost
::1         localhost
127.0.1.1   $HOSTNAME.localdomain $HOSTNAME
EOF

# -------------------------
# Time
# -------------------------
ln -sf /usr/share/zoneinfo/$TIMEZONE /etc/localtime
hwclock -w

# -------------------------
# Locale
# -------------------------
sed -i "s/#$LOCALE UTF-8/$LOCALE UTF-8/" /etc/locale.gen
locale-gen
echo "LANG=$LOCALE" > /etc/locale.conf

# -------------------------
# Keyboard
# -------------------------
echo "KEYMAP=$KEYMAP" > /etc/vconsole.conf

# -------------------------
# Network
# -------------------------
systemctl enable NetworkManager

# -------------------------
# GRUB (UEFI)
# -------------------------
grub-install \
  --target=x86_64-efi \
  --efi-directory=/boot \
  --bootloader-id=GRUB

grub-mkconfig -o /boot/grub/grub.cfg

# -------------------------
# Users
# -------------------------
passwd

useradd -m "$NEW_USER"
usermod -aG wheel "$NEW_USER"
sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers
passwd "$NEW_USER"

echo "Sistema base configurado correctamente."
