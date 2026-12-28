-- How windows look and move. Window border colours follow the wallpaper (scripts/theme.py writes
-- them, the entry file loads them after this).
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })   -- any screen: its best mode

hl.config({
    general = {
        layout = "scrolling",            -- windows in a scrolling row (see below), not split screens
        gaps_in = 4, gaps_out = 5, gaps_workspaces = 50,
        border_size = 1,
        col = { active_border = "rgba(0DB7D455)", inactive_border = "rgba(31313600)" },
        resize_on_border = true,
        no_focus_fallback = true,
        allow_tearing = true,            -- games can skip vsync (the "immediate" rules in rules.lua)
        snap = { enabled = true, window_gap = 4, monitor_gap = 5, respect_gaps = true },
    },
    -- New windows open full height to the right at half width; the ones already open keep their
    -- size, a lone window fills the screen, Super+arrows move along the row and the view follows.
    scrolling = { column_width = 0.5, fullscreen_on_one_column = true, follow_focus = true },
    dwindle = { preserve_split = true, smart_split = false, smart_resizing = false },
    decoration = {
        rounding = 18, rounding_power = 2.5,
        -- "liquid" glass: a soft, wide blur that keeps (and lifts) the colour of what's behind it
        blur = {
            enabled = true, xray = true, special = false, new_optimizations = true,
            size = 12, passes = 3, brightness = 1.0, contrast = 1.0, noise = 0.025,
            vibrancy = 0.62, vibrancy_darkness = 0.35,
            popups = false, popups_ignorealpha = 0.6,
            input_methods = true, input_methods_ignorealpha = 0.8,
        },
        shadow = { enabled = true, range = 20, offset = { 0, 2 }, render_power = 4, color = "rgba(00000020)" },
        dim_inactive = true, dim_strength = 0.05, dim_special = 0.2,
    },
    animations = { enabled = true },
    gestures = {
        workspace_swipe_distance = 700,
        workspace_swipe_cancel_ratio = 0.2,
        workspace_swipe_min_speed_to_force = 5,
        workspace_swipe_direction_lock = true,
        workspace_swipe_direction_lock_threshold = 10,
        workspace_swipe_create_new = true,
    },
    input = {
        kb_layout = "us",                -- your layouts: ~/.config/hypr/custom/general.lua
        numlock_by_default = true,
        repeat_delay = 250, repeat_rate = 35,
        follow_mouse = 1,
        off_window_axis_events = 2,
        touchpad = { natural_scroll = true, disable_while_typing = true, clickfinger_behavior = true, scroll_factor = 0.7 },
    },
    misc = {
        disable_hyprland_logo = true, disable_splash_rendering = true,
        vrr = 0,
        mouse_move_enables_dpms = true, key_press_enables_dpms = true,
        animate_manual_resizes = false, animate_mouse_windowdragging = false,
        enable_swallow = false, swallow_regex = "(foot|kitty|allacritty|Alacritty)",
        on_focus_under_fullscreen = 2,
        allow_session_lock_restore = true, session_lock_xray = true,
        initial_workspace_tracking = false,
        focus_on_activate = true,
    },
    binds = { scroll_event_delay = 0, hide_special_on_workspace_change = true },
    cursor = { zoom_factor = 1, zoom_rigid = false, zoom_disable_aa = true, hotspot_padding = 1 },
    xwayland = { force_zero_scaling = true },
})

