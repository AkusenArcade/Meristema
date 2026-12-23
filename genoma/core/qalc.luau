--!strict
-- The arithmetic: a `qalc` kept alive over a pipe (docs/plan.md §4).
--
-- qalc in interactive mode echoes each line it reads as `> line`, then its
-- answer indented by two spaces (several lines for a matrix), then an empty
-- line. A comment (`#…`) is echoed and answers nothing, so each sum is
-- followed by a numbered one, `#M<n>`, and the answer is what comes between
-- the sum's echo and that comment's. A calculation stopped by the time
-- limit can swallow the comment that was waiting behind it: a second one,
-- numbered higher, is sent if none came back in time, and any comment
-- numbered at or past the sum's first closes it, so a late one never closes
-- the sum after.
--
-- Two of them per window: `main` holds `ans` and the definitions of the
-- tape, and is given only what is going into it; `preview` answers the line
-- while it is typed and is given the same definitions, with `ans` written
-- out as the last answer (`M.for_preview`), so typing never changes what
-- the tape's next sum will mean.
--
-- qalc writes its settings file at every exit: XDG_CONFIG_HOME is pointed
-- at Meristema's own folder, so the launcher's qalc and the person's own
-- keep theirs. Exchange rates and saved definitions stay in qalc's data
-- folder, shared with them. Decimals follow LC_NUMERIC, as qalc does.
local g = require("@genoma")
local decimal = require("core/decimal")

local M = {}

-- Seconds a calculation may run before qalc gives it up.
M.LIMIT = 2

export type Answer = {
    -- What qalc gave, lines joined with "\n" (a matrix), indent taken off.
    text: string,
    -- Whether it is an answer: something qalc understood and worked out.
    ok: boolean,
    -- Why not, when not ("command", "unfinished", "not understood").
    reason: string?,
}

-- qalc's interactive commands (its `help`), which a line must not start
-- with: `quit` would end it, `help` waits for a key that never comes,
-- `set` would change what every answer after means. Followed by `(` it is
-- a function (`factor(12)`), and that is a sum.
local COMMANDS = {}
for _, w in {
    "approximate", "assume", "base", "clear", "delete", "exact", "expand", "exrates", "factor", "find",
    "list", "function", "help", "history", "info", "keep", "mc", "ms", "mr", "m+", "m-", "mode", "partial",
    "save", "store", "set", "variable", "quit", "exit", "rpn", "stack", "copy", "move", "pop", "rotate",
    "swap",
} do COMMANDS[w] = true end

local function trim(s: string): string return string.match(s, "^%s*(.-)%s*$") or "" end

-- Why a line is not to be handed to qalc as it is, or nil when it may be.
function M.refused(line: string): string?
    local t = trim(line)
    if t == "" then return "empty" end
    if string.sub(t, 1, 1) == "/" or string.sub(t, 1, 1) == "#" then return "command" end
    local first, after = string.match(string.lower(t), "^([%a][%w+%-]*)%s*(.?)")
    if first and COMMANDS[first] and after ~= "(" then return "command" end
    -- A sum still being typed: qalc would answer "5 +" with 5.
    if string.find(t, "[%+%-%*/%^,%.=:]%s*$") or string.find(t, "[×÷−]%s*$") then return "unfinished" end
    return nil
end

-- Whether the line defines a name (`x := 7`, `f(x) := x^2`): the preview
-- must learn it too once the tape has it.
function M.defines(line: string): boolean return string.find(line, ":=", 1, true) ~= nil end

