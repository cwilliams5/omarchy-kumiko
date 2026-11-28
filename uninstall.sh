#!/bin/bash
# Turns Kumiko's optional layouts off: removes the block install.sh added to
# ~/.config/hypr/hyprland.lua and the ~/.config/hypr/kumiko.lua link, then
# reloads Hyprland. Workspaces left on a Kumiko layout fall back to dwindle.
# Leaves hyprland.lua exactly as it was before install.sh. Safe to run again.
# (Latch's uninstaller, adapted.)
#
# For tests: KUMIKO_HYPR_DIR=<dir>, KUMIKO_NO_RELOAD=1 (as in install.sh).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HYPR_DIR="${KUMIKO_HYPR_DIR:-$HOME/.config/hypr}"
HYPR_MAIN="$HYPR_DIR/hyprland.lua"
LINK="$HYPR_DIR/kumiko.lua"

say() { printf '  %s\n' "$*"; }

echo "Kumiko: uninstalling"

if [[ -f $HYPR_MAIN ]] && grep -qF -e '-- >>> kumiko' "$HYPR_MAIN"; then
  # A block whose end line was edited away: removing it would take everything
  # after it. Change nothing.
  if ! awk '/^-- >>> kumiko/ { open = 1; next } /^-- <<< kumiko/ { open = 0 } END { exit open }' "$HYPR_MAIN"; then
    echo "Kumiko's block in $HYPR_MAIN has no end line (-- <<< kumiko): nothing changed. Remove the block by hand." >&2
    exit 1
  fi
  tmp=$(mktemp)
  trap 'rm -f "$tmp"' EXIT
  # Drop the block and the blank line install.sh put before it.
  awk '
    /^-- >>> kumiko/ { skip = 1; held = 0; next }
    skip { if (/^-- <<< kumiko/) skip = 0; next }
    /^$/ { if (held) print ""; held = 1; next }
    { if (held) { print ""; held = 0 } print }
    END { if (held) print "" }
  ' "$HYPR_MAIN" >"$tmp"
  cat "$tmp" >"$HYPR_MAIN"   # keep the file's own permissions and inode
  rm -f "$tmp"
  say "removed Kumiko's block from $HYPR_MAIN"
else
  say "no Kumiko block in $HYPR_MAIN"
fi

if [[ -L $LINK && $(readlink "$LINK") == */hypr/kumiko.lua ]]; then
  rm -f "$LINK"
  say "removed the link $LINK"
elif [[ -e $LINK || -L $LINK ]]; then
  say "left $LINK alone: it isn't Kumiko's link"
fi

if [[ -z ${KUMIKO_NO_RELOAD:-} ]] && hyprctl version >/dev/null 2>&1; then
  # Omarchy pauses Hyprland's reloads around package updates: never past that.
  if command -v omarchy-hyprland-reload-guard >/dev/null 2>&1 && omarchy-hyprland-reload-guard paused; then
    say "Omarchy has Hyprland's reloads paused (an update is running): the layouts go at the next reload"
  else
    hyprctl reload >/dev/null 2>&1 || true
    say "Hyprland reloaded: the layouts are off"
  fi
fi
echo "Done."
