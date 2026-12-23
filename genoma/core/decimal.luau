--!strict
-- The decimal separator, as LC_NUMERIC says it (qalc writes and reads
-- numbers the same way): the keypad's key types it, and a sum is read by it. A point until the
-- locale has answered, and for one the system has not generated.
local g = require("@genoma")

local M = {}

M.mark = g.signal(".")

-- Whether the locale has answered, and what waits for it: a sum read with
-- the wrong separator would be answered wrong, without a word.
local known = false
local waiting: { () -> () } = {}
function M.known(): boolean return known end
function M.when(f: () -> ()) if known then f() else table.insert(waiting, f) end end
local function settle()
    known = true
    for _, f in waiting do f() end
    waiting = {}
end

-- A sum as qalc is to read it. Where the comma is the decimal mark, qalc
-- drops every point as a thousands separator (12.5 would be 125), and a
-- keyboard's number pad may only have the point. So there both are taken:
--   12.5            12,5     one point alone is a decimal one, always
--   1.234.567       1234567  only thousands can repeat
--   1.234,5         1234,5   the last mark is the decimal one
--   1,234.5         1234,5
-- Anything else (24.12.2026) stays as written. Where the point is the
-- decimal mark nothing changes: a comma there divides a function's terms.
local function thousands(whole: string, sep: string): string?
    local parts = string.split(whole, sep)
    if #parts < 2 or not string.find(parts[1], "^%d%d?%d?$") then return nil end
    for i = 2, #parts do if not string.find(parts[i], "^%d%d%d$") then return nil end end
    return table.concat(parts)
end
local function numeral(n: string): string
    local _, points = string.gsub(n, "%.", "")
    local _, commas = string.gsub(n, ",", "")
    if points == 0 then return n end
    if commas == 0 then
        if points == 1 then return (string.gsub(n, "%.", ",")) end
        return thousands(n, ".") or n
    end
    if commas == 1 then
        local whole, rest = string.match(n, "^([%d%.]+),(%d*)$")
        local plain = whole and thousands(whole, ".")
        if plain then return `{plain},{rest}` end
    end
    if points == 1 then
        local whole, rest = string.match(n, "^([%d,]+)%.(%d*)$")
        local plain = whole and thousands(whole, ",")
        if plain then return `{plain},{rest}` end
    end
    return n
end
function M.read(line: string, mark: string): string
    if mark ~= "," then return line end
    -- A numeral starts where no name or number was going on (0x1F.8 is not one).
    return (string.gsub(line, "%f[%w_%.,][%w_%.,]+", function(word)
        local n, rest = string.match(word, "^([%d%.,]+)(.*)$")
        if not n or not string.find(n, "%d") then return word end
        if n == "0" and string.find(rest, "^[xXbBoO]") then return word end
        return numeral(n) .. rest
    end))
end

do
    local name = g.env("LC_ALL")
    if not name or name == "" then name = g.env("LC_NUMERIC") end
    if not name or name == "" then name = g.env("LANG") end
    if name and name ~= "" and name ~= "C" and name ~= "POSIX" then
        local missing = false
        local said = "."
        g.process {
            command = { "locale", "-k", "decimal_point" },
            env = { LC_ALL = name },
            on_line = function(line: string)
                local v = string.match(line, '^decimal_point="(.*)"$')
                if v and v ~= "" then said = v end
            end,
            on_error_line = function(line: string)
                if string.find(line, "Cannot set", 1, true) then missing = true end
            end,
            on_exit = function()
                if not missing then M.mark.value = said end
                settle()
            end,
        }
    else
        settle()
    end
end

return M
