#!/usr/bin/env bash
set -euo pipefail

# Launch the GFOS QEMU virtual machine.
# Automatically uses KVM when /dev/kvm is available, or falls back to multi-threaded TCG.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

DISK="${SCRIPT_DIR}/gfos.qcow2"
OVMF_VARS="${SCRIPT_DIR}/OVMF_VARS.fd"
RAM="${GFOS_VM_RAM:-4096M}"
CPUS="${GFOS_VM_CPUS:-4}"
SSH_PORT="${GFOS_VM_SSH_PORT:-2222}"
RES="${GFOS_VM_RES:-1440x900}"
USE_ISO=0
ISO_PATH=""
USE_SNAPSHOT=0
USE_GL=0
USE_AUDIO=1
USE_SHARE=1

usage() {
    cat <<EOF
Usage: $0 [options]

Options:
  --iso [PATH]      Boot from the Arch Linux ISO (defaults to newest vm/archlinux-*.iso)
  --snapshot        Disposable session (all disk writes are discarded on exit)
  --gl              Enable virtio-vga-gl 3D acceleration (recommended with KVM)
  --ram SIZE        Guest memory, e.g. 6144M or 4G (default: 4096M)
  --cpus N          Guest vCPU count (default: 4)
  --res WxH         Initial virtual display resolution (default: 1440x900)
  --ssh-port PORT   Host localhost port forwarded to guest port 22 (default: 2222)
  --no-audio        Disable virtual PipeWire audio device
  --no-share        Disable virtio-9p shared host repo folder
  -h, --help        Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --iso)
            USE_ISO=1
            if [ $# -ge 2 ] && [[ "$2" != --* ]]; then
                ISO_PATH="$2"
                shift 2
            else
                shift
            fi
            ;;
        --snapshot) USE_SNAPSHOT=1; shift ;;
        --gl) USE_GL=1; shift ;;
        --ram) RAM="$2"; shift 2 ;;
        --cpus) CPUS="$2"; shift 2 ;;
        --res) RES="$2"; shift 2 ;;
        --ssh-port) SSH_PORT="$2"; shift 2 ;;
        --no-audio) USE_AUDIO=0; shift ;;
        --no-share) USE_SHARE=0; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
    esac
done

if ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
    echo "Error: qemu-system-x86_64 is not installed. Run ./vm/setup-host.sh first." >&2
    exit 1
fi

if [ ! -f "$DISK" ] || [ ! -f "$OVMF_VARS" ]; then
    echo "Error: VM disk or UEFI vars missing. Run ./vm/create-vm.sh first." >&2
    exit 1
fi

find_ovmf_code() {
    for p in \
        /usr/share/edk2/x64/OVMF_CODE.4m.fd \
        /usr/share/edk2-ovmf/x64/OVMF_CODE.4m.fd \
        /usr/share/edk2/x64/OVMF_CODE.fd \
        /usr/share/edk2-ovmf/x64/OVMF_CODE.fd; do
        if [ -f "$p" ]; then
            echo "$p"
            return 0
        fi
    done
    return 1
}

OVMF_CODE="$(find_ovmf_code)" || {
    echo "Error: OVMF_CODE firmware not found. Install edk2-ovmf." >&2
    exit 1
}

XRES="${RES%x*}"
YRES="${RES#*x}"

ARGS=(
    -name "GFOS Test VM"
    -machine q35
    -m "$RAM"
    -smp "$CPUS"
    -rtc base=utc,clock=host
    -boot menu=on
    -drive "if=pflash,format=raw,readonly=on,file=${OVMF_CODE}"
    -drive "if=pflash,format=raw,file=${OVMF_VARS}"
    -drive "if=none,id=disk0,file=${DISK},format=qcow2,cache=writeback,discard=unmap"
    -device "virtio-blk-pci,drive=disk0,bootindex=2"
    -device qemu-xhci
    -device usb-tablet
    -device usb-kbd
    -device virtio-rng-pci
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:${SSH_PORT}-:22"
    -device virtio-net-pci,netdev=net0
)

if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    echo "[VM] Hardware acceleration: KVM enabled."
    ARGS+=(-enable-kvm -cpu host)
else
    echo "[VM] WARNING: /dev/kvm is unavailable — falling back to software emulation (TCG)."
    if [ -e /dev/kvm ]; then
        echo "     Hint: add yourself to the kvm group (sudo usermod -aG kvm \$USER) and re-login."
    else
        echo "     Hint: enable Intel VT-x / AMD-V in BIOS/UEFI for near-native speed."
    fi
    ARGS+=(-accel tcg,thread=multi -cpu max)
fi

if [ "$USE_GL" -eq 1 ]; then
    ARGS+=(-device "virtio-vga-gl,edid=on,xres=${XRES},yres=${YRES}" -display "gtk,gl=on,show-cursor=on")
else
    ARGS+=(-device "virtio-vga,edid=on,xres=${XRES},yres=${YRES}" -display "gtk,gl=off,show-cursor=on")
fi

if [ "$USE_AUDIO" -eq 1 ]; then
    ARGS+=(-audiodev pipewire,id=snd0 -device ich9-intel-hda -device hda-duplex,audiodev=snd0)
fi

if [ "$USE_SHARE" -eq 1 ]; then
    ARGS+=(-virtfs "local,path=${REPO_ROOT},mount_tag=gfos,security_model=none,id=gfos")
    echo "[VM] Host repo shared via 9p (mount inside VM with:"
    echo "     sudo mkdir -p /mnt/gfos && sudo mount -t 9p -o trans=virtio,version=9p2000.L,msize=104857600 gfos /mnt/gfos)"
fi

if [ "$USE_ISO" -eq 1 ]; then
    if [ -z "$ISO_PATH" ]; then
        ISO_PATH="$(ls -1t "${SCRIPT_DIR}"/archlinux-*.iso 2>/dev/null | head -n 1 || true)"
    fi
    if [ -z "$ISO_PATH" ] || [ ! -f "$ISO_PATH" ]; then
        echo "Error: Arch ISO not found. Run ./vm/create-vm.sh or pass --iso /path/to.iso." >&2
        exit 1
    fi
    echo "[VM] Booting from ISO: ${ISO_PATH}"
    ARGS+=(-drive "if=none,id=cd0,media=cdrom,readonly=on,file=${ISO_PATH}" -device "ide-cd,drive=cd0,bootindex=1")
fi

if [ "$USE_SNAPSHOT" -eq 1 ]; then
    echo "[VM] Snapshot mode: disk changes will NOT be saved."
    ARGS+=(-snapshot)
fi

echo "[VM] SSH forward: ssh -p ${SSH_PORT} gfos@127.0.0.1"
exec qemu-system-x86_64 "${ARGS[@]}"
