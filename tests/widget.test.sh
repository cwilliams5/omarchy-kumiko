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
# Kumiko's Lua layouts, loaded as a user's hyprland.lua would (phase D).
printf 'dofile("%s/hypr/kumiko.lua")\n' "$repo" > "$dir/extra.lua"
NESTED_OMARCHY=1 NESTED_EXTRA_LUA="$dir/extra.lua" "$N" start >/dev/null || { echo "nested Hyprland did not start"; exit 1; }
nested_sig=$(source "$XDG_RUNTIME_DIR/kumiko-nested/env"; echo "$HYPRLAND_INSTANCE_SIGNATURE")
nested_home=$(source "$XDG_RUNTIME_DIR/kumiko-nested/env"; echo "$NESTED_HOME")
nested_bus=$(source "$XDG_RUNTIME_DIR/kumiko-nested/env"; echo "$DBUS_SESSION_BUS_ADDRESS")
real_bus=${DBUS_SESSION_BUS_ADDRESS:-}
if [[ -z $nested_sig || $nested_sig == "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  echo "refusing: no nested Hyprland, or it is the desktop's"; exit 1
fi
if [[ -z $nested_bus || $nested_bus == "$real_bus" ]]; then
  echo "refusing: the nested Hyprland has no private bus"; exit 1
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
# A one-shot fault: a file fail-once-<n> holding text the call contains makes
# that call fail as a timeout would (Hyprland busy, a hung request).
for f in "$dir"/fail-once-*; do
  [ -e "\$f" ] || continue
  pat=\$(cat "\$f")
  case "\$*" in *"\$pat"*) rm -f "\$f"; echo "FAULT hyprctl \$*" >> "$dir/calls.txt"; exit 124 ;; esac
done
out=\$(/usr/bin/hyprctl "\$@" 2>&1); code=\$?
printf '%s\\n' "\$out"
case "\$out" in error*|*"Bad workspace"*|*"rror:"*) echo "REPLY-ERROR \$* -> \$out" >> "$dir/calls.txt" ;; esac
exit \$code
EOF
for c in notify-send omarchy-notification-send omarchy-restart-hyprctl omarchy python3 python; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls.txt"\n' "$c" "$dir" > "$dir/bin/$c"
done
# omarchy-shell: logged; its refresh of the stock widget is passed on to the
# test's own Quickshell, as Omarchy routes it to the widget that replaces it
# (clonedFrom). Nothing reaches the desktop's shell.
cat > "$dir/bin/omarchy-shell" <<EOF
#!/bin/sh
echo "omarchy-shell \$*" >> "$dir/calls.txt"
if [ "\$*" = "-q omarchy.workspaces refresh" ]; then
  env -u WAYLAND_DISPLAY qs ipc -p "$dir/cfg" call omarchy.workspaces refresh >> "$dir/calls.txt" 2>&1
  echo "forwarded: exit \$?" >> "$dir/calls.txt"
fi
exit 0
EOF
# uwsm-app (how Omarchy starts an app, and so how a pattern does): logged; a
# test app (test-NAME) opens as a window in the nested Hyprland with no rule
# of its own, titled launched-NAME, so only Kumiko's claim can place it.
cat > "$dir/bin/uwsm-app" <<STANDIN
#!/bin/bash
echo "uwsm-app \$*" >> "$dir/calls.txt"
id=\${3%.desktop}
case \$id in
  # A one-window app: started again, it only shows the window it has.
  test-solo) if "$dir/bin/hyprctl" clients -j | grep -q '"class": "test-solo"'; then "$dir/bin/hyprctl" dispatch 'hl.dsp.focus({ window = "class:test-solo" })' >/dev/null; exit 0; fi ;&
  # An app that never opens a window (R2/R3: an opening cut off mid-way).
  test-ghost|test-void) ;;
  # Slow to open a second window, and doesn't raise the first (an IDE
  # opening a project): it must not be taken for a one-window app (R32).
  test-slowtwin) ( sleep 4; "$dir/bin/hyprctl" dispatch "hl.dsp.exec_cmd(\"foot --app-id test-slowtwin --title slowtwin2 -e sh -c 'sleep 36000'\")" >/dev/null ) & ;;
  # The same app in two places (Q4): the second start opens 2 s after the first.
  test-twice) mkdir "$dir/twice.first" 2>/dev/null || sleep 2
    "$dir/bin/hyprctl" dispatch "hl.dsp.exec_cmd(\"foot --app-id test-twice --title twice-\$\$ -e sh -c 'sleep 36000'\")" >/dev/null ;;
  # Slow to open its first window (a big app at login): 4 s after the start.
  test-late) ( sleep 4; "$dir/bin/hyprctl" dispatch "hl.dsp.exec_cmd(\"foot --app-id test-late --title launched-late -e sh -c 'sleep 36000'\")" >/dev/null ) & ;;
  test-[a-z]*) "$dir/bin/hyprctl" dispatch "hl.dsp.exec_cmd(\"foot --app-id \$id --title launched-\${id#test-} -e sh -c 'sleep 36000'\")" >/dev/null ;;
esac
STANDIN
chmod +x "$dir/bin/"*
: > "$dir/calls.txt"
# Test apps, installed in the scratch HOME (the widget's DesktopEntries).
mkdir -p "$nested_home/.local/share/applications"
for app in alpha beta gamma solo ghost delta twice void slowtwin late gate pass; do
  printf '[Desktop Entry]\nType=Application\nName=Test %s\nExec=true\nIcon=utilities-terminal\n' "$app" > "$nested_home/.local/share/applications/test-$app.desktop"
done

# --- the plugin (code only) and a Quickshell config around it
mkdir -p "$dir/repo" "$dir/cfg/Ui"
(cd "$repo" && tar --exclude=.git --exclude=branding --exclude=docs --exclude=tests --exclude=media --exclude=preview.png -cf - .) | (cd "$dir/repo" && tar -xf -)
ln -s /usr/share/omarchy/shell/Commons "$dir/cfg/Commons"
for f in /usr/share/omarchy/shell/Ui/*; do
  [ "$(basename "$f")" = KeyboardPanel.qml ] || ln -s "$f" "$dir/cfg/Ui/"
done
# Omarchy's KeyboardPanel is a layer-shell window, which can't exist
# offscreen: this stand-in (Transom's) builds the content in place.
cat > "$dir/cfg/Ui/KeyboardPanel.qml" <<'QML'
import QtQuick
Item {
  id: root
  required property Item anchorItem
  property var owner: null
  property QtObject bar: null
  property bool open: false
  property Item focusTarget: null
  property int contentWidth: 640
  property int contentHeight: 700
  property Component content: null
  readonly property Item loadedContent: loader.item
  readonly property real loadedContentHeight: loader.item ? loader.item.implicitHeight : 0
  function fittedContentWidth(w) { return w }
  function fittedContentHeight(h, max) { return Math.min(h, max) }
  width: contentWidth
  height: 2000
  Loader { id: loader; sourceComponent: root.content; width: root.contentWidth; height: 2000 }
}
QML
cat > "$dir/cfg/shell.qml" <<EOF
import QtQuick
import Quickshell
import qs.Commons
import Quickshell.Hyprland
import "file://$dir/repo/src" as K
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
  // The widget's bar entry in shell.json, as Omarchy hands it over. Kumiko
  // never reads it (its settings are in kumiko.json); a Kumiko key in it
  // must never reach the file (R24).
  property var barEntry: ({ id: "io.github.cwilliams5.kumiko", displayMode: "text" })
  Loader { id: widgetLoader; active: true; sourceComponent: Component { K.Workspaces { bar: fakeBar; settings: barEntry } } }
  readonly property var w: widgetLoader.item
  // A second bar's widget (another monitor's), off unless a test loads it.
  // Offscreen both resolve to the focused monitor, so both act as the
  // notifier: what matters here is what one leaving does to the other.
  Loader { id: widgetLoader2; active: false; sourceComponent: Component { K.Workspaces { bar: fakeBar; settings: barEntry } } }
  readonly property var w2: widgetLoader2.item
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
      return JSON.stringify({ loaded: true, monitor: d.monitor, block: d.block, active: d.activeWorkspace, layout: d.layout,
        chipShows: w.chipShows, windowsAs: w.textMode ? "names" : "icons", settingsProblem: d.settingsProblem, luaLayouts: d.luaLayouts,
        glyph: w.layoutGlyph, regular: d.regular, overlays: d.overlays, actionError: d.actionError })
    }
    function click(name: string): string {
      var g = chip(name)
      if (!g) return "no chip " + name
      w.selectWorkspace(g)
      return "clicked " + name
    }
    function layout(): string { w.cycleLayout(); return "layout" }
    function press(button: string): string { w.layoutButtonPressed(button === "right" ? Qt.RightButton : Qt.LeftButton); return button }
    function menu(): string {
      var m = w.layoutMenu
      return JSON.stringify({ open: m.open, cursor: m.cursor, modes: m.layouts.map(function(l) { return l.mode }) })
    }
    function pick(index: int): string { w.layoutMenu.pick(index); return "picked " + index }
    function menuItems(): string { return JSON.stringify(w.layoutMenu.items.map(function(i) { return i.type + (i.name ? ":" + i.name : "") })) }
    function menuSaveAs(name: string): string { return w.layoutMenu.saveAs(name) ? "saved" : w.layoutMenu.nameError }
    function savePattern(name: string): string { return w.savePattern(name) || "ok" }
    function openPattern(name: string): bool { return w.openPattern(name) }
    function patterns(): string { return JSON.stringify(w.diagnostics().patterns) }
    function panelDelete(name: string): string { return String(w.settingsPanel.pressDelete(name)) + "|" + w.settingsPanel.confirmDelete }
    function panelRename(old: string, name: string): string { w.settingsPanel.startRename(old); return String(w.settingsPanel.finishRename(old, name)) + "|" + w.settingsPanel.nameError }
    // Whether keys go to a text field being edited (not to the panel's cursor).
    // (Offscreen nothing has focus: this sets what a field's focus sets.)
    function panelFieldFocus(on: bool): bool { w.settingsPanel.fieldFocused = on; return w.settingsPanel.keysToField }
    function setLayout(mode: string): string { w.setLayout(mode); return mode }
    function restore(title: string): string {
      var windows = w.minimizedWindows
      for (var i = 0; i < windows.length; i++) if (String(windows[i].title) === title) { w.restoreWindow(windows[i]); return "restore " + title }
      return "no minimized " + title
    }
    function minimizedCount(): int { return w.minimizedWindows.length }
    function restoreTo(title: string, id: int): string {
      var windows = w.minimizedWindows
      for (var i = 0; i < windows.length; i++) if (String(windows[i].title) === title) { w.restoreWindowTo(windows[i], id); return "restore " + title }
      return "no minimized " + title
    }
    function refresh(): string { w.refresh(); return "refresh" }
    // The panel's step on the chipShows row (its options, in its order).
    function cycleDisplay(): bool { return w.stepSetting("chipShows", ["both", "name", "windows"], 1) }
    // U7: what each chip draws (diagnostics' geometry and labels).
    function chips(): string { var d = w.diagnostics(); return JSON.stringify({ geometry: d.geometry, labels: d.labels, strip: d.minimizedLabels }) }
    function rightClickChip(name: string): string { var g = chip(name); w.openSettings(null); return g ? "opened" : "no chip" }
    function settingsPanel(): string {
      var p = w.settingsPanel
      return JSON.stringify({ open: p.open, page: p.page, cursor: p.cursor, rows: p.rows.map(function(r) { return r.key || r.type }) })
    }
    function panelGo(page: string): string { w.settingsPanel.go(page); return w.settingsPanel.page }
    function panelBack(): string { w.settingsPanel.back(); return w.settingsPanel.page + "|" + w.settingsPanel.open }
    function panelTab(): string { w.settingsPanel.jumpToPattern(); return w.settingsPanel.page }
    function panelRowValue(key: string): string {
      var rows = w.settingsPanel.rows
      for (var i = 0; i < rows.length; i++) if (rows[i].key === key) return String(rows[i].value || "")
      return ""
    }
    function panelHelpText(): string { return w.settingsPanel.helpText }
    // Rows on every page whose explanation is missing (it would show its key).
    function panelHelpMissing(): string {
      var p = w.settingsPanel, missing = [], pages = ["main", "patterns", "oneWindow", "bar", "look", "icons", "spacing"]
      for (var i = 0; i < w.patternNames.length; i++) pages.push("pattern:" + w.patternNames[i])
      pages.push("ws:1")
      var start = p.page
      for (var j = 0; j < pages.length; j++) {
        p.go(pages[j])
        if (p.pageHelp.indexOf("help.") === 0) missing.push(pages[j])
        for (var k = 0; k < p.rows.length; k++) if (String(p.rows[k].help || "").indexOf("help.") === 0) missing.push(p.rows[k].key)
      }
      p.show(null)
      return missing.join(" ")
    }
    function panelMove(dy: int): int { w.settingsPanel.moveCursor(dy); return w.settingsPanel.cursor }
    function panelCursor(key: string): int {
      var rows = w.settingsPanel.rows
      for (var i = 0; i < rows.length; i++) if ((rows[i].key || rows[i].type) === key) w.settingsPanel.cursor = i
      return w.settingsPanel.cursor
    }
    function panelAdjust(step: int): string { w.settingsPanel.adjust(step); return "adjusted" }
    function panelActivate(): string { w.settingsPanel.activate(); return "activated" }
    function nameEdit(): string { return JSON.stringify({ editing: w.settingsPanel.editingId, error: w.settingsPanel.nameError }) }
    function nameFinish(id: int, text: string): bool { return w.settingsPanel.finishEdit(id, text) }
    function view(): string {
      return JSON.stringify({ iconSize: w.iconSize, iconSpacing: w.iconSpacing, right: w.layoutButtonRight, layoutText: w.layoutButtonText,
        overlays: w.shownOverlays.length, iconClick: w.iconClickFocusesWindow })
    }
    // A click on an icon the way Omarchy's bar delivers it: the pointer over
    // the icon (what its HoverHandler records), then a press on the chip.
    function clickIcon(workspace: string, title: string): string {
      var chip = w.chipItem(workspace)
      if (!chip) return "no chip " + workspace
      var tops = Hyprland.toplevels.values, address = ""
      for (var i = 0; i < tops.length; i++) if (String(tops[i].title) === title) address = String(tops[i].address)
      if (!address) return "no window " + title
      chip.pointerIcon = address
      chip.triggerPress(Qt.LeftButton)
      chip.pointerIcon = ""
      return "clicked " + title
    }
    // Remove the widget and add it back, with an empty bar entry (Omarchy
    // deletes the entry when a widget is removed).
    function readd(): string { barEntry = ({ id: "io.github.cwilliams5.kumiko" }); widgetLoader.active = false; widgetLoader.active = true; return "readded" }
    function readdWithEntry(): string { barEntry = ({ id: "io.github.cwilliams5.kumiko", slots: 3, iconSize: 30 }); widgetLoader.active = false; widgetLoader.active = true; return "readded" }
    // The widget removed (Kumiko turned off: Omarchy unloads it) and back.
    function unload(): string { widgetLoader.active = false; return "unloaded" }
    function load(): string { widgetLoader.active = true; return "loaded" }
    function load2(): string { widgetLoader2.active = true; return "loaded" }
    function unload2(): string { widgetLoader2.active = false; return "unloaded" }
    function alive2(): string { return w2 ? "yes" : "no" }
    function widgets(): int { return w ? w.patternEngine.diagnostics().widgets : (w2 ? w2.patternEngine.diagnostics().widgets : 0) }
    // A config reload as the widget sees it when Kumiko's Lua module isn't
    // loaded (the nested Hyprland always has it).
    function reloadedWithoutModule(): string { w.patternEngine.reloaded(false); return "reloaded" }
    function clearPatternError(): string { w.patternEngine.lastError = ""; return "cleared" }
    // As if the desktop entries weren't read yet (at login, for a moment).
    function setAppsKnown(on: bool): bool { w.patternEngine.appsKnown = on; return w.patternEngine.appsKnown }
    // R5: a bar that isn't the notifier when it starts (the other monitor's
    // is), then becomes it.
    function loadAsSecondBar(): string { widgetLoader.active = true; w.patternEngine.notifier = false; return "loaded" }
    function becomeNotifier(): string { w.patternEngine.notifier = true; return "notifier" }
    // Q5 (P13's race): two saves in a row, before the first write lands.
    function twoSaves(): string { w.saveSetting("iconSize", 21); w.saveSetting("iconSpacing", 7); return "saved" }
    function iconsCreated(): int { return w.iconsCreated }
    function panelDeleteKey(): string { w.settingsPanel.deleteKey(); return w.settingsPanel.confirmDelete }
    // The key events the panel's key catcher passes on: a release (a real one,
    // or one of a held key's repeats) and Enter.
    function panelKeyUp(autoRepeat: bool): string { w.settingsPanel.keyReleased(autoRepeat); return "up" }
    function panelEnter(): string { w.settingsPanel.activate(true); return w.settingsPanel.confirmDelete }
    function saveSettingNumber(key: string, value: int): bool { return w.saveSetting(key, value) }
    function patternField(name: string, field: string, value: string): bool { return w.changePattern(name, [field], value) }
    // As if Kumiko's Lua module weren't loaded (R40).
    function setLua(on: bool): bool { w.luaLayouts = on; return w.luaLayouts }
    function wheel(name: string, delta: int): string { var c = w.chipItem(name); if (!c) return "no chip"; c.wheelMoved(delta); return "wheel" }
  }
}
EOF

# --- the widget
export HOME=$nested_home XDG_CONFIG_HOME=$nested_home/.config XDG_STATE_HOME=$nested_home/.local/state XDG_CACHE_HOME=$nested_home/.cache XDG_DATA_HOME=$nested_home/.local/share
# An opening waits 8 s for its apps here (30 s for real): the deadline paths in reach.
export KUMIKO_CLAIM_SECONDS=8 KUMIKO_LEAVING_SECONDS=6
# A settings file from the start, empty: the defaults.
mkdir -p "$nested_home/.config/omarchy"; echo '{}' > "$nested_home/.config/omarchy/kumiko.json"
export HYPRLAND_INSTANCE_SIGNATURE=$nested_sig PATH="$dir/bin:$PATH" QT_QPA_PLATFORM=offscreen
# The nested desktop's private bus (nothing starts on it), never the real
# session's: Quickshell asks the bus for portals, accessibility and settings.
export DBUS_SESSION_BUS_ADDRESS=$nested_bus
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

# --- 2b. empty workspaces show, 1-5 like Omarchy's widget (U1)
check "empty workspaces 3, 4, 5 show" "3 4 5" "$(st | jq -r '[.regular[] | select(.id >= 3 and .id <= 5) | .label] | join(" ")')"
kj="$nested_home/.config/omarchy/kumiko.json"
jq '.workspacesShown = "inUse"' "$kj" > "$kj.tmp" && mv "$kj.tmp" "$kj"; settle 1
check "P8: in use only: just 1 and 2 (windows) show" "1 2" "$(st | jq -r '[.regular[] | select(.id > 0) | .label] | join(" ")')"
jq 'del(.workspacesShown)' "$kj" > "$kj.tmp" && mv "$kj.tmp" "$kj"; settle 1
ipc click 4 >/dev/null; settle 1
check "clicking empty workspace 4 goes there" 4 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
check "and it shows as the viewed one" true "$(st | jq -r '.regular[] | select(.id == 4) | .viewed')"
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle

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

# --- 6. Super+L from outside (Omarchy's script, run as the key does): the
# refresh it sends reaches Kumiko through the omarchy.workspaces target
nrun env PATH="$dir/bin:$PATH" HOME="$nested_home" XDG_STATE_HOME="$nested_home/.local/state" XDG_CONFIG_HOME="$nested_home/.config" \
  omarchy-hyprland-workspace-layout-toggle >/dev/null 2>&1; settle 1.5
check "after an outside toggle, workspace 1 floats (Hyprland's mode file)" floating "$(sed -n 's/.*mode = "\([a-z:-]*\)".*/\1/p' "$nested_home/.local/state/omarchy/workspace-layouts/1.lua" 2>/dev/null)"
check "and the widget shows floating, through Omarchy's refresh" floating "$(st | jq -r .layout)"

