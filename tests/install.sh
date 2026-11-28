#!/bin/bash
# install.sh / uninstall.sh in throwaway folders (never the real config), then
# the block install.sh writes, loaded by a hidden nested Hyprland.
#   tests/install.sh   (exit code = failures)
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"; "$here/tests/nested.sh" stop >/dev/null 2>&1' EXIT
pass=0 fail=0
t() { if [[ $2 == "$3" ]]; then echo "ok    $1"; pass=$((pass + 1)); else echo "FAIL  $1: expected '$2', got '$3'"; fail=$((fail + 1)); fi; }
run() { KUMIKO_HYPR_DIR=$T/h KUMIKO_NO_RELOAD=1 "$@" >/dev/null 2>&1; }
hash() { sha256sum < "$1"; }
mkdir -p "$T/h"

echo "== install.sh / uninstall.sh on a copy of this machine's hyprland.lua"
cp "$HOME/.config/hypr/hyprland.lua" "$T/h/hyprland.lua"
# On a machine where Kumiko's layouts are installed, start from the file without its block.
grep -q '^-- >>> kumiko' "$T/h/hyprland.lua" && run "$here/uninstall.sh"
t "baseline has no Kumiko block" "0" "$(grep -c '^-- >>> kumiko' "$T/h/hyprland.lua")"
orig=$(hash "$T/h/hyprland.lua")
run "$here/install.sh"
t "install adds the block" "1" "$(grep -c '^-- >>> kumiko' "$T/h/hyprland.lua")"
t "install links the engine" "$here/hypr/kumiko.lua" "$(readlink "$T/h/kumiko.lua")"
after1=$(hash "$T/h/hyprland.lua"); run "$here/install.sh"
t "a second install changes nothing" "$after1" "$(hash "$T/h/hyprland.lua")"
run "$here/uninstall.sh"
t "uninstall restores hyprland.lua byte for byte" "$orig" "$(hash "$T/h/hyprland.lua")"
t "uninstall removes the link" "gone" "$([[ -e $T/h/kumiko.lua || -L $T/h/kumiko.lua ]] && echo there || echo gone)"
run "$here/uninstall.sh"
t "a second uninstall changes nothing" "$orig" "$(hash "$T/h/hyprland.lua")"

# R15: Omarchy pauses Hyprland's reloads around package updates; neither
# script reloads then. Stand-ins: a hyprctl that logs (and says 0.56), a
# guard that says paused. Nothing here reaches the real Hyprland.
mkdir -p "$T/bin"
# (It reports the config errors in $T/errors, and the module as loaded
# unless $T/notloaded exists.)
cat > "$T/bin/hyprctl" <<EOF
#!/bin/sh
echo "\$*" >> "$T/hyprctl.log"
[ "\$1" = version ] && echo "Hyprland 0.56.2 built from branch"
[ "\$1" = configerrors ] && cat "$T/errors" 2>/dev/null
[ "\$1" = repl ] && { [ -e "$T/notloaded" ] && echo "not loaded" || echo "kumiko 0.1.0; layouts lua:kumiko-grid"; }
exit 0
EOF
printf '#!/bin/sh\n[ "$1" = paused ]\n' > "$T/bin/omarchy-hyprland-reload-guard"
chmod +x "$T/bin/hyprctl" "$T/bin/omarchy-hyprland-reload-guard"
cp "$HOME/.config/hypr/hyprland.lua" "$T/h/hyprland.lua"; grep -q '^-- >>> kumiko' "$T/h/hyprland.lua" && run "$here/uninstall.sh"
: > "$T/hyprctl.log"
PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h "$here/install.sh" >/dev/null 2>&1
t "install with reloads paused: no reload" "0" "$(grep -c '^reload' "$T/hyprctl.log")"
PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h "$here/uninstall.sh" >/dev/null 2>&1
t "uninstall with reloads paused: no reload" "0" "$(grep -c '^reload' "$T/hyprctl.log")"
printf '#!/bin/sh\nexit 1\n' > "$T/bin/omarchy-hyprland-reload-guard"
PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h "$here/install.sh" >/dev/null 2>&1
t "not paused: install reloads" "1" "$(grep -c '^reload' "$T/hyprctl.log")"
PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h KUMIKO_NO_RELOAD=1 "$here/uninstall.sh" >/dev/null 2>&1
# Config errors that aren't Kumiko's don't stop the install; Kumiko's own,
# or layouts that didn't load, take back everything it added.
orig=$(hash "$T/h/hyprland.lua")
echo 'hyprland.lua:12: some other setting is wrong' > "$T/errors"
if PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h "$here/install.sh" >/dev/null 2>&1; then r=installed; else r=failed; fi
t "another config error: installed anyway" "installed|yes" "$r|$(grep -q '^-- >>> kumiko' "$T/h/hyprland.lua" && echo yes || echo no)"
PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h KUMIKO_NO_RELOAD=1 "$here/uninstall.sh" >/dev/null 2>&1
echo "$T/h/kumiko.lua:40: attempt to index a nil value" > "$T/errors"
if PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h "$here/install.sh" >/dev/null 2>&1; then r=installed; else r=failed; fi
t "an error in Kumiko's module: fails and takes it all back" "failed|$orig|gone" "$r|$(hash "$T/h/hyprland.lua")|$([[ -e $T/h/kumiko.lua || -L $T/h/kumiko.lua ]] && echo there || echo gone)"
: > "$T/errors"; touch "$T/notloaded"
if PATH="$T/bin:$PATH" KUMIKO_HYPR_DIR=$T/h "$here/install.sh" >/dev/null 2>&1; then r=installed; else r=failed; fi
t "the layouts didn't load: fails and takes it all back" "failed|$orig" "$r|$(hash "$T/h/hyprland.lua")"
rm -f "$T/notloaded"

