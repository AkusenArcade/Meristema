--!strict
-- What the person chose: ~/.config/meristema/config.json, each key a
-- signal a binding follows. Keys it does not know (a newer Meristema's)
-- stay in the file. (qalc's own settings file lives beside it, in
-- ~/.config/meristema/qalculate: core/qalc.luau.)
local g = require("@genoma")

local M = {}

local dir = (g.env("XDG_CONFIG_HOME") or ((g.env("HOME") or "") .. "/.config")) .. "/meristema"
M.path = dir .. "/config.json"

M.defaults = {
    -- What sin(90) means: degrees or radians.
    angle = "deg",
    -- Decimals an answer shows at most; -1 as many as it has.
    decimals = -1,
    -- The tape kept across restarts.
    keep = true,
    -- The keypad open at the foot of the window, until it is closed again.
    keypad = false,
} :: { [string]: any }

M.DECIMALS = { -1, 2, 4, 8, 12 }
local CHOICES: { [string]: { any } } = {
    angle = { "deg", "rad" },
    decimals = M.DECIMALS,
}

local file = g.file { path = M.path, watch = false }

local function valid(key: string, value: any): boolean
    if type(value) ~= type(M.defaults[key]) then return false end
    local choices = CHOICES[key]
    return choices == nil or table.find(choices, value) ~= nil
end

local kept: { [string]: any } = {}
local signals: { [string]: any } = {}
do
    if file.text then
        local ok, parsed = pcall(g.json.decode, file.text)
        if ok and type(parsed) == "table" then kept = parsed end
    end
    for key, default in M.defaults do
        local value = kept[key]
        if not valid(key, value) then value = default end
        signals[key] = g.signal(value)
    end
end

function M.get(key: string): any return signals[key].value end

local saving: any = nil
function M.set(key: string, value: any)
    if not valid(key, value) then return end
    signals[key].value = value
    if saving then saving:stop() end
    saving = g.after(0.4, function()
        saving = nil
        local out = table.clone(kept)
        for k, s in signals do out[k] = g.untracked(function() return s.value end) end
        file:write(g.json.encode(out, true))
    end)
end

return M
