#!/bin/bash
# A private, invisible Hyprland for spike tests. It draws to two virtual
# monitors nobody sees, has its own D-Bus session and a minimal config, so
# nothing on the real desktop moves, gets focus or is typed into. Its host
# window sits on a hidden special workspace and never takes focus.
# (Approach learned from mitschabaude/omarchy-alt-tab's tests/hidden-desktop.sh.)
# Copied from Latch (cwilliams5/omarchy-latch, tests/nested.sh), own state folder.
#
#   nested.sh start        start it (monitors TEST-A and TEST-B, 1920x1080;
#                          NESTED_MODE=2400x1600 NESTED_SCALE=2 for a laptop's)
#   nested.sh run CMD...   run a command against it (hyprctl, foot, ...)
#   nested.sh eval LUA     run Lua in it and print what it returns
#   nested.sh window TITLE WORKSPACE [floating]   open a test window, wait for it
#   nested.sh stop         stop it and everything inside
#
# Kumiko's changes:
# - It always runs with HOME and the XDG config/state/data/cache folders in a
#   scratch folder ($state/home, exported as NESTED_HOME), recreated at each
#   start. Omarchy's Lua writes state files (monitor-workspaces.lua:134); a
#   nested Hyprland started from the desktop would otherwise overwrite the
#   real ones. The current theme is linked in read-only.
# - NESTED_OMARCHY=1 loads Omarchy's workspace modules (per-monitor blocks,
#   layout modes, the o.* helpers), and nothing else of Omarchy's: no
#   autostart, no bindings, no apps.
set -euo pipefail

state=$XDG_RUNTIME_DIR/kumiko-nested
here=$(cd "$(dirname "$0")" && pwd)

# Every command against it under a deadline: a compositor that stops
# answering fails the step instead of hanging the run.
run() { (source "$state/env" && timeout 20 "$@"); }

