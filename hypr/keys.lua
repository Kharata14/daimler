-- Daimler's keyboard shortcuts. Super+/ shows the ones with a description, grouped by the word
-- before the colon. Your own: ~/.config/hypr/custom/keybinds.lua (kept across Daimler updates).
local function key(combo, action, opts) hl.bind(combo, action, opts) end
local function desktop(name) return hl.dsp.global("daimler:" .. name) end   -- handled by the desktop (shell.qml)
local run = hl.dsp.exec_cmd
local qs = "qs -c daimler ipc call"

-- the first of these apps that's installed: { "program", "command" } or "command"
local function first(list)
    local parts = {}
    for _, c in ipairs(list) do
        local check, cmd = c, c
        if type(c) == "table" then check, cmd = c[1], c[2] else check = c:match("^(%S+)") end
        parts[#parts + 1] = "command -v " .. check .. " >/dev/null && exec " .. cmd
    end
    return table.concat(parts, " || ")
end
local apps = {
    terminal = first({ "foot", "kitty -1", "alacritty", "wezterm", "konsole", "kgx", "uxterm", "xterm" }),
    files = first({ "dolphin", "nautilus", "nemo", "thunar", { "yazi", "kitty -1 fish -c yazi" } }),
    browser = first({ "brave", "google-chrome-stable", "zen-browser", "firefox", "chromium", "microsoft-edge-stable", "opera", "librewolf" }),
    code = first({ "windsurf", "antigravity", "code", "codium", "cursor", "zed", "zedit", "zeditor", "kate", "gnome-text-editor", "emacs",
                   { "nvim", "kitty -1 nvim" }, { "micro", "kitty -1 micro" } }),
    office = first({ "wps", "onlyoffice-desktopeditors", "libreoffice" }),
    text = first({ "kate", "gnome-text-editor", "emacs" }),
    mixer = first({ "pavucontrol-qt", "pavucontrol" }),
    tasks = first({ "gnome-system-monitor", "plasma-systemmonitor --page-name Processes", { "btop", "kitty -1 fish -c btop" } }),
}

-- Super+1..0 mean "workspace 1..10 of the group of ten you're in" (each screen has its own ten)
local function in_group(i)
    local cur = hl.get_active_workspace().id
    return math.floor((cur - 1) / 10) * 10 + i
end

---------------------------------------------------------------- the desktop
-- tap Super alone = search; the desktop tells a tap from Super+another key (see below)
key("SUPER + SUPER_L", desktop("searchTap"), { description = "Desktop: Search (tap Super)" })
key("SUPER + SUPER_R", desktop("searchTap"))
for _, k in ipairs({ "SUPER_L", "SUPER_R" }) do     -- holding Super shows workspace numbers
    key(k, desktop("workspaceNumbers"), { ignore_mods = true, transparent = true })
    key(k, desktop("workspaceNumbers"), { ignore_mods = true, transparent = true, release = true })
end
key("SUPER + A", desktop("search"), { description = "Desktop: Search" })
key("SUPER + B", desktop("search"))
key("SUPER + O", desktop("search"))
key("SUPER + ALT + A", desktop("search"))
key("SUPER + Tab", desktop("overview"), { description = "Desktop: All workspaces" })
key("SUPER + V", desktop("clipboard"), { description = "Desktop: Clipboard history" })
key("SUPER + Period", desktop("emoji"), { description = "Desktop: Emoji" })
key("SUPER + N", desktop("controlCenter"), { description = "Desktop: Control Center" })
key("SUPER + M", desktop("music"), { description = "Desktop: Music on the island" })
key("SUPER + Slash", desktop("shortcuts"), { description = "Desktop: Keyboard shortcuts" })
key("SUPER + J", desktop("topBar"), { description = "Desktop: Hide / show the top bar" })
key("CTRL + ALT + Delete", desktop("power"), { description = "Desktop: Power menu" })
key("CTRL + SUPER + T", desktop("wallpaperPick"), { description = "Desktop: Change wallpaper" })
key("CTRL + SUPER + ALT + T", desktop("wallpaperRandom"), { description = "Desktop: Random wallpaper" })
key("CTRL + SUPER + SHIFT + D", desktop("lightDark"), { description = "Desktop: Light / dark" })
key("CTRL + SUPER + R", run("killall ydotool qs quickshell; MALLOC_CONF=narenas:2,dirty_decay_ms:1000,muzzy_decay_ms:0 qs -c daimler &"), { description = "Desktop: Restart the desktop" })
key("SUPER + I", run(qs .. " settings start || systemsettings"), { description = "Desktop: Settings" })

-- A Super press with another key in between (Super+N, Super+2 ...) isn't a tap: tell the desktop,
-- so releasing Super doesn't open search. Keycodes are xkb's: 133/134 = Super left/right.
-- Super+Backspace waits until Super is let go: while it's held, the Ctrl+C it sends would be Super+Ctrl+C.
do
    local superDown, retype = false, false
    key("SUPER + BackSpace", function() retype = true end, { description = "Tools: Typed in the wrong language: select it, then this" })
    hl.on("input.keyboard.key", function(code, _, state)
        if code == 133 or code == 134 then
            superDown = (state == 1)
            if state == 0 and retype then retype = false; hl.dispatch(desktop("retype")) end
        elseif superDown and state == 1 then
            hl.dispatch(desktop("searchTapCancel"))
        end
    end)
end

---------------------------------------------------------------- brightness and volume
key("XF86MonBrightnessUp", run(qs .. " brightness increment || brightnessctl s 5%+"), { locked = true, repeating = true })
key("XF86MonBrightnessDown", run(qs .. " brightness decrement || brightnessctl s 5%-"), { locked = true, repeating = true })
key("XF86AudioRaiseVolume", run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%+ -l 1.5"), { locked = true, repeating = true })
key("XF86AudioLowerVolume", run("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-"), { locked = true, repeating = true })

---------------------------------------------------------------- tools
key("SUPER + SHIFT + S", desktop("screenshotRegion"), { description = "Tools: Screenshot a part of the screen" })
key("CTRL + SUPER + SHIFT + S", desktop("longScreenshot"), { description = "Tools: Long screenshot (scroll through an area)" })
key("SUPER + SHIFT + A", desktop("searchScreen"), { description = "Tools: Search the screen (Google Lens)" })
key("SUPER + SHIFT + X", desktop("copyText"), { description = "Tools: Copy text from the screen" })
key("SUPER + SHIFT + T", desktop("translateScreen"), { description = "Tools: Translate the screen" })
key("SUPER + SHIFT + C", run("hyprpicker -a"), { description = "Tools: Pick a colour (copied)" })
key("SUPER + SHIFT + Q", desktop("scanQr"), { description = "Tools: Read a QR code on the screen" })
key("SUPER + H", desktop("voiceType"), { description = "Tools: Voice typing (again to stop)" })
key("SUPER + SHIFT + R", desktop("recordRegion"), { locked = true, description = "Tools: Record a part of the screen" })
key("SUPER + ALT + R", desktop("recordRegion"), { locked = true })
local record = "\"${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/daimler/scripts/record.sh\""
key("CTRL + ALT + R", run(record .. " --fullscreen"), { locked = true })
key("SUPER + SHIFT + ALT + R", run(record .. " --fullscreen --sound"), { locked = true, description = "Tools: Record the screen (with sound)" })
local grabScreen = "grim -o \"$(hyprctl activeworkspace -j | jq -r '.monitor')\""
key("Print", run(grabScreen .. " - | wl-copy"), { locked = true, description = "Tools: Screenshot (copied)" })
local saveScreen = "d=\"$(xdg-user-dir PICTURES)/Screenshots\"; mkdir -p \"$d\" && f=\"$d/Screenshot_$(date '+%Y-%m-%d_%H.%M.%S').png\" && "
    .. grabScreen .. " \"$f\" && wl-copy < \"$f\""
key("CTRL + Print", run(saveScreen), { locked = true, description = "Tools: Screenshot (saved and copied)" })

---------------------------------------------------------------- zoom
local function zoom(by)
    local z = hl.get_config("cursor:zoom_factor") + by
    hl.config({ cursor = { zoom_factor = math.max(1.0, math.min(3.0, z)) } })
end
key("SUPER + Minus", function() zoom(-0.3) end, { repeating = true, description = "Screen: Zoom out" })
key("SUPER + Equal", function() zoom(0.3) end, { repeating = true, description = "Screen: Zoom in" })
key("SUPER + code:82", function() zoom(-0.3) end, { repeating = true })   -- keypad - and +
key("SUPER + code:86", function() zoom(0.3) end, { repeating = true })

---------------------------------------------------------------- media
local nextTrack = "playerctl next || playerctl position `bc <<< \"100 * $(playerctl metadata mpris:length) / 1000000 / 100\"`"
key("SUPER + SHIFT + N", run(nextTrack), { locked = true, description = "Media: Next track" })
key("SUPER + SHIFT + B", run("playerctl previous"), { locked = true, description = "Media: Previous track" })
key("SUPER + SHIFT + P", run("playerctl play-pause"), { locked = true, description = "Media: Play / pause" })
key("SUPER + SHIFT + M", run("wpctl set-mute @DEFAULT_SINK@ toggle"), { locked = true, description = "Media: Mute" })
key("SUPER + ALT + M", run("wpctl set-mute @DEFAULT_SOURCE@ toggle"), { locked = true, description = "Media: Mute the microphone" })
key("XF86AudioNext", run(nextTrack), { locked = true })
key("XF86AudioPrev", run("playerctl previous"), { locked = true })
key("XF86AudioPlay", run("playerctl play-pause"), { locked = true })
key("XF86AudioPause", run("playerctl play-pause"), { locked = true })
key("XF86AudioMute", run("wpctl set-mute @DEFAULT_SINK@ toggle"), { locked = true })
key("ALT + XF86AudioMute", run("wpctl set-mute @DEFAULT_SOURCE@ toggle"), { locked = true })
key("XF86AudioMicMute", run("wpctl set-mute @DEFAULT_SOURCE@ toggle"), { locked = true })
key("SUPER + SHIFT + ALT + mouse:275", run("playerctl previous"))   -- mouse side buttons
key("SUPER + SHIFT + ALT + mouse:276", run(nextTrack))

---------------------------------------------------------------- windows
key("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Windows: Move (drag)" })
key("SUPER + mouse:274", hl.dsp.window.drag(), { mouse = true })
key("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Windows: Resize (drag)" })
for arrow, dir in pairs({ Left = "l", Right = "r", Up = "u", Down = "d" }) do
    key("SUPER + " .. arrow, hl.dsp.focus({ direction = dir }), { description = "Windows: Focus " .. arrow:lower() })
    key("SUPER + SHIFT + " .. arrow, hl.dsp.window.move({ direction = dir }), { description = "Windows: Move " .. arrow:lower() })
