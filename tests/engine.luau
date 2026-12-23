--!strict
-- The engine without a window (docs/plan.md §4): a list of sums asked of
-- the two qalc, the answers compared, the result written to MERISTEMA_TEST_OUT.
--
--   tests/engine.sh            (both locales)
local g = require("@genoma")
local qalc = require("core/qalc")
local decimal = require("core/decimal")

local comma = (g.env("MERISTEMA_TEST_COMMA") or "") == "1"
local function d(s: string): string return if comma then (string.gsub(s, "%.", ",")) else s end

local out: { string } = {}
local failed = 0
local function check(what: string, got: any, want: any)
    local ok = got == want
    if not ok then failed += 1 end
    table.insert(out, `{if ok then "ok  " else "FAIL"} {what}: got {tostring(got)}, want {tostring(want)}`)
end

-- Pure helpers.
check("refuses quit", qalc.refused("quit"), "command")
check("refuses help", qalc.refused("  Help me"), "command")
check("refuses set", qalc.refused("set angle 1"), "command")
check("refuses slash", qalc.refused("/save"), "command")
check("factor() is a sum", qalc.refused("factor(12)"), nil)
check("unfinished", qalc.refused("5 +"), "unfinished")
check("empty", qalc.refused("   "), "empty")
check("plain", qalc.refused("2+2"), nil)
check("preview ans", qalc.for_preview("ans*2 + answer", "21"), "(21)*2 + answer")
check("preview to", qalc.for_preview("to cm", "5 ft"), "(5 ft) to cm")
check("defines", qalc.defines("f(x) := x^2"), true)

check("preview of an equation", qalc.for_preview("ans*2", "x = 9 or x = −9"), "ans*2")
for typed, read in {
    ["(3+5)*12.5"] = "(3+5)*12,5", ["12,5"] = "12,5", [".5+1"] = ",5+1", ["3.142"] = "3,142", ["1.5e3"] = "1,5e3",
    ["1.234,5"] = "1234,5", ["1,234.5"] = "1234,5", ["1.234.567,89"] = "1234567,89", ["1.234.567"] = "1234567",
    ["24.12.2026"] = "24.12.2026", ["0x1F.8"] = "0x1F.8", ["max(1.5;2)"] = "max(1,5;2)", ["x2.5"] = "x2.5", ["2.5kg to g"] = "2,5kg to g",
} do
    check(`comma reads {typed}`, decimal.read(typed, ","), read)
    check(`point keeps {typed}`, decimal.read(typed, "."), typed)
end

local main = qalc.start("main")
local preview = qalc.start("preview")

local cases: { { line: string, want: string?, ok: boolean, engine: any } } = {
    { line = "2+3", want = "5", ok = true, engine = main },
    { line = "ans*10", want = "50", ok = true, engine = main },
    { line = "x := 7", want = "7", ok = true, engine = main },
    { line = "x^2", want = "49", ok = true, engine = main },
    { line = "sqrt(2)", want = d("1.414213562"), ok = true, engine = main },
    { line = "5 ft to cm", want = d("152.4") .. " cm", ok = true, engine = main },
    { line = "(3 + 5) * 12.5", want = "100", ok = true, engine = main },
    { line = "price := 18.50", want = d("18.5"), ok = true, engine = main },
    { line = "price * 2", want = "37", ok = true, engine = main },
    { line = d("0.5") .. " + 0.25", want = d("0.75"), ok = true, engine = main },
    { line = "y^2 = 81", want = "y = 9 or y = −9", ok = true, engine = main },
    { line = "[1,2;3,4]", want = nil, ok = true, engine = main },
    { line = "1/0", want = nil, ok = false, engine = main },
    { line = "12", want = "12", ok = true, engine = main },
    { line = "sqrt(", want = nil, ok = false, engine = main },
    { line = "factorial(100000000)", want = nil, ok = false, engine = main },
    { line = "6*7", want = "42", ok = true, engine = main },
    { line = "quit", want = "", ok = false, engine = main },
    { line = "10 EUR to USD", want = nil, ok = true, engine = main },
    { line = "ans", want = "42", ok = true, engine = preview },
}
-- The preview asked with `ans` written out as the main's last answer.
cases[#cases].line = qalc.for_preview("ans", "42")

local started = os.clock()
local i = 0
local function next_case()
    i += 1
    local c = cases[i]
    if not c then
        table.insert(out, `{failed} failed`)
        g.file({ path = g.env("MERISTEMA_TEST_OUT") or "/dev/null", watch = false }):write(table.concat(out, "\n") .. "\n")
        main.stop()
        preview.stop()
        return
    end
    local asked = os.clock()
    c.engine:ask(c.line, function(a: qalc.Answer)
        local shown = string.gsub(a.text, "\n", " | ")
        check(`{c.line} ok`, a.ok, c.ok)
        if c.want ~= nil then check(`{c.line} =`, a.text, c.want) end
        table.insert(out, `     {c.line} -> [{shown}] {a.reason or ""} ({math.floor((os.clock() - asked) * 1000)} ms cpu)`)
        next_case()
    end)
end
next_case()
local _ = started

return g.window {
    title = "engine test",
    app_id = "dev.akusen.meristema.test",
    width = 200,
    height = 100,
    g.box { grow = 1 },
}
