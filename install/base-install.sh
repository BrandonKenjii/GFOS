#!/usr/bin/env bash
set -euo pipefail

# Barebones UEFI Arch Linux installer for GFOS (run from the Arch live ISO as root).
# Example:
#   ./install/base-install.sh --disk /dev/vda --user gfos --timezone America/Edmonton

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

DISK=""
USERNAME="gfos"
HOSTNAME="gfos"
TIMEZONE="UTC"
LOCALE="en_US.UTF-8"
KEYMAP="us"
YES_WIPE=0

usage() {
    cat <<EOF
Usage: $0 --disk /dev/XXX [options]

Options:
  --disk PATH       Target block device to WIPE and install onto (required)
  --user NAME       Primary user account (default: gfos)
  --hostname NAME   System hostname (default: gfos)
  --timezone TZ     IANA timezone, e.g. America/Vancouver (default: UTC)
  --locale LOCALE   System locale (default: en_US.UTF-8)
  --keymap MAP      Console keymap (default: us)
  --yes             Skip interactive WIPE confirmation (use with caution)
  -h, --help        Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --disk) DISK="$2"; shift 2 ;;
        --user) USERNAME="$2"; shift 2 ;;
        --hostname) HOSTNAME="$2"; shift 2 ;;
        --timezone) TIMEZONE="$2"; shift 2 ;;
        --locale) LOCALE="$2"; shift 2 ;;
        --keymap) KEYMAP="$2"; shift 2 ;;
        --yes) YES_WIPE=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
    esac
done

if [ "$(id -u)" -ne 0 ]; then
    echo "Error: run this script as root from the Arch Linux live ISO." >&2
    exit 1
fi

if [ ! -d /sys/firmware/efi/efivars ]; then
    echo "Error: UEFI mode is required (boot the VM with OVMF)." >&2
    exit 1
fi

if [ -z "$DISK" ] || [ ! -b "$DISK" ]; then
    echo "Error: valid --disk block device is required. Available disks:" >&2
    lsblk -d -o NAME,SIZE,MODEL,TYPE
    exit 1
fi

for cmd in sgdisk mkfs.fat mkfs.ext4 pacstrap genfstab arch-chroot blkid; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: missing required tool '$cmd' (are you inside the Arch live ISO?)." >&2
        exit 1
    fi
done

if [ ! -f "/usr/share/zoneinfo/$TIMEZONE" ]; then
    echo "Error: invalid timezone '$TIMEZONE'." >&2
    exit 1
fi

echo "========================================"
echo "  GFOS Base Arch Linux Installer"
echo "========================================"
echo "  Target disk : $DISK"
echo "  Hostname    : $HOSTNAME"
echo "  User        : $USERNAME (sudo enabled)"
echo "  Timezone    : $TIMEZONE"
echo "  Locale      : $LOCALE"
echo "========================================"
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS "$DISK"
echo

if [ "$YES_WIPE" -ne 1 ]; then
    read -r -p "ALL DATA on $DISK will be erased. Type WIPE to continue: " CONFIRM
    if [ "$CONFIRM" != "WIPE" ]; then
        echo "Aborted."
        exit 1
    fi
fi

# Resolve partition paths (/dev/vda1 vs /dev/nvme0n1p1)
if [[ "$DISK" == *"nvme"* || "$DISK" == *"mmcblk"* || "$DISK" == *"loop"* ]]; then
    PART_EFI="${DISK}p1"
    PART_ROOT="${DISK}p2"
else
    PART_EFI="${DISK}1"
    PART_ROOT="${DISK}2"
fi

echo "[1/6] Syncing clock and partitioning $DISK..."
timedatectl set-ntp true || true
umount -R /mnt 2>/dev/null || true
sgdisk --zap-all "$DISK"
sgdisk -n 1:0:+512M -t 1:ef00 -c 1:"EFI" "$DISK"
sgdisk -n 2:0:0 -t 2:8300 -c 2:"GFOS" "$DISK"
partprobe "$DISK"
sleep 1

echo "[2/6] Formatting partitions..."
mkfs.fat -F 32 -n EFI "$PART_EFI"
mkfs.ext4 -F -L GFOS "$PART_ROOT"

mount "$PART_ROOT" /mnt
mkdir -p /mnt/boot
mount -o umask=0077 "$PART_EFI" /mnt/boot

echo "[3/6] Installing barebones Arch packages..."
mapfile -t BASE_PKGS < <(grep -Ev '^\s*(#|$)' "$REPO_ROOT/packages/base.txt")
pacstrap -K /mnt "${BASE_PKGS[@]}"

echo "[4/6] Generating fstab..."
genfstab -U /mnt > /mnt/etc/fstab

echo "[5/6] Configuring system inside chroot..."
ROOT_PARTUUID="$(blkid -s PARTUUID -o value "$PART_ROOT")"

arch-chroot /mnt /bin/bash -euo pipefail <<CHROOT
ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
hwclock --systohc

sed -i "s/^#${LOCALE}/${LOCALE}/" /etc/locale.gen
locale-gen
echo "LANG=${LOCALE}" > /etc/locale.conf
echo "KEYMAP=${KEYMAP}" > /etc/vconsole.conf

echo "${HOSTNAME}" > /etc/hostname
cat > /etc/hosts <<HOSTS
127.0.0.1 localhost
::1       localhost
127.0.1.1 ${HOSTNAME}.localdomain ${HOSTNAME}
HOSTS

# Compressed swap in RAM (keeps 4 GB VMs and laptops snappy)
cat > /etc/systemd/zram-generator.conf <<ZRAM
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
ZRAM

# Enable sudo for wheel group
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel
visudo -cf /etc/sudoers.d/10-wheel

# Create user account
if ! id -u "${USERNAME}" >/dev/null 2>&1; then
    useradd -m -G wheel,video,input,audio -s /bin/bash "${USERNAME}"
fi

# Install systemd-boot
bootctl install
cat > /boot/loader/loader.conf <<LOADER
default gfos.conf
timeout 2
console-mode max
editor no
LOADER

{
    echo "title   GFOS (Arch Linux)"
    echo "linux   /vmlinuz-linux"
    [ -f /boot/intel-ucode.img ] && echo "initrd  /intel-ucode.img"
    [ -f /boot/amd-ucode.img ] && echo "initrd  /amd-ucode.img"
    echo "initrd  /initramfs-linux.img"
    echo "options root=PARTUUID=${ROOT_PARTUUID} rw quiet"
} > /boot/loader/entries/gfos.conf

# Enable core services
systemctl enable NetworkManager.service
systemctl enable systemd-timesyncd.service
systemctl enable sshd.service
CHROOT

echo "[6/6] Set password for user '${USERNAME}':"
arch-chroot /mnt passwd "$USERNAME"
echo "Set password for root (or press Ctrl+C if you prefer locking it manually):"
arch-chroot /mnt passwd root

umount -R /mnt

echo
echo "Base Arch install complete!"
echo "Next steps:"
echo "  1. Run: poweroff"
echo "  2. Boot the VM without --iso: ./vm/start-vm.sh"
echo "  3. Log in as '${USERNAME}' and run:"
echo "       sudo mkdir -p /mnt/gfos"
echo "       sudo mount -t 9p -o trans=virtio,version=9p2000.L,msize=104857600 gfos /mnt/gfos"
echo "       /mnt/gfos/install/install-gfos.sh --vm"
echo "  4. Reboot into GFOS!"
