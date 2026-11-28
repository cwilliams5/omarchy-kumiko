#!/bin/bash
# The README's shots, in the media rig (rig.sh). Frames land in
# $MEDIA_OUT/<scene>/ (default: a folder in the runtime directory).
#   APP_DELAYS="nvim=0.8 com.mitchellh.ghostty=1.6 org.gnome.Nautilus=2.4 google-chrome=3.2" \
#     KUMIKO_JSON=kumiko-demo.json ./rig.sh start tokyo-night
#   for s in stage pattern hero layouts bars panel; do ./shoot.sh $s; done
#   ./rig.sh stop
#   PA=000.png PB=002.png PC=004.png PD=009.png PE=012.png PF=015.png PG=029.png ./compose.sh
# (PA..PG: the pattern frames to use; look at the burst first, the timing varies.)
set -euo pipefail
M=$(cd "$(dirname "$0")" && pwd)
R=$M/rig.sh
O=${MEDIA_OUT:-$XDG_RUNTIME_DIR/kumiko-media}
PL=/run/user/$UID/kumiko-nested/home/.config/omarchy/plugins/io.github.cwilliams5.kumiko
ws() { $R run hyprctl dispatch "hl.dsp.focus({ workspace = \"$1\" })" >/dev/null; }
layout() { $R run "$PL/src/bin/kumiko-layout" "$1" "$2" >/dev/null; }
shot() { $R shot "$1"; }

stage() { # Main: Ghostty + Files; Web: Chrome; Media: an Omarchy wallpaper
  $R open imv 4
  OPEN_SETTLE=4 $R open google-chrome 2
  $R open com.mitchellh.ghostty 1
  $R open org.gnome.Nautilus 1
  ws 1; sleep 1.5
}

pattern() { # a first visit to Code opens its pattern: frames every ~0.35 s
  local d=$O/pattern; rm -rf "$d"; mkdir -p "$d"
  $R fast "$d/000.ppm"
  ws 3
  local t0=$SECONDS i=1
  while (( SECONDS - t0 < 10 )); do $R fast "$(printf '%s/%03d.ppm' "$d" $i)"; i=$((i + 1)); done
  for f in "$d"/*.ppm; do magick "$f" "${f%.ppm}.png" && rm "$f"; done
}

key() { $R run wtype -k "$1"; sleep 0.25; }

layouts() { # Code through Omarchy's layouts, then Kumiko's, from the menu, and a resize
  local d=$O/layouts; rm -rf "$d"; mkdir -p "$d"
  ws 3; sleep 0.5
  local n=1 m
  for m in dwindle master monocle scrolling; do
    layout 3 "$m"; sleep 1.8; shot "$(printf '%s/%02d-%s.png' "$d" $n "$m")"; n=$((n + 1))
  done
  $R run omarchy-shell kumiko layoutMenu; sleep 1.2
  key Down; key Down; sleep 0.6
  shot "$(printf '%s/%02d-menu.png' "$d" $n)"; n=$((n + 1))
  key Return; sleep 1.8
  shot "$(printf '%s/%02d-grid.png' "$d" $n)"; n=$((n + 1))
  for m in lua:kumiko-columns lua:kumiko-rows lua:kumiko-grid; do
    layout 3 "$m"; sleep 1.8; shot "$(printf '%s/%02d-%s.png' "$d" $n "${m#lua:kumiko-}")"; n=$((n + 1))
  done
  $R run hyprctl dispatch 'hl.dsp.focus({ window = "class:nvim" })' >/dev/null; sleep 0.5
  for step in 1 2; do  # one press of Super + = each (the module's step)
    $R run hyprctl eval 'kumiko.resize(100, 0)' >/dev/null; sleep 1
    shot "$(printf '%s/%02d-resize%d.png' "$d" $n $step)"; n=$((n + 1))
  done
  $R run hyprctl eval 'kumiko.resize(0, 100)' >/dev/null; sleep 1
  shot "$(printf '%s/%02d-resize3.png' "$d" $n)"
}

CFG=/run/user/$UID/kumiko-nested/home/.config/omarchy/kumiko.json
setcfg() { # setcfg JQ-EXPR: the hero settings with a change, swapped in atomically
  jq "$1" "$M/kumiko-demo.json" > "$CFG.tmp" && mv "$CFG.tmp" "$CFG"; sleep 1.6
}

bars() { # the workspace picker, configured several ways: crops of the bar's left part
  local d=$O/bars; rm -rf "$d"; mkdir -p "$d"
  ws 3; sleep 0.5
  local i=1 name expr
  while IFS='|' read -r name expr; do
    [[ -z $name ]] && continue
    setcfg "$expr"
    shot "$d/full.png"
    magick "$d/full.png" -crop 1240x52+0+0 +repage "$(printf '%s/%02d-%s.png' "$d" $i "$name")"
    i=$((i + 1))
  done <<'LIST'
names-icons|.
numbers-icons|del(.names)
names-only|.chipShows = "name"
icons-only|.chipShows = "windows"
number-name-outline|.showNumber = true | .activeStyle = "outline"
fill-grayscale|.activeStyle = "fill" | .colourType = "grayscale"
bold-theme|.activeStyle = "bold" | .colourType = "theme"
app-names|.windowsAs = "names"
active-only|.iconsOn = "active" | .dimIcons = "inactiveWorkspaces"
in-use|.workspacesShown = "inUse"
button-right|.layoutButtonSide = "right" | .layoutButtonShows = "text"
LIST
  rm -f "$d/full.png"
  setcfg "."
}

hero() { # Code in Grid, plain and with the layout menu open
  local d=$O/hero; mkdir -p "$d"
  ws 3; sleep 2
  shot "$d/grid.png"
  $R run omarchy-shell kumiko layoutMenu; sleep 1.5
  shot "$d/grid-menu.png"
  key Escape
}

panel() { # the settings panel: its main page, then pattern Code's page (keys go to the rig only)
  local d=$O/panel; mkdir -p "$d"
  ws 3; sleep 0.5
  $R run omarchy-shell kumiko settings; sleep 1.5
  shot "$d/main.png"
  local i; for i in $(seq 8); do key Down; done
  key Return; sleep 0.8; key Down; key Return; sleep 1
  shot "$d/pattern.png"
  key Escape; key Escape; key Escape
}

for scene in "$@"; do case $scene in
  panel) panel ;;
  hero) hero ;;
  bars) bars ;;
  layouts) layouts ;;
  stage) stage ;;
  pattern) pattern ;;
  *) echo "usage: shoot.sh stage|pattern|hero|layouts|bars|panel..." >&2; exit 2 ;;
esac; done