# --- 6b. the layout menu (U3, C1): left-click opens it; a pick sets the
# layout through Omarchy's own mode and file (bin/kumiko-layout)
modefile="$nested_home/.local/state/omarchy/workspace-layouts/1.lua"
filemode() { sed -n 's/.*mode = "\([a-z:-]*\)".*/\1/p' "$modefile" 2>/dev/null; }
ipc press left >/dev/null
check "left-click opens the layout menu" true "$(ipc menu | jq -r .open)"
check "it lists every layout, Kumiko's Lua ones too (module loaded)" "dwindle master monocle scrolling floating lua:kumiko-grid lua:kumiko-columns lua:kumiko-rows" "$(ipc menu | jq -r '.modes | join(" ")')"
check "the cursor starts on the current one (floating)" 4 "$(ipc menu | jq -r .cursor)"
ipc pick 1 >/dev/null; settle 1.5
check "a pick closes the menu" false "$(ipc menu | jq -r .open)"
check "master is set in Hyprland" master "$(neval 'return hl.get_workspace("1").tiled_layout')"
check "and saved in Omarchy's mode file" master "$(filemode)"
check "and the button shows it" master "$(st | jq -r .layout)"
ipc press left >/dev/null; ipc pick 0 >/dev/null; settle 1.5
check "tiling (the default) is set" dwindle "$(neval 'return hl.get_workspace("1").tiled_layout')"
check "and the mode file is gone (it follows the default, as Omarchy's toggle does)" gone "$([ -e "$modefile" ] && echo there || echo gone)"
check "the button shows tiling" dwindle "$(st | jq -r .layout)"
ipc press left >/dev/null; ipc pick 2 >/dev/null; settle 1.5
check "monocle is set" monocle "$(neval 'return hl.get_workspace("1").tiled_layout')"
ipc press left >/dev/null; ipc pick 4 >/dev/null; settle 1.5
check "floating is saved" floating "$(filemode)"
check "and asked Omarchy to load the title bars" yes "$(grep -q '^omarchy-restart-hyprctl' "$dir/calls.txt" && echo yes || echo no)"
n=$(wc -l < "$dir/calls.txt")
ipc setLayout 'master"); os.execute("touch /tmp/kumiko-pwned' >/dev/null; settle
check "a layout name Kumiko doesn't know does nothing" "$n" "$(wc -l < "$dir/calls.txt")"
ipc press left >/dev/null; ipc press left >/dev/null
check "clicking again closes the menu" false "$(ipc menu | jq -r .open)"

# --- 7. a special workspace: its chip opens and closes it
"$N" window sp special:scratchpad >/dev/null; settle
ndispatch 'hl.dsp.workspace.toggle_special("scratchpad")'; settle
check "the scratchpad chip shows" true "$(st | jq -r '[.overlays[] | select(.name == "special:scratchpad")] | length > 0')"
open_special() { nrun hyprctl monitors -j | jq -r '.[] | select(.name == "TEST-A") | .specialWorkspace.name'; }
before=$(open_special)
ipc click special:scratchpad >/dev/null; settle 1
check "clicking it toggles the scratchpad" yes "$([[ $(open_special) != "$before" ]] && echo yes || echo no)"
[[ -n $(open_special) ]] && { ipc click special:scratchpad >/dev/null; settle 1; }

# --- 8. a minimized window comes back to the workspace in view
"$N" window mini 1 >/dev/null; settle
mini=$(nrun hyprctl clients -j | jq -r '.[] | select(.title == "mini") | .address')
ndispatch "hl.dsp.window.tag({ tag = \"+omarchy-minimized-from-1\", window = \"address:$mini\" })"
ndispatch "hl.dsp.window.move({ workspace = \"special:minimized\", follow = false, window = \"address:$mini\" })"
ndispatch 'hl.dsp.focus({ workspace = "2" })'; settle 1
check "the widget lists the minimized window" 1 "$(ipc minimizedCount)"
ipc restore mini >/dev/null; settle 1.5
check "restored onto workspace 2 (the one in view)" 2 "$(nrun hyprctl clients -j | jq -r '.[] | select(.title == "mini") | .workspace.id')"
check "and focused" mini "$(nrun hyprctl activewindow -j | jq -r .title)"

# --- 9. a click that fails says so
check "no action error so far" "" "$(st | jq -r .actionError)"

# --- 10. the next Omarchy release's block file (monitors/workspaces) wins
check "block from Omarchy 4.5's file" 0 "$(st | jq -r .block)"
mkdir -p "$nested_home/.local/state/omarchy/monitors"
printf '1\tTEST-A\tTEST-A\n0\tTEST-B\tTEST-B\n' > "$nested_home/.local/state/omarchy/monitors/workspaces"
ipc refresh >/dev/null; settle
check "the newer file wins once it exists" 1 "$(st | jq -r .block)"
rm -f "$nested_home/.local/state/omarchy/monitors/workspaces"; ipc refresh >/dev/null; settle
check "and without it, 4.5's file again" 0 "$(st | jq -r .block)"

# --- 11. settings live in ~/.config/omarchy/kumiko.json (A5)
cfgfile="$nested_home/.config/omarchy/kumiko.json"
fileval() { jq -r --arg p "$1" 'getpath($p | split(".")) | if . == null then "-" else . end' "$cfgfile" 2>/dev/null; }
notes() { grep -c '^notify-send' "$dir/calls.txt"; }
check "the bar entry is never copied into kumiko.json" - "$(fileval displayMode)"
printf '{\n  "displayMode": "text"\n}\n' > "$cfgfile"; settle 1
check "an old displayMode in kumiko.json reads as what it meant (app names)" names "$(st | jq -r .windowsAs)"
check "cycling a choice saves the next one" true "$(ipc cycleDisplay)"
check "kumiko.json says name" name "$(fileval chipShows)"
ipc readd >/dev/null; settle 1
check "removed and added back, it remembers (no amnesia)" name "$(st | jq -r .chipShows)"
check "and the empty bar entry changed nothing" name "$(fileval chipShows)"

printf '{\n  "chipShows": "name",\n  "future": {"keep": true}\n}\n' > "$cfgfile"; settle
ipc cycleDisplay >/dev/null; settle
check "keys Kumiko doesn't know survive a save" true "$(fileval future.keep)"
check "and the change landed" windows "$(fileval chipShows)"

n0=$(notes)
printf '{ "chipShows": ' > "$cfgfile"; settle 1
check "a broken file is reported" yes "$([[ -n $(st | jq -r .settingsProblem) ]] && echo yes || echo no)"
check "a click saves nothing over it" false "$(ipc cycleDisplay)"
check "the broken file is untouched" '{ "chipShows": ' "$(cat "$cfgfile")"
check "one notification" $((n0 + 1)) "$(notes)"
printf '{\n  "chipShows": "both"\n}\n' > "$cfgfile"; settle 1
check "fixed, the problem clears" "" "$(st | jq -r .settingsProblem)"
check "and saving works again" true "$(ipc cycleDisplay)"
n1=$(notes)
: > "$cfgfile"; sleep 0.15; printf '{\n  "chipShows": "windows"\n}\n' > "$cfgfile"; settle 1
check "an editor's in-place save sends no notification" "$n1" "$(notes)"
check "and is read" windows "$(st | jq -r .chipShows)"

# a symlinked file, re-pointed behind the watcher's back
mkdir -p "$dir/dotfiles"
printf '{\n  "chipShows": "both"\n}\n' > "$dir/dotfiles/a.json"
printf '{\n  "chipShows": "windows",\n  "fromB": 1\n}\n' > "$dir/dotfiles/b.json"
ln -sfn "$dir/dotfiles/a.json" "$cfgfile"; ipc readd >/dev/null; settle 1
check "a symlinked file is read" both "$(st | jq -r .chipShows)"
ln -sfn "$dir/dotfiles/b.json" "$cfgfile"
ipc cycleDisplay >/dev/null; settle
check "after the link is re-pointed, a save builds on the new target" both "$(jq -r .chipShows "$dir/dotfiles/b.json")"
check "and keeps what the new target had" 1 "$(jq -r .fromB "$dir/dotfiles/b.json")"
check "the old target is left alone" both "$(jq -r .chipShows "$dir/dotfiles/a.json")"