-- Touchpad gestures. Daimler's own: 3 fingers move a window / pinch it fullscreen, 4 fingers
-- sideways change workspace, 4 fingers up / down the app library / Control Center (the desktop
-- follows those itself, services/Gesture.qml; Hyprland's part only shows all workspaces when that's
-- off). Yours, from Settings › Mouse & touchpad › Gestures: ~/.config/hypr/custom/daimler-gestures.lua
do
    local G = { ["3side"] = "move", ["3up"] = "move", ["3down"] = "move", ["3in"] = "fullscreen", ["3out"] = "fullscreen",
                ["4side"] = "workspace", ["4up"] = "library", ["4down"] = "cc", ["4in"] = "none", ["4out"] = "none" }
    local ok, mine = pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/custom/daimler-gestures.lua")
    if ok and type(mine) == "table" then for k, v in pairs(mine) do if G[k] and type(v) == "string" then G[k] = v end end end
    local global = { library = "search", cc = "controlCenter", overview = "overview", screenshot = "screenshotRegion",
                     lock = "lock", lightDark = "lightDark" }
    local function act(a)
        if global[a] then return function() hl.dispatch(hl.dsp.global("daimler:" .. global[a])) end end
        if a == "media" then return function() hl.dispatch(hl.dsp.exec_cmd("playerctl play-pause")) end end
        if a == "scratchpad" then return function() hl.dispatch(hl.dsp.workspace.toggle_special("special")) end end
        return a   -- Hyprland's own: move, resize, workspace, fullscreen, float, close
    end
    local function g(fingers, dir, a)
        if a and a ~= "none" then
            local ok2, err = pcall(hl.gesture, { fingers = fingers, direction = dir, action = act(a) })
            if not ok2 then print("daimler gestures: " .. tostring(err)) end
        end
    end
    for _, f in ipairs({ 3, 4 }) do
        local side, up, down = G[f .. "side"], G[f .. "up"], G[f .. "down"]
        -- 4 fingers up / down to a panel: the desktop draws it following your fingers
        if f == 4 then
            if up == "library" or up == "cc" then up = "overview" end
            if down == "library" or down == "cc" then down = "overview" end
        end
        if side == up and up == down and (side == "move" or side == "resize") then
            g(f, "swipe", side)
        else
            g(f, "horizontal", side)
            if up == down then g(f, "vertical", up) else g(f, "up", up); g(f, "down", down) end
        end
        local pin, pout = G[f .. "in"], G[f .. "out"]
        if pin == pout then g(f, "pinch", pin) else g(f, "pinchin", pin); g(f, "pinchout", pout) end
    end
end

-- Motion. Bezier curves are all Hyprland offers, so these are tuned to feel close to the
-- desktop's own springs.
hl.curve("glassSpring", { type = "bezier", points = { { 0.2, 1.08 }, { 0.3, 1.0 } } })   -- a little overshoot
hl.curve("glassGlide",  { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.curve("easeOut",     { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1 } } })
hl.curve("easeIn",      { type = "bezier", points = { { 0.3, 0 }, { 0.8, 0.15 } } })
hl.curve("snapOut",     { type = "bezier", points = { { 0.1, 1 }, { 0, 1 } } })
hl.curve("snapIn",      { type = "bezier", points = { { 0.52, 0.03 }, { 0.72, 0.08 } } })
hl.curve("linger",      { type = "bezier", points = { { 1, -0.1 }, { 0.7, 0.85 } } })
hl.curve("plainOut",    { type = "bezier", points = { { 0, 0 }, { 0, 1 } } })

-- How things move (Settings › Style, ~/.config/hypr/custom/daimler-anim.lua): smooth (these),
-- snappy (faster), bouncy (more overshoot), minimal (quick, no overshoot)
local feel = "smooth"
do
    local ok, o = pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/hypr/custom/daimler-anim.lua")
    if ok and type(o) == "table" and type(o.feel) == "string" then feel = o.feel end
end
local pace = ({ snappy = 0.65, bouncy = 1.1, minimal = 0.5 })[feel] or 1
hl.curve("glassBounce", { type = "bezier", points = { { 0.18, 1.32 }, { 0.32, 1.0 } } })
local spring = feel == "bouncy" and "glassBounce" or feel == "minimal" and "glassGlide" or "glassSpring"
local function anim(leaf, speed, curve, style)
    if curve == "glassSpring" then curve = spring end
    if feel == "minimal" and style and style:match("^popin") then style = "popin 95%" end
    hl.animation({ leaf = leaf, enabled = true, speed = speed * pace, bezier = curve, style = style })
end
anim("windowsIn", 4.2, "glassSpring", "popin 82%")
anim("windowsMove", 4, "glassSpring", "slide")
-- closing: fades and shrinks fast at first and eases out, so it's visibly gone by the end
anim("windowsOut", 2.4, "glassGlide", "popin 86%")
anim("fadeIn", 2.5, "glassGlide")
anim("fadeOut", 2.0, "glassGlide")
anim("workspaces", 4.5, "glassGlide", "slide")
anim("border", 10, "easeOut")
anim("layersIn", 2.7, "easeOut", "popin 93%")       -- other apps' panels (the desktop animates its own)
anim("layersOut", 2.4, "snapIn", "popin 94%")
anim("fadeLayersIn", 0.5, "snapOut")
anim("fadeLayersOut", 2.7, "linger")
anim("specialWorkspaceIn", 2.8, "easeOut", "slidevert")
anim("specialWorkspaceOut", 1.2, "easeIn", "slidevert")
anim("zoomFactor", 3, "plainOut")
