# Meristema — plan

Status: planned 2026-12-22, with Akusen's four choices (§8). Phases 0
(repo), 1 (engine), 2 (window), 3 (keypad, settings, the entry's menu) 4 (one
window, Bioma's launcher: Bioma 8c51564) and 5 (glyph, AUR package) built the same day;
1.0.0 released 2026-12-22.

## 1. What it is

The calculator of the Bioma suite, written in Luau on Genoma and opened as a
`g.window` (`app_id = "dev.akusen.meristema"`). Named for the tissue a plant
grows from, where cells divide and multiply. Launchers find it as
*Calculator* (GenericName and Keywords, as every suite app).

It is a tape and a line: what was worked out above, what is being typed
below, and the answer to it as it is typed. Arithmetic, units, currencies,
functions, variables, bases, equations: everything `qalc` (libqalculate)
understands, which the Bioma launcher already uses for its sums.

Principles carried over from Bioma, where they make sense in an app:

- **At rest the interface does not speak.** An empty Meristema is an empty
  line with its caret. The tape holds only what the person worked out; no
  keypad, no labels, no hint text once the first sum is done.
- **Movement means something.** A sum given with Enter rises from the line
  into the tape (it grows from its origin); the answer under the line
  follows what is typed. Nothing moves on a fixed beat.
- **Expanded forms grow from their origin.** The keypad buds from its button;
  settings from the round logo button.
- **Nothing is lost by accident.** The tape is kept across restarts; clearing
  it says so and can be undone until the next sum.

Looks: the rules of every Genoma app (no title bar, opaque ground, Bioma's
fonts, glyphs and RADIUS through the shared look file, controls behind
buttons as floating cells, settings from the round logo button
bottom-right). Floating cells cast `--shadow-float`.

## 2. Scope

**v1**

- **The line**: a `g.field`. While typing, the answer appears under it,
  faint, once qalc has it (nothing while the sum is still unfinished, as the
  launcher's trailing-operator rule). Enter gives it: the sum and its answer
  go into the tape and the line empties. Nothing that qalc did not
  understand goes into the tape: Enter leaves the line as it is, and under
  it, where the answer would be, qalc's reason in the alert colour.
- **The tape**: newest at the bottom, next to the line. Each entry is the sum
  as typed (expressive font: it is what the person wrote) and its answer
  (technical font, larger: what the machine worked out). Clicking an entry's
  answer adds it at the line's end (a field's caret is not reachable from
  Luau); clicking the sum puts the sum back in the line.
  Up/Down walk the tape into the line. A right click or long press copies
  the answer; removing one entry waits for phase 3's menu.
- **`ans` and variables**: `ans` is the last answer, `x := 7` defines `x` for
  what follows, `f(x) := x^2` a function; all of qalc's syntax holds.
- **Units and currencies**: `5 ft to cm`, `10 EUR to USD`, `100 km/h in m/s`.
  Exchange rates refreshed once a day, as the launcher does (same file).
- **Decimals** from `LC_NUMERIC`: a comma for an Italian locale, a point for
  an English one. A point typed where the locale has a comma is read as the
  decimal point too when it cannot be anything else (qalc's own rule).
- **Copy**: Ctrl+C with nothing selected copies the last answer, as it
  would be typed (the unit or currency stays).
- **Keypad** for touch (HDMI-A-1 is a touchscreen): a floating cell from a
  button bottom-left. Digits, the four operations, parentheses, power,
  root, π, `ans`, `to`, backspace, Enter. It comes and goes; the line keeps
  the keyboard.
- **Settings** (round logo button, bottom right): angles in degrees or
  radians, how many decimals at most (auto, 2, 4, 8, 12), keep the tape
  across restarts (on), clear the tape.
- **One window**: `meristema "expr"` with a window open sends the sum there
  (IPC socket `meristema`, as Fitocromo's), raised.
- **From Bioma's launcher**: Enter on a calculated row still copies; a
  second key (Shift+Enter) and the row's action open Meristema with that
  sum already in the tape, to go on from there.

**Later, or maybe**

- Plotting a function (`plot(x^2)`), in a cell over the tape.
- A programmer's view (bits of a number, base switches on the answer).
- Exporting the tape as text.

## 3. What Genoma already gives

- `g.process` with `p:write` and `on_line`: a program kept alive and fed
  line by line (io.rs). No Genoma change is needed for the engine.
- `g.field` (a line to type into, with `on_change` / `on_submit`), the
  scroll and list nodes the apps already use, `clipboard:set_text`.
- `g.ipc` for one window, `g.file` for the tape and the settings,
  `@genoma/kit` for the theme the suite follows.

## 4. The engine (core/qalc.luau)

One `qalc -t -s "color 0"` per window, in interactive mode over a pipe.
Checked by hand 2026-12-22 (qalc 5.13.1):

- Each line written is echoed as `> line`, then its answer indented by two
  spaces, then an empty line. A matrix answer spans several lines.
- A comment line (`#…`) is echoed and answers nothing. So after each sum
  Meristema writes `#MERISTEMA`, and the answer is everything between the
  sum's echo and the echo `> #MERISTEMA`. No timing guesses.
- `ans` and `x := 7` hold from one line to the next.
- Something qalc does not understand still gets an answer (`foo bar` →
  `1 femtobar·B²`, `1/0` → `1 / 0`). The launcher's `valid()` rules apply:
  the answer equal to the sum, or a function left standing, is no answer.
  Words that are no unit, variable or function: qalc says so on stderr in
  interactive mode; those warnings travel with the answer and are shown
  under the line.
- `-m 2000`: a calculation that runs away stops after two seconds.
- **Previews never change state.** A second qalc answers the line as it is
  typed. It receives every definition the first one does (`:=` lines), so
  it knows the same names, and `ans` in a preview is replaced by the last
  answer, in parentheses, before it is sent. A preview newer than the
  answer it waits for makes the older one be dropped when it arrives.
- **Its own settings file**: `XDG_CONFIG_HOME` pointed at
  `~/.config/meristema` so qalc's cfg (written at every exit) is not the
  launcher's or the person's own qalc's. Definitions and rates stay in
  qalc's data folder, shared with qalculate-gtk: a variable made there
  works here too.
- **Decimals**: qalc already follows `LC_NUMERIC`. The window's tests run
  with both locales. With a comma for decimals, `[1,2;3,4]` is two numbers
  (1.2 and 3.4): qalc's own rule, kept; a matrix is written `[1 2; 3 4]`.
- A qalc that dies is started again, and the definitions in the tape are
  replayed into it.

Verified headless before any interface: a script that feeds the engine a
list of sums (plain, `ans`, variables, matrix, units, rates, nonsense,
division by zero, a runaway) and compares answers, under `it_IT` and
`en_US`.

## 5. Interface

```
┌──────────────────────────────────────────┐
│                                          │
│            12 × 7                    84  │  tape: sum left (expressive),
│            ans / 4                   21  │  answer right (technical)
│            5 ft to cm          152,4 cm  │
│                                          │
│  ────────────────────────────────────    │  thread
│  10 EUR to USD█                          │  the line
│                                10,71 $   │  answer as typed, faint
│ (⌨)                                (◉)   │  keypad, settings
└──────────────────────────────────────────┘
```

- Window 420 × 440 by default (with the keypad under it, both fit a 1080 screen), min 360 × 280. Opaque ground, the tape
  scrolls; the newest entry sits just over the line.
- The line in the expressive font at 20, the preview answer in the
  technical font at 15, faint, right-aligned under it. On Enter the preview
  becomes the tape's last answer: the same text moves up to its place,
  solid.
- Keypad and settings buttons are round, 40, in a row of their own under
  the line, in the window's corners, so the line's text starts where the
  tape's sums do (Akusen, 2026-12-22); they come only with the pointer or a
  touch, their room kept. The settings open above the line. The keypad is
  a piece of the window, at its foot under a thread, that stays open until
  it is closed, across uses and restarts (config `keypad`). A floating
  window grows down by it (Genoma's `extend`), as far as its screen has
  room, and gives it back; a tiled one, or any on Hyprland, keeps its size
  and the tape gives way. (A popup under the window at first: on a tiled
  one it had nowhere to go. Akusen, 2026-12-22.)

## 6. Memory and speed

Two qalc processes, 32 MB each resident (measured 2026-12-22, after a
currency conversion loaded the rates). They
are started with the window and end with it; nothing runs without a
window. A preview is asked 60 ms after the last key (timing set), never per
frame.

## 7. Phases

0. **Repo**: README, LICENSE, `.desktop` (GenericName Calculator,
   Keywords calculator;calc;math;units;currency;convert;qalculate;),
   launcher script, `install.sh --here`, `ui/look.luau` and
   `ui/controls.luau` from Fitocromo.
1. **Engine**: `core/qalc.luau` (§4), headless test script, both locales.
2. **Window**: line, preview, tape, copy, keys, tape kept in
   `XDG_STATE_HOME/meristema/tape.json` (last 500 entries).
3. **Keypad and settings** cells.
4. **One window and Bioma's launcher** (IPC `ask`, Shift+Enter in the
   launcher, the row's action).
5. **Glyph** chosen with Akusen; icon, README, packaging (AUR
   `meristema`, depends `genoma`, `libqalculate`).

## 8. Decisions (2026-12-22, Akusen)

1. **Form**: tape above, line below with the answer as typed; keypad
   behind a button as a floating cell.
2. **Engine**: a qalc kept alive per window over a pipe; libqalculate in
   Genoma stays a P3 of Genoma's.
3. **Decimals**: from `LC_NUMERIC` (his is Italian: a comma, though his
   language is English).
4. **Bioma's launcher**: Enter copies as today; Shift+Enter or the row's
   action opens Meristema with the sum in the tape.
5. **Glyph** (phase 5): a cell dividing, a ÷ inside it — the meristem's
   division and the calculator's — on a teal tile (the suite's free colour:
   Rizoma green, Floema amber, Fitocromo red).

## 9. Open

Nothing.
