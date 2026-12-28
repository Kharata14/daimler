-- Rules for windows and panels.
local function rule(match, props)
    for k, v in pairs(props) do hl.window_rule({ match = match, [k] = v }) end
end
local mid = { "(monitor_w*0.45)", "(monitor_h*0.45)" }
local big = { "(monitor_w*0.60)", "(monitor_h*0.65)" }

-- Windows don't blur what's behind them (the desktop's own glass does that); X11 menus never.
rule({ class = ".*" }, { no_blur = true })
rule({ class = "^()$", title = "^()$" }, { no_blur = true })

-- File dialogs and "save/open" questions float in the middle
for _, t in ipairs({ "^(Open File)(.*)$", "^(Select a File)(.*)$", "^(Open Folder)(.*)$", "^(Save As)(.*)$",
                     "^(Library)(.*)$", "^(File Upload)(.*)$", "^(.*)(wants to save)$", "^(.*)(wants to open)$" }) do
    rule({ title = t }, { float = true, center = true })
end
rule({ title = "^(Choose wallpaper)(.*)$" }, { float = true, center = true, size = big })
rule({ class = "org.freedesktop.impl.portal.desktop.kde" }, { float = true, size = big })

-- Small settings windows float
for _, c in ipairs({ "^(pavucontrol)$", "^(org.pulseaudio.pavucontrol)$", "^(nm-connection-editor)$" }) do
    rule({ class = c }, { float = true, center = true, size = mid })
end
for _, c in ipairs({ "^(blueberry\\.py)$", "^(guifetch)$", ".*plasmawindowed.*", "kcm_.*", ".*bluedevilwizard" }) do
    rule({ class = c }, { float = true })
end
rule({ title = ".*Welcome" }, { float = true })
rule({ class = "^(Zotero)$" }, { float = true, size = mid })
rule({ class = "^dev\\.warp\\.Warp$" }, { tile = true })
rule({ title = "^(Copying — Dolphin)$" }, { move = { 40, 80 } })   -- Dolphin's copy progress, out of the way

-- Daimler's own windows: Settings and Store float in the middle, frosted like the panels
rule({ title = "^(Daimler (Settings|Store))$" }, { float = true, center = true, size = { "1080", "740" } })
rule({ title = "^(Daimler (Settings|Store))$" }, { no_blur = false })
-- the phone's screen (scrcpy, from the phone button next to Control Center)
rule({ class = "^(scrcpy)$" }, { float = true, center = true })

-- Picture-in-picture: a small pinned window in the bottom right, keeping its shape
rule({ title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, {
    float = true, pin = true, keep_aspect_ratio = true,
    move = { "(monitor_w*0.73)", "(monitor_h*0.72)" }, size = { "(monitor_w*0.25)", "(monitor_h*0.25)" } })
-- "… is sharing your screen" bars: pinned at the bottom centre
rule({ title = ".*is sharing (a window|your screen).*" }, {
    float = true, pin = true, move = { "(monitor_w*.5-window_w*.5)", "(monitor_h-window_h-12)" } })

-- Games may skip vsync (less input lag)
rule({ title = ".*\\.exe" }, { immediate = true })
rule({ title = ".*minecraft.*" }, { immediate = true })
rule({ class = "^(steam_app).*" }, { immediate = true })

-- Where new apps open (Settings › Desktop & dock › Windows, ~/.config/hypr/custom/daimler-windows.lua):
-- "new" puts each new app window on the next empty workspace of its screen (staying put if the one you're
-- on is empty). Floating windows (dialogs, pickers, picture-in-picture) stay with their app, and apps
-- opened onto a set workspace (your apps from last time, layouts) still go there.
do
    local ok, o = pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/custom/daimler-windows.lua")
    if ok and type(o) == "table" and o.newApps == "new" then
        hl.window_rule({ match = { class = ".*", float = false }, workspace = "emptynm" })
    end
end

rule({ float = 0 }, { no_shadow = true })   -- tiled windows have no shadow

hl.workspace_rule({ workspace = "special:special", gaps_out = 30 })   -- the scratchpad (Super+S)

-- Panels (layers). Blur sees only the wallpaper, not the windows under it.
hl.layer_rule({ match = { namespace = ".*" }, xray = true })
-- the desktop's bar, dock and menus: frosted, only where something is drawn
hl.layer_rule({ match = { namespace = "daimler-(top|dock|menu)" }, blur = true })
hl.layer_rule({ match = { namespace = "daimler-(top|dock|menu)" }, ignore_alpha = 0.03 })
hl.layer_rule({ match = { namespace = "daimler-(top|dock|menu)" }, xray = false })
-- Full-screen panels (Control Center, search, overview...) blur the screen themselves, with a blur
-- that fades smoothly; Hyprland's is all-or-nothing per pixel and snapped off at the end.
hl.layer_rule({ match = { namespace = "daimler-overlay" }, blur = false })
-- The desktop animates its panels itself (springs); Hyprland animating them too made them fight.
hl.layer_rule({ match = { namespace = "daimler-.*" }, no_anim = true })
-- Other apps' panels: selection tools and pickers appear instantly, launchers and notifications are frosted
for _, n in ipairs({ "selection", "hyprpicker", "walker", "anyrun", "overview", "indicator.*", "osk", "noanim", "gtk4-layer-shell" }) do
    hl.layer_rule({ match = { namespace = n }, no_anim = true })
end
for n, a in pairs({ ["gtk-layer-shell"] = 0, launcher = 0.5, notifications = 0.69 }) do
    hl.layer_rule({ match = { namespace = n }, blur = true })
    hl.layer_rule({ match = { namespace = n }, ignore_alpha = a })
end
hl.layer_rule({ match = { namespace = "logout_dialog" }, blur = true })
