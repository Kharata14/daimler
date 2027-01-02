# Changelog

## 0.4.9

- **Games and memory**: when memory is nearly full during a game, the warning now shows over the game and offers
  to close another app, never the game itself (Settings › Health)
- **It didn't crash**: when the system stops a game or app because memory ran out, the island says so and what
  helps, instead of it just disappearing (Settings › Health)
- **Daimler uses less memory**: it gives back what it no longer needs, so more is left for your apps
- **Memory in the logs**: saved logs now show what was using memory and what was stopped for it (Settings › Logs)
- Fixed: saved logs now also blank out your Steam account number and the serial number of a connected phone

## 0.4.8

- **Add a language**: choose the languages you type in, which comes first and which keys switch between them,
  without editing a file (Settings › Keyboard)

## 0.4.7

- **Remind me when I'm back**: type "later fix the save bug first" in search, and the island shows it the next
  time you come back to that project or app, until you tick it off (Settings › Island)
- **Charger too weak**: the island says when you're plugged in but the battery still goes down, and offers to
  save power (Settings › Battery & power)
- Fixed: voice typing no longer flashes "error" as the keyboard language on the island
- Fixed: a full battery with the charger connected is "Plugged in", no longer "On battery"

## 0.4.6

- **Headphones about to run out**: the island says so at 20% and again at 10%, also for a wireless mouse or
  controller, and a call in your calendar mentions a headset that won't last (Settings › Island)
- **What's using the internet**: see which app is downloading or uploading right now. On your phone's
  internet, the island says when an app has used a lot (Settings › Internet use)
- **Files you forgot**: finds identical copies, and big files nothing has changed in a year. You choose what
  goes to the Trash, one of each copy always stays, and Undo works there too (Settings › Storage)
- Fixed: undoing a delete of files from several folders no longer names only one of the folders

## 0.4.5

- **Before it freezes**: when memory is nearly full, the island names the app using the most and offers to
  close it, before everything gets stuck. Nothing is closed by itself (Settings › Health)
- **Undo a delete**: when files go to the Trash, the island has an Undo button for a few seconds. It puts them
  back where they were and never replaces anything (Settings › Island)
- **Trim a recording**: after a screen recording, cut the start and end and save a small video or a GIF that
  fits in a chat. It's copied, ready to paste, and the recording stays as it is (Settings › Island)
- **A speaker for each app**: with more than one output connected, choose where each app plays, like music on
  the speakers and the call in the headset. It's remembered (Settings › Sound)
- **Read before you update**: when Arch asks for a step by hand for something you have installed, the island
  and the Store say so before you update (Settings › Health)
- **Settings files left by updates**: see what's different, keep yours or take the new one. The other one is
  kept as a backup, and Daimler won't offer a new one that would break something it knows about
  (Settings › Health)
- **Restart needed**: said only when something really stops working until you restart (Settings › Health)

## 0.4.4

- **Typed in the wrong language?** Select the text and press Super + Backspace: it's typed again in your other
  keyboard language, and the keyboard switches too. What you had copied stays on the clipboard. Works with
  any two layouts, not in terminals (Settings › Keyboard)
- **Hide private things in a screenshot**: "Hide" on the island after a screenshot covers the e-mails, phone
  and card numbers, keys and passwords it can read. Click a box to show it again, drag over anything it
  missed. The picture is read on this computer, and the one you took stays as it is
- **USB sticks**: plug one in and the island offers Open and Eject. Eject finishes writing, then says "Safe to
  unplug"; if a file is still open, it says which app has it (Settings › Island)
- **Where you left off**: back after a few hours, or the next day, one card shows your last project and branch,
  file and web page, and brings them back. Kept only on this computer; private windows are left out
  (Settings › Island)
- **Wi-Fi with a login page**: in a hotel or café the island offers to open the page where you sign in, and
  says when you're online (Settings › Island)
- **What grew on the disk**: the "almost full" note comes in time on smaller disks too and names the folder
  that grew most. Settings › Storage lists what grew in the last week
