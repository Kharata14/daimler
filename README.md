# Daimler

A desktop for [Hyprland](https://hypr.land), built with [Quickshell](https://quickshell.org): a top bar
with a Dynamic-Island-style **island**, a **dock**, a Control Center, an app library, and Settings for
everything, so you never need a terminal or a config file to change something.

![Daimler's desktop](docs/desktop.jpg)

| Control Center (Super+N) | Settings (Super+I) |
|---|---|
| ![Control Center](docs/control-center.jpg) | ![Settings › Appearance](docs/settings.jpg) |

![Every shortcut on one sheet (Super+/)](docs/keys.jpg)

- **The island** shows what's going on: music, timers, downloads, recordings, calls and notifications
  from your phone (Android through KDE Connect; iPhone notifications and calls over Bluetooth, see
  Settings › Phone › iPhone), your next calendar event (with Join for video calls), the weather,
  battery, keyboard language.
- **Control Center** (Super+N): Wi-Fi, Bluetooth, sound, brightness, Focus modes, notifications.
- **App library** (tap Super): search apps, files (also by the words inside documents and
  screenshots), settings, quick answers and commands.
- **Settings** (Super+I): appearance, wallpaper colours, mouse and touchpad, displays, keyboard,
  notifications, battery and power, privacy, default and startup apps, and more.
- **Style** (Settings › Style): ready-made looks you can save and share, icon shapes and packs,
  how things move, the lock screen clock, a picture for each workspace, your own shortcuts and gestures,
  and where notifications show up and for how long.
- **Desktop widgets** (clock, weather, calendar, system, note), long screenshots, a noise filter for
  your mic, fingerprint unlock, and hibernating instead of dying when the battery runs out.
- **Store**: install apps (Arch packages, Flatpak, AppImage) in a window. A file no app can open
  gets the right app offered; Windows programs run with Wine.
- **For programmers**: git branch in the bar, pull request checks and dev servers on the island, projects and quick tools (uuid, hashes, base64, timestamps) in search; copied errors open at their line, reviews to try in their own folder, a dev server on your phone by QR code, two copies compared, unpushed work in the power menu, time per project.
- **Phone over USB**: tethering noticed, shown, and moved to Wi-Fi when the cable stalls.
- **Session restore**, per-app keyboard language, window positions remembered, new apps on their own workspace if you like, Time Machine (Snapper), and every log in one place (look at them, or save a .zip to send).
- **Tools**: voice typing anywhere (Super+H, Georgian or English, with your Gemini key), QR codes
  (share Wi-Fi with a phone, read one off the screen with Super+Shift+Q), reopen a closed window
  (Super+Shift+Z), VPN (WireGuard and OpenVPN files), eye-break reminders, shake the mouse to find the pointer.
- Frosted "liquid glass" look and spring animations; colours follow your wallpaper, or a colour you pick, in five styles (apps and terminal too); save it all as looks, with your own corners, font, windows and top bar.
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

Tested on CachyOS and on a clean Arch Linux install. Laptops and desktops both work (battery, brightness
and the GPU readout show up only when there is one). Screens need room for about 720 points of height:
1080p at up to 1.5× scale, or 4K at 2×.

## Update

Daimler tells you when there's a new version (once, on the island) and never updates by itself.
Update whenever you like: **Settings › About › Update**, or by hand:

```bash
cd ~/daimler
git pull
./install.sh --deps     # also installs anything new the update needs
```

Your settings, pins and wallpapers stay. If the new version doesn't start, the previous one comes back
by itself.

## Uninstall

```bash
cd ~/daimler
./uninstall.sh            # keeps your Daimler settings, in case you come back
./uninstall.sh --purge    # removes those too
```

It puts back the files the installer replaced (your old `hyprland.lua`, `gtk.css`, kitty colours line) and
moves everything else Daimler added to `~/.local/share/daimler/removed-<date>/`. Nothing is deleted
outright. Your own `~/.config/hypr/custom/` files, the fonts and the packages stay.

## Privacy

Daimler has no account, no telemetry and no analytics. It only goes online for these, and only when
you use them:

| What | Where it goes | What's sent |
|---|---|---|
| Weather on the island | wttr.in, once a day | nothing; it answers with the town your internet connection is in (skipped if you type a place) |
| Weather and rain forecast | Open-Meteo (open-meteo.com) | that town's coordinates, or the place you typed in Settings › Island |
| Voice typing (Super+H) | Google's Gemini API, with Atlas's key | the recording, only while you use it (deleted afterwards) |
| Song lyrics | lrclib.net | the song's title and artist |
| Teams you follow | ESPN's public scoreboards | the team or league |
| Search the screen (Super+Shift+A) | uguu.se, then Google Lens | **the part of the screen you choose**, uploaded to a public file host for a few hours. Asks first. |
| Translate the screen (Super+Shift+T) | Google Translate (translate-shell) | the text read from the screen |
| Search the web (app library) | DuckDuckGo, in your browser | what you typed |
| Store | Arch's package mirrors, the AUR, Flathub | what you search for |
| Install, updates | GitHub | downloading Daimler, its fonts and wallpapers |
| New-version reminder (Settings › About, can be turned off) | GitHub | nothing: once a day it reads the public page of the latest release |
| News before an update (Arch and its relatives; Settings › Health, can be turned off) | archlinux.org | nothing: it reads the public news page every 6 hours |
| Calendar (Settings › Calendar) | your calendar's own server (Google, Outlook, iCloud…) | the calendar address you added, every 10 minutes; your events stay on this computer |
| iPhone set-up (Settings › Phone › iPhone) | Codeberg, crates.io | downloading and building [ancs-client](https://codeberg.org/chf/ancs-client); the iPhone's notifications themselves only travel over Bluetooth |

Copying text from the screen (Super+Shift+X), QR codes, VPN switching and clearing copied passwords work offline. The optional Atlas add-on uses Google
Gemini with your own API key; see its README.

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
Used to Windows? Settings › Keyboard › Windows-style shortcuts turns on Alt+Tab, Alt+F4, Super+arrows
to snap and the like, one by one.

## If something goes wrong

- The desktop restarts itself if it crashes; if an update keeps crashing it goes back to the last
  version that worked.
- `desktop-snapshot "note"` saves everything; `desktop-restore` puts the newest snapshot back
  (it also works from a text console: Ctrl+Alt+F3).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE) and [NOTICE](NOTICE) for credits.