# a save that can't be written
rm -f "$cfgfile"; printf '{\n  "chipShows": "name"\n}\n' > "$cfgfile"; ipc readd >/dev/null; settle 1
chmod 444 "$cfgfile"; chmod 555 "$(dirname "$cfgfile")"
ipc cycleDisplay >/dev/null; settle 1
check "a failed save is reported" yes "$([[ $(st | jq -r .settingsProblem) == *"couldn't be saved"* ]] && echo yes || echo no)"
check "and the widget goes back to what's on disk" name "$(st | jq -r .chipShows)"
chmod 755 "$(dirname "$cfgfile")"; chmod 644 "$cfgfile"
ipc cycleDisplay >/dev/null; settle 1
check "once writable, saving works and the problem clears" "windows|" "$(fileval chipShows)|$(st | jq -r .settingsProblem)"
jq '.chipShows = "both"' "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 1

# --- 12. layoutClick: cycle makes a left-click cycle, like Super+L (U3)
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
before=$(st | jq -r .layout)
jq '.layoutClick = "cycle"' "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 1
ipc press left >/dev/null; settle 1.5
check "with layoutClick cycle, a click doesn't open the menu" false "$(ipc menu | jq -r .open)"
check "it cycles the layout instead" yes "$([[ $(st | jq -r .layout) != "$before" ]] && echo yes || echo no)"

# --- 13. the settings panel (U8) and its options (U2, U4, U5, U6)
ipc press right >/dev/null
check "right-click on the layout button opens Kumiko's settings" true "$(ipc settingsPanel | jq -r .open)"
check "P7: the main page: workspaces (how many show, each one), Patterns, then a row per set-and-forget group, the file" "workspacesShown slots ws:1 ws:2 ws:3 ws:4 ws:5 nav:patterns nav:bar nav:look nav:icons nav:spacing file" "$(ipc settingsPanel | jq -r '.rows | join(" ")')"
check "the groups' pages hold every other option" "layoutButtonSide layoutButtonShows layoutClick specialWorkspaces|chipShows showNumber activeStyle hoverHighlight tooltips|windowsAs iconsShown iconsOn iconSort iconClickFocusesWindow iconColour colourType focusedTrueColour dimIcons|iconSize iconSpacing workspaceSpacing chipPadding pillPadding labelGap" "$(for g in bar look icons spacing; do ipc panelGo $g >/dev/null; ipc settingsPanel | jq -r '.rows | join(" ")'; done | paste -sd'|')"
check "a group's row sums up its values" yes "$(ipc panelGo main >/dev/null; ipc settingsPanel >/dev/null; [[ $(ipc panelRowValue nav:bar) == *"·"* ]] && echo yes || echo no)"
ipc panelCursor ws:2 >/dev/null; ipc panelActivate >/dev/null
check "P7: Enter on a workspace opens its page: name and pattern" "ws:2|name:2 assign:2" "$(ipc settingsPanel | jq -r '"\(.page)|\(.rows | join(" "))"')"
check "P7: Esc goes back to the main page, the panel still open" "main|true" "$(ipc panelBack)"
check "P7: the patterns page (none yet: a hint, and the one-window apps)" "patternsHint nav:oneWindow" "$(ipc panelGo patterns >/dev/null; ipc settingsPanel | jq -r '.rows | join(" ")')"
ipc panelBack >/dev/null
check "P7: Esc on the main page closes the panel" "main|false" "$(ipc panelBack)"
ipc press right >/dev/null; [[ $(ipc settingsPanel | jq -r .open) == true ]] || ipc press right >/dev/null
ipc panelMove 1 >/dev/null; ipc panelMove 1 >/dev/null
check "down moves between rows" 1 "$(ipc settingsPanel | jq -r .cursor)"
ipc panelGo bar >/dev/null; ipc panelCursor layoutButtonSide >/dev/null; ipc panelAdjust 1 >/dev/null; settle
check "U2: right puts the layout button after the workspaces" "right|true" "$(fileval layoutButtonSide)|$(ipc view | jq -r .right)"
ipc panelCursor specialWorkspaces >/dev/null
check "U4/U7: special workspace chips are off by default" 0 "$(ipc view | jq -r .overlays)"
ipc panelActivate >/dev/null; settle
check "U4: turned on (glyph and icons), they show" "both|yes" "$(fileval specialWorkspaces)|$([[ $(ipc view | jq -r .overlays) -gt 0 ]] && echo yes || echo no)"
size0=$(ipc view | jq -r .iconSize)
ipc panelGo spacing >/dev/null; ipc panelCursor iconSize >/dev/null; ipc panelAdjust 4 >/dev/null; settle
check "U5: icon size saved" 20 "$(fileval iconSize)"
check "U5: and the icons grow" yes "$(awk -v a="$(ipc view | jq -r .iconSize)" -v b="$size0" 'BEGIN { print (a > b) ? "yes" : "no" }')"
ipc panelCursor iconSpacing >/dev/null; ipc panelAdjust -8 >/dev/null; settle
check "U5: icon spacing saved" 0 "$(fileval iconSpacing)"
ipc panelCursor iconSize >/dev/null; ipc panelAdjust 99 >/dev/null; settle
check "a number can't go past its range" 32 "$(fileval iconSize)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
ipc clickIcon Media w2 >/dev/null; settle 1
lastdispatch() { grep '^hyprctl dispatch' "$dir/calls.txt" | tail -1; }
check "U6: off (the default), a click on w2's icon is a click on its workspace" yes "$([[ $(lastdispatch) == *o.workspaces.focus* ]] && echo yes || echo no)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
ipc panelGo icons >/dev/null; ipc panelCursor iconClickFocusesWindow >/dev/null; ipc panelActivate >/dev/null; settle
check "U6: on, a click on w2's icon (as Omarchy's bar delivers it)" "clicked w2" "$(ipc clickIcon Media w2)"; settle 1
check "U6: focuses that window itself (focus + raise)" yes "$([[ $(lastdispatch) == *alter_zorder* ]] && echo yes || echo no)"
check "U6: focuses w2 itself, on its workspace" "w2|2" "$(nrun hyprctl activewindow -j | jq -r '"\(.title)|\(.workspace.id)"')"
ipc panelGo main >/dev/null; ipc panelCursor file >/dev/null; ipc panelActivate >/dev/null; settle
check "the file row opens kumiko.json in Omarchy's editor launcher" yes "$(grep -q "^omarchy launch config editor $cfgfile" "$dir/calls.txt" && echo yes || echo no)"
check "and closes the panel" false "$(ipc settingsPanel | jq -r .open)"
ipc rightClickChip 1 >/dev/null
check "right-click on a workspace opens the settings too" true "$(ipc settingsPanel | jq -r .open)"
check "what a workspace shows is in the panel, on the Look page (no longer a right-click cycle)" yes "$(ipc panelGo look >/dev/null; ipc settingsPanel | jq -r '.rows | index("chipShows") != null | if . then "yes" else "no" end')"

# --- 14. names (B1, B2): Hyprland's own names, from kumiko.json
hname() { nrun hyprctl workspaces -j | jq -r --argjson id "$1" '.[] | select(.id == $id) | .name'; }
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
jq '.names = {"1": "Main", "4": "Com", "5": "e+1"}' "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 1.5
check "workspace 1 is named Main in Hyprland itself" Main "$(hname 1)"
check "the bar shows Main" Main "$(st | jq -r '.regular[] | select(.id == 1) | .label')"
check "empty workspace 4 shows its name before it exists" Com "$(st | jq -r '.regular[] | select(.id == 4) | .label')"
check "a refused name (e+1) is ignored: 5 stays 5" 5 "$(st | jq -r '.regular[] | select(.id == 5) | .label')"
check "a name someone else set (Media on 2) is left alone" Media "$(hname 2)"
ipc click Com >/dev/null; settle 1.5
check "clicking Com goes to workspace 4" 4 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
check "which Hyprland now calls Com" Com "$(hname 4)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
jq 'del(.names["1"])' "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 1.5
check "a name taken out goes back to the number" 1 "$(hname 1)"
check "and Media (not Kumiko's) still stands" Media "$(hname 2)"

# --- 15. renaming from the settings panel (B3)
ipc press right >/dev/null; [[ $(ipc settingsPanel | jq -r .open) == true ]] || ipc press right >/dev/null
ipc panelGo ws:3 >/dev/null
ipc panelCursor name:3 >/dev/null; ipc panelActivate >/dev/null
check "Enter on a name row edits that workspace's name" 3 "$(ipc nameEdit | jq -r .editing)"
check "a name Hyprland could misread is refused" false "$(ipc nameFinish 3 'e+1')"
check "and says why" yes "$([[ $(ipc nameEdit | jq -r .error) == *selector* ]] && echo yes || echo no)"
check "a name another workspace has is refused" false "$(ipc nameFinish 3 'com')"
check "B3: while a name field has focus, keys go to it, not the cursor (j/k/h/l/x/space)" true "$(ipc panelFieldFocus true)"
check "B3: and otherwise the panel takes them" false "$(ipc panelFieldFocus false)"
check "a good name is saved" true "$(ipc nameFinish 3 'Chat')"; settle 1
check "kumiko.json has it" Chat "$(fileval names.3)"
check "and the bar shows it" Chat "$(st | jq -r '.regular[] | select(.id == 3) | .label')"
ipc panelGo ws:4 >/dev/null
ipc panelCursor name:4 >/dev/null; ipc panelActivate >/dev/null
check "clearing a name" true "$(ipc nameFinish 4 '')"; settle 1
check "takes it out of kumiko.json" - "$(fileval names.4)"
check "and the bar shows the number again" 4 "$(st | jq -r '.regular[] | select(.id == 4) | .label')"

# --- 16. two monitors (B4): the second monitor's workspaces are 11-20 and
# keep their own names through an unplug and a replug
jq '.names["11"] = "Desk"' "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 1
"$N" window deskwin 11 >/dev/null; settle 1.5
check "workspace 11 (TEST-B's first) is named Desk" Desk "$(hname 11)"
check "and sits on TEST-B" TEST-B "$(nrun hyprctl workspaces -j | jq -r '.[] | select(.id == 11) | .monitor')"
nrun hyprctl output remove TEST-B >/dev/null; settle 3
deskws() { nrun hyprctl clients -j | jq -r '.[] | select(.title == "deskwin") | "\(.workspace.id)|\(.workspace.name)|\(.monitor)"'; }
check "unplugged: Desk's window is on the laptop's screen, its workspace still named Desk" "Desk" "$(deskws | cut -d'|' -f2)"
guest=$(deskws | cut -d'|' -f1)
check "the bar on TEST-A lists it by name" Desk "$(st | jq -r --argjson id "${guest:-0}" '.regular[] | select(.id == $id) | .label')"
nrun hyprctl output create headless TEST-B >/dev/null; settle 3
check "plugged back: Desk returns to workspace 11, still named" "11|Desk" "$(deskws | cut -d'|' -f1,2)"
check "no two workspaces share a name" "" "$(nrun hyprctl workspaces -j | jq -r '[.[] | select(.id > 0) | .name] | group_by(.) | map(select(length > 1)) | .[][0]' | head -1)"

# --- 17. Kumiko's Lua layouts (D): Grid, Columns, Rows on workspace 6
check "Hyprland has the module" yes "$([[ $(neval 'return kumiko and kumiko.version or "none"') =~ ^[0-9]+\. ]] && echo yes || echo no)"
for g in g1 g2 g3; do "$N" window "$g" 6 >/dev/null; done
ndispatch 'hl.dsp.focus({ workspace = "6" })'; settle
geo() { nrun hyprctl clients -j | jq -r --arg t "$1" '.[] | select(.title == $t) | "\(.at[0]) \(.at[1]) \(.size[0]) \(.size[1])"'; }
jq '.layoutClick = "menu"' "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 1
ipc press left >/dev/null; ipc pick 5 >/dev/null; settle 1.5
check "Grid is set (Hyprland's Lua says so)" lua:kumiko-grid "$(neval 'return hl.get_workspace("6").tiled_layout')"
check "and saved in Omarchy's mode file" yes "$(grep -q 'mode = "lua:kumiko-grid"' "$nested_home/.local/state/omarchy/workspace-layouts/6.lua" && echo yes || echo no)"
check "the button reads it back (not hyprctl's misreport)" lua:kumiko-grid "$(st | jq -r .layout)"
# C3: Omarchy's own reader took a lua: mode for "no mode" and answered with
# the default layout once one was set; Kumiko reads Hyprland's Lua instead.
defaultfile="$nested_home/.local/state/omarchy/workspace-layouts/default.lua"
printf 'o.workspace_default({ default = "scrolling" })\n' > "$defaultfile"
ipc refresh >/dev/null; settle 1
check "C3: with a default layout set, Grid still reads as Grid" lua:kumiko-grid "$(st | jq -r .layout)"
printf 'o.workspace_default({ default = "floating" })\n' > "$defaultfile"
ndispatch 'hl.dsp.focus({ workspace = "8" })'; settle 1
check "C3: a workspace with no mode of its own follows a floating default" floating "$(st | jq -r .layout)"
rm -f "$defaultfile"; ipc refresh >/dev/null; settle 1
check "C3: and without a default, Hyprland's tiling" dwindle "$(st | jq -r .layout)"
ndispatch 'hl.dsp.focus({ workspace = "6" })'; settle 1
read -r x1 y1 w1 h1 <<<"$(geo g1)"; read -r x3 y3 w3 h3 <<<"$(geo g3)"
check "3 windows: two on top, the third below spanning both" yes "$([[ $y3 -gt $y1 && $w3 -gt $((w1 * 3 / 2)) ]] && echo yes || echo no)"
ndispatch 'hl.dsp.focus({ window = "title:g1" })'
neval 'kumiko.resize(-300, 0)' >/dev/null; settle
read -r _ _ w1b _ <<<"$(geo g1)"; read -r _ _ w2b _ <<<"$(geo g2)"
check "Super+Ctrl+minus's step moves the boundary: g1 narrower, g2 wider" yes "$([[ $w1b -lt $w1 && $w2b -gt $w1 ]] && echo yes || echo no)"
nrun hyprctl reload >/dev/null; settle 3
check "after a config reload the grid is still there" lua:kumiko-grid "$(neval 'return hl.get_workspace("6").tiled_layout')"
read -r _ _ w1c _ <<<"$(geo g1)"
check "D5: and keeps its sizes (g1 still narrower)" "$w1b" "$w1c"
check "D5: kept in the nested instance's own runtime folder" yes "$(f=$(neval 'return kumiko.weights_path()'); [[ $f == "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-weights" && -s $f ]] && echo yes || echo no)"
check "and the menu still offers it" true "$(st | jq -r '.luaLayouts // false')"
ipc press left >/dev/null; ipc pick 6 >/dev/null; settle 1.5
check "Columns" lua:kumiko-columns "$(neval 'return hl.get_workspace("6").tiled_layout')"
read -r _ ya _ _ <<<"$(geo g1)"; read -r _ yb _ _ <<<"$(geo g3)"
check "columns: side by side" "$ya" "$yb"
ipc press left >/dev/null; ipc pick 7 >/dev/null; settle 1.5
check "Rows" lua:kumiko-rows "$(neval 'return hl.get_workspace("6").tiled_layout')"
# A grid of two windows is one full row (Cody's first try found its resize
# did nothing: the one row was treated as a short last row).
ndispatch 'hl.dsp.window.close({ window = "title:g3" })'; settle 1
ipc press left >/dev/null; ipc pick 5 >/dev/null; settle 1.5
ndispatch 'hl.dsp.focus({ window = "title:g1" })'
read -r _ _ a1 _ <<<"$(geo g1)"
neval 'kumiko.resize(-100, 0)' >/dev/null; settle
read -r _ _ a2 _ <<<"$(geo g1)"; read -r _ _ b2 _ <<<"$(geo g2)"
check "grid of 2: Super+minus's step makes the focused window narrower" yes "$([[ $a2 -lt $a1 && $b2 -gt $a2 ]] && echo yes || echo no)"
check "the module counted the key and the message" yes "$([[ $(neval 'return kumiko.status()') == *"resize messages "[1-9]* ]] && echo yes || echo no)"

