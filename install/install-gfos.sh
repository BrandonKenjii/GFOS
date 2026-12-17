#!/usr/bin/env bash
set -euo pipefail

# Install or update the GFOS desktop environment on an existing Arch Linux install.
# Run as your normal user (with sudo privileges), NOT as root.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

INSTALL_PKGS=1
INSTALL_APPS=1
INSTALL_VM=0
INSTALL_SYSTEM=1
DEFAULT_THEME="light"

usage() {
    cat <<EOF
Usage: $0 [options]

Options:
  --vm              Also install QEMU/SPICE guest packages and enable VM service
  --configs-only    Only sync user configs, scripts, themes, and wallpapers (no pacman/sudo)
  --no-apps         Skip packages/apps.txt (install desktop shell only)
  --no-system       Skip /etc/greetd and systemd service configuration
  --theme MODE      Initial theme: light or dark (default: light)
  -h, --help        Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --vm) INSTALL_VM=1; shift ;;
        --configs-only) INSTALL_PKGS=0; INSTALL_SYSTEM=0; shift ;;
        --no-apps) INSTALL_APPS=0; shift ;;
        --no-system) INSTALL_SYSTEM=0; shift ;;
        --theme) DEFAULT_THEME="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
    esac
done

if [ "$(id -u)" -eq 0 ]; then
    echo "Error: run this script as your normal user (not root). It will call sudo when needed." >&2
    exit 1
fi

if [ "$DEFAULT_THEME" != "light" ] && [ "$DEFAULT_THEME" != "dark" ]; then
    echo "Error: --theme must be 'light' or 'dark'." >&2
    exit 1
fi

read_pkg_file() {
    grep -Ev '^\s*(#|$)' "$1"
}

echo "========================================"
echo "  Installing GFOS Prototype"
echo "========================================"

if [ "$INSTALL_PKGS" -eq 1 ]; then
    echo "[1/5] Installing packages via pacman..."
    PKGS=()
    mapfile -t DESKTOP_PKGS < <(read_pkg_file "$REPO_ROOT/packages/desktop.txt")
    PKGS+=("${DESKTOP_PKGS[@]}")

    if [ "$INSTALL_APPS" -eq 1 ]; then
        mapfile -t APP_PKGS < <(read_pkg_file "$REPO_ROOT/packages/apps.txt")
        PKGS+=("${APP_PKGS[@]}")
    fi

    if [ "$INSTALL_VM" -eq 1 ]; then
        mapfile -t VM_PKGS < <(read_pkg_file "$REPO_ROOT/packages/vm-guest.txt")
        PKGS+=("${VM_PKGS[@]}")
    fi

    sudo pacman -Syu --needed --noconfirm "${PKGS[@]}"
else
    echo "[1/5] Skipping package installation (--configs-only)."
fi

echo "[2/5] Installing user configs, scripts, themes, and wallpapers..."
mkdir -p \
    "$HOME/.config" \
    "$HOME/.local/bin" \
    "$HOME/.local/share/applications" \
    "$HOME/.local/share/themes" \
    "$HOME/.local/share/gfos/wallpapers" \
    "$HOME/Pictures/Screenshots"

copy_config_dir() {
    local name="$1"
    mkdir -p "$HOME/.config/$name"
    cp -r "$REPO_ROOT/config/$name/." "$HOME/.config/$name/"
}

for dir in labwc waybar fuzzel swaync nwg-bar gtklock swayosd gtk-3.0 gtk-4.0 foot satty xdg-desktop-portal environment.d; do
    copy_config_dir "$dir"
done

# Ensure wlroots portal lookup also hits the same config
cp "$REPO_ROOT/config/xdg-desktop-portal/labwc-portals.conf" \
   "$HOME/.config/xdg-desktop-portal/wlroots-portals.conf"

# labwc themes live in ~/.local/share/themes/
rm -rf "$HOME/.config/labwc/themes"
cp -r "$REPO_ROOT/config/labwc/themes/GFOS-Light" "$HOME/.local/share/themes/"
cp -r "$REPO_ROOT/config/labwc/themes/GFOS-Dark" "$HOME/.local/share/themes/"

# Populate expanded PATH in labwc/environment (labwc does not expand $HOME there)
{
    echo
    echo "PATH=${HOME}/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/bin"
} >> "$HOME/.config/labwc/environment"

# Ensure ~/.local/bin is in bash interactive/login shells too
if [ -f "$HOME/.bash_profile" ]; then
    grep -q '\.local/bin' "$HOME/.bash_profile" || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bash_profile"
else
    cat > "$HOME/.bash_profile" <<'PROFILE'
