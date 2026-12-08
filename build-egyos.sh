#!/bin/bash
set -e

echo "=== Starting EgyOS 1.0 Build Process ==="

apt-get update -y
apt-get install -y debootstrap squashfs-tools xorriso isolinux syslinux-common live-boot live-config wget curl ca-certificates gnupg

WORK_DIR="/tmp/egyos-build"
CHROOT_DIR="$WORK_DIR/chroot"
ISO_DIR="$WORK_DIR/iso"

rm -rf "$WORK_DIR"
mkdir -p "$CHROOT_DIR" "$ISO_DIR/live"

debootstrap --arch=amd64 bookworm "$CHROOT_DIR" http://deb.debian.org/debian/

mount --bind /dev "$CHROOT_DIR/dev"
mount -t proc none "$CHROOT_DIR/proc"
mount -t sysfs none "$CHROOT_DIR/sys"
mount -t devpts none "$CHROOT_DIR/dev/pts"

cleanup() {
    umount -lf "$CHROOT_DIR/dev/pts" 2>/dev/null || true
    umount -lf "$CHROOT_DIR/sys" 2>/dev/null || true
    umount -lf "$CHROOT_DIR/proc" 2>/dev/null || true
    umount -lf "$CHROOT_DIR/dev" 2>/dev/null || true
}
trap cleanup EXIT

cat << 'EOF' > "$CHROOT_DIR/setup-egyos.sh"
#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive

echo "EgyOS" > /etc/hostname
cat << 'OSREL' > /etc/os-release
PRETTY_NAME="EgyOS 1.0"
NAME="EgyOS"
VERSION_ID="1.0"
VERSION="1.0 (Cairo)"
ID=egyos
ID_LIKE=debian
HOME_URL="https://github.com/"
OSREL

cat << 'SOURCES' > /etc/apt/sources.list
deb http://deb.debian.org/debian bookworm main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security bookworm-security main contrib non-free non-free-firmware
deb http://deb.debian.org/debian bookworm-updates main contrib non-free non-free-firmware
SOURCES

apt-get update -y
apt-get install -y --no-install-recommends \
    linux-image-amd64 \
    systemd-sysv \
    network-manager \
    xfce4 \
    xfce4-terminal \
    xfce4-goodies \
    lightdm \
    lightdm-gtk-greeter \
    gnome-software \
    gnome-software-plugin-flatpak \
    flatpak \
    wine \
    mesa-vulkan-drivers \
    fonts-noto-core \
    fonts-noto-color-emoji \
    sudo

flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

wget -q https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -O /tmp/chrome.deb
apt-get install -y /tmp/chrome.deb || apt-get -f install -y
rm -f /tmp/chrome.deb

useradd -m -s /bin/bash -G sudo egyos || true
echo "egyos:egyos" | chpasswd

apt-get clean
rm -rf /var/lib/apt/lists/*
EOF

chmod +x "$CHROOT_DIR/setup-egyos.sh"
chroot "$CHROOT_DIR" /setup-egyos.sh
rm -f "$CHROOT_DIR/setup-egyos.sh"

umount -lf "$CHROOT_DIR/dev/pts" || true
umount -lf "$CHROOT_DIR/sys" || true
umount -lf "$CHROOT_DIR/proc" || true
umount -lf "$CHROOT_DIR/dev" || true
trap - EXIT

mksquashfs "$CHROOT_DIR" "$ISO_DIR/live/filesystem.squashfs" -comp xz -e boot

cp "$CHROOT_DIR"/boot/vmlinuz-* "$ISO_DIR/live/vmlinuz"
cp "$CHROOT_DIR"/boot/initrd.img-* "$ISO_DIR/live/initrd"

cp /usr/lib/ISOLINUX/isolinux.bin "$ISO_DIR/isolinux.bin"
cp /usr/lib/syslinux/modules/bios/ldlinux.c32 "$ISO_DIR/ldlinux.c32"
cp /usr/lib/syslinux/modules/bios/libutil.c32 "$ISO_DIR/libutil.c32"
cp /usr/lib/syslinux/modules/bios/menu.c32 "$ISO_DIR/menu.c32"
cp /usr/lib/syslinux/modules/bios/vesamenu.c32 "$ISO_DIR/vesamenu.c32"

cat << 'ISOLINUX' > "$ISO_DIR/isolinux.cfg"
DEFAULT egyos
LABEL egyos
  MENU LABEL Start EgyOS 1.0
  KERNEL /live/vmlinuz
  APPEND initrd=/live/initrd boot=live quiet splash
ISOLINUX

mkdir -p "$WORK_DIR/output"
xorriso -as mkisofs \
  -o "$WORK_DIR/output/EgyOS-1.0.iso" \
  -isolinux-mbr /usr/lib/ISOLINUX/isohdpfx.bin \
  -c isolinux/boot.cat \
  -b isolinux.bin \
  -no-emul-boot \
  -boot-load-size 4 \
  -boot-info-table \
  "$ISO_DIR"

mkdir -p /github/workspace/dist
cp "$WORK_DIR/output/EgyOS-1.0.iso" /github/workspace/dist/EgyOS-1.0.iso

echo "=== EgyOS 1.0 ISO built successfully! ==="