end
key("SUPER + BracketLeft", hl.dsp.focus({ direction = "l" }))
key("SUPER + BracketRight", hl.dsp.focus({ direction = "r" }))
key("SUPER + Q", hl.dsp.window.close(), { description = "Windows: Close" })
key("SUPER + SHIFT + Z", desktop("reopenClosed"), { description = "Windows: Reopen the last closed window" })
key("SUPER + SHIFT + ALT + Q", run("hyprctl kill"), { description = "Windows: Force a window to quit (click it)" })
key("ALT + F4", function()   -- still reaches the app (virtual machines use it), with a reminder
    hl.exec_cmd("notify-send -a Daimler \"Super+Q closes windows\" \"Alt+F4 is passed on to the app (for virtual machines).\"")
end, { non_consuming = true })
key("SUPER + Semicolon", hl.dsp.layout("splitratio -0.1"), { repeating = true })
key("SUPER + Apostrophe", hl.dsp.layout("splitratio +0.1"), { repeating = true })
key("SUPER + ALT + Space", hl.dsp.window.float({ action = "toggle" }), { description = "Windows: Float / tile" })
key("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }), { description = "Windows: Maximize" })
key("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), { description = "Windows: Fullscreen" })
key("SUPER + ALT + F", hl.dsp.window.fullscreen_state({ internal = 0, client = 3, action = "toggle" }),
    { description = "Windows: Fullscreen inside the window" })
key("SUPER + P", hl.dsp.window.pin(), { description = "Windows: Keep on every workspace" })
key("CTRL + SUPER + Backslash", hl.dsp.window.resize({ x = 640, y = 480, "exact" }))

-- send the window to a workspace
local keypad = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }   -- keypad 1..9, 0
for i = 1, 10 do
    local send = function() hl.dispatch(hl.dsp.window.move({ workspace = in_group(i), follow = false })) end
    key("SUPER + ALT + " .. (i % 10), send, { description = "Windows: Send to workspace " .. i })
    key("SUPER + ALT + code:" .. keypad[i], send)
end
for combo, ws in pairs({ ["SUPER + SHIFT + mouse_down"] = "r-1", ["SUPER + SHIFT + mouse_up"] = "r+1",
                         ["SUPER + ALT + mouse_down"] = "r-1", ["SUPER + ALT + mouse_up"] = "r+1",
                         ["SUPER + ALT + Page_down"] = "r+1", ["SUPER + ALT + Page_up"] = "r-1",
                         ["CTRL + SUPER + SHIFT + Right"] = "r+1", ["CTRL + SUPER + SHIFT + Left"] = "r-1" }) do
    key(combo, hl.dsp.window.move({ workspace = ws }))
end
key("SUPER + SHIFT + Page_Up", hl.dsp.window.move({ workspace = "r-1" }), { description = "Windows: Send to workspace left" })
key("SUPER + SHIFT + Page_Down", hl.dsp.window.move({ workspace = "r+1" }), { description = "Windows: Send to workspace right" })
key("SUPER + ALT + S", hl.dsp.window.move({ workspace = "special:special", follow = false }), { description = "Windows: Send to scratchpad" })

---------------------------------------------------------------- workspaces
local numberRow = { 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 }   -- the number keys whatever the layout
for i = 1, 10 do
    local go = function() hl.dispatch(hl.dsp.focus({ workspace = in_group(i) })) end
    key("SUPER + " .. (i % 10), go, { description = "Workspaces: Go to " .. i })
    key("SUPER + code:" .. numberRow[i], go)
    key("SUPER + code:" .. keypad[i], go)
end
key("CTRL + SUPER + Left", hl.dsp.focus({ workspace = "r-1" }), { description = "Workspaces: Go left" })
key("CTRL + SUPER + Right", hl.dsp.focus({ workspace = "r+1" }), { description = "Workspaces: Go right" })
for combo, ws in pairs({ ["CTRL + SUPER + ALT + Left"] = "m-1", ["CTRL + SUPER + ALT + Right"] = "m+1",
                         ["SUPER + Page_Down"] = "r+1", ["SUPER + Page_Up"] = "r-1",
                         ["CTRL + SUPER + Page_Down"] = "r+1", ["CTRL + SUPER + Page_Up"] = "r-1",
                         ["SUPER + mouse_up"] = "+1", ["SUPER + mouse_down"] = "-1",
                         ["CTRL + SUPER + mouse_up"] = "r+1", ["CTRL + SUPER + mouse_down"] = "r-1",
                         ["CTRL + SUPER + BracketLeft"] = "-1", ["CTRL + SUPER + BracketRight"] = "+1",
                         ["CTRL + SUPER + Up"] = "r-5", ["CTRL + SUPER + Down"] = "r+5" }) do
    key(combo, hl.dsp.focus({ workspace = ws }))
end
key("SUPER + S", hl.dsp.workspace.toggle_special("special"), { description = "Workspaces: Scratchpad" })
key("CTRL + SUPER + S", hl.dsp.workspace.toggle_special("special"))
key("SUPER + mouse:275", hl.dsp.workspace.toggle_special("special"))

---------------------------------------------------------------- virtual machines
-- Super+Alt+F1: pass every shortcut to the virtual machine, until pressed again
hl.define_submap("virtual-machine", function()
    key("SUPER + ALT + F1", function()
        local cur = hl.get_current_submap()
        if cur == "virtual-machine" then
            hl.dispatch(run("notify-send -a Daimler 'Shortcuts are back' 'Left virtual machine mode'"))
            hl.dispatch(hl.dsp.submap("reset"))
        elseif cur == "" then
            hl.dispatch(run("notify-send -a Daimler 'Virtual machine mode' 'Shortcuts go to the virtual machine. Super+Alt+F1 to leave.'"))
            hl.dispatch(hl.dsp.submap("virtual-machine"))
        end
    end, { submap_universal = true })
end)

---------------------------------------------------------------- session
key("SUPER + L", run("loginctl lock-session"), { description = "Session: Lock" })
key("SUPER + SHIFT + L", run("systemctl suspend || loginctl suspend"), { locked = true, description = "Session: Sleep" })
key("CTRL + SHIFT + ALT + SUPER + Delete", run("systemctl poweroff || loginctl poweroff"), { description = "Session: Shut down" })

---------------------------------------------------------------- apps
key("SUPER + Return", run(apps.terminal), { description = "Apps: Terminal" })
key("SUPER + T", run(apps.terminal))
key("CTRL + ALT + T", run(apps.terminal))
key("SUPER + E", run(apps.files), { description = "Apps: Files" })
key("SUPER + W", run(apps.browser), { description = "Apps: Browser" })
key("SUPER + C", run(apps.code), { description = "Apps: Code editor" })
key("SUPER + X", run(apps.text), { description = "Apps: Text editor" })
key("CTRL + SUPER + SHIFT + ALT + W", run(apps.office), { description = "Apps: Office" })
key("CTRL + SUPER + V", run(apps.mixer), { description = "Apps: Volume mixer" })
key("CTRL + SHIFT + Escape", run(apps.tasks), { description = "Apps: Task manager" })

---------------------------------------------------------------- Windows-style shortcuts
-- For people used to Windows: Settings › Keyboard › Windows-style shortcuts. Each one is off until
-- chosen there (written to ~/.config/hypr/custom/daimler-keys.lua); the shortcuts above stay otherwise.
do
    local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
    local ok, pick = pcall(dofile, config .. "/hypr/custom/daimler-keys.lua")
    if not ok or type(pick) ~= "table" then pick = {} end
    local function swap(combo, action, opts) hl.unbind(combo); key(combo, action, opts) end

    if pick.altTab then   -- hold Alt, tap Tab: the windows on the screens, most recently used first
        local list, at, last = nil, 1, 0
        local function step(by)
            if not list or os.time() - last > 4 then
                local ws = {}
                for _, w in ipairs(hl.get_windows()) do
                    if w.mapped and not w.hidden and w.workspace and w.workspace.visible and not w.workspace.special then ws[#ws + 1] = w end
                end
                table.sort(ws, function(a, b) return a.focus_history_id < b.focus_history_id end)
                list, at = {}, 1
                for i, w in ipairs(ws) do list[i] = w.address end
            end
            last = os.time()
            if #list < 2 then return end
            at = (at - 1 + by) % #list + 1
            hl.dispatch(hl.dsp.focus({ window = "address:" .. list[at] }))
            hl.dispatch(hl.dsp.window.bring_to_top())
        end
        key("ALT + Tab", function() step(1) end, { repeating = true, description = "Windows: Switch windows (hold Alt)" })
        key("ALT + SHIFT + Tab", function() step(-1) end, { repeating = true })
        hl.on("input.keyboard.key", function(code, _, state)   -- 64/108 = Alt left/right: letting go ends the round
            if (code == 64 or code == 108) and state == 0 then list = nil end
        end)
    end

    if pick.altF4 then
        swap("ALT + F4", hl.dsp.window.close(), { description = "Windows: Close (Alt+F4)" })
    end

    if pick.windowKeys then   -- Super+arrows place the window; moving the focus goes to Super+Shift+arrows
        for arrow, dir in pairs({ Left = "l", Right = "r", Up = "u", Down = "d" }) do
            swap("SUPER + SHIFT + " .. arrow, hl.dsp.focus({ direction = dir }), { description = "Windows: Focus " .. arrow:lower() })
        end
        swap("SUPER + Left", hl.dsp.window.move({ direction = "l" }), { description = "Windows: Snap left" })
        swap("SUPER + Right", hl.dsp.window.move({ direction = "r" }), { description = "Windows: Snap right" })
        swap("SUPER + Up", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }), { description = "Windows: Maximize" })
        swap("SUPER + Down", function()
            local w = hl.get_active_window()
            if w and w.fullscreen == 1 then hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
            elseif w and (w.fullscreen or 0) > 1 then hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })) end
        end, { description = "Windows: Restore" })
        local back = nil   -- Super+D: an empty workspace (the desktop), and back again
        swap("SUPER + D", function()
            local cur = hl.get_active_workspace()
            if not cur or not cur.id or cur.id < 1 then return end
            if back and cur.windows == 0 then hl.dispatch(hl.dsp.focus({ workspace = back })); back = nil; return end
            if cur.windows == 0 then return end
            local base = math.floor((cur.id - 1) / 10) * 10
            for i = 1, 10 do
                local ws = hl.get_workspace(base + i)   -- one that's empty, not showing elsewhere, on this screen
                if not ws or (ws.windows == 0 and not ws.visible and ws.monitor and cur.monitor and ws.monitor.name == cur.monitor.name) then
                    back = cur.id; hl.dispatch(hl.dsp.focus({ workspace = base + i })); return
                end
            end
        end, { description = "Windows: Show the desktop" })
    end

    if pick.search then   -- Super+S / Super+R search, Super+A the Control Center (Quick Settings)
        swap("SUPER + S", desktop("search"), { description = "Desktop: Search" })
        swap("SUPER + R", desktop("search"))
        swap("SUPER + A", desktop("controlCenter"), { description = "Desktop: Control Center" })
        swap("CTRL + SUPER + S", hl.dsp.workspace.toggle_special("special"), { description = "Workspaces: Scratchpad" })
    end

    if pick.print then
        key("SUPER + Print", run(saveScreen), { locked = true, description = "Tools: Screenshot (saved)" })
    end