export PATH="$HOME/.local/bin:$PATH"
[ -f ~/.bashrc ] && . ~/.bashrc
PROFILE
fi

chmod +x "$HOME/.config/labwc/autostart"

# Enable brightness slider in SwayNC automatically when a laptop backlight exists
if [ -d /sys/class/backlight ] && [ -n "$(ls -A /sys/class/backlight 2>/dev/null)" ]; then
    BL_DEV="$(ls -1 /sys/class/backlight | head -n 1)"
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$HOME/.config/swaync/config.json" "$BL_DEV" <<'PY'
import json, sys
path, dev = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    cfg = json.load(f)
widgets = cfg.get("widgets", [])
if "backlight" not in widgets:
    idx = widgets.index("volume") + 1 if "volume" in widgets else 1
    widgets.insert(idx, "backlight")
    cfg["widgets"] = widgets
cfg.setdefault("widget-config", {})["backlight"] = {
    "label": "\uf185",
    "device": dev,
    "min": 5,
}
with open(path, "w", encoding="utf-8") as f:
    json.dump(cfg, f, indent=2)
    f.write("\n")
PY
        echo "    Detected backlight device '${BL_DEV}' — enabled Quick Settings brightness slider."
    fi
fi

# Helper scripts & desktop entries
cp "$REPO_ROOT/scripts/"gfos-* "$HOME/.local/bin/"
chmod +x "$HOME/.local/bin/"gfos-*

cp "$REPO_ROOT/config/applications/"*.desktop "$HOME/.local/share/applications/"

# Wallpapers
if [ -d "$REPO_ROOT/assets/wallpapers" ]; then
    cp "$REPO_ROOT/assets/wallpapers/"*.png "$HOME/.local/share/gfos/wallpapers/" 2>/dev/null || true
fi

# Standard XDG folders
if command -v xdg-user-dirs-update >/dev/null 2>&1; then
    xdg-user-dirs-update || true
fi

echo "[3/5] Applying '${DEFAULT_THEME}' theme..."
PATH="$HOME/.local/bin:$PATH" gfos-theme "$DEFAULT_THEME"

if [ "$INSTALL_SYSTEM" -eq 1 ]; then
    echo "[4/5] Configuring login screen (greetd + ReGreet) and session entry..."
    sudo mkdir -p /etc/greetd /usr/share/wayland-sessions /usr/share/backgrounds/gfos
    sudo cp "$REPO_ROOT/config/greetd/config.toml" /etc/greetd/config.toml
    sudo cp "$REPO_ROOT/config/greetd/regreet.toml" /etc/greetd/regreet.toml
    sudo cp "$REPO_ROOT/config/greetd/regreet.css" /etc/greetd/regreet.css
    sudo cp "$REPO_ROOT/config/greetd/gfos.desktop" /usr/share/wayland-sessions/gfos.desktop

    if [ -f "$REPO_ROOT/assets/wallpapers/gfos-light.png" ]; then
        sudo cp "$REPO_ROOT/assets/wallpapers/gfos-light.png" /usr/share/backgrounds/gfos/gfos-light.png
    fi
    if [ -f "$REPO_ROOT/assets/wallpapers/gfos-dark.png" ]; then
        sudo cp "$REPO_ROOT/assets/wallpapers/gfos-dark.png" /usr/share/backgrounds/gfos/gfos-dark.png
    fi

    # Add Flathub system-wide so GNOME Software shows everyday apps (Spotify, Discord, etc.)
    if command -v flatpak >/dev/null 2>&1; then
        sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || true
    fi

    echo "[5/5] Enabling system services..."
    sudo systemctl enable NetworkManager.service
    sudo systemctl enable bluetooth.service || true
    sudo systemctl enable power-profiles-daemon.service || true
    sudo systemctl enable swayosd-libinput-backend.service || true
    sudo systemctl enable greetd.service

    # Enable PipeWire user services if systemd user instance is present
    systemctl --user enable pipewire.service pipewire-pulse.service wireplumber.service 2>/dev/null || true

    if [ "$INSTALL_VM" -eq 1 ]; then
        sudo systemctl enable qemu-guest-agent.service || true
    fi
else
    echo "[4/5] Skipping system / greetd setup."
    echo "[5/5] Skipping service enablement."
fi

echo
echo "GFOS installation complete!"
if [ "$INSTALL_SYSTEM" -eq 1 ]; then
    echo "Reboot now (sudo reboot) to enter the GFOS login screen."
else
    echo "Restart labwc or run 'labwc --reconfigure' to reload changes."
fi
