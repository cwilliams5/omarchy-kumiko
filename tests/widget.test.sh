#!/bin/bash
# Kumiko's real widget (Workspaces.qml and everything it loads), on Qt's
# offscreen platform, connected to a hidden nested Hyprland that runs
# Omarchy's own workspace modules (per-monitor blocks, layout modes).
#
# Nothing can reach the desktop or the user's files:
# - The nested Hyprland (tests/nested.sh, NESTED_OMARCHY=1) draws to two
#   virtual screens nobody sees, with HOME and the XDG folders in a scratch
#   folder. The widget runs with the same scratch HOME, so the layout mode
#   files it and Omarchy's scripts write are scratch files too.
# - `hyprctl` is a stand-in that refuses to run unless HYPRLAND_INSTANCE_SIGNATURE
#   is the nested one, then runs the real hyprctl and logs the call.
# - `omarchy-shell`, notifications and `omarchy-restart-hyprctl` are logging
#   stand-ins: the real ones would reach the desktop's shell.
# - Qt's offscreen platform: no window appears.
#
#   tests/widget.test.sh          run it; exit code = failures
#   KEEP=1 tests/widget.test.sh   leave the nested Hyprland and the temp folder
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
N="$repo/tests/nested.sh"
dir=$(mktemp -d -t kumiko-widget.XXXXXX) || exit 1
qs_pid=""
failed=0
passed=0

cleanup() {
  [ -n "$qs_pid" ] && kill "$qs_pid" 2>/dev/null
  if [ -z "${KEEP:-}" ]; then
    "$N" stop >/dev/null 2>&1
    [[ $dir == */kumiko-widget.* && -d $dir ]] && rm -rf -- "$dir"
  else
    echo "kept: $dir (nested Hyprland still running: tests/nested.sh stop)"
  fi
}
trap cleanup EXIT

check() { # check NAME EXPECTED ACTUAL
  if [[ $2 == "$3" ]]; then echo "ok    $1"; passed=$((passed + 1))
  else echo "FAIL  $1: expected '$2', got '$3'"; failed=$((failed + 1)); fi
}