# (an empty string back from hyprctl repl reads "unknown request": use a word)
check "the module noted no errors" none "$(neval 'return #kumiko.errors > 0 and kumiko.errors[#kumiko.errors] or "none"')"

# --- 18. U7: how workspaces and their windows show (Cody's list)
setcfg() { jq "$1" "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 0.8; }
chip() { ipc chips | jq -c --arg ws "$1" '[.geometry[] | select(.workspace == $ws or .label == $ws)][0]'; }
addr() { nrun hyprctl clients -j | jq -r --arg t "$1" '.[] | select(.title == $t) | .address | sub("^0x"; "")'; }
order7() { # the icons on workspace 7, as titles
  local list a out=""
  list=$(ipc chips | jq -r '[.geometry[] | select(.workspace == "7" or .workspace == "Seven")][0].icons[]')
  for a in $list; do out+="$(nrun hyprctl clients -j | jq -r --arg a "0x${a#0x}" '.[] | select(.address == $a) | .title') "; done
  echo "${out% }"
}
iconof() { ipc chips | jq -r --arg a "$(addr "$1")" --arg k "$2" '[.labels[] | select(.address == $a)][0][$k]'; }
for u in ub ua uc; do "$N" window "$u" 7 >/dev/null; done
ndispatch 'hl.dsp.focus({ workspace = "7" })'
ndispatch 'hl.dsp.focus({ window = "title:ub" })'; ndispatch 'hl.dsp.focus({ window = "title:uc" })'; ndispatch 'hl.dsp.focus({ window = "title:ua" })'; settle
check "U7: the workspace in view has the pill (the default)" pill "$(chip 7 | jq -r .highlight)"
check "U7: the others have no highlight" none "$(chip 1 | jq -r .highlight)"
check "U7: icons in launch order (the default)" "ub ua uc" "$(order7)"
setcfg '.iconSort = "recent"'
check "U7: most recently used first" "ua uc ub" "$(order7)"
setcfg '.iconsShown = "active"'
check "U7: only the active window" "ua" "$(order7)"
setcfg '.iconsShown = "unminimized" | .iconsOn = "active"'
check "U7: icons only on the workspace in view: 7 has them" 3 "$(chip 7 | jq '.icons | length')"
check "U7: and 1 has none" 0 "$(chip 1 | jq '.icons | length')"
setcfg '.iconsOn = "inactive"'
check "U7: inactive only: 7 has none" 0 "$(chip 7 | jq '.icons | length')"
check "U7: and 1 has its own" yes "$([[ $(chip 1 | jq '.icons | length') -gt 0 ]] && echo yes || echo no)"
setcfg '.iconsOn = "all" | .iconSort = "launch"'
check "U7: the focused window's icon in true colour, the rest plain (the default)" "true plain" "$(iconof ua look) $(iconof ub look)"
check "U7: and the rest faded" "false true" "$(iconof ua dimmed) $(iconof ub dimmed)"
setcfg '.iconColour = "all" | .colourType = "theme"'
check "U7: all in the theme's colour" "theme theme" "$(iconof ua look) $(iconof ub look)"
setcfg '.focusedTrueColour = true'
check "U7: the focused one in true colour regardless" "true theme" "$(iconof ua look) $(iconof ub look)"
setcfg '.iconColour = "activeWorkspace" | .colourType = "grayscale" | .focusedTrueColour = false | .dimIcons = "inactiveWorkspaces"'
check "U7: grayscale on the workspace in view, plain elsewhere" "grayscale plain" "$(iconof ub look) $(iconof w1 look)"
check "U7: faded only on the others" "false true" "$(iconof ub dimmed) $(iconof w1 dimmed)"
setcfg '.dimIcons = "none"'
check "U7: none faded" "false false" "$(iconof ub dimmed) $(iconof w1 dimmed)"
setcfg '.names["7"] = "Seven"'
check "U7: a name" Seven "$(chip Seven | jq -r .label)"
setcfg '.showNumber = true'
check "U7: with its number" "7 Seven" "$(chip Seven | jq -r .label)"
setcfg '.showNumber = false | .chipShows = "windows"'
check "U7: windows only: no name on a workspace with windows" false "$(chip Seven | jq -r .nameShown)"
check "U7: an empty one still shows its name" true "$(chip 5 | jq -r .nameShown)"
setcfg '.chipShows = "name"'
check "U7: name only: no icons" 0 "$(chip Seven | jq '.icons | length')"
setcfg '.chipShows = "both" | .activeStyle = "outline"'
check "U7: an outline" outline "$(chip Seven | jq -r .highlight)"
w0=$(chip Seven | jq -r '"\(.width) \(.highlightWidth)"')
setcfg '.pillPadding = 4'
check "P12: pill padding widens the pill, not the workspace" yes "$(chip Seven | jq -r --arg w0 "$w0" '($w0 | split(" ") | map(tonumber)) as $b | if .width == $b[0] and .highlightWidth > $b[1] then "yes" else "no" end')"
setcfg 'del(.pillPadding)'
setcfg '.activeStyle = "bold"'
check "U7: bold only: no box" none "$(chip Seven | jq -r .highlight)"
setcfg '.specialWorkspaces = "both"'
check "U7: the scratchpad chip: its glyph and its window's icon" "true|1" "$(chip special:scratchpad | jq -r '"\(.nameShown)|\(.icons | length)"')"
setcfg '.specialWorkspaces = "icons"'
check "U7: icons only: no glyph" "false|1" "$(chip special:scratchpad | jq -r '"\(.nameShown)|\(.icons | length)"')"
setcfg '.specialWorkspaces = "none"'
check "U7: none: no chip" null "$(chip special:scratchpad)"
setcfg '.specialWorkspaces = "both"'
setcfg '.layoutButtonShows = "text"'
check "U7: the layout button can show the layout's name" yes "$([[ $(ipc view | jq -r .layoutText) =~ ^(Tiling|Master|Monocle|Scrolling|Floating|Grid|Columns|Rows)$ ]] && echo yes || echo no)"
setcfg '.layoutButtonShows = "both"'
check "U7: or its icon and name" yes "$([[ $(ipc view | jq -r .layoutText) == *" "* ]] && echo yes || echo no)"
setcfg 'del(.layoutButtonShows)'
check "U7: tooltips on (the default)" true "$(chip Seven | jq -r .tooltip)"
setcfg '.tooltips = false'
check "U7: tooltips off" false "$(chip Seven | jq -r .tooltip)"
wide=$(chip Seven | jq -r .width)
setcfg '.chipPadding = 0 | .iconSpacing = 0 | .labelGap = 0'
check "U7: smooshed: the workspace gets narrower" yes "$(awk -v a="$(chip Seven | jq -r .width)" -v b="$wide" 'BEGIN { print (a < b) ? "yes" : "no" }')"
# a minimized window: on its home workspace with iconsShown "all", in the strip otherwise
uc=$(addr uc)
ndispatch "hl.dsp.window.tag({ tag = \"+omarchy-minimized-from-7\", window = \"address:0x$uc\" })"
ndispatch "hl.dsp.window.move({ workspace = \"special:minimized\", follow = false, window = \"address:0x$uc\" })"; settle
check "U7: minimized, uc leaves workspace 7's icons" "ub ua" "$(order7)"
check "U7: and is in the strip" yes "$(ipc chips | jq -r --arg a "$uc" 'if any(.strip[]; .address == $a) then "yes" else "no" end')"
setcfg '.iconsShown = "all"'
check "U7: all: uc is back among 7's icons" "ub ua uc" "$(order7)"
check "U7: faded, marked minimized" "true true" "$(iconof uc dimmed) $(iconof uc minimized)"
check "U7: and not in the strip" no "$(ipc chips | jq -r --arg a "$uc" 'if any(.strip[]; .address == $a) then "yes" else "no" end')"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
ipc clickIcon Seven uc >/dev/null; settle 1.5
check "U7: its icon brings it back to workspace 7, focused" "7|uc" "$(nrun hyprctl activewindow -j | jq -r '"\(.workspace.id)|\(.title)"')"
[[ $(ipc settingsPanel | jq -r .open) == true ]] && qs ipc -p "$dir/cfg" call kumiko settings >/dev/null 2>&1; settle 0.3
qs ipc -p "$dir/cfg" call kumiko settings >/dev/null 2>&1; settle 0.3
check "omarchy-shell kumiko settings opens the settings panel" true "$(ipc settingsPanel | jq -r .open)"
qs ipc -p "$dir/cfg" call kumiko layoutMenu >/dev/null 2>&1; settle 0.3
check "omarchy-shell kumiko layoutMenu opens the layout menu" true "$(ipc menu | jq -r .open)"
qs ipc -p "$dir/cfg" call kumiko layoutMenu >/dev/null 2>&1; settle 0.3
qs ipc -p "$dir/cfg" call kumiko settings >/dev/null 2>&1; settle 0.3
check "and again closes it" false "$(ipc settingsPanel | jq -r .open)"
setcfg '.iconsShown = "unminimized" | .tooltips = true | .activeStyle = "pill" | del(.chipPadding, .iconSpacing, .labelGap, .iconColour, .colourType, .dimIcons, .iconSort)'

# --- 19. Patterns (phase E): save, open (here, bring, start), arrange,
# keep here, first visit. Test apps are test-alpha/-beta/-gamma (entries in
# the scratch HOME); a started one comes from the uwsm-app stand-in.
pat() { jq -r --arg p "$1" 'getpath($p | split(".")) | if . == null then "-" else (if type == "array" or type == "object" then tojson else tostring end) end' "$cfgfile" 2>/dev/null; }
wsof() { nrun hyprctl clients -j | jq -r --arg t "$1" '[.[] | select(.title == $t)][0].workspace.id'; }
xof() { nrun hyprctl clients -j | jq -r --arg t "$1" '[.[] | select(.title == $t)][0].at[0]'; }
engine() { ipc patterns | jq -r "$1"; }
# An opening that never ends is a failure, not a pause.
waitidle() { sleep 0.5; for _ in $(seq 160); do [[ $(engine .busy) == false ]] && return 0; sleep 0.25; done; echo "FAIL  an opening was still busy after 40 s"; failed=$((failed + 1)); return 1; }
editcfg() { jq "$1" "$cfgfile" > "$cfgfile.tmp" && mv "$cfgfile.tmp" "$cfgfile"; settle 1.2; }
check "E4: the session's files exist from the start, even listing nothing" "yes yes" "$([[ -f $XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-opened ]] && echo yes || echo no) $([[ -f $XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-rules ]] && echo yes || echo no)"
"$N" window alpha 8 >/dev/null; "$N" window beta 8 >/dev/null
ndispatch 'hl.dsp.focus({ workspace = "8" })'; settle
ipc setLayout lua:kumiko-columns >/dev/null; settle 1.5
ndispatch 'hl.dsp.focus({ window = "title:alpha" })'
neval 'kumiko.resize(200, 0)' >/dev/null; settle
check "E2: Save as a pattern from the menu" saved "$(ipc menuSaveAs Duo)"; waitidle; settle
check "E2: the pattern holds the layout" lua:kumiko-columns "$(pat patterns.Duo.layout)"
check "E2: its sizes (alpha's column wider)" yes "$(jq -r '.patterns.Duo.weights.cols | if .[0] > .[1] then "yes" else "no" end' "$cfgfile")"
check "E2: its apps, left to right, with their classes" '["test-alpha","test-beta"]|["test-alpha","test-beta"]' "$(jq -c '[.patterns.Duo.places[].app]' "$cfgfile")|$(jq -c '[.patterns.Duo.places[].class]' "$cfgfile")"
check "E2: a new pattern starts another when an app is open elsewhere (Cody)" new "$(pat patterns.Duo.alreadyOpen)"
# Saved again while Hyprland doesn't answer the sizes query: refused, and
# the pattern keeps the sizes it had (never replaced by none).
duo_cols=$(jq -c .patterns.Duo.weights.cols "$cfgfile")
printf 'workspace_weights' > "$dir/fail-once-weights"
mark=$(wc -l < "$dir/calls.txt")
ipc savePattern Duo >/dev/null; waitidle; settle
check "M1: sizes unread: not saved, the old sizes kept" "$duo_cols|yes" "$(jq -c .patterns.Duo.weights.cols "$cfgfile")|$([[ $(engine .lastError) == "Couldn't read the layout's sizes"* ]] && echo yes || echo "no: $(engine .lastError)")"
check "M1: and the on-screen display says so" 1 "$(tail -n +"$((mark + 1))" "$dir/calls.txt" | grep -c "osd show .*Couldn't read the layout's sizes")"
ipc clearPatternError >/dev/null
editcfg '.patterns.Duo.alreadyOpen = "bring"'
check "E2: a name Hyprland could misread is refused" yes "$([[ $(ipc savePattern 'e+1') == *selector* ]] && echo yes || echo no)"
check "E6: the menu lists it" '["open:Duo","save"]' "$(ipc menuItems | jq -c '[.[] | select(startswith("layout") | not)]')"
editcfg '.patterns.Duo.showInMenu = false'
check "per pattern: Show in the layout menu off, it's not listed" '["save"]' "$(ipc menuItems | jq -c '[.[] | select(startswith("layout") | not)]')"
editcfg '.patterns.Duo.showInMenu = true'
# Open on workspace 9, where beta already is: alpha is brought from 8, and
# the two are put in the pattern's order (alpha arrives second, goes left).
nrun hyprctl dispatch 'hl.dsp.window.move({ workspace = "9", follow = false, window = "title:beta" })' >/dev/null
ndispatch 'hl.dsp.focus({ workspace = "9" })'; settle
check "E4: open Duo here" true "$(ipc openPattern Duo)"; waitidle; settle
check "E4: alpha was brought from 8" 9 "$(wsof alpha)"
check "E4: beta, already here, stayed" 9 "$(wsof beta)"
check "E3: Columns, from the pattern" lua:kumiko-columns "$(neval 'return hl.get_workspace("9").tiled_layout')"
check "P4: alpha on the left (it arrived second, into its held place)" yes "$([[ $(xof alpha) -lt $(xof beta) ]] && echo yes || echo no)"
check "P4: the places were held, then let go" "yes yes" "$(grep -q 'kumiko.reserve(9, { "test-alpha", "test-beta" }, 23)' "$dir/calls.txt" && echo yes || echo no) $(grep -q 'kumiko.release(9)' "$dir/calls.txt" && echo yes || echo no)"
check "P4: no swap was needed to put them in order" 0 "$(grep -c '^hyprctl dispatch hl.dsp.window.swap' "$dir/calls.txt")"
check "E3: the pattern's sizes (alpha wider)" yes "$(nrun hyprctl clients -j | jq -r '[.[] | select(.title == "alpha" or .title == "beta")] | sort_by(.at[0]) | if .[0].size[0] > .[1].size[0] then "yes" else "no" end')"
check "E4: what it did" "here 1, brought 1, started 0" "$(engine .lastResult | sed -E 's/.*: ([0-9]+) here, ([0-9]+) brought, ([0-9]+) started.*/here \1, brought \2, started \3/')"
# A missing app is started; its claim sends it here; then the claim ends.
ndispatch 'hl.dsp.window.close({ window = "title:alpha" })'; settle 1
ndispatch 'hl.dsp.focus({ workspace = "10" })'; settle
ipc openPattern Duo >/dev/null; waitidle; settle
check "P5: while it opened, Omarchy's on-screen display said so, with progress" yes "$(grep -q 'omarchy-shell osd show .*Opening Duo.*"max":2' "$dir/calls.txt" && echo yes || echo no)"
check "P5: and when it was done" yes "$(grep -q 'omarchy-shell osd show .*Duo is ready' "$dir/calls.txt" && echo yes || echo no)"
check "E4: alpha, not open anywhere, was started (as Omarchy starts apps)" yes "$(grep -q '^uwsm-app -- gtk-launch test-alpha.desktop' "$dir/calls.txt" && echo yes || echo no)"
check "E4: its window, with no rule of its own, opened here (the claim)" 10 "$(wsof launched-alpha)"
check "E4: beta was brought" 10 "$(wsof beta)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
nrun hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id test-alpha --title later-alpha -e sh -c 'sleep 36000'\")" >/dev/null; sleep 1.5
check "E4: afterwards the claim is off: another alpha opens where you are" 1 "$(wsof later-alpha)"
check "E4: no claim left on Kumiko's list" "" "$(engine '.rules | map(select(startswith("kumiko-claim"))) | join(" ")')"
# alreadyOpen "new": another is started though beta is open.
editcfg '.patterns.Duo.alreadyOpen = "new"'
ndispatch 'hl.dsp.focus({ workspace = "5" })'; settle
ipc openPattern Duo >/dev/null; waitidle; settle
check "E4: with \"start another\", a beta started here" 5 "$(wsof launched-beta)"
check "E4: and the open beta stayed where it was" 10 "$(wsof beta)"
# Keep here (E5): beta's new windows open on workspace 10, Duo's home.
editcfg '.patterns.Duo.alreadyOpen = "bring" | .patterns.Duo.places[1].keep = "quiet" | .assign = {"10": "Duo"}'
check "E5: a keep rule for beta on 10" kumiko-keep-10-2 "$(engine '.rules | map(select(startswith("kumiko-keep"))) | join(" ")')"
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
nrun hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id test-beta --title kept-beta -e sh -c 'sleep 36000'\")" >/dev/null; sleep 1.5
check "E5: a new beta, started from 1, opens on 10" 10 "$(wsof kept-beta)"
check "E5: quietly: you stay on 1" 1 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
nrun hyprctl reload >/dev/null; settle 3
nrun hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id test-beta --title kept-beta2 -e sh -c 'sleep 36000'\")" >/dev/null; sleep 1.5
check "E5: after a config reload, the rule is back" 10 "$(wsof kept-beta2)"
editcfg '.patterns.Duo.places[1].keep = "off"'
nrun hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id test-beta --title free-beta -e sh -c 'sleep 36000'\")" >/dev/null; sleep 1.5
check "E5: keep off: the rule is turned off (beta opens where you are)" 1 "$(wsof free-beta)"
# First visit (E4): Solo assigned to workspace 4, emptied first; going there
# opens it, once a session.
editcfg '.patterns.Solo = {"places": [{"app": "test-gamma", "class": "test-gamma"}]} | .assign["4"] = "Solo"'
for t in $(nrun hyprctl clients -j | jq -r '.[] | select(.workspace.id == 4) | .address'); do nrun hyprctl dispatch "hl.dsp.window.move({ workspace = \"3\", follow = false, window = \"address:$t\" })" >/dev/null; done
ndispatch 'hl.dsp.focus({ workspace = "4" })'; waitidle; settle
check "E4: the first visit to 4 opens Solo (gamma started there)" 4 "$(wsof launched-gamma)"
check "E4: the session remembers it" yes "$(engine '.opened | index(4) != null | if . then "yes" else "no" end')"
ndispatch 'hl.dsp.window.close({ window = "title:launched-gamma" })'; settle 1
ndispatch 'hl.dsp.focus({ workspace = "1" })'; ndispatch 'hl.dsp.focus({ workspace = "4" })'; waitidle; settle
check "E4: a second visit opens nothing" 1 "$(grep -c '^uwsm-app -- gtk-launch test-gamma.desktop' "$dir/calls.txt")"
check "E4: the opened list is in the session's runtime folder" yes "$(grep -qx 4 "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-opened" && echo yes || echo no)"
# When a pattern opens (P6): every visit fills in what's missing; by hand
# never on a visit; "only if empty" leaves a workspace with windows alone.
gammas() { grep -c '^uwsm-app -- gtk-launch test-gamma.desktop' "$dir/calls.txt"; }
editcfg '.patterns.Solo.opens = "everyVisit"'
ndispatch 'hl.dsp.focus({ workspace = "1" })'; ndispatch 'hl.dsp.focus({ workspace = "4" })'; waitidle; settle
check "P6: every visit: gamma, closed, is started again" 2 "$(gammas)"
osds=$(grep -c 'omarchy-shell osd show' "$dir/calls.txt")
ndispatch 'hl.dsp.focus({ workspace = "1" })'; ndispatch 'hl.dsp.focus({ workspace = "4" })'; waitidle; settle
check "P6: every visit, all there: nothing started" 2 "$(gammas)"
check "P5: a visit that finds everything there shows nothing" "$osds" "$(grep -c 'omarchy-shell osd show' "$dir/calls.txt")"
nrun hyprctl dispatch 'hl.dsp.window.close({ window = "title:launched-gamma" })' >/dev/null; settle 1
editcfg '.patterns.Solo.ifNotEmpty = "empty"'
"$N" window stranger 4 >/dev/null
ndispatch 'hl.dsp.focus({ workspace = "1" })'; ndispatch 'hl.dsp.focus({ workspace = "4" })'; waitidle; settle
check "P6: only if empty: another window there, so nothing opens" 2 "$(gammas)"
check "P6: and it says why" yes "$([[ $(engine .lastResult) == *unopened* ]] && echo yes || echo no)"
editcfg '.patterns.Solo.ifNotEmpty = "fill" | .patterns.Solo.opens = "manual"'
ndispatch 'hl.dsp.focus({ workspace = "1" })'; ndispatch 'hl.dsp.focus({ workspace = "4" })'; waitidle; settle
check "P6: by hand: a visit opens nothing" 2 "$(gammas)"
ipc openPattern Solo >/dev/null; waitidle; settle
check "P6: but asking does (by hand always fills in)" 3 "$(gammas)"
nrun hyprctl dispatch 'hl.dsp.window.close({ window = "title:launched-gamma" })' >/dev/null
nrun hyprctl dispatch 'hl.dsp.window.close({ window = "title:stranger" })' >/dev/null; settle 1
editcfg '.patterns.Solo.opens = "firstVisit"'
# The settings panel (E6).
ipc press right >/dev/null; [[ $(ipc settingsPanel | jq -r .open) == true ]] || ipc press right >/dev/null
check "P7: a pattern's page: name, when it opens, what it does, its apps, open, delete" "rename:Duo field:Duo:opens field:Duo:ifNotEmpty field:Duo:alreadyOpen menu:Duo keep:Duo:0 keep:Duo:1 open:Duo delete:Duo" "$(ipc panelGo pattern:Duo >/dev/null; ipc settingsPanel | jq -r '.rows | join(" ")')"
check "P7: the patterns page lists them, then the one-window apps" "pattern:Duo pattern:Solo nav:oneWindow" "$(ipc panelGo patterns >/dev/null; ipc settingsPanel | jq -r '.rows | join(" ")')"
ipc panelGo main >/dev/null
ipc panelCursor ws:4 >/dev/null
check "P7: Tab on workspace 4 goes straight to its pattern" pattern:Solo "$(ipc panelTab)"
check "P7: a workspace's page leads to its pattern" "assign:4 nav:pattern:Solo" "$(ipc panelGo ws:4 >/dev/null; ipc settingsPanel | jq -r '.rows[1:] | join(" ")')"
check "P7: every row on every page is explained" "" "$(ipc panelHelpMissing)"
ipc panelGo ws:4 >/dev/null
ipc panelCursor assign:4 >/dev/null; ipc panelAdjust 1 >/dev/null; settle
check "E6: stepping workspace 4's pattern past the last one: none" "-" "$(pat assign.4)"
check "E6: rename refuses a taken name" "false|There's already a pattern with that name" "$(ipc panelRename Solo duo)"
check "E6: rename" "true|" "$(ipc panelRename Duo Pair)"; settle
check "E6: the pattern has its new name, and its workspace's assignment followed" "-|Pair" "$(pat patterns.Duo)|$(pat assign.10)"
check "E6: delete asks first" "false|Solo" "$(ipc panelDelete Solo)"
sleep 0.5
check "E6: and deletes on the second press" "true|" "$(ipc panelDelete Solo)"; settle
check "E6: Solo is gone" "-" "$(pat patterns.Solo)"
# A one-window app (E4): "start another" can't, so it's moved here, you're
# brought back from where it pulled you, and it's remembered.
"$N" window solo 3 >/dev/null
editcfg '.patterns.Uno = {"places": [{"app": "test-solo", "class": "test-solo"}]}'
# ... but only once the move worked: a move Hyprland didn't take teaches nothing.
printf 'workspace = "2", follow = false' > "$dir/fail-once-learnmove"
ndispatch 'hl.dsp.focus({ workspace = "2" })'; settle
ipc openPattern Uno >/dev/null; waitidle; settle
check "L5: the move failed: not remembered as one-window" "3|null" "$(wsof solo)|$(jq -c .oneWindowApps "$cfgfile")"
ndispatch 'hl.dsp.focus({ workspace = "2" })'; settle
ipc openPattern Uno >/dev/null; sleep 1.5
check "E4: started again, the one-window app pulled you to its window (as Signal does)" 3 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
waitidle; settle
check "E4: no second window came, so the open one was moved here" 2 "$(wsof solo)"
check "E4: and you're back on 2" 2 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
check "E4: the app is remembered as one-window" '["test-solo"]' "$(jq -c .oneWindowApps "$cfgfile")"
nrun hyprctl dispatch 'hl.dsp.window.move({ workspace = "3", follow = false, window = "title:solo" })' >/dev/null; settle
n=$(grep -c '^uwsm-app -- gtk-launch test-solo.desktop' "$dir/calls.txt")
ipc openPattern Uno >/dev/null; waitidle; settle
check "E4: next time it's moved straight away, not started" "2|$n" "$(wsof solo)|$(grep -c '^uwsm-app -- gtk-launch test-solo.desktop' "$dir/calls.txt")"
# P11: the one-window page, and the user's own say per app.
ipc press right >/dev/null; [[ $(ipc settingsPanel | jq -r .open) == true ]] || ipc press right >/dev/null
check "P11: the one-window page: detection, wait, remember, then each app" "oneWindowDetect oneWindowSeconds oneWindowRemember" "$(ipc panelGo oneWindow >/dev/null; ipc settingsPanel | jq -r '.rows[0:3] | join(" ")')"
check "P11: the learned app is listed" yes "$(ipc settingsPanel | jq -r '.rows | if index("app:test-solo") != null then "yes" else "no" end')"
ipc panelCursor app:test-solo >/dev/null; ipc panelAdjust -1 >/dev/null; settle
check "P11: Several windows: on the never list, no longer learned" '["test-solo"]|[]' "$(jq -c .oneWindowNever "$cfgfile")|$(jq -c .oneWindowApps "$cfgfile")"
ipc panelAdjust -1 >/dev/null; settle
check "P11: One window: on the always list" '["test-solo"]|[]' "$(jq -c .oneWindowAlways "$cfgfile")|$(jq -c .oneWindowNever "$cfgfile")"
nrun hyprctl dispatch 'hl.dsp.window.move({ workspace = "3", follow = false, window = "title:solo" })' >/dev/null; settle
n=$(grep -c '^uwsm-app -- gtk-launch test-solo.desktop' "$dir/calls.txt")
ipc panelBack >/dev/null; ipc panelBack >/dev/null
ndispatch 'hl.dsp.focus({ workspace = "2" })'; ipc openPattern Uno >/dev/null; waitidle; settle
check "P11: always one window: moved, never started" "2|$n" "$(wsof solo)|$(grep -c '^uwsm-app -- gtk-launch test-solo.desktop' "$dir/calls.txt")"
# P13: hooks for keys of the user's own (Kumiko binds none).
ndispatch 'hl.dsp.focus({ workspace = "6" })'; settle
check "P13: openAssigned with no pattern says so" "this workspace has no pattern" "$(qs ipc -p "$dir/cfg" call kumiko openAssigned 2>/dev/null)"
qs ipc -p "$dir/cfg" call kumiko saveAssigned >/dev/null 2>&1; waitidle; settle 1
check "P13: saveAssigned with no pattern: one named after the workspace, assigned to it" "Workspace 6|yes" "$(pat assign.6)|$(jq -r 'if .patterns["Workspace 6"].places | length > 0 then "yes" else "no" end' "$cfgfile")"
check "P13: openAssigned opens it" "opening Workspace 6" "$(qs ipc -p "$dir/cfg" call kumiko openAssigned 2>/dev/null)"; waitidle
check "P13: a pattern's page shows the command for a key" yes "$(ipc panelGo 'pattern:Workspace 6' >/dev/null; [[ $(ipc panelHelpText) == *"openPattern 'Workspace 6'"* ]] && echo yes || echo no)"
check "E7: patterns reported no error" "" "$(engine .lastError)"
ipc readd >/dev/null; settle 1.5
check "E4: a restarted widget (as after a shell restart) isn't a new session" false "$(engine .sessionStart)"
check "E4: and still knows workspace 4 opened" yes "$(engine '.opened | index(4) != null | if . then "yes" else "no" end')"
# At login (a setting): the first shell of a session opens every assigned
# pattern, in view or not. (A missing opened file is a new session.)
editcfg '.patterns.Trio = {"places": [{"app": "test-gamma", "class": "test-gamma"}]} | .assign = {"7": "Trio"} | .patternsAtLogin = true'
rm -f "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-opened"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
ipc readd >/dev/null; settle 1.5; waitidle; settle
check "E4: at login (a setting), an assigned pattern opens though its workspace isn't in view" 7 "$(wsof launched-gamma)"
check "E4: and you stay where you are" 1 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
editcfg '.patternsAtLogin = false | del(.assign)'

# --- Strict review round 1 (docs/PLAN.md R1-R22)
nopen() { # nopen APP-ID TITLE: a window with no rule of the test's, where Hyprland puts it
  nrun hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id $1 --title $2 -e sh -c 'sleep 36000'\")" >/dev/null
  for _ in $(seq 80); do [[ $(wsof "$2") =~ ^[0-9]+$ ]] && return 0; sleep 0.1; done; return 1
}
since() { tail -n +"$(( $1 + 1 ))" "$dir/calls.txt"; }
# R1: hyprctl routes a request on "/--batch" (and other "/" words) anywhere
# in it: a name with one runs nothing, and no request Kumiko sends has a "/".
mark=$(wc -l < "$dir/calls.txt")
editcfg '.names["8"] = "x/--batch;eval kumikoPWN=1;"'
ndispatch 'hl.dsp.focus({ workspace = "8" })'; settle 1
check "R1: a name with /--batch runs nothing" nil "$(neval 'return tostring(kumikoPWN)')"
check "R1: it is only a name" "x/--batch;eval kumikoPWN=1;" "$(nrun hyprctl workspaces -j | jq -r '.[] | select(.id == 8) | .name')"
check "R1: no request from Kumiko had a /" 0 "$(since "$mark" | grep -E '^hyprctl (eval|repl|dispatch) ' | grep -v 'kumikoPWN)' | grep -c '/')"
editcfg 'del(.names["8"])'
# R18: the wheel moves along the row, as on Omarchy's own widget.
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
ipc wheel 1 -120 >/dev/null; settle
check "R18: a wheel notch down: the next workspace" 2 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
ipc wheel 1 120 >/dev/null; settle
check "R18: and back up" 1 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
# R13: a change of focus remakes no icons.
"$N" window fa 3 >/dev/null; "$N" window fb 3 >/dev/null
ndispatch 'hl.dsp.focus({ workspace = "3" })'; settle
n0=$(ipc iconsCreated)
for _ in 1 2 3 4; do ndispatch 'hl.dsp.focus({ window = "title:fa" })'; ndispatch 'hl.dsp.focus({ window = "title:fb" })'; done; settle
check "R13: eight focus changes remade no icons" "$n0" "$(ipc iconsCreated)"
# Q5 (P13's race): two saves in a row both land.
ipc twoSaves >/dev/null; settle 1
check "Q5: two saves in a row both land" "21|7" "$(jq -r '"\(.iconSize)|\(.iconSpacing)"' "$cfgfile")"
setcfg 'del(.iconSize, .iconSpacing)'
# A keep rule for what follows: beta, kept quietly on 5.
editcfg '.patterns.Keeper = {"places": [{"app": "test-beta", "class": "test-beta", "keep": "quiet"}]} | .patterns.Keeper.opens = "manual" | .assign = {"5": "Keeper"}'
settle 1
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-beta kept1
check "R6 setup: the keep rule holds (beta opened from 1 lands on 5)" 5 "$(wsof kept1)"
check "R6: Kumiko's Lua module gets the keep rules in a file" yes "$(grep -q "^kumiko-keep-5-1	5	1	test-beta$" "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-keep" && echo yes || echo no)"
# R6: Kumiko leaves Hyprland's config errors alone: no eval or repl after a
# reload (the module re-adds the keep rules itself) or on a workspace switch.
ncfg="$XDG_RUNTIME_DIR/kumiko-nested/hyprland.lua"
cp "$ncfg" "$dir/nested.lua.bak"
echo 'hl.config({ general = { kumiko_review_bogus = 1 } })' >> "$ncfg"
mark=$(wc -l < "$dir/calls.txt")
nrun hyprctl reload >/dev/null; settle 2
check "R6: the module is seen after the reload (hyprctl binds)" true "$(st | jq -r .luaLayouts)"
check "R6: a config error is still listed 2 s after a reload" yes "$(/usr/bin/env HYPRLAND_INSTANCE_SIGNATURE=$nested_sig /usr/bin/hyprctl configerrors | grep -q kumiko_review_bogus && echo yes || echo no)"
check "R6: and Kumiko sent no eval or repl" "" "$(since "$mark" | grep -E '^hyprctl (eval|repl)' | head -2)"
mark=$(wc -l < "$dir/calls.txt")
for ws in 3 1 9 1; do ndispatch "hl.dsp.focus({ workspace = \"$ws\" })"; done; settle 1
check "R6: four workspace switches: no eval, repl or process of Kumiko's" "" "$(since "$mark" | grep -vE '^hyprctl dispatch hl.dsp.focus\(\{ workspace' | grep -E '^(hyprctl|sh|sed)' | head -2)"
check "R6: the layout still reads right (9 is Columns)" lua:kumiko-columns "$(ndispatch 'hl.dsp.focus({ workspace = "9" })'; settle; st | jq -r .layout)"
check "R6: the module re-added the keep rule at the reload" 1 "$(neval 'return kumiko.kept')"
nopen test-beta kept2
check "R6: and it holds" 5 "$(wsof kept2)"
cp "$dir/nested.lua.bak" "$ncfg"; nrun hyprctl reload >/dev/null; settle 1.5
# R10: a claim another bar added a moment ago is its own; a stale one is
# turned off.
rules="$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-rules"
now=$(date +%s)
printf 'kumiko-claim-12-1\t%s\nkumiko-claim-13-1\t%s\n' "$now" "$((now - 600))" >> "$rules"; settle 1
mark=$(wc -l < "$dir/calls.txt")
editcfg '.patterns.Keeper.showInMenu = false'; settle 1
check "R10: a stale claim is turned off" yes "$(since "$mark" | grep -q 'kumiko-claim-13-1' && echo yes || echo no)"
check "R10: another bar's live claim is left alone" "" "$(since "$mark" | grep 'kumiko-claim-12-1' | head -1)"
check "R10: and stays listed" yes "$(grep -q '^kumiko-claim-12-1	' "$rules" && echo yes || echo no)"
# R2/R3: the widget removed mid-open takes back what it added.
editcfg '.patterns.Ghost = {"layout": "lua:kumiko-columns", "opens": "manual", "places": [{"app": "test-alpha", "class": "test-alpha"}, {"app": "test-ghost", "class": "test-ghost"}]}'
ndispatch 'hl.dsp.focus({ workspace = "8" })'; settle
ipc openPattern Ghost >/dev/null; sleep 2.5
check "R2 setup: opening, places held" true "$(neval 'return tostring(kumiko.reserved["8"] ~= nil)')"
mark=$(wc -l < "$dir/calls.txt")
ipc unload >/dev/null; settle 1.5
check "R2: the widget gone mid-open: its held places are let go" true "$(neval 'return tostring(kumiko.reserved["8"] == nil)')"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-ghost ghostly
check "R3: and its claim is off (a ghost window stays where it opens)" 1 "$(wsof ghostly)"
# (The module waits 6 s for a widget to come back before turning them off.)
sleep 6.5
nopen test-beta kept3
check "R3: and the keep rules are off" 1 "$(wsof kept3)"
check "R3: the module won't bring them back at a reload" 0 "$(wc -c < "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-keep")"
check "R3: the on-screen display says it stopped (not stuck on waiting)" yes "$(since "$mark" | grep -q 'osd show .*Stopped opening Ghost' && echo yes || echo no)"
check "R3: every progress message has an end" "" "$(grep -E '^omarchy-shell osd show .*"duration":0[,}]' "$dir/calls.txt" | head -1)"
ipc load >/dev/null; settle 2
nopen test-beta kept4
check "R3: the widget back: its keep rules too" 5 "$(wsof kept4)"
# R11: the one-window probe brings you back only if the app pulled you away:
# go somewhere yourself meanwhile and you stay there.
editcfg '.oneWindowAlways = [] | .oneWindowNever = [] | .oneWindowApps = [] | .oneWindowSeconds = 2'
nrun hyprctl dispatch 'hl.dsp.window.move({ workspace = "3", follow = false, window = "title:solo" })' >/dev/null; settle
ndispatch 'hl.dsp.focus({ workspace = "2" })'; settle
ipc openPattern Uno >/dev/null; sleep 1
ndispatch 'hl.dsp.focus({ workspace = "6" })'
waitidle; settle
check "R11: you went to 6 yourself while it opened: you stay on 6" 6 "$(nrun hyprctl activeworkspace -j | jq -r .id)"
check "R11: and the app was still moved to the pattern's workspace" 2 "$(wsof solo)"
editcfg 'del(.oneWindowSeconds)'
# R12: an automatic opening that changes nothing leaves the layout alone
# (no o.workspace_mode: it would undo a Super+L choice every visit).
editcfg '.patterns.Every = {"opens": "everyVisit", "layout": "master", "places": [{"app": "", "class": "test-fa"}]} | .assign = {"3": "Every"}'
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
mark=$(wc -l < "$dir/calls.txt")
ndispatch 'hl.dsp.focus({ workspace = "3" })'; waitidle; settle
check "R12: a visit that finds the pattern's app there sets no layout" "" "$(since "$mark" | grep 'o.workspace_mode' | head -1)"
# R38: in a Kumiko layout too: no places held and let go when nothing changes.
editcfg '.patterns.Every.layout = "lua:kumiko-columns"'
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
mark=$(wc -l < "$dir/calls.txt")
ndispatch 'hl.dsp.focus({ workspace = "3" })'; waitidle; settle
check "R38: an every-visit opening in a Kumiko layout that changes nothing sends no eval" "" "$(since "$mark" | grep -E '^hyprctl (eval|repl)' | head -1)"
editcfg 'del(.assign) | del(.patterns.Every)'
# R40: without the module, a Kumiko layout isn't written into Omarchy's mode file.
ipc setLua false >/dev/null
editcfg '.patterns.GridLess = {"opens": "manual", "layout": "lua:kumiko-grid", "places": [{"app": "", "class": "test-fa"}]}'
ndispatch 'hl.dsp.focus({ workspace = "3" })'; settle
mark=$(wc -l < "$dir/calls.txt")
ipc openPattern GridLess >/dev/null; waitidle; settle
check "R40: no module: the pattern's Kumiko layout isn't written" "" "$(since "$mark" | grep 'o.workspace_mode' | head -1)"
ipc setLua true >/dev/null
editcfg 'del(.patterns.GridLess)'
# Q4: the same app in two places waits for two windows (one window doesn't
# fill both): go elsewhere meanwhile, and the late second one still comes.
editcfg '.patterns.Twice = {"opens": "manual", "places": [{"app": "test-twice", "class": "test-twice"}, {"app": "test-twice", "class": "test-twice"}]}'
ndispatch 'hl.dsp.focus({ workspace = "10" })'; settle
ipc openPattern Twice >/dev/null; sleep 0.5
ndispatch 'hl.dsp.focus({ workspace = "1" })'
waitidle; settle
check "Q4: both windows of an app that's in two places came to its workspace" 2 "$(nrun hyprctl clients -j | jq '[.[] | select(.class == "test-twice" and .workspace.id == 10)] | length')"
editcfg 'del(.patterns.Twice)'
# R5: a bar that wasn't the notifier at login, made the notifier later
# (undocking), doesn't run the login openings again.
editcfg '.patterns.Late = {"opens": "login", "places": [{"app": "test-delta", "class": "test-delta"}]} | .assign = {"15": "Late"}'
ipc unload >/dev/null; settle 1
rm -f "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-opened"
ipc loadAsSecondBar >/dev/null; settle 1
printf '# Kumiko: workspaces whose pattern opened this session\n' > "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-opened"
ipc becomeNotifier >/dev/null; settle 2
check "R5: the session had started: nothing opened at login again" 0 "$(grep -c 'gtk-launch test-delta.desktop' "$dir/calls.txt")"
ipc readd >/dev/null; settle 1.5
editcfg 'del(.assign) | del(.patterns.Late) | del(.patterns.Ghost) | del(.patterns.Keeper)'

# --- Strict review round 2 (docs/PLAN.md R24-R43)
rules="$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-rules"
# R24: a bar entry holding Kumiko keys never reaches kumiko.json.
editcfg '.names["6"] = "Six"'
ipc readdWithEntry >/dev/null; settle 1.5
check "R24: a bar entry with Kumiko keys leaves kumiko.json alone" "Six|-" "$(pat names.6)|$(pat iconSize)"
ipc readd >/dev/null; settle 1.5
editcfg 'del(.names["6"])'
# R25: a named workspace is born with its name: no rename on each visit.
editcfg '.names["16"] = "Spare"'; settle 1
check "R25: the module gets the names in a file" yes "$(grep -q '^16	Spare$' "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-names" && echo yes || echo no)"
mark=$(wc -l < "$dir/calls.txt")
for _ in 1 2 3; do
  ndispatch 'hl.dsp.focus({ workspace = "16" })'
  born=$(nrun hyprctl workspaces -j | jq -r '.[] | select(.id == 16) | .name')
  ndispatch 'hl.dsp.focus({ workspace = "1" })'
done
check "R25: an empty named workspace is born with its name" Spare "$born"
check "R25: three visits, no rename" 0 "$(since "$mark" | grep -c 'workspace.rename')"
nrun hyprctl reload >/dev/null; settle 2.5
mark=$(wc -l < "$dir/calls.txt")
ndispatch 'hl.dsp.focus({ workspace = "16" })'; settle
check "R25: after a reload (the module re-added the names), still born with it" Spare "$(nrun hyprctl workspaces -j | jq -r '.[] | select(.id == 16) | .name')"
check "R25: and no eval or rename for it" "" "$(since "$mark" | grep -E '^hyprctl (eval|repl)|workspace.rename' | head -1)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
# R41: a module probe with no answer keeps the last answer.
echo 'binds -j' > "$dir/fail-once-binds"
mark=$(wc -l < "$dir/calls.txt")
nrun hyprctl reload >/dev/null; settle 3
check "R41: the probe failed once" yes "$(since "$mark" | grep -q '^FAULT hyprctl binds' && echo yes || echo no)"
check "R41: Grid, Columns and Rows still offered" true "$(st | jq -r .luaLayouts)"
check "R41: and no eval after the reload" "" "$(since "$mark" | grep -E '^hyprctl (eval|repl)' | head -1)"
# R37: an editor saving by rename (the file gone for a moment) resets nothing.
editcfg '.names["1"] = "Home"'; settle 1
mark=$(wc -l < "$dir/calls.txt")
# Gone for half a second each time: long enough for the watcher to see it
# missing, shorter than the second look Kumiko takes.
for _ in 1 2 3; do mv "$cfgfile" "$cfgfile~"; sleep 0.5; cp "$cfgfile~" "$cfgfile"; rm -f "$cfgfile~"; sleep 1.2; done; settle 1
check "R37: no name taken back, no name rules sent again" "" "$(since "$mark" | grep -E 'workspace.rename|workspace_rule' | head -1)"
check "R37: workspace 1 still named" Home "$(nrun hyprctl workspaces -j | jq -r '.[] | select(.id == 1) | .name')"
editcfg 'del(.names["1"])'
# R29: a number a guest holds (another monitor's workspace, here while that
# monitor is unplugged) gets no automatic opening of this slot's pattern.
editcfg '.patterns.Guest = {"opens": "everyVisit", "places": [{"app": "test-delta", "class": "test-delta"}]} | .assign = {"4": "Guest"}'
printf '4\t11\tTEST-B\n' > "$nested_home/.local/state/omarchy/monitor-workspaces-merged"; ipc refresh >/dev/null; settle 1
n=$(grep -c 'gtk-launch test-delta.desktop' "$dir/calls.txt")
ndispatch 'hl.dsp.focus({ workspace = "1" })'; ndispatch 'hl.dsp.focus({ workspace = "4" })'; settle 1.5
check "R29: a visit to a number a guest holds opens nothing" "$n" "$(grep -c 'gtk-launch test-delta.desktop' "$dir/calls.txt")"
rm -f "$nested_home/.local/state/omarchy/monitor-workspaces-merged"; ipc refresh >/dev/null; settle 1
editcfg 'del(.assign) | del(.patterns.Guest)'
ndispatch 'hl.dsp.focus({ workspace = "1" })'
# R34: Hyprland not answering is not "no windows".
editcfg '.patterns.Probe = {"opens": "manual", "places": [{"app": "test-alpha", "class": "test-alpha"}]}'
echo 'clients -j' > "$dir/fail-once-clients"
mark=$(wc -l < "$dir/calls.txt")
ipc savePattern Probe >/dev/null; settle 1.5
check "R34: a save whose window list failed keeps the pattern as it was" 1 "$(jq '.patterns.Probe.places | length' "$cfgfile")"
check "R34: and says it wasn't saved" yes "$(since "$mark" | grep -q '^omarchy-shell osd show' && echo yes || echo no)"
echo 'clients -j' > "$dir/fail-once-clients"
n=$(grep -c 'gtk-launch test-alpha.desktop' "$dir/calls.txt")
ipc openPattern Probe >/dev/null; settle 1.5
check "R34: an opening whose window list failed starts nothing" "$n" "$(grep -c 'gtk-launch test-alpha.desktop' "$dir/calls.txt")"
editcfg 'del(.patterns.Probe)'
# R31: a window's title changing all the time doesn't hold an opening up.
printf '#!/bin/sh\nwhile :; do printf "\\033]0;storm %%s\\007" "$(date +%%N)"; sleep 0.1; done\n' > "$nested_home/storm.sh"; chmod +x "$nested_home/storm.sh"
nrun hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id test-storm --title storm -e $nested_home/storm.sh\", { workspace = \"1\" })" >/dev/null; sleep 1.5
t1a=$(nrun hyprctl clients -j | jq -r '[.[] | select(.class == "test-storm")][0].title'); sleep 0.35
t1b=$(nrun hyprctl clients -j | jq -r '[.[] | select(.class == "test-storm")][0].title')
check "R31 setup: the storm window's title keeps changing" yes "$([[ -n $t1a && $t1a != null && $t1a != "$t1b" ]] && echo yes || echo "no: '$t1a' '$t1b'")"
# An app with no window anywhere, so the opening really has to wait for one.
editcfg '.patterns.Quick = {"opens": "manual", "places": [{"app": "test-delta", "class": "test-delta"}]}'
ndispatch 'hl.dsp.focus({ workspace = "10" })'; settle
n=$(grep -c 'gtk-launch test-delta.desktop' "$dir/calls.txt")
t0=$(date +%s%N); ipc openPattern Quick >/dev/null; waitidle; t1=$(date +%s%N)
check "R31 setup: the opening started its app" $((n + 1)) "$(grep -c 'gtk-launch test-delta.desktop' "$dir/calls.txt")"
check "R31: with a title changing ten times a second, the opening still ends at once (under 4 s)" yes "$( (( (t1 - t0) / 1000000 < 4000 )) && echo yes || echo "no: $(( (t1 - t0) / 1000000 )) ms")"
nrun hyprctl dispatch 'hl.dsp.window.close({ window = "class:test-storm" })' >/dev/null
editcfg 'del(.patterns.Quick)'
# R27: a place that has its window lets go of its claim. Q1: an opening whose
# app never comes ends at its deadline (8 s here).
editcfg '.patterns.Mix = {"opens": "manual", "places": [{"app": "test-alpha", "class": "test-alpha"}, {"app": "test-ghost", "class": "test-ghost"}]}'
ndispatch 'hl.dsp.focus({ workspace = "7" })'; settle
ipc openPattern Mix >/dev/null; sleep 2.5
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-alpha mine
check "R27: your own new window of an app already arrived stays where you opened it" 1 "$(wsof mine)"
waitidle; settle 1
check "Q1: an opening whose app never comes ends at its deadline" false "$(engine .busy)"
check "Q1: and its claims are gone" "" "$(grep '^kumiko-claim-7-' "$rules" | head -1)"
# R28: a claim whose turning off fails is turned off once it lapses. (An app
# that never opens and has no window anywhere: started, so claimed.)
editcfg '.patterns.Void = {"opens": "manual", "places": [{"app": "test-void", "class": "test-void"}]}'
printf '7 silent", enabled = false' > "$dir/fail-once-claimoff"
ndispatch 'hl.dsp.focus({ workspace = "7" })'; settle
ipc openPattern Void >/dev/null; waitidle
check "R28 setup: turning the claim off failed" yes "$(grep -q '^FAULT hyprctl eval .*kumiko-claim-7-' "$dir/calls.txt" && echo yes || echo no)"
check "R28: that claim is still listed (never confirmed off)" yes "$(grep -q '^kumiko-claim-7-' "$rules" && echo yes || echo no)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-void voidly
check "R28: before it lapses it still claims (Hyprland never turned it off)" 7 "$(wsof voidly)"
sleep 18
nopen test-void voidly2
check "R28: once it lapsed, the sweep turned it off" 1 "$(wsof voidly2)"
check "R28: and it's no longer listed" "" "$(grep '^kumiko-claim-7-' "$rules" | head -1)"
editcfg 'del(.patterns.Void)'
editcfg 'del(.patterns.Mix)'

# (Q2, a layout cycle from a bar whose monitor isn't focused, can't be tested
# here: offscreen the widget has no window, so its monitor is the focused one.)
# Q3: a settings file that can't be read pauses saving; nothing is written over it.
cp "$cfgfile" "$dir/kumiko.json.keep"; chmod 000 "$cfgfile"; settle 1.5
check "Q3: an unreadable file: a change isn't saved" false "$(ipc cycleDisplay)"
chmod 644 "$cfgfile"
check "Q3: and the file is as it was" yes "$(cmp -s "$cfgfile" "$dir/kumiko.json.keep" && echo yes || echo no)"
settle 1

# R32: an app that's only slow to open a second window (and doesn't raise the
# first) is neither moved nor learned as one-window; its window still comes.
editcfg '.oneWindowSeconds = 2 | .patterns.Slow = {"opens": "manual", "places": [{"app": "test-slowtwin", "class": "test-slowtwin"}]}'
"$N" window slowtwin 3 >/dev/null
ndispatch 'hl.dsp.focus({ workspace = "2" })'; settle
ipc openPattern Slow >/dev/null; waitidle; settle
check "R32: a slow app's open window wasn't moved" 3 "$(wsof slowtwin)"
check "R32: nor learned as one-window" no "$(jq -r 'if ((.oneWindowApps // []) | index("test-slowtwin")) != null then "yes" else "no" end' "$cfgfile")"
check "R32: and its new window came to the pattern's workspace" 2 "$(wsof slowtwin2)"
editcfg 'del(.oneWindowSeconds) | del(.patterns.Slow)'

# --- Redesign C: saves are edits on the file as it is on disk
# A save that failed (the folder read-only) and is tried again lands.
cfgdir=$(dirname "$cfgfile")
chmod 555 "$cfgdir"
ipc saveSettingNumber iconSize 23 >/dev/null; settle 1
check "C: a save into a read-only folder doesn't land" - "$(pat iconSize)"
chmod 755 "$cfgdir"; settle 0.5
ipc saveSettingNumber iconSize 23 >/dev/null; settle 1
check "C: the same change tried again lands" 23 "$(pat iconSize)"
setcfg 'del(.iconSize)'
# A pattern's place field Kumiko doesn't know survives an edit in the panel.
editcfg '.patterns.Edit = {"opens": "manual", "places": [{"app": "", "class": "test-fa", "mine": 7}]}'
ipc patternField Edit opens everyVisit >/dev/null; settle 1
check "C: one field edited, a place's unknown field kept" "everyVisit|7" "$(jq -r '"\(.patterns.Edit.opens)|\(.patterns.Edit.places[0].mine)"' "$cfgfile")"
editcfg 'del(.patterns.Edit)'

# --- Redesign A: a restart (the widget gone and back at once, as a shell
# restart or a plugin reload does) undoes and redoes nothing: one eval
# ("leaving"), the keep rules hold throughout, the records stay.
editcfg '.patterns.Keeper = {"opens": "manual", "places": [{"app": "test-beta", "class": "test-beta", "keep": "quiet"}]} | .assign = {"5": "Keeper"}'; settle 1
keep_before=$(cat "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-keep")
mark=$(wc -l < "$dir/calls.txt")
ipc unload >/dev/null; sleep 0.3; ipc load >/dev/null; sleep 7.5
check "A: a restart sends one eval, the leaving notice with this run's token" "1|1" "$(since "$mark" | grep -cE '^hyprctl eval')|$(since "$mark" | grep -cE 'kumiko.leaving\(6, "[0-9]+"\)')"
check "A: and the keep rules' record is untouched" yes "$([[ $(cat "$XDG_RUNTIME_DIR/hypr/$nested_sig/kumiko-keep") == "$keep_before" && -n $keep_before ]] && echo yes || echo no)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-beta kept5
check "A: and they still hold" 5 "$(wsof kept5)"

# Two bars (two monitors): one going while the other stays sends nothing
# shared; the keep rules, the names and their records stay.
rt="$XDG_RUNTIME_DIR/hypr/$nested_sig"
editcfg '.names["16"] = "Spare"'; settle 1
ipc load2 >/dev/null; settle 2
check "two bars: two widgets counted" "yes|2" "$(ipc alive2)|$(ipc widgets)"
mark=$(wc -l < "$dir/calls.txt")
ipc unload >/dev/null; sleep 7.5
check "two bars: one going sends no leaving notice" 0 "$(since "$mark" | grep -c 'kumiko.leaving')"
check "two bars: the keep and names records stay" yes "$(grep -q '^kumiko-keep-5-1' "$rt/kumiko-keep" && grep -q '^16	Spare$' "$rt/kumiko-names" && echo yes || echo no)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-beta kept5b
check "two bars: the keep rule still holds for the bar that stays" 5 "$(wsof kept5b)"
ipc load >/dev/null; settle 2; ipc unload2 >/dev/null; settle 1
check "two bars: back to one" "no|1" "$(ipc alive2)|$(ipc widgets)"

# A record emptied behind the widget's back (another bar's teardown, an
# older run): the next sync writes it again, and after that nothing is sent
# for new workspaces (a view never skips writing a record it just read).
: > "$rt/kumiko-keep"; : > "$rt/kumiko-names"
editcfg '.patterns.Keeper.showInMenu = false'; settle 1
check "records emptied elsewhere: written again by the next sync" yes "$(grep -q '^kumiko-keep-5-1' "$rt/kumiko-keep" && grep -q '^16	Spare$' "$rt/kumiko-names" && echo yes || echo no)"
mark=$(wc -l < "$dir/calls.txt")
for ws in 17 18 19; do ndispatch "hl.dsp.focus({ workspace = \"$ws\" })"; settle 0.4; done
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle 0.4
check "then new workspaces send no eval" 0 "$(since "$mark" | grep -cE '^hyprctl eval')"

# Without Kumiko's Lua module, a reload sends the keep rules and names again
# (Hyprland lost them), in one eval.
mark=$(wc -l < "$dir/calls.txt")
ipc reloadedWithoutModule >/dev/null; settle 1
check "no module, after a reload: the keep rules and names sent again" "1|1" "$(since "$mark" | grep -E '^hyprctl eval' | grep -c 'kumiko-keep-5-1')|$(since "$mark" | grep -E '^hyprctl eval' | grep -c 'default_name = "Spare"')"

# A keep rule whose turning off fails (Hyprland busy) isn't forgotten: it's
# sent again (by the retry, or a sync that comes sooner) and ends off.
mark=$(wc -l < "$dir/calls.txt")
printf '5 silent", enabled = false' > "$dir/fail-once-keepoff"
editcfg 'del(.assign)'; sleep 6
check "a keep rule's off failed, then was sent again" "1|yes" "$(since "$mark" | grep -c '^FAULT hyprctl eval.*5 silent", enabled = false')|$([[ $(since "$mark" | grep -cE '^hyprctl eval.*5 silent", enabled = false') -ge 2 ]] && echo yes || echo no)"
check "and it's no longer listed" no "$(grep -q '^kumiko-keep-5-1' "$rt/kumiko-rules" && echo yes || echo no)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-beta kept5c
check "a new window of the app opens where you are" 1 "$(wsof kept5c)"

# Without the module, Kumiko turned off (the last widget gone): keep rules
# off, names back to their numbers, both records emptied.
editcfg '.assign = {"5": "Keeper"}'; settle 1
ipc setLua false >/dev/null
mark=$(wc -l < "$dir/calls.txt")
ipc unload >/dev/null; settle 1.5
check "no module, turned off: keep rules off and names given back, in one eval" "1|1|1" "$(since "$mark" | grep -cE '^hyprctl eval')|$(since "$mark" | grep -E '^hyprctl eval' | grep -c 'kumiko-keep-5-1.*enabled = false')|$(since "$mark" | grep -E '^hyprctl eval' | grep -c 'workspace = "16", default_name = "16"')"
check "and both records emptied" "0|0" "$(wc -c < "$rt/kumiko-keep")|$(wc -c < "$rt/kumiko-names")"
ipc load >/dev/null; settle 2
editcfg 'del(.assign) | del(.patterns.Keeper) | del(.names["16"])'

# A key held down on a pattern arms the delete and never confirms it, however
# slow its repeats (Omarchy's delay is 250 ms, Hyprland's 600): only a press
# after the key was really let go confirms. Enter on "Delete pattern" too;
# clicks aren't held to it.
editcfg '.patterns.Held = {"opens": "manual", "places": []}'
ipc press right >/dev/null; [[ $(ipc settingsPanel | jq -r .open) == true ]] || ipc press right >/dev/null
ipc panelGo patterns >/dev/null; ipc panelCursor pattern:Held >/dev/null
ipc panelKeyUp false >/dev/null
armed=$(ipc panelDeleteKey); sleep 0.7
ipc panelKeyUp true >/dev/null; ipc panelDeleteKey >/dev/null; sleep 0.7
ipc panelKeyUp true >/dev/null; ipc panelDeleteKey >/dev/null; settle 1
check "held x (slow repeats): armed, not deleted" "Held|yes" "$armed|$(jq -r 'if .patterns.Held then "yes" else "no" end' "$cfgfile")"
ipc panelKeyUp false >/dev/null; ipc panelDeleteKey >/dev/null; settle 1
check "a press after letting go deletes it" null "$(jq -r '.patterns.Held' "$cfgfile")"
editcfg '.patterns.Held = {"opens": "manual", "places": []}'
ipc panelCursor pattern:Held >/dev/null; ipc panelActivate >/dev/null; settle
ipc panelCursor delete:Held >/dev/null
ipc panelKeyUp false >/dev/null
armed=$(ipc panelEnter); sleep 0.7; ipc panelKeyUp true >/dev/null; ipc panelEnter >/dev/null; settle 1
check "held Enter on Delete pattern: armed, not deleted" "Held|yes" "$armed|$(jq -r 'if .patterns.Held then "yes" else "no" end' "$cfgfile")"
ipc panelActivate >/dev/null; settle 1
check "a click confirms it (clicks don't repeat)" null "$(jq -r '.patterns.Held' "$cfgfile")"
ipc panelBack >/dev/null; ipc panelBack >/dev/null

# --- Round 5
# A kumiko.json Kumiko can't read when it starts (a typo, then a restart or
# login): it runs on defaults but changes nothing in Hyprland, and once the
# file is fixed there's nothing to redo.
editcfg '.patterns.Keeper = {"opens": "manual", "places": [{"app": "test-beta", "class": "test-beta", "keep": "quiet"}]} | .assign = {"5": "Keeper"} | .names["16"] = "Spare"'; settle 1
good=$(cat "$cfgfile"); keep_rec=$(cat "$rt/kumiko-keep"); names_rec=$(cat "$rt/kumiko-names")
ipc unload >/dev/null; sleep 0.3; printf '{ "names": ' > "$cfgfile"; sleep 0.3
printf 'kumiko-claim-9-1\t1\n' >> "$rt/kumiko-rules"   # a claim left by a crashed engine, long lapsed
mark=$(wc -l < "$dir/calls.txt")
ipc load >/dev/null; settle 3
check "unreadable at start: nothing sent, the records as they were" "0|yes" "$(since "$mark" | grep -cE '^hyprctl eval')|$([[ $(cat "$rt/kumiko-keep") == "$keep_rec" && $(cat "$rt/kumiko-names") == "$names_rec" && -n $keep_rec ]] && echo yes || echo no)"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
nopen test-beta kept5d
check "and the keep rule still holds" 5 "$(wsof kept5d)"
check "unreadable: the sweep waits (no timer every second)" false "$(engine .sweeping)"
# A reload without the module meanwhile: Hyprland lost the rules, and the
# records say so, so fixing the file sends them all again.
ipc reloadedWithoutModule >/dev/null; settle 1
check "unreadable, a reload without the module: the records emptied, nothing sent" "0|0|0" "$(wc -c < "$rt/kumiko-keep")|$(wc -c < "$rt/kumiko-names")|$(since "$mark" | grep -cE '^hyprctl eval')"
printf '%s\n' "$good" > "$cfgfile"; settle 2.5
check "fixed: read, the keep rules and names sent again, the stale claim off" "|1|1|no" "$(st | jq -r .settingsProblem)|$(since "$mark" | grep -E '^hyprctl eval' | grep -c 'kumiko-keep-5-1.*enabled = true')|$(since "$mark" | grep -E '^hyprctl eval' | grep -c 'default_name = "Spare"')|$(grep -q '^kumiko-claim-9-1' "$rt/kumiko-rules" && echo yes || echo no)"
editcfg 'del(.assign) | del(.patterns.Keeper) | del(.names["16"])'

# Openings wait for the desktop entries (at login they come a moment after
# the shell): nothing starts before, and the opening runs once they're read.
editcfg '.patterns.Gate = {"opens": "manual", "places": [{"app": "test-gate", "class": "test-gate"}]}'
ipc setAppsKnown false >/dev/null
ipc openPattern Gate >/dev/null; settle 1.5
check "before the desktop entries are read: nothing started" 0 "$(grep -c 'gtk-launch test-gate.desktop' "$dir/calls.txt")"
ipc setAppsKnown true >/dev/null; waitidle; settle
check "once they are: the opening runs" 1 "$(grep -c 'gtk-launch test-gate.desktop' "$dir/calls.txt")"

# An app whose desktop entry is gone: an opening by hand says it didn't open
# (never "ready", never silence).
editcfg '.patterns.Gone = {"opens": "manual", "places": [{"app": "test-uninstalled", "class": "test-uninstalled"}]}'
mark=$(wc -l < "$dir/calls.txt")
ipc openPattern Gone >/dev/null; waitidle; settle
check "an app no longer installed: the display names it" "yes|0" "$(since "$mark" | grep 'osd show' | grep -q "test-uninstalled didn't open" && echo yes || echo no)|$(since "$mark" | grep 'osd show' | grep -c 'is ready')"

# A double-click on Delete pattern is one gesture: it arms, and doesn't
# delete; a click a moment later does.
editcfg '.patterns.Dbl = {"opens": "manual", "places": []}'
ipc press right >/dev/null; [[ $(ipc settingsPanel | jq -r .open) == true ]] || ipc press right >/dev/null
ipc panelGo patterns >/dev/null; ipc panelCursor pattern:Dbl >/dev/null; ipc panelActivate >/dev/null; settle
ipc panelCursor delete:Dbl >/dev/null
ipc panelActivate >/dev/null; ipc panelActivate >/dev/null; settle 1
check "a double-click on Delete pattern: armed, not deleted" yes "$(jq -r 'if .patterns.Dbl then "yes" else "no" end' "$cfgfile")"
ipc panelActivate >/dev/null; settle 1
check "a click a moment later deletes it" null "$(jq -r '.patterns.Dbl' "$cfgfile")"
ipc panelBack >/dev/null; ipc panelBack >/dev/null

# A config reload while an opening waits for a slow app (Hyprland drops the
# rules Kumiko added): the widget hears it (Hyprland's event, then its probe
# for the module) and puts the claim back, so the app still lands in its
# place, wherever the user has gone meanwhile.
editcfg '.patterns.Late = {"opens": "manual", "places": [{"app": "test-late", "class": "test-late"}]}'
ndispatch 'hl.dsp.focus({ workspace = "8" })'; settle
mark=$(wc -l < "$dir/calls.txt")
ipc openPattern Late >/dev/null; sleep 1
nrun hyprctl reload >/dev/null; sleep 1
ndispatch 'hl.dsp.focus({ workspace = "1" })'
waitidle; settle
check "a reload mid-opening: the claim sent again after it" yes "$([[ $(since "$mark" | grep -E '^hyprctl eval' | grep -c 'kumiko-claim-8-1.*enabled = true') -ge 2 ]] && echo yes || echo no)"
check "and the slow app lands in its place" 8 "$(wsof launched-late)"

# A workspace passed through (Super+N in quick succession, the wheel) isn't
# a visit: its pattern opens only once it stays in view.
editcfg '.patterns.Pass = {"opens": "everyVisit", "places": [{"app": "test-pass", "class": "test-pass"}]} | .assign = {"6": "Pass"}'
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
nrun hyprctl dispatch 'hl.dsp.focus({ workspace = "6" })' >/dev/null; nrun hyprctl dispatch 'hl.dsp.focus({ workspace = "1" })' >/dev/null; settle 1.5
check "passed through: not a visit" 0 "$(grep -c 'gtk-launch test-pass.desktop' "$dir/calls.txt")"
ndispatch 'hl.dsp.focus({ workspace = "6" })'; settle 1; waitidle; settle
check "stayed in view: its pattern opened" 1 "$(grep -c 'gtk-launch test-pass.desktop' "$dir/calls.txt")"
ndispatch 'hl.dsp.focus({ workspace = "1" })'
editcfg 'del(.assign) | del(.patterns.Gate) | del(.patterns.Gone) | del(.patterns.Late) | del(.patterns.Pass)'

# A window opening (and closing) on one workspace makes its own icon and
# nothing else: the chips aren't made again (round 3: every window event
# remade every chip and icon).
ndispatch 'hl.dsp.focus({ workspace = "1" })'; settle
n0=$(ipc iconsCreated)
"$N" window churn 3 >/dev/null; settle 1
nrun hyprctl dispatch 'hl.dsp.window.close({ window = "title:churn" })' >/dev/null; settle 1
check "a window opened and closed: one icon made, no chip remade" $((n0 + 1)) "$(ipc iconsCreated)"

# --- safety and health
qs_env() { tr '\0' '\n' < "/proc/$qs_pid/environ" 2>/dev/null | sed -n "s/^$1=//p"; }
check "the widget's Quickshell is on the nested desktop's private bus" "$nested_bus" "$(qs_env DBUS_SESSION_BUS_ADDRESS)"
check "the widget's Quickshell isn't on the real session bus" no "$([[ $(qs_env DBUS_SESSION_BUS_ADDRESS) == "$real_bus" ]] && echo yes || echo no)"
check "the widget's Quickshell has the scratch HOME" "$nested_home" "$(qs_env HOME)"
# nested-bus.conf lists no service folders: no portal, accessibility bus,
# gvfs or dconf can start on it (they'd attach to the real desktop).
check "the private bus can start no service" "" "$({ timeout 5 dbus-send --bus="$nested_bus" --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ListActivatableNames || echo 'string "the bus did not answer"'; } | grep -oE 'string "[^"]+"' | grep -v '"org.freedesktop.DBus"' | head -3)"
check "no Python ran" 0 "$(grep -cE '^python' "$dir/calls.txt")"
check "Hyprland refused nothing" "" "$(grep '^REPLY-ERROR' "$dir/calls.txt" | head -2)"
check "no hyprctl call outside the nested Hyprland" 0 "$(grep -c '^REFUSED' "$dir/calls.txt")"
check "no QML errors" "" "$(grep -E 'ReferenceError|TypeError|is not defined|Cannot assign|Unable to assign|unavailable|Failed to load|is not a type|Binding loop' "$dir/qs.log" | head -3)"

echo "$passed passed, $failed failed"
[ -n "${KEEP:-}" ] && echo "log: $dir/qs.log, calls: $dir/calls.txt"
exit "$failed"
