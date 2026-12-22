--!strict
-- Meristema, the suite's calculator (docs/plan.md): a tape and a line.
--
--   meristema ["sum"]                      (the launcher)
--   genoma ipc meristema put|give <text>   (GENOMA_IPC=meristema)
local g = require("@genoma")
g.icon_dir(g.dir)
local qalc = require("core/qalc")
local tape = require("core/tape")
local look = require("ui/look")

local clipboard = require("@genoma/clipboard")

-- ---- The engines ---------------------------------------------------------------

local main = qalc.start("main")
local preview = qalc.start("preview")

-- What the tape defined, told again to both: `x` means what it meant.
for _, sum in tape.definitions() do
    main:keep(sum)
    preview:keep(sum)
    main:ask(sum, function() end)
    preview:ask(sum, function() end)
end
-- And `ans` is the tape's last answer again.
do
    local last = tape.last()
    if last ~= "" and not string.find(last, "\n") then main:ask(last, function() end) end
end

-- ---- The line --------------------------------------------------------------------

-- What is typed.
local line = g.signal("")
-- The answer under it: qalc's, for `of` (the line it answers), or why there
-- is none once Enter asked for one (`refused`).
local shown = g.signal({ of = "", text = "", ok = false, refused = "" })
-- A note in its place for a moment ("Copied").
local note = g.signal("")
-- Enter pressed while the preview was still working it out.
local waiting_enter = ""
-- Up and Down walking the tape: the entry's place, nil at the line.
local walking: number? = nil

local REASONS = {
    command = "qalc's commands are not taken here",
    unfinished = "Not finished",
    ["not understood"] = "Not understood",
}

local submit: (text: string) -> ()

local asking: any = nil
local function ask_preview(text: string)
    if asking then asking:stop() end
    asking = nil
    local why = qalc.refused(text)
    if why then
        shown.value = { of = text, text = "", ok = false, refused = "" }
        return
    end
    asking = g.after(look.PREVIEW_AFTER, function()
        asking = nil
        local last = g.untracked(tape.last)
        preview:ask(qalc.for_preview(text, last), function(a: qalc.Answer)
            if g.untracked(function() return line.value end) ~= text then return end
            shown.value = { of = text, text = a.text, ok = a.ok, refused = "" }
            if waiting_enter == text then
                waiting_enter = ""
                submit(text)
            end
        end)
    end)
end

local function set_line(text: string)
    line.value = text
    note.value = ""
    ask_preview(text)
end

local noting: any = nil
local function copy(text: string)
    clipboard:set_text(text)
    note.value = "Copied"
    if noting then noting:stop() end
    noting = g.after(look.NOTE, function()
        noting = nil
        note.value = ""
    end)
end

-- The newest entry, rising from the line to its place.
local rising = g.signal(0)

submit = function(text: string)
    local t = string.match(text, "^%s*(.-)%s*$") or ""
    if t == "" then
        -- Enter on an empty line: the last answer, copied.
        local last = g.untracked(tape.last)
        if last ~= "" then copy(last) end
        return
    end
    local why = qalc.refused(t)
    if why then
        shown.value = { of = text, text = "", ok = false, refused = REASONS[why] or "Not understood" }
        return
    end
    local s = g.untracked(function() return shown.value end)
    if s.of ~= text or (asking ~= nil) then
        -- The preview has not answered this line yet: Enter waits for it.
        waiting_enter = text
        return
    end
    if not s.ok then
        shown.value = { of = text, text = "", ok = false, refused = REASONS["not understood"] }
        return
    end
    -- What the preview understood goes to the one that keeps `ans`.
    main:ask(t, function(a: qalc.Answer)
        if not a.ok then
            shown.value = { of = text, text = "", ok = false, refused = REASONS[a.reason or ""] or "Not understood" }
            return
        end
        local defines = qalc.defines(t)
        if defines then
            main:keep(t)
            preview:keep(t)
            preview:ask(t, function() end)
        end
        tape.forget_cleared()
        local e = tape.add(t, a.text, defines)
        rising.value = e.id
        g.after(0, function() rising.value = 0 end)
        walking = nil
        if g.untracked(function() return line.value end) == text then set_line("") end
    end)
end

-- Up and Down: the tape's sums, newest first, into the line.
local function walk(step: number)
    local list = g.untracked(function() return tape.entries.value end)
    if #list == 0 then return end
    local at = walking
    if at == nil then
        if step > 0 then return end
        at = #list
    else
        at += step
    end
    if at > #list then
        walking = nil
        set_line("")
        return
    end
    at = math.max(1, at)
    walking = at
    set_line(list[at].sum)
end

-- ---- The tape ----------------------------------------------------------------------

local ROW = 40
local tape_width = g.signal(0)
local tape_height = g.signal(0)

-- A matrix's lines on one row.
local function one_line(s: string): string return (string.gsub(s, "\n+", "; ")) end