- **Headphones never start too loud**: 70% at most when you connect them, or a limit you choose
  (Settings › Accessibility)

## 0.4.3

- **Whose browser is this?** With two or more profiles in Chrome, Brave, Edge, Vivaldi or Chromium, each
  open one now has its own dock icon with its picture or letter on it, so one click opens the right one. The
  top bar and the overview show its name in its colour, and typing the name in search goes to its window.
  A window Daimler didn't open itself is recognised after up to 12 seconds in front. Only the
  profile's name, colour and picture are read, on this computer (Settings › Desktop & dock)
- Right-click a profile's icon and choose "Keep this profile" to have it in the dock all the time
- Fixed: after Daimler restarted, the top bar could show an app's technical name and a plain icon

## 0.4.2

Security fixes. Please update.

- **Project folders can't run anything by themselves**: a project's own git settings can name programs
  that git starts, even just to show the branch. Opening a project folder from somewhere else (a zip, a
  USB stick) could run one through Daimler. Those settings are now ignored when Daimler looks at a project
- **Text from outside stays text**: a notification, window title, Wi-Fi name or song title could contain
  formatting, which could load a picture from the internet (telling its sender you saw it) or look like
  something it isn't. It's now always shown as plain text
- Pictures of the screen made for "copy text" and "translate" now go to a private file, not to a fixed name in /tmp
- What Daimler remembers (clipboard pictures, the search index, notifications) can only be read by you,
  also on computers where home folders are open to other users
- The parts that run with your password check more strictly what they're given (undoing an update, the login screen)
- The Store only takes names of apps, never options for the package manager

## 0.4.1

- **What's new fits how far you came**: update from an old version and this page shows the changes of
  every version you skipped, each under its number, with the numbers on top to jump to. "Earlier
  versions" goes all the way back, and Settings › About shows the same list again later
- Fixed: coming from the very first release (0.1.0), nothing was shown after the update

## 0.4.0

More for programmers (Settings › Developer):

- **From an error to its line**: copy an error, a stack trace or "Player.cs:42" and the island offers
  the line of your code it's about; click it and your editor opens there (Rider, VS Code, Zed, the
  JetBrains editors, Sublime Text, Kate, Neovim)
- **Unpushed work in the power menu**: before you shut down, see which projects have changes that
  aren't committed or commits that aren't pushed, and open them from there. It only tells you; nothing
  is held up
- **Reviews waiting for you**: when someone asks you to review a pull request, the island says so and
  Control Center lists it. "Try it" gets it into a folder of its own and opens it, so your own
  unfinished work isn't touched; "Done" removes that folder, unless you changed something in it
- **A dev server on your phone**: press the QR button next to it in Control Center and scan the code
  with a phone on the same Wi-Fi. Only a phone that scanned the code gets in, and it closes when you press "Close it",
  when the server stops, or after 2 hours without use
- **Compare two copies**: copy two texts, type "compare" in search, and see them side by side with what
  changed marked (JSON is laid out the same way first)
- **Time per project**: how long you spent in each project and branch today, this week and this month.
  Counted only while you're there, kept only on this computer, with Clear
- **Git in peace**: looking at a project's branch never holds git's lock any more, so it can't get in
  the way of a commit you make at the same moment

## 0.3.9

For programmers, all in Settings › Developer:

- **Git branch in the top bar** for the terminal or editor you're in (Rider, VS Code, Zed…), with a
  dot when there are changes and ↑↓ when you're ahead or behind
- **Pull request checks on the island**: when the checks on your open pull requests pass or fail
  (through your own `gh` sign-in); click to open the pull request
- **Dev servers**: what your programs serve on localhost, in Control Center with Open, Copy and
  Stop, and "localhost:5173 is ready" on the island when one starts
- **Projects in search**: type part of a project's name to open it in your editor (C# and Godot C#
  in Rider, with the .sln), or "t name" for a terminal in it. Daimler finds them in ~/projects,
  ~/RiderProjects and other usual folders; add your own
