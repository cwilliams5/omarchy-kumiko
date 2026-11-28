#!/bin/bash
# Builds the README's media from the shots (shoot.sh) into media/.
set -euo pipefail
M=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-$(cd "$M/.." && pwd)}
O=${MEDIA_OUT:-$XDG_RUNTIME_DIR/kumiko-media}
mkdir -p "$OUT"
W=$(mktemp -d)

# gifd OUT WIDTH "frame.png:seconds" ...: a looping GIF, a hold per frame,
# one shared palette.
gifd() {
  local out=$1 width=$2; shift 2
  local list=$W/list.txt last=""
  : > "$list"
  for fs in "$@"; do
    echo "file '${fs%:*}'" >> "$list"; echo "duration ${fs##*:}" >> "$list"; last=${fs%:*}
  done
  echo "file '$last'" >> "$list"
  ffmpeg -v error -y -f concat -safe 0 -i "$list" \
    -vf "scale=$width:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=200[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
    -loop 0 "$out"
  echo "$(basename "$out"): $# frames, $(du -h "$out" | cut -f1)"
}
# caption IN OUT TEXT X|br Y: a label in a dark rounded pill (JetBrains Mono,
# as Omarchy ships it). "br" puts it 16 px in from the bottom-right corner.
FONT=$(fc-match -f '%{file}' 'JetBrainsMono Nerd Font:style=Regular')
caption() {
  local in=$1 out=$2 text=$3 size=20 w iw ih pw ph px py
  w=$(magick -font "$FONT" -pointsize $size label:"$text" -format '%w' info:)
  read -r iw ih < <(magick identify -format '%w %h\n' "$in")
  pw=$((w + 44)); ph=$((size * 2))
  if [[ $4 == br ]]; then px=$((iw - pw - 16)); py=$((ih - ph - 16)); else px=$4; py=$5; fi
  magick "$in" \( -size "${pw}x$ph" xc:none -fill '#00000099' \
    -draw "roundrectangle 0,0 $((pw - 1)),$((ph - 1)) 10,10" \) -geometry "+$px+$py" -composite \
    -font "$FONT" -pointsize $size -fill '#f8f8f2' -gravity NorthWest \
    -annotate "+$((px + 22))+$((py + size / 2 + 2))" "$text" "$out"
}
cap() { caption "$1" "$2" "$3" br; }
# capt IN OUT TEXT: top right, just under the bar (clear of Omarchy's display)
capt() {
  local w iw
  w=$(magick -font "$FONT" -pointsize 20 label:"$3" -format '%w' info:)
  iw=$(magick identify -format '%w' "$1")
  caption "$1" "$2" "$3" $((iw - w - 44 - 20)) 40
}

# --- hero: Code in Grid, the layout menu open; and the plain one
magick "$O/hero/grid-menu.png" -resize 1600x "$OUT/hero.png"
magick "$O/hero/grid.png" -resize 1600x "$OUT/hero-plain.png"
magick "$OUT/hero.png" -resize 1280x800 "$OUT/../preview.png"   # the marketplace card

# --- the bar, close up (2x)
magick "$O/bars/01-names-icons.png" -crop 1120x52+0+0 +repage "$OUT/bar.png"

# --- pattern.gif: a first visit opens Code's pattern (half-size frames).
# PA..PG: the frames to use (look at the burst first: the timing varies);
# the last one defaults to the burst's last frame.
P=$O/pattern
PG=${PG:-$(ls "$P" | tail -1)}
capt "$P/$PA" "$W/p0.png" "Code has a pattern"
capt "$P/$PB" "$W/p1.png" "First visit today: it opens"
capt "$P/$PC" "$W/p2.png" "Each app lands in its own tile"
capt "$P/$PD" "$W/p3.png" "Each app lands in its own tile"
capt "$P/$PE" "$W/p4.png" "Each app lands in its own tile"
capt "$P/$PF" "$W/p5.png" "Each app lands in its own tile"
capt "$P/$PG" "$W/p6.png" "Code is ready"
gifd "$OUT/pattern.gif" 1100 "$W/p0.png:2.2" "$W/p1.png:1.4" "$W/p2.png:0.9" "$W/p3.png:0.9" "$W/p4.png:0.9" "$W/p5.png:1.0" "$W/p6.png:3"

# --- layouts.gif: Omarchy's layouts, the menu, Kumiko's, resizing
L=$O/layouts
i=0; args=()
while IFS='|' read -r f text secs; do
  [[ -z $f ]] && continue
  magick "$L/$f" -resize 1280x "$W/l$i-raw.png"
  cap "$W/l$i-raw.png" "$W/l$i.png" "$text"
  args+=("$W/l$i.png:$secs"); i=$((i + 1))
done <<'LIST'
01-dwindle.png|Tiling (built in)|1.4
02-master.png|Master (built in)|1.1
03-monocle.png|Monocle (built in)|1.1
04-scrolling.png|Scrolling (built in)|1.1
05-menu.png|The layout menu adds Grid, Columns and Rows|2.0
06-grid.png|Grid|1.4
07-columns.png|Columns|1.2
08-rows.png|Rows|1.2
10-resize1.png|Grid: Super + =  makes a tile wider|1.0
11-resize2.png|Grid: Super + =  makes a tile wider|1.2
12-resize3.png|Super + Shift + =  makes it taller|2.2
LIST
gifd "$OUT/layouts.gif" 1000 "${args[@]}"

# --- picker.gif: the workspace picker, configured different ways
B=$O/bars
font=$(fc-match -f '%{file}' 'JetBrainsMono Nerd Font:style=Regular')
i=0; args=()
while IFS='|' read -r f text; do
  [[ -z $f ]] && continue
  magick "$B/$f" -crop 1120x52+0+0 +repage "$W/b$i-strip.png"
  magick -size 1120x150 xc:'#16161e' \
    -font "$font" -pointsize 30 -fill '#c0caf5' -gravity North -annotate +0+18 "$text" \
    "$W/b$i-strip.png" -gravity South -geometry +0+20 -composite "$W/b$i.png"
  args+=("$W/b$i.png:1.6"); i=$((i + 1))
done <<'LIST'
01-names-icons.png|Names and app icons, the one in view as a pill
02-numbers-icons.png|No names: numbers and icons
03-names-only.png|Names only
04-icons-only.png|Icons only
05-number-name-outline.png|Number and name, outlined
06-fill-grayscale.png|Filled, icons in grayscale
07-bold-theme.png|Bold, icons in the theme's colour
09-active-only.png|Icons on the workspace in view only
10-in-use.png|Only workspaces in use (no empty Notes)
11-button-right.png|The layout button on the right, as text
LIST
gifd "$OUT/picker.gif" 1120 "${args[@]}"

# --- settings.png: the panel's main page and a pattern's page, side by side
# (the panel's border, measured: x 32-951, y 62 to 1209 / 1185)
magick "$O/panel/main.png" -crop 920x1148+32+62 +repage "$W/s1.png"
magick "$O/panel/pattern.png" -crop 920x1124+32+62 +repage "$W/s2.png"
magick "$W/s1.png" \( -size 32x10 xc:none \) "$W/s2.png" -background none -gravity North +append -resize 1600x +repage \
  -background '#1a1b26' -flatten -colors 128 "PNG8:$OUT/settings.png"

ls -la "$OUT" | awk 'NR>1 {print $5, $9}'
