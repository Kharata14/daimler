-- Started once when you log in.
hl.on("hyprland.start", function()
    hl.exec_cmd("qs -c daimler")                                                         -- the desktop
    hl.exec_cmd("command -v daimler-watchdog >/dev/null && exec daimler-watchdog || exec \"$HOME/.local/bin/daimler-watchdog\"")  -- keeps it running
    hl.exec_cmd("hypridle")                                                              -- dim, lock and sleep when idle
    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")                     -- saved passwords for apps
    hl.exec_cmd("dbus-update-activation-environment --all")
    hl.exec_cmd("sleep 1 && dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")  -- portals (screen sharing, file dialogs)
    hl.exec_cmd("wl-paste --type text --watch cliphist store")                           -- clipboard history (Super+V)
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    -- location for apps that ask (weather, maps), if GeoClue is installed
    hl.exec_cmd("for a in /usr/libexec/geoclue-2.0/demos/agent /usr/lib/geoclue-2.0/demos/agent; do [ -x \"$a\" ] && exec \"$a\"; done")
    hl.exec_cmd("command -v easyeffects >/dev/null && exec easyeffects --hide-window --service-mode")  -- sound effects, if installed
end)
