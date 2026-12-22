--!strict
-- The decimal separator, as LC_NUMERIC says it (qalc writes and reads
-- numbers the same way): the keypad's key types it. A point until the
-- locale has answered, and for one the system has not generated.
local g = require("@genoma")

local M = {}

M.mark = g.signal(".")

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
            on_exit = function() if not missing then M.mark.value = said end end,
        }
    end
end

return M