start() {
  if [[ -f $state/env ]]; then echo "already running (nested.sh stop)" >&2; exit 1; fi
  mkdir -p "$state"
  local home=$state/home
  [[ $home == */kumiko-nested/home ]] && rm -rf -- "$home"
  mkdir -p "$home/.config/omarchy" "$home/.local/state/omarchy" "$home/.local/share" "$home/.cache"
  local theme=${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/current
  [[ -e $theme ]] && ln -s "$(readlink -f "$theme")" "$home/.config/omarchy/current"
  : "${NESTED_MODE:=1920x1080}" "${NESTED_SCALE:=1}"
  cat > "$state/hyprland.lua" <<EOF
hl.config({
  debug = { suppress_errors = true }, -- config errors listed, no overlay drawn (it once hung a test compositor)
  misc = { disable_hyprland_logo = true, disable_splash_rendering = true,
    on_focus_under_fullscreen = 1, focus_on_activate = true }, -- the last two as Omarchy sets them
  ecosystem = { no_update_news = true, no_donation_nag = true },
  animations = { enabled = false },
})
hl.monitor({ output = "WAYLAND-1", disabled = true })
hl.monitor({ output = "TEST-A", mode = "${NESTED_MODE:-1920x1080}", position = "0x0", scale = ${NESTED_SCALE:-1} })
hl.monitor({ output = "TEST-B", mode = "${NESTED_MODE:-1920x1080}", position = "$(( ${NESTED_MODE%%x*} / ${NESTED_SCALE:-1} ))x0", scale = ${NESTED_SCALE:-1} })
EOF
  if [[ ${NESTED_OMARCHY:-} == 1 ]]; then
    cat >> "$state/hyprland.lua" <<'EOF'
-- Omarchy's workspace modules only (NESTED_OMARCHY=1).
dofile("/usr/share/omarchy/default/hypr/bootstrap.lua")
require("default.hypr.helpers")
require("default.hypr.monitor-workspaces")
require("default.hypr.workspace-layouts")
EOF
  else
    cat >> "$state/hyprland.lua" <<'EOF'
-- Same idea as Omarchy: workspace 1 on TEST-A, 2 on TEST-B.
hl.workspace_rule({ workspace = "1", monitor = "TEST-A" })
hl.workspace_rule({ workspace = "2", monitor = "TEST-B" })
EOF
  fi
  # NESTED_EXTRA_LUA=<file>: appended to the config (loader tests).
  [[ -n ${NESTED_EXTRA_LUA:-} ]] && cat "$NESTED_EXTRA_LUA" >> "$state/hyprland.lua"
  local host_focus before instance
  host_focus=$(hyprctl activewindow -j | jq -r '.address // ""')
  before=$(hyprctl instances -j | jq -c '[.[].instance]')
  # HYPRLAND_NO_SD_VARS: Hyprland otherwise runs `systemctl --user
  # import-environment` of its display variables at start and
  # `unset-environment` of them at exit, on the real user manager (not over
  # D-Bus, so the private bus doesn't stop it).
  hyprctl dispatch "hl.dsp.exec_cmd(\"env HOME=$home XDG_CONFIG_HOME=$home/.config XDG_STATE_HOME=$home/.local/state XDG_DATA_HOME=$home/.local/share XDG_CACHE_HOME=$home/.cache HYPRLAND_NO_SD_VARS=1 dbus-run-session --config-file=$here/nested-bus.conf -- Hyprland --config $state/hyprland.lua > $state/hyprland.log 2>&1\", { workspace = \"special:kumiko-nested silent\", no_initial_focus = true })" >/dev/null
  # Ours is the one started with this config (R21: not "the one that wasn't
  # there before", which another harness starting at the same moment breaks).
  instance=""
  for _ in $(seq 100); do
    while read -r sig sock ipid; do
      [[ $ipid =~ ^[0-9]+$ ]] || continue
      if tr '\0' ' ' < "/proc/$ipid/cmdline" 2>/dev/null | grep -qF -- "--config $state/hyprland.lua"; then
        instance="$sig $sock $ipid"; break
      fi
    done < <(hyprctl instances -j | jq -r --argjson before "$before" \
      '.[] | select(.instance as $i | $before | index($i) | not) | "\(.instance) \(.wl_socket) \(.pid)"')
    [[ -n $instance ]] && break
    sleep 0.1
  done
  [[ -n $instance ]] || { echo "nested Hyprland did not start; see $state/hyprland.log" >&2; exit 1; }
  local signature socket pid
  read -r signature socket pid <<< "$instance"
  # Its private bus (nested-bus.conf: nothing starts on it) goes in the env
  # file too, so whatever a test starts from outside (`run`, the media rig,
  # the widget test's Quickshell) uses it and nothing of the test sits on the
  # real session bus. No private bus: refuse to run.
  local bus
  bus=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p')
  if [[ -z $bus || $bus == "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    echo "nested Hyprland has no private bus; stopping it" >&2
    kill "$pid" 2>/dev/null; exit 1
  fi
  # And its scratch HOME and XDG folders (Cody's environment sets the XDG
  # ones, so HOME alone would still reach his real folders): a caller's own
  # HOME=... after sourcing still wins.
  printf 'export HYPRLAND_INSTANCE_SIGNATURE=%s WAYLAND_DISPLAY=%s NESTED_HOME=%s DBUS_SESSION_BUS_ADDRESS=%q\n' "$signature" "$socket" "$home" "$bus" > "$state/env"
  printf 'export HOME=%q XDG_CONFIG_HOME=%q XDG_STATE_HOME=%q XDG_DATA_HOME=%q XDG_CACHE_HOME=%q\n' \
    "$home" "$home/.config" "$home/.local/state" "$home/.local/share" "$home/.cache" >> "$state/env"
  printf 'NESTED_PID=%s\n' "$pid" >> "$state/env"
  for _ in $(seq 50); do run hyprctl monitors >/dev/null 2>&1 && break; sleep 0.1; done
  run hyprctl output create headless TEST-A >/dev/null
  run hyprctl output create headless TEST-B >/dev/null
  sleep 0.3
  if [[ $(hyprctl activewindow -j | jq -r '.address // ""') != "$host_focus" ]]; then
    echo "warning: host focus moved" >&2
  fi
  echo "started (pid $pid, $socket)"
}

window() { # window TITLE WORKSPACE [floating]
  local title=$1 ws=$2 float=${3:-}
  local rules="workspace = \"$ws\""
  [[ $float == floating ]] && rules="$rules, float = true"
  run hyprctl dispatch "hl.dsp.exec_cmd(\"foot --app-id test-$title --title $title -e sh -c 'sleep 36000'\", { $rules })" >/dev/null
  for _ in $(seq 80); do
    run hyprctl clients -j | jq -e --arg t "$title" 'any(.title == $t)' >/dev/null && return 0
    sleep 0.1
  done
  echo "window $title did not open" >&2; return 1
}

stop() {
  [[ -f $state/env ]] || { echo "not running"; return 0; }
  local pid
  pid=$(source "$state/env"; echo "$NESTED_PID")
  # Close every window first: Hyprland 0.56.2 segfaults on exit while a
  # window group is still open (it draws the group bar after the monitor is
  # gone: CHyprGroupBarDecoration::draw <- unmapWindow <- CCompositor::cleanup).
  for a in $(run hyprctl clients -j 2>/dev/null | jq -r '.[].address'); do
    run hyprctl dispatch "hl.dsp.window.close({ window = \"address:$a\" })" >/dev/null 2>&1
  done
  for _ in $(seq 30); do [[ $(run hyprctl clients -j 2>/dev/null | jq length) == 0 ]] && break; sleep 0.1; done
  run hyprctl dispatch 'hl.dsp.exit()' >/dev/null 2>&1 || true
  for _ in $(seq 30); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  kill "$pid" 2>/dev/null || true
  rm -f "$state/env"
  echo "stopped"
}

case ${1:-} in
  start) start ;;
  stop) stop ;;
  run) shift; run "$@" ;;
  eval) shift; run hyprctl repl "$*" ;;
  window) shift; window "$@" ;;
  *) sed -n 2,13p "$0"; exit 2 ;;
esac
