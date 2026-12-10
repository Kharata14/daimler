# Daimler

A desktop for [Hyprland](https://hypr.land), built with [Quickshell](https://quickshell.org): a top bar
with a Dynamic-Island-style **island**, a **dock**, a Control Center, an app library, and Settings for
everything, so you never need a terminal or a config file to change something.

- **The island** shows what's going on: music, timers, downloads, recordings, calls and notifications
  from your phone (KDE Connect), the weather, battery, keyboard language.
- **Control Center** (Super+N): Wi-Fi, Bluetooth, sound, brightness, Focus modes, notifications.
- **App library** (tap Super): search apps, files, settings, quick answers and commands.
- **Settings** (Super+I): appearance, wallpaper colours, mouse and touchpad, displays, keyboard,
  notifications, battery and power, privacy, default and startup apps, and more.
- **Store**: install apps (Arch packages, Flatpak, AppImage) in a window.
- **Session restore**, per-app keyboard language, window positions remembered, Time Machine (Snapper).
- Frosted "liquid glass" look and spring animations; colours follow your wallpaper (apps and terminal too).
- Optional: the **Atlas** voice assistant add-on.

## Install

Arch Linux or CachyOS, Hyprland 0.55 or newer (Lua config).

```bash
git clone https://github.com/Kharata14/daimler ~/daimler
cd ~/daimler
./install.sh --check     # what's missing
./install.sh --deps      # install what's missing (pacman), then Daimler
```

Then log out and back in. Files the installer replaces are kept in `~/.local/share/daimler/replaced-<date>/`.

## Wallpapers

The installer downloads Daimler's wallpapers (about 70 MB, `--no-wallpapers` skips it) into
`~/.local/share/wallpapers/Daimler`: twelve public-domain and CC0 photos (mountains, coast, aurora,
space from the Webb telescope and Artemis II) at up to 7680 px wide. Put your own in `~/Pictures/Wallpapers`;
a `name-dark.jpg` / `name-light.jpg` pair follows light/dark mode.
Settings › Look shows both. Credits: [wallpapers/CREDITS.md](wallpapers/CREDITS.md).

## Your own settings

Daimler sets up `~/.config/hypr/hyprland.lua`. Put your own Hyprland settings, rules and shortcuts in
`~/.config/hypr/custom/` (`general.lua`, `rules.lua`, `keybinds.lua`, …): they load after Daimler's,
so they win, and updates never touch them. Super+/ lists every shortcut.

## If something goes wrong

- The desktop restarts itself if it crashes; if an update keeps crashing it goes back to the last
  version that worked.
- `desktop-snapshot "note"` saves everything; `desktop-restore` puts the newest snapshot back
  (it also works from a text console: Ctrl+Alt+F3).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE) and [NOTICE](NOTICE) for credits.
