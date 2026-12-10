-- Environment for apps started in this session.
hl.env("qsConfig", "daimler")                         -- the desktop: qs -c $qsConfig
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")        -- Electron apps run natively on Wayland
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "kde")                 -- Qt apps take colours, icons and dialogs from KDE's settings
hl.env("XDG_MENU_PREFIX", "plasma-")                  -- Dolphin's "Open with" finds your apps
-- Flatpak apps show up in the app library
hl.env("XDG_DATA_DIRS", os.getenv("HOME") .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share:" .. (os.getenv("XDG_DATA_DIRS") or ""))
