-- Hyprland, set up by the Daimler desktop (installed as ~/.config/hypr/hyprland.lua).
-- Daimler's part is in ~/.config/quickshell/daimler/hypr/ and is replaced when Daimler updates.
-- Yours is ~/.config/hypr/custom/*.lua (env, execs, general, rules, keybinds): loaded after
-- Daimler's, so anything there wins, and never touched by updates. Screens: monitors.lua.
local home = os.getenv("HOME")
local config = os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")
local state = os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")

local function exists(p) local f = io.open(p, "r"); if f then f:close() end; return f ~= nil end
local problems = {}
local function load(path)
    if not exists(path) then return end
    local ok, err = pcall(dofile, path)
    if not ok then problems[#problems + 1] = tostring(err) end
end

-- Daimler's files; if they're missing or broken, the last version that worked (daimler.good)
local daimler = os.getenv("DAIMLER_HYPR") or (config .. "/quickshell/daimler/hypr")
if not exists(daimler .. "/keys.lua") then daimler = config .. "/quickshell/daimler.good/hypr" end
for _, part in ipairs({ "env", "start", "look", "rules", "keys" }) do load(daimler .. "/" .. part .. ".lua") end
load(state .. "/quickshell/daimler-colors/hyprland.lua")                 -- border colours from the wallpaper

-- yours
for _, part in ipairs({ "env", "variables", "execs", "general", "rules", "keybinds" }) do
    load(config .. "/hypr/custom/" .. part .. ".lua")
end
load(config .. "/hypr/custom/daimler-settings.lua")   -- what you set in Daimler Settings (mouse, touchpad, accessibility)
load(config .. "/hypr/workspaces.lua")
load(config .. "/hypr/monitors.lua")                                      -- Settings › Display writes this
load(config .. "/hypr/atlas.lua")                                         -- the Atlas assistant, if installed

if #problems > 0 then
    hl.exec_cmd("notify-send -u critical -a Daimler 'Part of the Hyprland setup did not load' " ..
                "'" .. problems[1]:gsub("'", "") .. "'")
end
