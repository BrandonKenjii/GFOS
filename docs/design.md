# GFOS Design Notes

## Goal

Keep the system genuinely lightweight and maintainable (barebones Arch + stacking Wayland WM), while making day-to-day use feel calm, obvious, and predictable for someone coming from **Windows 11**.

## Key UX Decisions

1. **Stacking WM, not tiling (`labwc`)**
   - Floating windows with visible titlebars, app icons, and familiar right-aligned minimize / maximize / close buttons.
   - Click-to-focus (`followMouse = no`) so moving the cursor away from a window never steals typing focus.
   - Aero Snap enabled: dragging to the top edge maximizes, sides/corners snap with a translucent overlay, and a gentle `40px` drag pulls a maximized window back down effortlessly.

2. **Removed surprising Linux/Openbox defaults**
   - **No scroll-to-shade on titlebars:** scrolling near the top of a window can't collapse it into a thin strip.
   - **No left-click desktop menu:** only right-clicking the desktop opens a menu (matching Windows).
   - **No scroll-wheel desktop switching on the wallpaper:** prevents accidentally teleporting to an empty desktop and thinking all open apps vanished.
   - **Touchpad vs. mouse scroll separated:** touchpads get tap-to-click, palm rejection (`disableWhileTyping`), and natural scrolling; external mice keep classic scroll direction.

3. **Discoverability over memorizing keybinds**
   - Centered bottom taskbar with **Start**, **All Apps** button on the left (full categorized icon grid), pinned apps, and active window icons.
   - Clicking the Wi-Fi / volume / battery pill or the 2-line clock opens one unified **Quick Settings & Notifications** panel anchored bottom-right.
   - Dedicated power button at the far bottom-right so shutting down is always obvious.
   - **Settings**, **Snipping Tool**, and **Software Updates** are registered as standard `.desktop` apps so typing their names in Start finds them immediately.

4. **Safe, self-contained maintenance**
   - Official Arch packages only in the base install (less breakage than AUR-heavy rices).
   - Everyday app installation goes through **GNOME Software + Flathub** so she never needs `pacman` commands.
   - `gfos-update` wraps `pacman -Syu` and `flatpak update` in a clear, readable window.
   - `zram-generator` provides compressed swap in RAM (`ram / 2`) for smooth multitasking on laptops and 4 GB VMs.
   - `install-gfos.sh` auto-detects `/sys/class/backlight` and only adds the Quick Settings brightness slider on laptops that actually have one.
