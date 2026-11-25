#!/bin/bash
# Kumiko's Grid in a real (hidden, nested) Hyprland, with the keys Omarchy
# binds: Super+arrows (hl.dsp.focus direction) and Super+Shift+arrows
# (hl.dsp.window.swap direction), on grids of 3, 5 and 6 windows, and the
# window order after a config reload (plan item D3). Simulated keys never
# trigger binds, so the test sends what the binds send.
#
#   tests/layouts.nested.sh          run it; exit code = failures
#   KEEP=1 tests/layouts.nested.sh   leave the nested Hyprland running
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
N="$repo/tests/nested.sh"
failed=0
passed=0
check() { # check NAME EXPECTED ACTUAL
  if [[ $2 == "$3" ]]; then echo "ok    $1"; passed=$((passed + 1))
  else echo "FAIL  $1: expected '$2', got '$3'"; failed=$((failed + 1)); fi
}
cleanup() { [ -z "${KEEP:-}" ] && "$N" stop >/dev/null 2>&1; }
trap cleanup EXIT

extra=$(mktemp -t kumiko-layouts.XXXXXX.lua) || exit 1
printf 'dofile("%s/hypr/kumiko.lua")\n' "$repo" > "$extra"
"$N" stop >/dev/null 2>&1
NESTED_OMARCHY=1 NESTED_EXTRA_LUA="$extra" "$N" start >/dev/null || { echo "nested Hyprland did not start"; exit 1; }
rm -f "$extra"
sig=$(source "$XDG_RUNTIME_DIR/kumiko-nested/env"; echo "$HYPRLAND_INSTANCE_SIGNATURE")
home=$(source "$XDG_RUNTIME_DIR/kumiko-nested/env"; echo "$NESTED_HOME")
if [[ -z $sig || $sig == "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then echo "refusing: not a nested Hyprland"; exit 1; fi
nrun() { "$N" run "$@"; }
neval() { "$N" eval "$1"; }
ndispatch() { nrun hyprctl dispatch "$1" >/dev/null; sleep 0.25; }

# Each workspace uses Grid through Omarchy's own mode, with its mode file, as
# Kumiko's layout menu sets it: so a reload brings it back.
grid() { # grid WORKSPACE
  local apply="o.workspace_mode({ workspace = \"$1\", mode = \"lua:kumiko-grid\" })"
  mkdir -p "$home/.local/state/omarchy/workspace-layouts"
  printf '%s\n' "$apply" > "$home/.local/state/omarchy/workspace-layouts/$1.lua"
  nrun hyprctl eval "$apply" >/dev/null
}
# "title x y w h" for each window on a workspace, by title.
boxes() { nrun hyprctl clients -j | jq -r --argjson ws "$1" '[.[] | select(.workspace.id == $ws)] | sort_by(.title)[] | "\(.title) \(.at[0]) \(.at[1]) \(.size[0]) \(.size[1])"'; }
focused() { nrun hyprctl activewindow -j | jq -r .title; }

# The neighbours of a window in a direction, from the boxes: windows wholly on
# that side that overlap it across the other axis, nearest first (any of the
# nearest is a right answer when several touch it).
neighbours() { # neighbours BOXES TITLE DIR
  awk -v me="$2" -v dir="$3" '
    { t[NR] = $1; x[NR] = $2; y[NR] = $3; w[NR] = $4; h[NR] = $5; if ($1 == me) m = NR }
    END {
      best = 1e9; out = ""
      for (i = 1; i <= NR; i++) {
        if (i == m) continue
        if (dir == "l") { ok = x[i] + w[i] <= x[m] + 1 && y[i] < y[m] + h[m] && y[i] + h[i] > y[m]; d = x[m] - (x[i] + w[i]) }
        if (dir == "r") { ok = x[i] >= x[m] + w[m] - 1 && y[i] < y[m] + h[m] && y[i] + h[i] > y[m]; d = x[i] - (x[m] + w[m]) }
        if (dir == "u") { ok = y[i] + h[i] <= y[m] + 1 && x[i] < x[m] + w[m] && x[i] + w[i] > x[m]; d = y[m] - (y[i] + h[i]) }
        if (dir == "d") { ok = y[i] >= y[m] + h[m] - 1 && x[i] < x[m] + w[m] && x[i] + w[i] > x[m]; d = y[i] - (y[m] + h[m]) }
        if (!ok) continue
        if (d < best - 1) { best = d; out = t[i] } else if (d <= best + 1) out = out " " t[i]
      }
      print out
    }' <<<"$1"
}

for n in 3 5 6; do
  ws=$((n + 1)) # workspaces 4, 6, 7 on TEST-A
  ndispatch "hl.dsp.focus({ workspace = \"$ws\" })"
  grid "$ws"
  for i in $(seq "$n"); do "$N" window "n${n}w$i" "$ws" >/dev/null; done
  sleep 0.5
  check "grid of $n: Hyprland says Grid" lua:kumiko-grid "$(neval "return hl.get_workspace(\"$ws\").tiled_layout")"
  b=$(boxes "$ws")
  rows=$(awk '{ print $3 }' <<<"$b" | sort -un | wc -l)
  case $n in 3) want=2 ;; 5) want=2 ;; 6) want=2 ;; esac
  check "grid of $n: $want rows" "$want" "$rows"
  firstrow=$(awk -v y="$(awk '{ print $3 }' <<<"$b" | sort -n | head -1)" '$3 == y' <<<"$b" | wc -l)
  case $n in 3) want=2 ;; 5) want=3 ;; 6) want=3 ;; esac
  check "grid of $n: $want in the first row" "$want" "$firstrow"

  # Every window, every direction: focus goes to a neighbour when there is
  # one. With none, Hyprland 0.56 wraps around to a window on the far side
  # (dwindle does the same: checked 2026-11-25), or goes to the next monitor,
  # so any answer is Hyprland's own.
  bad=""
  for i in $(seq "$n"); do
    for dir in l r u d; do
      me="n${n}w$i"
      ndispatch "hl.dsp.focus({ window = \"title:$me\" })"
      ndispatch "hl.dsp.focus({ direction = \"$dir\" })"
      got=$(focused)
      want=$(neighbours "$b" "$me" "$dir")
      if [[ -n $want ]]; then
        [[ " $want " == *" $got "* ]] || bad+=" $me-$dir:$got(not $want)"
      fi
    done
  done
  check "grid of $n: Super+arrows reach the neighbour, every window, every way that has one" "" "${bad# }"

  # Super+Shift+Right from the first window: it trades places with its
  # right-hand neighbour, nothing else moves.
  ndispatch "hl.dsp.focus({ window = \"title:n${n}w1\" })"
  right=$(neighbours "$b" "n${n}w1" r | awk '{ print $1 }')
  ndispatch 'hl.dsp.window.swap({ direction = "r" })'
  sleep 0.3
  a=$(boxes "$ws")
  box() { awk -v t="$2" '$1 == t { print $2, $3, $4, $5 }' <<<"$1"; }
  check "grid of $n: swap right: w1 takes $right's place" "$(box "$b" "$right")" "$(box "$a" "n${n}w1")"
  check "grid of $n: and $right takes w1's" "$(box "$b" "n${n}w1")" "$(box "$a" "$right")"
  others_same=yes
  for i in $(seq "$n"); do
    t="n${n}w$i"; [[ $t == "n${n}w1" || $t == "$right" ]] && continue
    [[ $(box "$a" "$t") == "$(box "$b" "$t")" ]] || others_same=no
  done
  check "grid of $n: the others stay put" yes "$others_same"
done

# --- a config reload: Grid comes back (Omarchy's mode file) with every window
# where it was, the swaps included
before=$(for ws in 4 6 7; do boxes "$ws"; done)
nrun hyprctl reload >/dev/null; sleep 3
for ws in 4 6 7; do
  check "after a reload, workspace $ws is still Grid" lua:kumiko-grid "$(neval "return hl.get_workspace(\"$ws\").tiled_layout")"
done
after=$(for ws in 4 6 7; do boxes "$ws"; done)
check "after a reload, every window in the same place (the swaps kept)" "$before" "$after"
check "the module noted no errors" none "$(neval 'return #kumiko.errors > 0 and kumiko.errors[#kumiko.errors] or "none"')"

echo "$passed passed, $failed failed"
exit "$failed"
