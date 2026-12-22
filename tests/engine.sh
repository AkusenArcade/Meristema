#!/usr/bin/env bash
# The engine's test (tests/engine.luau), offscreen, with a point and with a
# comma for decimals. GENOMA names the genoma to run it with.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
run="${GENOMA:-genoma}"
work="$(mktemp -d "${TMPDIR:-/tmp}/meristema-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/config"
ln -s "$here/genoma/core" "$work/app/core"
cp "$here/tests/engine.luau" "$work/app/shell.luau"
status=0
for numeric in en_US.UTF-8 it_IT.UTF-8; do
    comma=0; [[ $numeric == it_* ]] && comma=1
    echo "== LC_NUMERIC=$numeric"
    LC_NUMERIC=$numeric MERISTEMA_TEST_COMMA=$comma MERISTEMA_TEST_OUT="$work/out" \
        XDG_CONFIG_HOME="$work/config" XDG_RUNTIME_DIR="$work" \
        "$run" snapshot "$work/app" --out "$work/shot" --size 400x300 --wait 12 >"$work/log" 2>&1 || true
    if [[ -s $work/out ]]; then cat "$work/out"; else echo "no result"; tail -20 "$work/log"; status=1; fi
    grep -q "^0 failed" "$work/out" 2>/dev/null || status=1
    rm -f "$work/out"
done
exit $status