local function row(item: () -> tape.Entry, _: () -> number): any
    local over = g.signal(false)
    return g.capsule {
        height = ROW,
        direction = "row",
        align = "center",
        justify = "between",
        gap = look.gap,
        padding_x = look.gap,
        radius = look.round(look.radius_well),
        fill = function() return if over.value then look.hovered() else look.CLEAR end,
        rim_top = look.CLEAR,
        rim_bottom = look.CLEAR,
        transition = { fill = "ui_change", offset_y = "rise" },
        offset_y = function() return if rising.value == item().id then ROW else 0 end,
        on_hover = function(on: boolean) over.value = on end,
        -- A right click, or a long press, copies the answer.
        on_click = function(button: number)
            if button == 273 then copy(g.untracked(item).answer) end
        end,
        on_long_press = function()
            copy(g.untracked(item).answer)
            return true
        end,
        -- The sum, as it was typed: a click puts it back in the line.
        g.text {
            role = "button",
            name = "Put the sum back",
            text = function() return item().sum end,
            font = look.expressive,
            size = look.font_name,
            color = look.text_muted,
            max_width = function() return math.max(60, tape_width.value * 0.5) end,
            on_click = function(button: number)
                if button == 272 then set_line(g.untracked(item).sum) end
            end,
        },
        -- The answer: a click adds it to the line.
        g.text {
            role = "button",
            name = "Add the answer to the line",
            text = function() return one_line(item().answer) end,
            font = look.technical,
            size = look.font_answer,
            tabular = true,
            color = look.text,
            ellipsize = "start",
            max_width = function() return math.max(60, tape_width.value * 0.45) end,
            on_click = function(button: number)
                if button == 272 then
                    local l = g.untracked(function() return line.value end)
                    local a = one_line(g.untracked(item).answer)
                    set_line(if l == "" or string.find(l, "%s$") then l .. a else l .. " " .. a)
                end
            end,
        },
    }
end

local tape_view = g.box {
    grow = 1,
    direction = "column",
    justify = "end",
    align = "stretch",
    padding_x = look.margin_edge,
    on_size = function(w: number, h: number)
        tape_width.value = w
        tape_height.value = h
    end,
    g.list {
        height = function() return math.min(#tape.entries.value * ROW, tape_height.value) end,
        items = function() return tape.entries.value end,
        key = function(e: tape.Entry) return e.id end,
        row = row,
        row_height = ROW,
        reveal = function() return #tape.entries.value end,
    },
}

-- ---- The window ------------------------------------------------------------------

local function key(name: string, _: string?, mods: any)
    if mods.logo then return end
    if name == "Up" then walk(-1)
    elseif name == "Down" then walk(1)
    elseif name == "Escape" then
        walking = nil
        set_line("")
    elseif mods.ctrl and name == "l" then
        tape.clear()
    end
end

-- Asked from outside: `put` writes the line, `give` writes it and presses
-- Enter. What the launcher (phase 4) and the tests use.
g.ipc("meristema", {
    put = function(...: string): string
        set_line(table.concat({ ... }, " "))
        return "ok"
    end,
    give = function(...: string): string
        local text = table.concat({ ... }, " ")
        set_line(text)
        submit(text)
        return "ok"
    end,
})

do
    local asked = g.env("MERISTEMA_ASK") or ""
    if asked ~= "" then set_line(asked) end
end

return g.window {
    title = "Meristema",
    app_id = "dev.akusen.meristema",
    width = 420,
    height = 560,
    min = { 300, 240 },
    on_close = function()
        main.stop()
        preview.stop()
        g.quit()
    end,
    g.capsule {
        grow = 1,
        radius = 0,
        fill = look.background,
        rim_top = look.CLEAR,
        rim_bottom = look.CLEAR,
        direction = "column",
        align = "stretch",
        padding_y = look.margin_edge,
        catch = true,
        on_key = key,
        tape_view,
        -- Where the tape ends and the line begins.
        g.capsule {
            height = look.thread,
            radius = 0,
            fill = look.line,
            rim_top = look.CLEAR,
            rim_bottom = look.CLEAR,
            present = function() return #tape.entries.value > 0 end,
        },
        g.box {
            direction = "column",
            align = "stretch",
            padding_x = function() return look.margin_edge + look.gap end,
            padding_y = look.gap,
            gap = 4,
            g.field {
                id = "line",
                size = look.font_line,
                font = look.expressive,
                color = look.text,
                caret_color = look.primary,
                selection_color = look.chosen,
                focused = true,
                text = function() return line.value end,
                on_change = function(text: string)
                    walking = nil
                    set_line(text)
                end,
                on_submit = function(text: string) submit(text) end,
            },
            -- The answer as it is typed; why not, once Enter asked; a note.
            g.box {
                direction = "row",
                justify = "end",
                height = function() return look.font_preview * 1.4 end,
                g.text {
                    text = function()
                        if note.value ~= "" then return note.value end
                        local s = shown.value
                        if s.of ~= line.value then return "" end
                        if s.refused ~= "" then return s.refused end
                        return if s.ok then one_line(s.text) else ""
                    end,
                    font = look.technical,
                    size = look.font_preview,
                    tabular = true,
                    ellipsize = "start",
                    max_width = function() return math.max(60, tape_width.value - look.gap * 2) end,
                    color = function()
                        local s = shown.value
                        if note.value == "" and s.refused ~= "" and s.of == line.value then return look.alert() end
                        return look.text_faint()
                    end,
                },
            },
        },
    },
}
