--!strict
-- What opens from the window: the keypad under it, from its button bottom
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
-- A piece of the window under it (Akusen, 2026-12-22): a popup anchored
-- below the window, as wide as it, that grows down from its edge and stays
-- open until it is closed again, across uses and restarts (config "keypad").

local KEY_H, KEY_GAP, KEY_PAD = 44, 6, 10
local KEYS = {
    { "(", ")", "^", "√", "⌫" },
    { "7", "8", "9", "÷", "π" },
    { "4", "5", "6", "×", "ans" },
    { "1", "2", "3", "−", "to" },
    { "0", "decimal", "%", "+", "↵" },
}
-- What a key types, where it is not its label.
local TYPES = { ["√"] = "sqrt(", ["÷"] = "/", ["×"] = "*", ["−"] = "-", ["π"] = "pi", ["to"] = " to " }
M.KEYPAD_H = KEY_H * 5 + KEY_GAP * 4 + KEY_PAD * 2
-- The keypad's distance from the window, and the room its popup keeps
-- round it for its shadow: shorter than the floating one (0 24px 52px),
-- whose room below would push the keypad back over the line on a 1080
-- screen (the compositor slides a popup that does not fit; Akusen,
-- 2026-12-22). The window's own floating shadow is the compositor's.
local KEYPAD_GAP = look.margin_edge
local SHADOW_Y, SHADOW_BLUR = 8, 20
local PAD_X, PAD_TOP, PAD_BOTTOM = SHADOW_BLUR, SHADOW_BLUR - SHADOW_Y, SHADOW_BLUR + SHADOW_Y

-- Shown (the popup there) and grown (its keys out): apart, so it opens
-- from the window's edge and goes back into it before it leaves.
local keypad_there = g.signal(false)
local keypad_grown = g.signal(false)
local keypad_leaving: any = nil
local dismissed_once = false
local function keypad_show()
    if keypad_leaving then
        keypad_leaving:stop()
        keypad_leaving = nil
    end
    keypad_there.value = true
    g.after(0, function() keypad_grown.value = true end)
end
local function keypad_hide()
    keypad_grown.value = false
    if keypad_leaving then keypad_leaving:stop() end
    keypad_leaving = g.after(look.CLOSE, function()
        keypad_leaving = nil
        keypad_there.value = false
    end)
end
function M.keypad_open(): boolean return config.get("keypad") end
-- From what is seen: shown, it closes; not shown (closed, or taken away
-- by the compositor while it was meant open), it opens.
function M.toggle_keypad()
    local on = not g.untracked(function() return keypad_grown.value end)
    config.set("keypad", on)
    if on then keypad_show() else keypad_hide() end
end
-- Open as Meristema starts, if it was left open: once the window is laid
-- out at its size (a popup asked before its window is mapped is lost, the
-- button lit over nothing: Akusen, 2026-12-22).
local started = false
function M.keypad_start()
    if started then return end
    started = true
    if g.untracked(M.keypad_open) then g.after(0.1, keypad_show) end
end
-- Back after the compositor took it away (the window hidden and shown).
function M.keypad_wake()
    if config.get("keypad") and not g.untracked(function() return keypad_there.value end) then keypad_show() end
end

-- `t`: type(text), back(), enter(), width() (the window's).
local function key(label: string, t: { [string]: any }): any
    local over = g.signal(false)
    local function shown(): string return if label == "decimal" then decimal.mark.value else label end
    local function lit(): boolean return label == "↵" end
    return g.capsule {
        id = "key-" .. label,
        role = "button",
        name = if label == "decimal" then "Decimal point" elseif label == "⌫" then "Delete" elseif label == "↵" then "Enter" else label,
        -- Five to a row, all alike, across the window's width.
        width = function() return math.max(KEY_H, (t.width() - KEY_PAD * 2 - KEY_GAP * 4) / 5) end,
        height = KEY_H,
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

-- `t`: type(text), back(), enter(), awake(), on_hold(inside), width() (the
-- window's), anchor (the id of the node the window is). Gives the popup and
-- its button.
function M.keypad(t: { [string]: any }): (any, any)
    local rows: { any } = {}
    for _, labels in KEYS do
        local keys: { [any]: any } = { direction = "row", gap = KEY_GAP }
        for _, label in labels do table.insert(keys, key(label, t)) end
        table.insert(rows, g.box(keys))
    end
    local pad: { [any]: any } = {
        height = function() return if keypad_grown.value then M.KEYPAD_H else 0 end,
        opacity = function() return if keypad_grown.value then 1 else 0 end,
        transition = { height = "cell_open", opacity = "cell_open" },
        width = function() return t.width() end,
        clip = true,
        direction = "column",
        align = "stretch",
        justify = "end",
        padding = KEY_PAD,
        gap = KEY_GAP,
        -- The window's own corners and ground: a piece of it.
        radius = look.in_corner(0),
        fill = look.background,
        rim_top = look.rim,
        rim_bottom = look.line,
        shadow = shadow,
        shadow_y = SHADOW_Y,
        shadow_blur = SHADOW_BLUR,
    }
    for _, r in rows do table.insert(pad, r) end
    local popup = g.popup {
        anchor = t.anchor,
        side = "bottom",
        align = "center",
        gap = 0,
        grab = false,
        offset = { x = 0, y = KEYPAD_GAP - PAD_TOP },
        present = function() return keypad_there.value end,
        -- Taken away by the compositor while meant open: asked again a
        -- moment later, once (a compositor that closes it as its window
        -- settles); after that, at the next touch of the window.
        on_dismiss = function()
            keypad_grown.value = false
            keypad_there.value = false
            if config.get("keypad") and not dismissed_once then
                dismissed_once = true
                g.after(0.3, M.keypad_wake)
            end
        end,
        g.box {
            width = function() return t.width() + PAD_X * 2 end,
            height = M.KEYPAD_H + PAD_TOP + PAD_BOTTOM,
            padding_x = PAD_X,
            direction = "column",
            align = "start",
            g.box { height = PAD_TOP },
            g.capsule(pad),
        },
    }
    local button = ui.round {
        id = "keypad",
        name = "Keypad",
        glyph = "keypad",
        lit = function() return keypad_grown.value end,
        on_click = function() M.toggle_keypad() end,
        props = {
            backdrop_blur = look.glass_blur,
            opacity = function() return if t.awake() or keypad_grown.value then 1 else 0 end,
            transition = { opacity = "ui_change" },
            on_hover = function(inside: boolean) t.on_hold(inside) end,
        },
    }
    return popup, button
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