- **Copied JSON, tokens, Unix times, base64 and encoded links**: the island offers to format or
  decode them, and the result is copied. Done on this computer; a password manager's copies are skipped
- **Quick tools in search**: uuid, sha256 / md5 text, base64 / unbase64 text, urlencode text,
  ts (now), ts 1700000000, jwt token, json text
- **Phone over USB**: when the phone is plugged in but its connection dropped (it stalled too often),
  Settings › Phone says so and has a Connect button; the network watcher also ignores Wi-Fi's own
  chatter now, so it does less in the background

## 0.3.8

- **Internet over USB from your phone**: plug in a phone with USB tethering on (Android, or an
  iPhone's Personal Hotspot) and Daimler says so on the island, shows a USB icon in the bar and
  "Phone over USB" in Control Center. Choose which one carries the internet when the phone and Wi-Fi
  are both there, and if the cable's connection keeps stalling, Daimler moves the internet to Wi-Fi
  until you plug it in again (click the island to undo). Nothing in your saved connections changes
  (Settings › Phone › Internet over USB)

## 0.3.7

- **Patient on a slow start**: the first start after a system update can take half a minute while
  Qt and the graphics driver rebuild their caches. Daimler's watchdog took that for a broken version
  and put back the previous one (undoing your last update). Now it waits until Daimler has finished
  loading, for up to 2 minutes, before deciding anything

## 0.3.6

- **Tidier notifications in Control Center**: one card per app, with its name and icon on top and
  each message on its own row (no more cards squashed into one). A card shows the newest two; "Show
  N more" opens the rest. Hover a message for its ×, or clear the whole app from the card's ×

## 0.3.5

- **Your own gestures**: choose what 3- and 4-finger swipes and pinches do on the touchpad: move or
  resize the window, change workspace, the app library, Control Center, all workspaces, fullscreen,
  float, close, the scratchpad, a screenshot, play or pause, light or dark, lock, or nothing. The app
  library and Control Center still follow your fingers (Settings › Mouse & touchpad › Gestures)
- **Notifications your way**: show them on the island or in the top or bottom right corner, choose
  how long they stay (up to until you close them), compact, normal or large (with the app's own
  buttons, like Reply), and whether the message text shows. "Show one" lets you see the result
  (Settings › Notifications › How they look)

## 0.3.4

- **New apps on a new workspace**: choose where apps open. "Where I am" works as before; "New
  workspace" gives each app you open its own empty workspace (it stays put if the one you're on is
  empty). Dialogs and small windows stay with their app, and your apps from last time still go back
  to their own workspaces (Settings › Desktop & dock › Windows)
- **Logs**: see what's happening, in plain sight: Daimler, windows and screens, problems since you
  turned it on and from last time, apps that crashed, Wi-Fi, sound, Bluetooth, sleep, the login
  screen, installs and Atlas. Look at any of them (or only their problems), copy them, open them in a
  text editor, or save them all in one .zip in Downloads to send to whoever helps you. Personal
  details can be blanked out; keys and passwords always are (Settings › Logs)

## 0.3.3

- **Ready-made looks**: six looks to try in one click (Calm, Midnight, Sharp, Playful, Vivid, Focus).
  They keep your wallpaper. Looks you save or share now also carry the icon shape, how things move
  and the lock screen clock (Settings › Style)
- **A picture for each workspace**: give any of workspaces 1 to 5 its own picture. It fades in when
  you go there, and the glass widgets see it too. Colours still come from your wallpaper
  (Settings › Appearance)
- **Lock screen your way**: a Classic, Bold, Thin or Stacked clock, its own picture (blurred or
  not), and you choose what shows under the clock: weather, your next event, the music playing
  (click it to pause) and notifications (Settings › Style)
- **How things move**: Smooth, Snappy, Bouncy or Minimal, for the whole desktop at once: windows,
  workspaces, the island, panels and menus (Settings › Style)