-- The line as the preview is to be asked it: `ans` written out as the last
-- answer, and a line that starts with a conversion (`to cm`) converting it.
function M.for_preview(line: string, last: string?): string
    local t = trim(line)
    if not last or last == "" or string.find(last, "[\n=]") then return t end
    local lowered = string.lower(t)
    for _, lead in { "to ", "convert ", "->", "→" } do
        if string.sub(lowered, 1, #lead) == lead then return "(" .. last .. ") " .. t end
    end
    local out = string.gsub(t, "%f[%w_]ans%f[^%w_]", "(" .. last .. ")")
    return out
end

-- What qalc gives back when it understood nothing: the question itself,
-- or a function it could not work out left standing (also what a
-- calculation stopped by the limit leaves).
local function flat(s: string): string
    return string.lower((string.gsub(string.gsub(s, "%s+", ""), "−", "-")))
end
function M.understood(line: string, out: string): boolean
    if out == "" then return false end
    if string.find(out, "[%a_]%(") or string.find(out, "√%(%)") then return false end
    -- The sum handed back unchanged (`1/0`), unless it was a number.
    if flat(out) == flat(line) and not string.find(line, "^[%s%d%.,]+$") then return false end
    return true
end

local function config_home(): string
    return (g.env("XDG_CONFIG_HOME") or ((g.env("HOME") or "") .. "/.config")) .. "/meristema"
end

type Request = {
    line: string,
    -- Handed to qalc as it is: Meristema's own settings (`set …`).
    raw: boolean?,
    done: ((Answer) -> ())?,
    tag: number?,
}

-- One qalc. `name` only labels what it logs.
function M.start(name: string): any
    local self: any = {}
    local queue: { Request } = {}
    local busy: Request? = nil
    local collecting = false
    local lines: { string } = {}
    local count = 0
    local watchdog: any = nil
    local process: any = nil
    local stopping = false
    -- What it has been told that must outlive it: definitions and settings,
    -- told again to the one started after it dies.
    local kept: { string } = {}

    local send: () -> ()

    local function finish()
        local req = busy :: Request
        busy = nil
        collecting = false
        if watchdog then
            watchdog:stop()
            watchdog = nil
        end
        -- The answer's lines without their indent, the empty ones around it
        -- dropped (a matrix keeps the ones inside).
        local out: { string } = {}
        for _, l in lines do
            local body = if string.sub(l, 1, 2) == "  " then string.sub(l, 3) else l
            table.insert(out, (string.gsub(body, "%s+$", "")))
        end
        lines = {}
        while #out > 0 and out[1] == "" do table.remove(out, 1) end
        while #out > 0 and out[#out] == "" do table.remove(out) end
        -- The solutions of an equation come one to a line: one answer.
        local text = string.gsub(table.concat(out, "\n"), " (%l+)\n", { ["or"] = " or ", ["and"] = " and " })
        if req.done then
            local ok = req.raw or M.understood(req.line, text)
            req.done({ text = text, ok = ok, reason = if ok then nil else "not understood" })
        end
        send()
    end

    local function remind()
        -- The comment was swallowed by a calculation the limit stopped.
        count += 1
        if process then pcall(function() process:write(`#M{count}\n`) end) end
        watchdog = g.after(M.LIMIT + 0.4, remind)
    end

    local function on_line(line: string)
        -- Names come in italics even with colours off.
        line = string.gsub(line, "\27%[[%d;]*m", "")
        if string.sub(line, 1, 2) == "> " or line == ">" then
            local echo = string.sub(line, 3)
            local n = string.match(echo, "^#M(%d+)$")
            if n then
                if busy and (tonumber(n) :: number) >= ((busy :: Request).tag :: number) then finish() end
                return
            end
            if busy then collecting = true end
            return
        end
        if busy and collecting then table.insert(lines, line) end
    end

    local function launch()
        local dir = config_home()
        process = g.process {
            command = { "sh", "-c", 'mkdir -p "$XDG_CONFIG_HOME" && exec qalc -t -m "$1" -s "color 0"', "qalc",
                tostring(M.LIMIT * 1000) },
            env = { XDG_CONFIG_HOME = dir },
            on_line = on_line,
            on_exit = function(code: number)
                process = nil
                if stopping then return end
                print(`meristema: qalc ({name}) ended ({code}), started again`)
                -- The sum it was on is answered as nothing; what it knew is
                -- told to the next one first.
                local req = busy
                busy = nil
                collecting = false
                lines = {}
                if watchdog then
                    watchdog:stop()
                    watchdog = nil
                end
                if req and req.done then req.done({ text = "", ok = false, reason = "not understood" }) end
                g.after(1, function()
                    if stopping then return end
                    launch()
                    for i = #kept, 1, -1 do table.insert(queue, 1, { line = kept[i], raw = string.sub(kept[i], 1, 4) == "set " }) end
                    send()
                end)
            end,
        }
    end

    send = function()
        if busy or #queue == 0 or not process or not decimal.known() then return end
        local req = table.remove(queue, 1) :: Request
        count += 1
        req.tag = count
        if not req.raw then req.line = decimal.read(req.line, g.untracked(function() return decimal.mark.value end)) end
        busy = req
        collecting = false
        lines = {}
        local line = string.gsub(req.line, "[\r\n]", " ")
        local ok = pcall(function() process:write(`{line}\n#M{count}\n`) end)
        if not ok then return end
        watchdog = g.after(M.LIMIT + 0.4, remind)
    end

    -- Ask a sum. `done(answer)` once qalc has answered it; a refused line is
    -- answered at once, never sent.
    function self.ask(_: any, line: string, done: (Answer) -> ())
        local why = M.refused(line)
        if why then
            done({ text = "", ok = false, reason = why })
            return
        end
        table.insert(queue, { line = trim(line), done = done })
        send()
    end

    -- A definition the tape now holds (asked and answered already): kept,
    -- so a qalc started again knows it.
    function self.keep(_: any, line: string) table.insert(kept, trim(line)) end

    -- Meristema's own settings (`angle 1`, `max decimals 4`): sent, and
    -- kept for a qalc started again.
    function self.set(_: any, option: string, value: string)
        local line = `set {option} {value}`
        -- The last word on an option is the one kept.
        for i = #kept, 1, -1 do
            if string.sub(kept[i], 1, #option + 5) == `set {option} ` then table.remove(kept, i) end
        end
        table.insert(kept, line)
        table.insert(queue, { line = line, raw = true })
        send()
    end

    -- Whether an answer is being waited for.
    function self.waiting(): boolean return busy ~= nil or #queue > 0 end

    function self.stop()
        stopping = true
        if watchdog then watchdog:stop() end
        if process then
            pcall(function() process:close_input() end)
            local p = process
            g.after(1, function() if p.running then p:kill() end end)
        end
    end

    launch()
    decimal.when(send)
    return self
end

return M
