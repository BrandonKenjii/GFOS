#!/usr/bin/env bash
set -euo pipefail

# Create the GFOS QEMU disk image, UEFI NVRAM copy, and download/verify the Arch ISO.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DISK="${SCRIPT_DIR}/gfos.qcow2"
DISK_SIZE="${GFOS_VM_DISK_SIZE:-40G}"
OVMF_VARS_LOCAL="${SCRIPT_DIR}/OVMF_VARS.fd"
ISO_MIRROR="https://geo.mirror.pkgbuild.com/iso/latest"

find_ovmf_vars() {
    for p in \
        /usr/share/edk2/x64/OVMF_VARS.4m.fd \
        /usr/share/edk2-ovmf/x64/OVMF_VARS.4m.fd \
        /usr/share/edk2/x64/OVMF_VARS.fd \
        /usr/share/edk2-ovmf/x64/OVMF_VARS.fd; do
        if [ -f "$p" ]; then
            echo "$p"
            return 0
        fi
    done
    return 1
}

if ! command -v qemu-img >/dev/null 2>&1; then
    echo "Error: qemu-img is not installed. Run ./vm/setup-host.sh (or: sudo pacman -S qemu-desktop edk2-ovmf)." >&2
    exit 1
fi

if [ ! -f "$DISK" ]; then
    echo "Creating ${DISK_SIZE} thin-provisioned qcow2 disk at ${DISK}..."
    qemu-img create -f qcow2 "$DISK" "$DISK_SIZE"
else
    echo "[OK] Disk already exists: ${DISK}"
fi

if [ ! -f "$OVMF_VARS_LOCAL" ]; then
    if VARS_SRC="$(find_ovmf_vars)"; then
        echo "Copying UEFI NVRAM template from ${VARS_SRC}..."
        cp "$VARS_SRC" "$OVMF_VARS_LOCAL"
    else
        echo "Error: OVMF_VARS firmware not found. Install edk2-ovmf first." >&2
        exit 1
    fi
else
    echo "[OK] UEFI NVRAM already exists: ${OVMF_VARS_LOCAL}"
fi

# Download latest Arch ISO if no archlinux-*.iso exists yet
EXISTING_ISO="$(ls -1t "${SCRIPT_DIR}"/archlinux-*.iso 2>/dev/null | head -n 1 || true)"
if [ -n "$EXISTING_ISO" ]; then
    echo "[OK] Arch ISO already present: ${EXISTING_ISO}"
else
    echo "Fetching latest Arch Linux ISO checksums..."
    (
        cd "$SCRIPT_DIR"
        curl -fsSLO "${ISO_MIRROR}/sha256sums.txt"
        ISO_NAME="$(awk '/archlinux-[0-9]+\.[0-9]+\.[0-9]+-x86_64\.iso$/ {print $2; exit}' sha256sums.txt)"
        echo "Downloading ${ISO_NAME}..."
        curl -fSL -C - -o "$ISO_NAME" "${ISO_MIRROR}/${ISO_NAME}"
        echo "Verifying SHA-256..."
        grep "  ${ISO_NAME}$" sha256sums.txt | sha256sum -c -
    )
fi

echo
echo "VM ready!"
echo "  First boot (install Arch): ${SCRIPT_DIR}/start-vm.sh --iso"
echo "  Normal boot              : ${SCRIPT_DIR}/start-vm.sh"