- **App icon shapes and icon packs**: show every app icon on the same tile (circle, squircle or
  rounded square) in the dock and the app library, and choose an icon pack, or get Papirus in one
  click (Settings › Style)
- **Your own shortcuts**: press the keys, then choose an app, a website, a folder or a command.
  Keys already in use are refused, so Daimler's own shortcuts never change (Settings › Keyboard)

## 0.3.2

- **Search inside files**: the app library also finds documents, PDFs and screenshots by the words
  in them ("that error I screenshotted"), with the matching words under the name. Daimler reads
  Documents, Downloads, Desktop and your screenshots slowly in the background; the list stays on
  this laptop, and turning it off deletes it (Settings › Privacy & security)
- **Files no app can open**: open a Word document, a Photoshop picture, an e-book or an archive with
  no app for it, and the island offers the right one ("Get LibreOffice · 425 MB"). One click
  installs it and then opens the file. Word documents no longer open in an unrelated app that only
  knows zip files
- **Windows programs**: open a .exe or .msi and the island offers to run it with Wine, installing
  Wine first if it isn't there yet
- **Overheating warning**: when the processor stays very hot (over 90°) for a minute, the island
  says which app is working it hard and offers Quiet mode. Not during games unless it gets hotter
  still (Settings › Battery & power)
- **Time zone follows you**: when you travel, the clock switches to local time and the island says
  so, with Undo. Allow it once and it switches without your password; not while a VPN is on
  (Settings › Date & time)

## 0.3.1

- **Live wallpapers**: use a video (MP4, WebM, MKV, MOV) as your wallpaper. It plays only while you
  can see it: it pauses behind windows, while locked, during games and on battery (unless you allow
  it), so it costs almost nothing. Colours, the lock screen and the blur use its still frame. Choose
  one with "Choose a picture or video…", or put videos in Pictures › Wallpapers (Settings › Appearance)
- **App permissions**: what each Flatpak app may use (internet, your files, sound and mic, camera
  and devices), with a switch for each and Reset. Only for you, no password; the app gets the change
  the next time it starts (Settings › Privacy & security)
- **Microphone off while locked**: every mic is muted while the screen is locked and comes back when
  you unlock (a mic you muted yourself stays muted). The lock screen also says if an app is using the
  camera (Settings › Privacy & security)

## 0.3.0

- **Desktop widgets**: a clock, weather, calendar, system load and a note on your wallpaper, under
  your windows, in frosted glass. Right-click the desktop › Add widgets, then drag them anywhere;
  × removes one and the note is typed right there. Done (or Escape) when you're happy
- **Long screenshots**: press Ctrl+Super+Shift+S (or search "long screenshot"), pick an area and
  scroll down through it: the frames are joined into one tall picture, with a fixed header or chat
  box kept once. Click the island to finish; it's saved and copied like any screenshot
- **Save your work before the battery dies**: at 3% a 30-second countdown on the island, then the
  laptop saves everything to the disk and turns off, and switching it on brings every window back.
  Plug in or click to cancel. Without hibernation it sleeps instead; Daimler can set hibernation up
  for you (Settings › Battery & power)
- **Clean microphone**: one switch filters keyboard clicks, fan noise and background sound out of
  your mic in calls. The first time, it installs a small filter, about 21 MB, and asks for your password
  (Settings › Sound)
- **Fingerprint login**: on laptops with a fingerprint reader, unlock the screen with a finger, and
  optionally approve password prompts with it too. Settings installs the fingerprint service and
  walks you through adding a finger (Settings › Privacy & security)

## 0.2.9

- **5 GHz Wi-Fi**: a laptop with no Wi-Fi country set (common on a fresh install) often doesn't see 5 GHz
  networks at all. Daimler notices, says so once on the island, and fixes it in one click: it sets the
  country your time zone is in, asking for your password (Settings › Wi-Fi). If the Wi-Fi card itself
  only does 2.4 GHz, it says that instead
- The Wi-Fi list shows which band each network is on (2.4 GHz, 5 GHz or both)
- Fixed: the top bar showed no Wi-Fi icon while Wi-Fi was on but not connected

