--!strict
-- What opens in the window: the keypad at its foot, from its button bottom
-- left; the settings over the tape, from the round logo button bottom
-- right; an entry's menu under the entry. Each grows from where it is asked
-- (its height from 0, never a scale) and casts the floating shadow
-- (tokens.css --shadow-float: 0 24px 52px).
local g = require("@genoma")
local look = require("ui/look")
local ui = require("ui/controls")
local config = require("core/config")
local tape = require("core/tape")
local decimal = require("core/decimal")

local M = {}

-- "settings", "entry" or "" (the keypad is apart: it stays).
M.open = g.signal("")
-- The entry the menu is about, and where it was asked.
M.entry = g.signal(nil :: tape.Entry?)
M.at = g.signal({ x = 0, y = 0 })

-- Grown to size: set a frame after a cell opens, cleared as it closes,
-- the cell leaving once its close has run.
local grown = g.signal("")
local leaving: any = nil

function M.show(which: string)
    if leaving then
        leaving:stop()
        leaving = nil
    end
    M.open.value = which
    grown.value = ""
    g.after(0, function()
        if g.untracked(function() return M.open.value end) == which then grown.value = which end
    end)
end
function M.close()
    local was = g.untracked(function() return M.open.value end)
    if was == "" then return end
    grown.value = ""
    if leaving then leaving:stop() end
    leaving = g.after(look.CLOSE, function()
        leaving = nil
        if g.untracked(function() return M.open.value end) == was then M.open.value = "" end
    end)
end
function M.toggle(which: string)
    if g.untracked(function() return grown.value end) == which then M.close() else M.show(which) end
end

local function shadow(): string return if look.is_dark() then "#00000099" else "#0000004d" end

-- A floating cell's glass, grown to `full()` tall while `which` is open.
local function cell(which: string, full: () -> number, props: { [any]: any }): any
    local node: { [any]: any } = {
        id = which .. "-cell",
        overlay = true,
        present = function() return M.open.value == which end,
        height = function() return if grown.value == which then full() else 0 end,
        opacity = function() return if grown.value == which then 1 else 0 end,
        transition = { height = "cell_open", opacity = "cell_open" },
        clip = true,
        direction = "column",
        align = "stretch",
        radius = look.round(look.radius_panel),
        fill = look.glass_over,
        rim_top = look.rim,
        rim_bottom = look.line,
        backdrop_blur = look.glass_blur,
        shadow = shadow,
        shadow_y = 24,
        shadow_blur = 52,
    }
    for k, v in props do node[k] = v end
    return g.capsule(node)
end

-- ---- The keypad ----------------------------------------------------------------
--
-- A piece of the window, at its foot (Akusen, 2026-12-22; a popup under it
-- at first, which a tiled window had no room for). A floating window grows
-- down by as much as the keypad takes and gives it back; a tiled one keeps
-- its size, the tape giving way. It stays open until it is closed again,
-- across uses and restarts (config "keypad").

local KEY_H, KEY_MIN, KEY_GAP = 44, 26, 6
-- Over the line that parts it from the window's buttons, and under it.
local KEY_PAD = look.margin_edge
local KEYS = {
    { "(", ")", "^", "√", "⌫" },
    { "7", "8", "9", "÷", "π" },
    { "4", "5", "6", "×", "ans" },
    { "1", "2", "3", "−", "to" },
    { "0", "decimal", "%", "+", "↵" },
}
-- What a key types, where it is not its label.
local TYPES = { ["√"] = "sqrt(", ["÷"] = "/", ["×"] = "*", ["−"] = "-", ["π"] = "pi", ["to"] = " to " }
local AROUND = KEY_GAP * 4 + KEY_PAD * 2 + 1
M.KEYPAD_H = KEY_H * 5 + AROUND

-- How far out it is, 0 to 1: the keypad's height and the window's follow
-- the same number, so what is over it does not move while they grow.
local out = g.animated(0)
local keypad_on = g.signal(false)
-- How much of it the window grows by, as it opened; the rest the tape gives.
local grows = g.signal(0)