end

-- Shake to find the cursor (Settings › Mouse & touchpad): a quick back-and-forth with the mouse or
-- touchpad makes the pointer big for a moment, then it shrinks back. Off in fullscreen (games, video).
-- Kept in ~/.config/hypr/custom/daimler-mouse.lua: return { findCursor = true, findCursorScale = 3 }
do
    local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
    local ok, o = pcall(dofile, config .. "/hypr/custom/daimler-mouse.lua")
    o = (ok and type(o) == "table") and o or {}
    if o.findCursor ~= false then
        local theme = os.getenv("HYPRCURSOR_THEME") or os.getenv("XCURSOR_THEME") or "default"
        theme = theme:gsub("[^%w%._%-]", "")
        local base = tonumber(os.getenv("HYPRCURSOR_SIZE") or os.getenv("XCURSOR_SIZE") or "") or 24
        local big = math.floor(base * (tonumber(o.findCursorScale) or 3) + 0.5)
        local STEP, WINDOW, FLIPS, MIN_SEG, HOLD = 40, 900, 4, 70, 1000   -- ms, ms, direction changes, px, ms
        local SLOW, still = 200, 0          -- a pointer that hasn't moved for 2 s is looked at 5 times a second
        local now, last, grown, hold, steps, step, fast, slow = 0, nil, false, 0, {}, STEP, nil, nil
        local axis = { x = { dir = 0, seg = 0, flips = {} }, y = { dir = 0, seg = 0, flips = {} } }
        local function cursor(s) hl.exec_cmd("hyprctl setcursor " .. theme .. " " .. s) end
        local function shaken(a, d)
            if math.abs(d) < 5 then return false end
            local s = d > 0 and 1 or -1
            if s ~= a.dir then
                if a.dir ~= 0 and a.seg >= MIN_SEG then a.flips[#a.flips + 1] = now end
                a.dir, a.seg = s, 0
            end
            a.seg = a.seg + math.abs(d)
            while a.flips[1] and now - a.flips[1] > WINDOW do table.remove(a.flips, 1) end
            return #a.flips >= FLIPS
        end
        local function tick()
            now = now + step
            if #steps > 0 then cursor(table.remove(steps, 1)) end          -- the grow / shrink animation
            local p = hl.get_cursor_pos()
            if not p then return end
            if last then
                local sx, sy = shaken(axis.x, p.x - last.x), shaken(axis.y, p.y - last.y)
                if sx or sy then
                    local w = hl.get_active_window()
                    if not (w and w.fullscreen and w.fullscreen > 0) then
                        if not grown then
                            grown = true
                            steps = { math.floor((base + big) / 2), big }
                        end
                        hold = HOLD
                    end
                end
            end
            local moved = not last or p.x ~= last.x or p.y ~= last.y
            last = { x = p.x, y = p.y }
            still = moved and 0 or still + step
            local want = (still >= 2000 and not grown and #steps == 0) and SLOW or STEP
            if want ~= step then          -- two timers, one on at a time (a timer's own interval can't change)
                step = want; fast:set_enabled(step == STEP); slow:set_enabled(step == SLOW)
            end
            if grown then
                hold = hold - step
                if hold <= 0 then
                    grown = false
                    axis.x.flips, axis.y.flips = {}, {}
                    steps = { math.floor((base + big) / 2), base }
                end
            end
        end
        fast = hl.timer(tick, { timeout = STEP, type = "repeat" })
        slow = hl.timer(tick, { timeout = SLOW, type = "repeat" })
        slow:set_enabled(false)
    end
end

-- Your own shortcuts (Settings › Keyboard › Your shortcuts, ~/.config/hypr/custom/daimler-shortcuts.lua):
-- added after all of Daimler's own, and only on keys nothing else uses (Settings checks that)
do
    local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
    local ok, list = pcall(dofile, config .. "/hypr/custom/daimler-shortcuts.lua")
    if ok and type(list) == "table" then
        for _, s in ipairs(list) do
            if type(s) == "table" and type(s.keys) == "string" and type(s.cmd) == "string" then
                pcall(key, s.keys, run(s.cmd), { description = "Yours: " .. tostring(s.name or s.cmd) })
            end
        end
    end
end