## 0.2.8

- Fixed: updating from Settings › About could leave Hyprland saying "cannot open hyprland.lua" (the file
  was replaced in two steps and Hyprland looked in between); it's now swapped in at once
- Fixed: after updating from Settings, Daimler now really restarts as the new version a few seconds
  later, so new pages and features show up without logging out

## 0.2.7

- **Your own colours**: pick the accent from the wallpaper's own colours, from nine ready ones, or from
  anything on screen with the colour picker. A colour you choose stays when the wallpaper changes; apps,
  the terminal and window borders follow, and it fades in (Settings › Appearance)
- **Colour style**: Soft, Vivid, Playful, Muted or Grey, or Automatic as before (Settings › Appearance)
- **A tinted island**: dark in your accent colour instead of black, if you like (Settings › Appearance)
- **Clearer or more solid panels** for the Control Center, Settings, the dock and the rest (Settings › Appearance)
- **Looks**: save everything about how the desktop looks (wallpaper, light or dark, colour, island, panels,
  corners, font, windows) under a name, put one on in a click, share it as a file, and let a day look
  and a night look take turns by themselves (Settings › Style)
- **Corners**: Round, Softer or Square, for panels, the island, the dock and app windows together (Settings › Style)
- **Windows**: space between them, border thickness, a soft glow in your colour around the one you're
  using, and how much the others dim (Settings › Style)
- **Font**: pick the desktop's font from a few good ones or any you have installed (Settings › Style)
- **Top bar**: put the items on the right in any order, add a clock (with seconds and the date if you
  like), the weather, the keyboard language or the volume, and hide what you don't use (Settings › Top bar)
- Fixed: window borders now change colour with the wallpaper right away, not only after a restart

## 0.2.6

- **Screens you plug in**: choose, once per screen, whether your workspaces move to it and which layout
  opens there; the next time you plug it in, it happens by itself. Unplug it and everything comes back
  to the laptop (Settings › Display)
- **Stays awake while copying or downloading**: no dimming, locking or sleeping in the middle of a file
  copy, download or install; the island says so. Closing the lid still sleeps (Settings › Battery & power)

## 0.2.5

- Uses less battery in the background: Daimler now waits to be told when something changes (recording,
  Wi-Fi, airplane mode, power mode, downloads, screenshots) instead of checking every few seconds,
  about 140 fewer small programs started every minute
- Shake to find the pointer checks less often while the pointer is still
- The iPhone helper is only checked while Settings is open, and the VPN list only when something changed

## 0.2.4

- **Shake to find the pointer**: move the mouse or touchpad quickly back and forth and the pointer grows for
  a moment, handy on two screens. Choose how big, or turn it off (Settings › Mouse & touchpad)

## 0.2.3

- **Voice typing**: press Super+H, talk, press it again, and the words are typed where you are, in Georgian
  or English. It uses Atlas's Gemini key (Settings › Keyboard)
- **QR codes**: share the Wi-Fi you're on with a phone from Control Center, type "qr" and a link in
  search, or read a QR code on the screen with Super+Shift+Q (Settings › Keyboard)
- **Reopen a closed window**: Super+Shift+Z brings back the last one you closed, on its workspace (Settings › Keyboard)
- **60 Hz on battery**: the laptop screen slows down while unplugged and saves power; back when you plug in (Settings › Battery & power)
- **Do not disturb while sharing the screen**: nobody sees your messages in a call or presentation (Settings › Notifications)
- **Copied passwords clear themselves**: one from a password manager leaves the clipboard after 30 seconds and
  never goes into clipboard history (Settings › Privacy & security)
- **VPN**: add a WireGuard or OpenVPN file, switch it from Control Center, see a lock in the top bar (Settings › VPN)
- **Eye breaks**: a reminder to look away for 20 seconds, every 20 to 60 minutes; off until you turn it on (Settings › Island)
- Control Center has a new row of buttons for these; choose which in Settings › Desktop & dock

## 0.2.2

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