-- `room`: how much taller the window may become (0 where its size is the
-- compositor's).
local function keypad_show(room: number)
    grows.value = math.clamp(math.floor(room), 0, M.KEYPAD_H)
    keypad_on.value = true
    out:set(1, "cell_open")
end
local function keypad_hide()
    keypad_on.value = false
    out:set(0, "cell_close")
end
function M.toggle_keypad(room: number)
    local on = not g.untracked(function() return keypad_on.value end)
    config.set("keypad", on)
    if on then keypad_show(room) else keypad_hide() end
end
-- Open as Meristema starts, if it was left open.
function M.keypad_start(room: number)
    if g.untracked(function() return config.get("keypad") and not keypad_on.value end) then keypad_show(room) end
end
-- What the window adds to its size for it.
function M.keypad_extends(): number return math.floor(out.value * grows.value + 0.5) end
-- How much of the window it takes.
local keypad_full: () -> number = function() return M.KEYPAD_H end
function M.keypad_height(): number return math.floor(out.value * keypad_full() + 0.5) end

-- `t`: type(text), back(), enter(), tall() (a key's height).
local function key(label: string, t: { [string]: any }): any
    local over = g.signal(false)
    local function shown(): string return if label == "decimal" then decimal.mark.value else label end
    local function lit(): boolean return label == "↵" end
    return g.capsule {
        id = "key-" .. label,
        role = "button",
        name = if label == "decimal" then "Decimal point" elseif label == "⌫" then "Delete" elseif label == "↵" then "Enter" else label,
        -- Five to a row, all alike, across the window's width.
        -- (Their share of it, not a width worked out from it: that held the
        -- window's content as wide as it had been, once it was narrower.)
        width = 1,
        grow = 1,
        height = function() return t.tall() end,
        align = "center",
        justify = "center",
        radius = look.in_corner(KEY_PAD),
        fill = function()
            if lit() then return if over.value then look.primary_top() else look.primary() end
            return if over.value then look.cell() else look.hovered()
        end,
        rim_top = look.CLEAR,
        rim_bottom = look.CLEAR,
        transition = { fill = "ui_change" },
        on_hover = function(on: boolean) over.value = on end,
        on_press = function() end,
        on_click = function(button: number)
            if button ~= 272 then return end
            if label == "⌫" then t.back()
            elseif label == "↵" then t.enter()
            elseif label == "decimal" then t.type(g.untracked(function() return decimal.mark.value end))
            else t.type(TYPES[label] or label) end
        end,
        g.text {
            text = shown,
            -- A word ("ans", "to") in the machine's voice; a figure or a
            -- sign as the line writes it.
            font = function() return if label == "ans" or label == "to" then look.technical() else look.expressive() end,
            size = function() return if label == "ans" or label == "to" then look.font_action else look.font_line end,
            color = function() return if lit() then look.background() else look.text() end,
        },
    }
end

-- `t`: type(text), back(), enter(), awake(), on_hold(inside), most() (what the window can give it, the tape gone), room()
-- (how much taller the window may become). Gives the keypad and its button.
function M.keypad(t: { [string]: any }): (any, any)
    -- In a window too short for it (a tile), its keys are shorter.
    local function tall(): number
        if grows.value > 0 then return KEY_H end
        return math.clamp(math.floor((t.most() - AROUND) / 5), KEY_MIN, KEY_H)
    end
    t.tall = tall
    keypad_full = function() return tall() * 5 + AROUND end
    local rows: { [any]: any } = {
        direction = "column",
        align = "stretch",
        padding_x = KEY_PAD,
        gap = KEY_GAP,
    }
    for _, labels in KEYS do
        local keys: { [any]: any } = { direction = "row", gap = KEY_GAP }
        for _, label in labels do table.insert(keys, key(label, t)) end
        table.insert(rows, g.box(keys))
    end
    local pad = g.box {
        id = "keypad-keys",
        height = M.keypad_height,
        present = function() return out.value > 0 end,
        clip = true,
        direction = "column",
        align = "stretch",
        justify = "start",
        g.box { height = KEY_PAD },
        g.capsule {
            height = look.thread,
            radius = 0,
            fill = look.line,
            rim_top = look.CLEAR,
            rim_bottom = look.CLEAR,
        },
        g.box { height = KEY_PAD },
        g.box(rows),
    }
    local button = ui.round {
        id = "keypad",
        name = "Keypad",
        glyph = "keypad",
        lit = function() return keypad_on.value end,
        on_click = function() M.toggle_keypad(t.room()) end,
        props = {
            backdrop_blur = look.glass_blur,
            opacity = function() return if t.awake() or keypad_on.value then 1 else 0 end,
            transition = { opacity = "ui_change" },
            on_hover = function(inside: boolean) t.on_hold(inside) end,
        },
    }
    return pad, button
end

-- ---- The settings -----------------------------------------------------------------

local SETTINGS_W, LABEL_W = 360, 100

local function setting(name: string, control: any): any
    return g.box {
        direction = "row",
        align = "center",
        gap = 12,
        height = 32,
        g.box { width = LABEL_W, ui.label(name) },
        control,
    }
end

-- `t`: awake(), on_hold(inside), on_change() (an engine setting moved),
-- bottom() (where the cell stands: above the line).
function M.settings(t: { [string]: any }): (any, any)
    local tall = g.signal(0)
    local decimals: { { [string]: any } } = {}
    for _, d in config.DECIMALS do table.insert(decimals, { key = d, label = if d < 0 then "Auto" else tostring(d) }) end
    local the_cell = cell("settings", function() return tall.value end, {
        right = look.margin_edge,
        bottom = function() return t.bottom() end,
        width = SETTINGS_W,
        g.box {
            direction = "column",
            align = "stretch",
            gap = 6,
            padding = 14,
            on_size = function(_: number, h: number) tall.value = h end,
            on_hover = function(inside: boolean) t.on_hold(inside) end,
            setting("Angles", ui.segmented {
                id = "angles",
                options = { { key = "deg", label = "Degrees" }, { key = "rad", label = "Radians" } },
                current = function() return config.get("angle") end,
                on_choose = function(k: string)
                    config.set("angle", k)
                    t.on_change()
                end,
            }),
            setting("Decimals", ui.segmented {
                id = "decimals",
                options = decimals,
                current = function() return config.get("decimals") end,
                on_choose = function(d: number)
                    config.set("decimals", d)
                    t.on_change()
                end,
            }),
            setting("Keep the tape", ui.switch {
                id = "switch-keep",
                name = "The tape is kept when Meristema closes",
                on = function() return config.get("keep") end,
                on_toggle = function(on: boolean)
                    config.set("keep", on)
                    tape.set_keep(on)
                end,
            }),
            setting("Tape", ui.action {
                id = "clear-tape",
                name = "Clear the tape, or put it back",
                label = function() return if tape.can_restore.value then "Put it back" else "Clear" end,
                disabled = function() return #tape.entries.value == 0 and not tape.can_restore.value end,
                on_click = function()
                    if not tape.restore() then tape.clear() end
                end,
            }),
        },
    })
    local button = ui.round {
        id = "settings",
        name = "Meristema",
        glyph = "meristema",
        glyph_size = 20,
        lit = function() return M.open.value == "settings" end,
        on_click = function() M.toggle("settings") end,
        props = {
            backdrop_blur = look.glass_blur,
            opacity = function() return if t.awake() or M.open.value == "settings" then 1 else 0 end,
            transition = { opacity = "ui_change" },
            on_hover = function(inside: boolean) t.on_hold(inside) end,
        },
    }
    return the_cell, button
end

-- ---- An entry's menu ---------------------------------------------------------------

local MENU_W = 200

local function item(label: string, act: () -> (), danger: boolean?): any
    local over = g.signal(false)
    return g.capsule {
        id = "entry-" .. string.lower((string.gsub(label, "%s+", "-"))),
        role = "button",
        name = label,
        height = look.row_height,
        direction = "row",
        align = "center",
        justify = "start",
        padding_x = 12,
        radius = look.round(look.row_height / 2),
        fill = function() return if over.value then look.hovered() else look.CLEAR end,
        rim_top = look.CLEAR,
        rim_bottom = look.CLEAR,
        transition = { fill = "ui_change" },
        on_hover = function(on: boolean) over.value = on end,
        on_press = function() end,
        on_click = function(button: number)
            if button == 272 then act() end
        end,
        g.text {
            text = label,
            color = function() return if danger then look.alert() else look.text() end,
            font = look.expressive,
            size = look.font_menu,
        },
    }
end

-- `t`: area() { w, h }, copy(text).
function M.entry_menu(t: { [string]: any }): any
    local tall = g.signal(0)
    local function entry(): tape.Entry? return g.untracked(function() return M.entry.value end) end
    return cell("entry", function() return tall.value end, {
        attach = "corner",
        offset_x = function() return math.clamp(M.at.value.x, 8, math.max(8, t.area().w - MENU_W - 8)) end,
        offset_y = function() return math.clamp(M.at.value.y, 8, math.max(8, t.area().h - tall.value - 8)) end,
        width = MENU_W,
        g.box {
            direction = "column",
            align = "stretch",
            gap = 2,
            padding = 8,
            on_size = function(_: number, h: number) tall.value = h end,
            item("Copy the answer", function()
                local e = entry()
                M.close()
                if e then t.copy(e.answer) end
            end),
            item("Copy the sum", function()
                local e = entry()
                M.close()
                if e then t.copy(e.sum) end
            end),
            item("Remove", function()
                local e = entry()
                M.close()
                if e then tape.remove(e.id) end
            end, true),
        },
    })
end

function M.show_entry(e: tape.Entry, x: number, y: number)
    M.entry.value = e
    M.at.value = { x = x, y = y }
    M.show("entry")
end

return M
