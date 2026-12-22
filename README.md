# Meristema

A calculator for Linux, built on [Genoma](https://github.com/AkusenArcade/Genoma) and part of the
[Bioma](https://github.com/AkusenArcade/Bioma) ecosystem.

The meristem is the tissue a plant grows from, where cells divide and
multiply. Bioma, Genoma, Rizoma, Floema, Fitocromo, Meristema.

A tape and a line: what you worked out above, what you are typing below,
and its answer as you type it. Arithmetic, units, currencies, functions,
variables, equations: everything [qalc](https://qalculate.github.io/)
understands. Decimals are written as your system writes them (`LC_NUMERIC`).

On Arch, from the AUR:

```
paru -S meristema     # or yay
```

Or for this user, from a clone:

```
./install.sh --here   # ~/.local: meristema and its desktop entry, running from this checkout
meristema ["sum"]     # the sum goes on the tape; with a window open, there
```

In Bioma's launcher, Shift+Enter on a sum opens it here, to go on from.

Needs `genoma` and `libqalculate` (its `qalc`).

## Use

| | |
|---|---|
| Enter | the sum goes into the tape |
| Enter on an empty line | copies the last answer |
| Up / Down | the tape's sums back into the line |
| Ctrl+L | empties the tape |
| Click a sum | puts it back in the line |
| Click an answer | adds it to the line |
| Right click, long press | the entry's menu: copy the answer or the sum, remove it |
| Escape | closes what is open, then empties the line |

`ans` is the last answer; `x := 7` and `f(x) := x^2` define names for what
follows, kept across restarts with the tape (`~/.local/state/meristema`).
A line starting with `to` converts the last answer (`to cm`).

With the pointer (or a touch) two buttons come under the line: the keypad,
for a touchscreen, bottom left, which opens at the window's foot and stays
open until it is closed (a floating window grows by it, a tiled one, or any
on Hyprland, gives it the tape's room); the settings, bottom right: angles in
degrees or radians, how many decimals an answer shows, whether the tape is
kept, and clearing it (put back until the next sum).
