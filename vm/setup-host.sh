#!/usr/bin/env bash
set -euo pipefail

# One-time host setup for running the GFOS test VM on Arch / EndeavourOS.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Checking host virtualization ==="
if grep -qEm1 '(vmx|svm)' /proc/cpuinfo; then
    echo "[OK] CPU virtualization flag (VT-x/AMD-V) is enabled."
else
    echo "[WARN] No vmx/svm flag found in /proc/cpuinfo."
    echo "       Intel VT-x / AMD-V appears disabled in BIOS/UEFI."
    echo "       The VM will still run via software emulation (TCG), just slower."
    echo "       To enable fast KVM acceleration on an ASUS Zenbook:"
    echo "         Reboot -> hold F2 -> Advanced -> Intel Virtualization Technology -> Enabled -> F10."
fi

echo
echo "=== Installing QEMU and UEFI firmware (OVMF) ==="
sudo pacman -S --needed qemu-desktop edk2-ovmf

if getent group kvm >/dev/null 2>&1 && ! id -nG "$USER" | grep -qw kvm; then
    echo
    echo "=== Adding $USER to the kvm group ==="
    sudo usermod -aG kvm "$USER"
    echo "[NOTE] Log out and back in once for the kvm group change to take effect."
fi

echo
echo "=== Creating VM disk and verifying Arch ISO ==="
"$SCRIPT_DIR/create-vm.sh"

echo
echo "Host setup complete! Launch the installer with:"
echo "  $SCRIPT_DIR/start-vm.sh --iso"
