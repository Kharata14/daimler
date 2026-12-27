# Changelog

## Unreleased

- **Island settings** (Settings › Island): turn each thing the island shows on or off, in one place
- **Weather on the island**: the temperature when nothing else is there, and a warning before it rains
  (15 min, 30 min or an hour ahead). °C or °F, and any town (Settings › Island)
- **Live progress for file copies**: copying and moving in Dolphin and other KDE apps shows on the island,
  with a button to stop it; so do Store installs and updates
- **Screen sharing dot**: a blue dot next to the camera and microphone dots while an app sees your
  screen, and an optional note when an app starts using one (Settings › Privacy & security)
- **Layouts**: save the apps open on their workspaces as "Work" or "Games", then open them all from
  search or Settings › Layouts
- Suggestions, the morning card, update and health notes, and four-finger swipes can each be turned off

## 0.2.1

- **Windows-style shortcuts**, for hands used to Windows (Settings › Keyboard): Alt+Tab, Alt+F4, Super+arrows
  to snap, Super+D for the desktop, Super+S to search, Super+Print. Each one is off until you turn it on

## 0.2.0

- **Calendar on the island**: Google, Outlook, iCloud or any iCal address (Settings › Calendar). The next
  event's countdown, an alert 10 minutes before and at the start, and "click to join" for video calls
- **New-version reminder**: the island says when a new Daimler is out; Settings › About shows what's new
  and updates when you press Update (never by itself)
- **iPhone notifications and calls** on the island, over Bluetooth (Settings › Phone › iPhone)
- **Light mode**: highlights in the wallpaper's colour, no white wash behind panels, clearer edges and switches (Settings › Appearance)
- Fixed: after an update that didn't start, the previous version now really comes back
- Fixed: Settings › About showed no version on other computers
- Phone: no more repeated "couldn't mount" messages; Store: "Update all" works when one package is held back
- The lock screen no longer restarts every few seconds

## 0.1.0 (first release)

The first public version of Daimler.

- The island, dock, Control Center, app library, Settings and Store
- Session restore, per-app keyboard language, Time Machine (Snapper), the lock screen
- Colours from your wallpaper, for apps and the terminal too; 12 wallpapers to start with
- `install.sh` (with `--check`, `--deps`, `--no-wallpapers`) and `uninstall.sh` (with `--purge`)
- Works on laptops and desktops; tested on CachyOS and a clean Arch Linux install
- Optional add-on: [Atlas](https://github.com/Kharata14/atlas), a voice assistant