# --- the nested Hyprland, fresh, with Omarchy's workspace modules
"$N" stop >/dev/null 2>&1
NESTED_OMARCHY=1 "$N" start >/dev/null || { echo "nested Hyprland did not start"; exit 1; }
nested_sig=$(source "$XDG_RUNTIME_DIR/kumiko-nested/env"; echo "$HYPRLAND_INSTANCE_SIGNATURE")
nested_home=$(source "$XDG_RUNTIME_DIR/kumiko-nested/env"; echo "$NESTED_HOME")
if [[ -z $nested_sig || $nested_sig == "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  echo "refusing: no nested Hyprland, or it is the desktop's"; exit 1
fi
nrun() { "$N" run "$@"; }
neval() { "$N" eval "$1"; }
ndispatch() { nrun hyprctl dispatch "$1" >/dev/null; sleep 0.3; }

# --- stand-in commands, first on PATH
mkdir -p "$dir/bin"
cat > "$dir/bin/hyprctl" <<EOF
#!/bin/bash
echo "hyprctl \$*" >> "$dir/calls.txt"
if [[ \${HYPRLAND_INSTANCE_SIGNATURE:-} != "$nested_sig" ]]; then
  echo "hyprctl stand-in: refusing a call outside the nested Hyprland" >&2
  echo "REFUSED hyprctl \$*" >> "$dir/calls.txt"
  exit 1
fi
exec /usr/bin/hyprctl "\$@"
EOF
for c in omarchy-shell notify-send omarchy-notification-send omarchy-restart-hyprctl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.txt"\n' "$c" "$dir" > "$dir/bin/$c"
done
chmod +x "$dir/bin/"*
: > "$dir/calls.txt"

# --- the plugin (code only) and a Quickshell config around it
mkdir -p "$dir/repo" "$dir/cfg/Ui"
(cd "$repo" && tar --exclude=.git --exclude=branding --exclude=docs --exclude=tests --exclude=preview.png -cf - .) | (cd "$dir/repo" && tar -xf -)
ln -s /usr/share/omarchy/shell/Commons "$dir/cfg/Commons"
for f in /usr/share/omarchy/shell/Ui/*; do ln -s "$f" "$dir/cfg/Ui/"; done
cat > "$dir/cfg/shell.qml" <<EOF
import QtQuick
import Quickshell
import qs.Commons
import "file://$dir/repo" as K
ShellRoot {
  // What Omarchy's bar hands a widget.
  QtObject {
    id: fakeBar
    property color foreground: "white"
    property color barForeground: "white"
    property color background: "black"
    property color urgent: "red"
    property bool foregroundAnimationEnabled: false
    property string fontFamily: "sans"
    property bool vertical: false
    property string position: "top"
    property int barSize: 26
    property var shell: null
    function hideTooltip(item) {}
    function showTooltip(item, text) {}
  }
  Loader { id: widgetLoader; active: true; sourceComponent: Component { K.Workspaces { bar: fakeBar } } }
  readonly property var w: widgetLoader.item
  function chip(name) {
    var groups = w.groups.regular.concat(w.groups.overlays)
    for (var i = 0; i < groups.length; i++) if (String(groups[i].name) === name || String(groups[i].id) === name) return groups[i]
    return null
  }
  ShellIpc {
    target: "kumiko.widgettest"
    function state(): string {
      if (!w) return JSON.stringify({ loaded: false })
      var d = w.diagnostics()
      return JSON.stringify({ loaded: true, monitor: d.monitor, active: d.activeWorkspace, layout: d.layout,
        glyph: w.layoutGlyph, regular: d.regular, overlays: d.overlays, actionError: d.actionError })
    }
    function click(name: string): string {
      var g = chip(name)
      if (!g) return "no chip " + name
      w.selectWorkspace(g)
      return "clicked " + name
    }
    function layout(): string { w.runAction("layout", ""); return "layout" }
    function refresh(): string { w.refresh(); return "refresh" }
  }
}
EOF

# --- the widget
export HOME=$nested_home XDG_CONFIG_HOME=$nested_home/.config XDG_STATE_HOME=$nested_home/.local/state XDG_CACHE_HOME=$nested_home/.cache
export HYPRLAND_INSTANCE_SIGNATURE=$nested_sig PATH="$dir/bin:$PATH" QT_QPA_PLATFORM=offscreen
unset WAYLAND_DISPLAY
qs -p "$dir/cfg" > "$dir/qs.log" 2>&1 &
qs_pid=$!
ipc() { qs ipc -p "$dir/cfg" call kumiko.widgettest "$@" 2>/dev/null; }
for _ in $(seq 50); do [[ $(ipc state | jq -r .loaded 2>/dev/null) == true ]] && break; sleep 0.1; done
st() { ipc state; }
settle() { sleep "${1:-0.6}"; }

# --- 1. loads, on the first nested screen
check "widget loaded" true "$(st | jq -r .loaded)"
check "on TEST-A" TEST-A "$(st | jq -r .monitor)"

# --- 2. workspaces with windows show, labelled by their slot
"$N" window w1 1 >/dev/null; "$N" window w2 2 >/dev/null
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
check "workspace 1 shows as 1" 1 "$(st | jq -r '.regular[] | select(.id == 1) | .label')"
check "workspace 2 shows as 2" 2 "$(st | jq -r '.regular[] | select(.id == 2) | .label')"
check "workspace 1 is the viewed one" true "$(st | jq -r '.regular[] | select(.id == 1) | .viewed')"

# --- 3. a Hyprland name shows on the bar (goal 1, 6)
ndispatch 'hl.dsp.workspace.rename({ workspace = "2", name = "Media" })'; settle
check "renamed workspace 2 shows as Media" Media "$(st | jq -r '.regular[] | select(.id == 2) | .label')"

# --- 4. clicking a named workspace goes there (rule 2: by id, never by name)
ipc click Media >/dev/null; settle 1.5
check "click on Media focuses workspace 2" 2 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
check "the click reported no error" "" "$(st | jq -r .actionError)"

# --- 5. the layout button cycles the active workspace through Omarchy's toggle
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
ipc layout >/dev/null; settle 2
check "workspace 1 now scrolls (Hyprland)" scrolling "$(neval 'return hl.get_workspace("1").tiled_layout')"
check "Omarchy's mode file says scrolling" scrolling "$(sed -n 's/.*mode = "\([a-z:-]*\)".*/\1/p' "$nested_home/.local/state/omarchy/workspace-layouts/1.lua" 2>/dev/null)"
check "the widget shows scrolling" scrolling "$(st | jq -r .layout)"
check "the toggle asked the bar to refresh" yes "$(grep -q 'omarchy-shell -q omarchy.workspaces refresh' "$dir/calls.txt" && echo yes || echo no)"

# --- safety and health
check "no hyprctl call outside the nested Hyprland" 0 "$(grep -c '^REFUSED' "$dir/calls.txt")"
check "no QML errors" "" "$(grep -E 'ReferenceError|TypeError|is not defined|Cannot assign|Unable to assign|unavailable|Failed to load|is not a type' "$dir/qs.log" | head -3)"

echo "$passed passed, $failed failed"
[ -n "${KEEP:-}" ] && echo "log: $dir/qs.log, calls: $dir/calls.txt"
exit "$failed"
