#!/bin/bash
# Turns on Kumiko's optional layouts in Hyprland: Grid, Columns and Rows, and
# their resize keys (beside Omarchy's on the same keys; see hypr/kumiko.lua).
# The bar widget works without this. Safe to run again any time. Run it from
# the Kumiko folder you installed (`omarchy plugin add` puts it in
# ~/.config/omarchy/plugins/io.github.cwilliams5.kumiko), or from a copy of the
# repository.
#
#   ./install.sh            uninstall.sh undoes it
#
# What it does (Latch's installer, adapted):
# - links ~/.config/hypr/kumiko.lua to this folder's hypr/kumiko.lua, so
#   updates to the folder reach Hyprland
# - adds a marked block at the end of ~/.config/hypr/hyprland.lua: one loading
#   line, Omarchy's require_optional, which does nothing if the file is gone
#   (so removing the plugin can't break your config)
# - reloads Hyprland and checks the layouts are there
#
# For tests: KUMIKO_HYPR_DIR=<dir> works on another folder; KUMIKO_NO_RELOAD=1
# skips the reload and check.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HYPR_DIR="${KUMIKO_HYPR_DIR:-$HOME/.config/hypr}"
HYPR_MAIN="$HYPR_DIR/hyprland.lua"
LINK="$HYPR_DIR/kumiko.lua"
BEGIN='-- >>> kumiko'

say() { printf '  %s\n' "$*"; }
fail() { echo "Kumiko: $*" >&2; exit 1; }

echo "Kumiko: installing the layouts from $REPO"

[[ -f $REPO/hypr/kumiko.lua ]] || fail "can't find $REPO/hypr/kumiko.lua."
if [[ ! -f $HYPR_MAIN ]] || ! grep -q 'require("default.hypr.omarchy")' "$HYPR_MAIN"; then
  fail "needs Omarchy with its Lua Hyprland config ($HYPR_MAIN)."
fi

running=true
if [[ -n ${KUMIKO_NO_RELOAD:-} ]]; then
  running=false
else
  version=$(hyprctl version 2>/dev/null | sed -n 's/^Hyprland \([0-9]*\)\.\([0-9]*\).*/\1 \2/p' | head -1 || true)
  if [[ -z $version ]]; then
    running=false
    say "Hyprland isn't running here: skipping the version check and the reload"
  else
    read -r major minor <<<"$version"
    if (( major == 0 && minor < 56 )); then
      fail "needs Hyprland 0.56 or newer (Lua layouts); this is $major.$minor."
    fi
  fi
fi

# The link. Only Kumiko's own link is ever touched: one to a Kumiko folder's
# hypr/kumiko.lua (an older copy is pointed here, and says so). Anything else
# there (a file, a link of the user's) is left alone.
if [[ -e $LINK || -L $LINK ]]; then
  [[ -L $LINK ]] || fail "$LINK exists and isn't Kumiko's link. Move it away, then run this again."
  old=$(readlink "$LINK")
  [[ $old == */hypr/kumiko.lua ]] || fail "$LINK links to $old, not to a Kumiko folder. Move it away, then run this again."
  [[ $old == "$REPO/hypr/kumiko.lua" ]] || say "$LINK pointed at $old; pointing it at this folder"
fi
mkdir -p "$HYPR_DIR"
ln -sfn "$REPO/hypr/kumiko.lua" "$LINK"
say "linked $LINK"

if grep -qF -e "$BEGIN" "$HYPR_MAIN"; then
  say "kept your Kumiko block in $HYPR_MAIN"
else
  cat >>"$HYPR_MAIN" <<'BLOCK'

-- >>> kumiko: Grid, Columns and Rows layouts >>>
-- https://github.com/cwilliams5/omarchy-kumiko  Kumiko's optional layouts and
-- their resize keys. Keep the loading line on a line of its own, as here.
require("default.hypr.require_optional").module("hypr.kumiko")
-- <<< kumiko <<<
BLOCK
  say "added Kumiko's block to the end of $HYPR_MAIN"
fi

if ! $running; then
  echo "Done. The layouts load the next time Hyprland starts."
  exit 0
fi

# Omarchy pauses Hyprland's reloads around package updates: never past that.
if command -v omarchy-hyprland-reload-guard >/dev/null 2>&1 && omarchy-hyprland-reload-guard paused; then
  echo "Done. Omarchy has Hyprland's reloads paused (an update is running): the layouts load at the next reload."
  exit 0
fi
# Didn't work: take back what this added, so the config is as it was.
undo() {
  echo "Kumiko: $*; taking the layouts out again." >&2
  KUMIKO_NO_RELOAD= "$REPO/uninstall.sh" >/dev/null 2>&1 || true
  exit 1
}
hyprctl reload >/dev/null 2>&1 || undo "hyprctl reload failed"
sleep 1
# Errors in the config that aren't Kumiko's are reported, not blamed on it.
errors=$(hyprctl configerrors 2>/dev/null | grep -v '^\s*$' || true)
if [[ -n $errors ]]; then
  echo "Hyprland reports config errors:" >&2
  echo "$errors" >&2
  if grep -qi 'kumiko' <<<"$errors"; then undo "some are Kumiko's"; fi
  say "(none of them Kumiko's)"
fi
status=$(hyprctl repl 'return kumiko and kumiko.status and kumiko.status() or "not loaded"' 2>/dev/null || true)
say "Hyprland reloaded: ${status:-no status}"
case $status in
  kumiko\ *) echo "Done. Kumiko's layout menu now offers Grid, Columns and Rows." ;;
  *) undo "the layouts didn't load (see the line above)" ;;
esac
