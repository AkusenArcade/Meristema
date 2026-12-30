--!strict
-- The tape: every sum given with Enter and its answer, oldest first, kept
-- in XDG_STATE_HOME/meristema/tape.json (the last 500) so a restart finds
-- them, and what they defined (`x := 7`) is known again.
local g = require("@genoma")

local M = {}

M.LIMIT = 500

export type Entry = {
    -- Unique while the tape lives: rows are keyed by it.
    id: number,
    -- The sum as it was typed.
    sum: string,
    -- qalc's answer, lines joined with "\n" (a matrix).
    answer: string,
    -- It defined a name, to be told again to a qalc that starts.
    defines: boolean?,
}

local dir = (g.env("XDG_STATE_HOME") or ((g.env("HOME") or "") .. "/.local/state")) .. "/meristema"
M.path = dir .. "/tape.json"

M.entries = g.signal({} :: { Entry })

local next_id = 1
local file = g.file { path = M.path, watch = false }
do
    local loaded: { Entry } = {}
    if file.text then
        local ok, parsed = pcall(g.json.decode, file.text)
        if ok and type(parsed) == "table" then
            for _, e in parsed do
                if type(e) == "table" and type(e.sum) == "string" and type(e.answer) == "string" then
                    table.insert(loaded, { id = next_id, sum = e.sum, answer = e.answer, defines = e.defines == true })
                    next_id += 1
                end
            end
        end
    end
    M.entries.value = loaded
end

-- Whether the tape outlives the window (the settings' KEEP THE TAPE): off,
-- the file is emptied and the tape lives only as long as the window.
local keeping = true

local saving: any = nil
local function save()
    if not keeping then return end
    if saving then saving:stop() end
    saving = g.after(0.4, function()
        saving = nil
        local out = {}
        for _, e in g.untracked(function() return M.entries.value end) do
            table.insert(out, { sum = e.sum, answer = e.answer, defines = e.defines or nil })
        end
        -- g.file makes the folder it is missing.
        file:write(g.json.encode(out, true))
    end)
end

function M.set_keep(on: boolean)
    if on == keeping then return end
    keeping = on
    if on then
        save()
    else
        if saving then
            saving:stop()
            saving = nil
        end
        file:write("[]\n")
    end
end

function M.add(sum: string, answer: string, defines: boolean): Entry
    local e: Entry = { id = next_id, sum = sum, answer = answer, defines = defines or nil }
    next_id += 1
    local list = table.clone(g.untracked(function() return M.entries.value end))
    table.insert(list, e)
    while #list > M.LIMIT do table.remove(list, 1) end
    M.entries.value = list
    save()
    return e
end

function M.remove(id: number)
    local list = {}
    for _, e in g.untracked(function() return M.entries.value end) do
        if e.id ~= id then table.insert(list, e) end
    end
    M.entries.value = list
    save()
end

-- The tape emptied; what it held is kept until the next sum, to be put
-- back (`M.restore`). `can_restore` says whether there is one.
local cleared: { Entry }? = nil
M.can_restore = g.signal(false)
function M.clear()
    cleared = g.untracked(function() return M.entries.value end)
    M.entries.value = {}
    M.can_restore.value = true
    save()
end
function M.restore(): boolean
    if not cleared then return false end
    M.entries.value = cleared :: { Entry }
    cleared = nil
    M.can_restore.value = false
    save()
    return true
end
function M.forget_cleared()
    cleared = nil
    M.can_restore.value = false
end

-- The last answer, for `ans` in a preview ("" with an empty tape).
function M.last(): string
    local list = M.entries.value
    return if #list > 0 then list[#list].answer else ""
end

-- The sums that defined something, oldest first.
function M.definitions(): { string }
    local out = {}
    for _, e in g.untracked(function() return M.entries.value end) do
        if e.defines then table.insert(out, e.sum) end
    end
    return out
end

return M
