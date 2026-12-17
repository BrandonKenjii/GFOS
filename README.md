# GFOS

Arch for the gurfend.

Every package comes from the official Arch repositories (no AUR required). Everyday apps like Spotify, Discord, or Notion can be installed graphically via **Software** (GNOME Software + Flathub) without touching a terminal.

## Stack at a Glance

| Role | Package | Notes |
| --- | --- | --- |
| Window manager | `labwc` + `xorg-xwayland` | Floating/stacking, titlebars, rounded corners, drop shadows, Aero Snap, thumbnail Alt+Tab |
| Taskbar | `waybar` | Bottom bar, centered Start + pinned apps + `wlr/taskbar`, right Quick Settings pill, 2-line clock, power button |
| Start menu / search | `fuzzel` + `nwg-drawer` | Bottom-centered searchable launcher (`Super`), optional full-screen categorized "All Apps" grid |
| Quick Settings & notifications | `swaync` | Bottom-right panel with Wi-Fi, Bluetooth, Night Light, Theme toggle, Screenshot, Settings, volume + per-app mixer, media controls |
| Volume / brightness OSD | `swayosd` | Floating pill for volume, mute, brightness, and Caps Lock |
| Login & lock screens | `greetd` + `cage` + `regreet`, `gtklock` + `swayidle` | Soft frosted login screen; auto-lock at 5 min, display off at 10 min |
| Power menu | `nwg-bar` | Lock, Sleep, Restart, Shut Down, Sign Out |
| Settings & helpers | `scripts/gfos-*` + `zenity` | Native GUI Settings hub, wallpaper picker, Snipping Tool, clipboard history, one-click Light/Dark theme switch |
| Core apps | `firefox`, `thunar`, `loupe`, `papers`, `mousepad`, `gnome-calculator`, `celluloid`, `xfce4-taskmanager`, `gnome-software` | Thumbnails, archive extraction, USB/phone/SMB auto-mount via `gvfs` + `udiskie` |
| Theme & fonts | `adw-gtk-theme`, `papirus-icon-theme`, `capitaine-cursors`, `inter-font` | Two palettes: **Light ("Cloud")** (default) and **Dark ("Twilight")** |

See [docs/design.md](docs/design.md) for the Windows 11 UX choices (such as disabling scroll-to-shade and separating touchpad vs. mouse scroll direction).

---

## Quick Start (Test VM on Arch / EndeavourOS)

### 1. One-time host setup

Install QEMU + UEFI firmware, create the 40 GB thin-provisioned `vm/gfos.qcow2` disk, and copy the UEFI NVRAM file:

```bash
./vm/setup-host.sh
```

> **Tip — Enable Intel VT-x for fast VM speed:** On this ASUS Zenbook, `vmx` is currently disabled in BIOS/UEFI, so `/dev/kvm` is unavailable. `start-vm.sh` will still boot via multi-threaded software emulation (TCG), just noticeably slower. To unlock near-native KVM speed: reboot, hold **F2**, go to **Advanced → Intel Virtualization Technology → Enabled**, then press **F10** to save and exit.

### 2. Boot the Arch ISO & install the base system

```bash
./vm/start-vm.sh --iso
```

Inside the Arch live environment:

```bash
mkdir -p /mnt/gfos
mount -t 9p -o trans=virtio,version=9p2000.L,msize=104857600 gfos /mnt/gfos
/mnt/gfos/install/base-install.sh --disk /dev/vda --user gfos --timezone America/Edmonton
poweroff
```

*(Change `--user` and `--timezone` to taste — e.g., `America/Vancouver`, `America/Toronto`, `America/New_York`.)*

### 3. Boot into the VM & install GFOS

```bash
./vm/start-vm.sh
```

*(Once KVM is enabled, you can also pass `--gl` for smoother 3D-accelerated rendering.)*

Log in as `gfos` (or SSH from the host with `ssh -p 2222 gfos@127.0.0.1`) and run:

```bash
sudo mkdir -p /mnt/gfos
sudo mount -t 9p -o trans=virtio,version=9p2000.L,msize=104857600 gfos /mnt/gfos
/mnt/gfos/install/install-gfos.sh --vm
sudo reboot
```

Pick **GFOS** from the login screen and sign in.

### 4. Iterating on configs fast

Because `start-vm.sh` shares this repo directly into the VM via 9p:

- Edit any file under `config/`, `scripts/`, or `assets/` on your host.
- Inside the VM, sync only user configs without touching `pacman`:
  ```bash
  /mnt/gfos/install/install-gfos.sh --configs-only
  labwc --reconfigure
  ```
- Boot a **throwaway session** where all disk writes are discarded on shutdown:
  ```bash
  ./vm/start-vm.sh --snapshot
  ```
- **Zero-VM alternative (on your EndeavourOS/Hyprland host):** If you install `labwc`, you can also test a nested `labwc` window directly inside Hyprland, though the VM gives you the full clean login screen and package test without touching your personal dotfiles.

---

## Everyday Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `Windows` key (tap) / `Win + S` | Open Start & search apps |
| `Win + E` | Open Files |
| `Win + D` | Show / hide desktop |
| `Win + L` | Lock screen |
| `Win + I` | Open Settings hub |
| `Win + N` / `Win + A` | Quick Settings & Notifications |
| `Win + V` | Clipboard history |
| `Win + Shift + S` | Snipping Tool (select region + optional markup) |
| `Print Screen` | Full-screen screenshot (saved + copied) |
| `Alt + Tab` / `Win + Tab` | Switch windows (with thumbnails) |
| `Alt + F4` | Close window |
| `Win + Left / Right` | Snap window to left / right half (combine for quarters) |
| `Win + Up / Down` / `Win + M` | Maximize / restore / minimize |
| `Win + Ctrl + Left / Right` | Switch virtual desktop |
| `Ctrl + Shift + Esc` | Task Manager |
| `Ctrl + Alt + Del` | Power menu |
| `Win + T` | Terminal (maintenance) |

---

## Customizing GFOS

- **Colors:** Each component reads `colors-light.css` and `colors-dark.css` (plus `fuzzel-*.ini` and `config/labwc/themes/GFOS-*/openbox-3/themerc`). Run `gfos-theme light|dark|toggle` to switch everything together.
- **Wallpapers:** Replace `assets/wallpapers/gfos-light.png` and `gfos-dark.png` (or tweak `assets/generate-wallpapers.py` and re-run it). Inside GFOS, right-click the desktop → **Change Wallpaper** to pick any personal photo without losing it on theme switches.
- **Login greeting:** Edit `greeting_msg` in `config/greetd/regreet.toml`.