printf 'require("default.hypr.omarchy")\n\n\nlocal x = 1\n\n' > "$T/h/hyprland.lua"; o2=$(hash "$T/h/hyprland.lua")
run "$here/install.sh"; run "$here/uninstall.sh"
t "runs of blank lines survive a round trip" "$o2" "$(hash "$T/h/hyprland.lua")"

echo 'my own file' > "$T/h/kumiko.lua"; before=$(hash "$T/h/hyprland.lua")
if run "$here/install.sh"; then r=installed; else r=refused; fi
t "refuses to replace a kumiko.lua that isn't its link" "refused" "$r"
t "and leaves hyprland.lua alone" "$before" "$(hash "$T/h/hyprland.lua")"
run "$here/uninstall.sh"
t "uninstall keeps a kumiko.lua that isn't its link" "my own file" "$(cat "$T/h/kumiko.lua")"
# A link of the user's own (not to a Kumiko folder) is left alone too.
rm -f "$T/h/kumiko.lua"; ln -s "$T/mine.lua" "$T/h/kumiko.lua"
if run "$here/install.sh"; then r=installed; else r=refused; fi
t "refuses to re-point a link that isn't Kumiko's" "refused|$T/mine.lua" "$r|$(readlink "$T/h/kumiko.lua")"
run "$here/uninstall.sh"
t "uninstall leaves a link that isn't Kumiko's" "$T/mine.lua" "$(readlink "$T/h/kumiko.lua")"
rm -f "$T/h/kumiko.lua"; echo 'my own file' > "$T/h/kumiko.lua"
# A block whose end line was edited away: uninstall changes nothing (removing
# it would take everything after it) and says so.
printf 'require("default.hypr.omarchy")\n\n-- >>> kumiko (added by install.sh)\nlocal keep = 1\nlocal after = 2\n' > "$T/h/hyprland.lua"; b3=$(hash "$T/h/hyprland.lua")
if run "$here/uninstall.sh"; then r=removed; else r=refused; fi
t "uninstall refuses a block with no end line" "refused" "$r"
t "and hyprland.lua is untouched" "$b3" "$(hash "$T/h/hyprland.lua")"
printf 'local x = 1\n' > "$T/h/hyprland.lua"; rm -f "$T/h/kumiko.lua"
if run "$here/install.sh"; then r=installed; else r=refused; fi
t "refuses a config that isn't Omarchy's" "refused" "$r"

echo "== the installed block, loaded by a nested Hyprland"
# The block exactly as install.sh writes it, with Omarchy's paths and a hypr/
# folder holding the link.
mkdir -p "$T/n/hypr"
ln -s "$here/hypr/kumiko.lua" "$T/n/hypr/kumiko.lua"
{ echo "package.path = \"/usr/share/omarchy/?.lua;$T/n/?.lua;\" .. package.path"
  sed -n '/^-- >>> kumiko/,/^-- <<< kumiko/p' "$here/install.sh"
  echo 'after_kumiko = true'; } > "$T/n/extra.lua"
NESTED_EXTRA_LUA="$T/n/extra.lua" "$here/tests/nested.sh" start >/dev/null
st=$("$here/tests/nested.sh" eval 'return kumiko and kumiko.status() or "not loaded"')
t "the block loads the layouts" "kumiko" "${st%% *}"
t "lines after the block still run" "true" "$("$here/tests/nested.sh" eval 'return tostring(after_kumiko)')"
t "all three layouts" "lua:kumiko-grid,lua:kumiko-columns,lua:kumiko-rows" "$(echo "$st" | sed -n 's/.*layouts \([^;]*\).*/\1/p')"
kbinds() { "$here/tests/nested.sh" run hyprctl binds -j | jq '[.[] | select(.description == "Kumiko: resize in Grid, Columns or Rows")] | length'; }
t "twelve resize binds beside Omarchy's" "12" "$(kbinds)"
"$here/tests/nested.sh" run hyprctl reload >/dev/null; sleep 1
st=$("$here/tests/nested.sh" eval 'return kumiko and kumiko.status() or "not loaded"')
t "after hyprctl reload: loaded again" "kumiko" "${st%% *}"
t "and still twelve binds, not doubled" "12" "$(kbinds)"
rm "$T/n/hypr/kumiko.lua"
"$here/tests/nested.sh" run hyprctl reload >/dev/null; sleep 1
t "plugin removed (link gone): config still loads" "true" "$("$here/tests/nested.sh" eval 'return tostring(after_kumiko)')"
t "and Kumiko's layouts are simply absent" "absent" "$("$here/tests/nested.sh" eval 'return rawget(_G, "kumiko") and "present" or "absent"')"

echo
echo "INSTALL: $pass passed, $fail failed"
exit $fail
