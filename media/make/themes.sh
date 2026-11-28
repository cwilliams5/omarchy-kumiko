#!/bin/bash
# The bar in several Omarchy themes, stacked into media/themes.png. One rig
# per theme (the theme is generated when the rig starts); the windows are
# light stand-ins (the bar shows only their app ids' icons).
#   ./themes.sh [theme...]   (default: a spread of accent colours, one light)
set -euo pipefail
M=$(cd "$(dirname "$0")" && pwd)
R=$M/rig.sh
O=${MEDIA_OUT:-$XDG_RUNTIME_DIR/kumiko-media}/themes
OUT=${OUT:-$(cd "$M/.." && pwd)}
themes=("$@")
(( ${#themes[@]} )) || themes=(tokyo-night ristretto matte-black hackerman lumon ethereal catppuccin-latte)
mkdir -p "$O"
cfg=$(mktemp)
jq 'del(.patterns, .assign)' "$M/kumiko-demo.json" > "$cfg"

# win WORKSPACE APP-ID: a stand-in window there, once it's in view
win() {
  $R run hyprctl dispatch "hl.dsp.focus({ workspace = \"$1\" })" >/dev/null
  local n; n=$($R run hyprctl clients -j | jq length)
  $R run hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id $2 -e sleep 3600\")" >/dev/null
  for _ in $(seq 50); do (( $($R run hyprctl clients -j | jq length) > n )) && break; sleep 0.1; done
}

for t in "${themes[@]}"; do
  # A theme already captured (and not blank: a screen that hadn't drawn yet
  # comes out all black) is kept.
  [[ -f $O/$t.png && $(magick "$O/$t.png" -format '%[max]' info:) != 0 ]] && continue
  KUMIKO_JSON=$cfg "$R" start "$t" >/dev/null
  win 1 com.mitchellh.ghostty; win 1 org.gnome.Nautilus
  win 2 google-chrome
  win 4 imv
  win 3 nvim; win 3 com.mitchellh.ghostty; win 3 org.gnome.Nautilus; win 3 google-chrome
  sleep 3
  $R shot "$O/$t-full.png"
  # Not drawn yet: wait and take it again.
  for _ in 1 2 3; do [[ $(magick "$O/$t-full.png" -format '%[max]' info:) != 0 ]] && break; sleep 2; $R shot "$O/$t-full.png"; done
  magick "$O/$t-full.png" -crop 1120x52+0+0 +repage "$O/$t.png"
  "$R" stop >/dev/null
done
rm -f "$cfg"

# Each strip with its theme's name on the left, in the strip's own colours.
font=$(fc-match -f '%{file}' 'JetBrainsMono Nerd Font:style=Regular')
parts=()
for t in "${themes[@]}"; do
  bg=$(magick "$O/$t.png" -format '%[pixel:p{1110,4}]' info:)
  fg=$(magick "$O/$t.png" -crop 300x52+150+0 +repage -colors 2 -format '%c' histogram:info: | sort -n | head -1 | grep -o '#[0-9A-Fa-f]\{6\}' | head -1)
  magick -size 300x52 "xc:$bg" -font "$font" -pointsize 22 -fill "${fg:-#888888}" -gravity West -annotate +24+0 "$t" \
    "$O/$t.png" +append "$O/$t-labelled.png"
  parts+=("$O/$t-labelled.png")
done
magick "${parts[@]}" -background '#000000' -splice 0x6 -append -chop 0x6 "$OUT/themes.png"
echo "$OUT/themes.png: $(magick identify -format '%wx%h' "$OUT/themes.png"), $(du -h "$OUT/themes.png" | cut -f1)"
