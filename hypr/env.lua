-- Environment for apps started in this session.
hl.env("qsConfig", "daimler")                         -- the desktop: qs -c $qsConfig
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")        -- Electron apps run natively on Wayland
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
local kde = io.open("/usr/lib/qt6/plugins/platformthemes/KDEPlasmaPlatformTheme6.so")
if kde then
  kde:close()
  hl.env("QT_QPA_PLATFORMTHEME", "kde")               -- Qt apps take colours, icons and dialogs from KDE's settings
else
  -- no KDE integration (plasma-integration): Qt would find almost no icons. The icon pack chosen
  -- in Settings › Style (kept in the theme file), else Breeze
  local pack = "breeze-dark"
  local f = io.open((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/quickshell/daimler-theme.json", "r")
  if f then
    local m = f:read("a"):match('"iconpack"%s*:%s*"([%w%._%+%- ]+)"')
    f:close()
    if m then pack = m end
  end
  hl.env("QS_ICON_THEME", pack)
end
hl.env("XDG_MENU_PREFIX", "plasma-")                  -- Dolphin's "Open with" finds your apps
-- Flatpak apps show up in the app library
hl.env("XDG_DATA_DIRS", os.getenv("HOME") .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share:" .. (os.getenv("XDG_DATA_DIRS") or ""))
