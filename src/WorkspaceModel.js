// Pure workspace policy. No IPC, title parsing, or application launching.
function kind(name) {
  name = String(name || "")
  if (name === "special:minimized") return "minimized"
  if (name === "special:screensaver") return "internal"
  if (name.indexOf("special:") === 0) return "overlay"
  return "regular"
}

function slot(id) { return (id - 1) % 10 + 1 }
function block(id) { return Math.floor((id - 1) / 10) }

// One highlighted destination per display. An open special workspace takes
// precedence over its underlying regular workspace, regardless of window focus.
function isViewed(workspace, activeId, activeSpecial) {
  var type = kind(workspace.name)
  if (type === "regular") return !activeSpecial && workspace.id === activeId
  return type === "overlay" && workspace.name === activeSpecial
}

function windowActive(viewed, activated) { return !!viewed && !!activated }

function icon(name) {
  if (name === "special:scratchpad") return "\u{f014c}" // clipboard-outline
  if (name === "special:qconsole") return "\uf489" // same terminal glyph as Omarchy's menu
  if (name === "special:minimized") return "\u{f10ac}" // dock-window
  if (kind(name) === "overlay") return "\u{f10ac}" // dock-window
  return ""
}

// `showNumber`: a named workspace of this monitor's block shows its
// number first ("1 Main").
function label(workspace, localBlock, showNumber) {
  if (workspace.name === "special:scratchpad") return "S"
  if (workspace.name === "special:qconsole") return ">_"
  if (kind(workspace.name) === "overlay") return String(workspace.name).slice(8)
  var own = workspace.id > 0 && block(workspace.id) === localBlock
  var number = slot(workspace.id) === 10 ? "0" : String(slot(workspace.id))
  if (own && /^\d+$/.test(String(workspace.name))) return number
  if (own && showNumber && workspace.name) return number + " " + workspace.name
  return String(workspace.name || workspace.id)
}

// --- App icons. Pure choices; Workspaces.qml gathers the facts.
//
// A workspace's windows as entries: { address, name (the app's), launch
// (opening order, lower first), recent (focus order, lower more recent),
// minimized }. Which of them show, in what order:
//   settings.iconsOn     all | active | inactive (the workspace in view or not)
//   settings.iconsShown  all | unminimized | active (only the workspace's
//                        most recently focused window that isn't minimized)
//   settings.iconSort    launch | alpha | recent
function shownWindows(entries, settings, viewed) {
  var on = settings.iconsOn
  if ((on === "active" && !viewed) || (on === "inactive" && viewed)) return []
  var list = (entries || []).filter(function(e) { return settings.iconsShown === "all" || !e.minimized })
  if (settings.iconsShown === "active") {
    var best = null
    for (var i = 0; i < list.length; i++) {
      if (!best || list[i].recent < best.recent || (list[i].recent === best.recent && list[i].launch < best.launch)) best = list[i]
    }
    list = best ? [best] : []
  }
  var sort = settings.iconSort
  return list.slice().sort(function(a, b) {
    if (sort === "alpha") {
      var x = String(a.name || "").toLowerCase(), y = String(b.name || "").toLowerCase()
      if (x !== y) return x < y ? -1 : 1
    } else if (sort === "recent" && a.recent !== b.recent) return a.recent < b.recent ? -1 : 1
    return a.launch - b.launch
  })
}

// How an icon is drawn: "true" (as it is), "grayscale", "theme" (shades of
// the theme's accent) or "plain" (the bar's text colour, like Omarchy's own
// glyphs).
//   settings.iconColour         activeWindow | activeWorkspace | all
//   settings.colourType         true | grayscale | theme
//   settings.focusedTrueColour  the focused window in true colour regardless
function iconLook(settings, focused, viewed) {
  if (focused && settings.focusedTrueColour) return "true"
  var colour = settings.iconColour
  var inColour = colour === "all" || (colour === "activeWorkspace" && viewed) || (colour === "activeWindow" && focused)
  return inColour ? (settings.colourType || "true") : "plain"
}

// Whether an icon is faded: settings.dimIcons allButActive | inactiveWorkspaces
// | none; a minimized window's icon always is.
function iconDimmed(settings, focused, viewed, minimized) {
  if (minimized) return true
  if (settings.dimIcons === "allButActive") return !focused
  if (settings.dimIcons === "inactiveWorkspaces") return !viewed
  return false
}

// Most recently focused first: the address just focused goes to the front.
// Addresses are kept without "0x", at most `cap` of them.
function focusOrder(order, focusedAddress, cap) {
  var a = String(focusedAddress || "").replace(/^0x/, "")
  if (!isAddress(a)) return order
  var out = [a]
  for (var i = 0; i < order.length && out.length < (cap || 256); i++) if (order[i] !== a) out.push(order[i])
  return out
}

// `slots`: like Omarchy's widget, workspaces 1..slots of this monitor's block
// always show, empty or not (0: only workspaces with windows, and the active
// one). One that exists but sits on another monitor isn't shown twice.
function partition(workspaces, monitorName, localBlock, activeId, monitors, slots, names) {
  var regular = [], overlays = []
  for (var i = 0; i < workspaces.length; i++) {
    var ws = workspaces[i], type = kind(ws.name)
    var occupied = (ws.windows || []).length > 0
    if (type === "regular") {
      var local = ws.monitorName ? ws.monitorName === monitorName
        : (ws.id > 0 && block(ws.id) === localBlock)
      if ((local && occupied) || ws.id === activeId) regular.push(ws)
    } else if (type === "overlay") {
      var openHere = false, openElsewhere = false
      for (var j = 0; j < monitors.length; j++) {
        if (monitors[j].specialWorkspace && monitors[j].specialWorkspace.name === ws.name) {
          if (monitors[j].name === monitorName) openHere = true
          else openElsewhere = true
        }
      }
      if (openHere || (occupied && !openElsewhere)) overlays.push(ws)
    }
  }
  var always = Math.max(0, Math.min(10, Number(slots) || 0))
  for (var n = 1; n <= always; n++) {
    var id = localBlock * 10 + n, existing = null
    for (var k = 0; k < workspaces.length; k++) if (workspaces[k].id === id) existing = workspaces[k]
    // An empty workspace doesn't exist in Hyprland yet: it shows its name
    // from the settings; Kumiko renames it when it's created.
    var configured = names && Object.prototype.hasOwnProperty.call(names, String(id)) ? names[String(id)] : ""
    if (!existing) regular.push({ id: id, name: configured || String(id), monitorName: monitorName, windows: [], empty: true })
    else if ((!existing.monitorName || existing.monitorName === monitorName) && regular.indexOf(existing) === -1) regular.push(existing)
  }
  regular.sort(function(a, b) {
    if ((a.id > 0) !== (b.id > 0)) return a.id > 0 ? -1 : 1
    return a.id > 0 ? a.id - b.id : String(a.name).localeCompare(String(b.name))
  })
  function priority(ws) { return ws.name === "special:scratchpad" ? 0 : ws.name === "special:qconsole" ? 1 : 2 }
  overlays.sort(function(a, b) { return priority(a) - priority(b) || String(a.name).localeCompare(String(b.name)) })
  return { regular: regular, overlays: overlays }
}

function origin(tags) {
  var ids = []
  for (var i = 0; i < (tags || []).length; i++) {
    var match = /^omarchy-minimized-from-([1-9][0-9]*)$/.exec(tags[i])
    if (match && Number(match[1]) <= 2147483647 && ids.indexOf(Number(match[1])) === -1) ids.push(Number(match[1]))
  }
  return ids.length === 1 ? ids[0] : 0
}

// WidgetButton's tooltip text is rendered by a host-owned component. Omarchy's
// bar shows it as plain text (Bar.qml), where escaped entities would show
// ("Q&amp;A"); a host using Text.AutoText would read tags. So: no "<" ever
// reaches it (shown as the look-alike "‹", and ">" as "›"), and everything
// else as written.
function safeTooltip(value) {
  return String(value || "").replace(/</g, "\u2039").replace(/>/g, "\u203a")
}

// --- Dispatch building (Kumiko). Everything that reaches Hyprland's Lua is
// either a number Hyprland gave us, a validated window address, or a string
// through luaQuote. Workspaces are addressed by id, never by name (CLAUDE.md,
// rule 2): a bare name only works while that workspace exists.

// A Lua string literal for any value: quotes and backslashes escaped, control
// bytes and "/" as fixed-width decimal escapes (Lua takes UTF-8 as is, but not
// JSON's \uXXXX). Ported from Konospaces' workspace-actions.py quote().
//
// "/" because hyprctl routes a request by searching the whole text for
// "/--batch", "/hyprsunset", "/plugin", ... before "/eval" (hyprctl
// main.cpp): a name like `x/--batch;eval ...` would otherwise be split into
// commands of its own, whatever the Lua quoting says.
function luaQuote(value) {
  var text = String(value), out = '"'
  for (var i = 0; i < text.length; i++) {
    var ch = text.charAt(i), code = text.charCodeAt(i)
    if (ch === '"' || ch === "\\") out += "\\" + ch
    else if (code < 32 || code === 127 || ch === "/") out += "\\" + ("00" + code).slice(-3)
    else out += ch
  }
  return out + '"'
}

// The argv for sending Lua to Hyprland: every eval, repl and dispatch goes
// through here. [] for a chunk with a "/" in it (hyprctl would route it
// somewhere else; nothing Kumiko builds has one, since luaQuote escapes them).
// Hyprland reads a request 1023 bytes at a time and waits for more after a
// full read (HyprCtl.cpp), so a request ("/<verb> " and the chunk, in UTF-8
// bytes) of exactly k * 1023 bytes would freeze it until hyprctl gives up:
// such a chunk gets a space.
function utf8Length(text) {
  var n = 0
  for (var i = 0; i < text.length; i++) {
    var code = text.charCodeAt(i)
    if (code < 0x80) n += 1
    else if (code < 0x800) n += 2
    else if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) { n += 4; i++ }
    else n += 3
  }
  return n
}
function hyprctl(verb, lua) {
  var text = String(lua || "")
  if (["eval", "repl", "dispatch"].indexOf(verb) === -1 || text === "" || text.indexOf("/") !== -1) return []
  if (utf8Length("/" + verb + " " + text) % 1023 === 0) text += " "
  return ["hyprctl", verb, text]
}

function isAddress(value) { return /^(0x)?[0-9a-fA-F]{1,16}$/.test(String(value || "")) }
function address(value) { return "0x" + String(value).replace(/^0x/, "") }

// One Hyprland dispatch that runs several steps in order, in one call.
function chunk(steps) {
  if (steps.length === 1) return steps[0]
  return "function() " + steps.map(function(step) { return "hl.dispatch(" + step + ")" }).join("; ") + " end"
}

function closeSpecial(activeSpecial) {
  return activeSpecial && activeSpecial.indexOf("special:") === 0
    ? ["hl.dsp.workspace.toggle_special(" + luaQuote(activeSpecial.slice(8)) + ")"] : []
}

// Go to a regular workspace from this monitor's bar: Omarchy's own focus for
// one of this monitor's block (it also focuses the monitor), a plain focus by
// id for a guest, by name only for a name: workspace (negative id).
function focusWorkspace(workspace, localBlock, monitorName, activeSpecial) {
  var id = Number(workspace.id)
  var step
  if (id > 0 && block(id) === localBlock) step = "o.workspaces.focus(" + slot(id) + ", " + luaQuote(monitorName) + ")"
  else if (id > 0) step = "hl.dsp.focus({ workspace = " + luaQuote(String(id)) + " })"
  else step = "hl.dsp.focus({ workspace = " + luaQuote("name:" + workspace.name) + " })"
  return chunk(closeSpecial(activeSpecial).concat([step]))
}

// Focus a monitor (a click on another monitor's bar acts there).
function focusMonitor(monitorName) { return "hl.dsp.focus({ monitor = " + luaQuote(monitorName) + " })" }

function toggleOverlay(name, monitorName) {
  return chunk(["hl.dsp.focus({ monitor = " + luaQuote(monitorName) + " })",
    "hl.dsp.workspace.toggle_special(" + luaQuote(String(name).slice(8)) + ")"])
}

// A minimized window back onto a regular workspace (by id), focused and on
// top, as Omarchy's dock does it. Returns "" for anything it can't vouch for.
function restoreWindow(windowAddress, workspaceId, activeSpecial) {
  if (!isAddress(windowAddress) || !(Number(workspaceId) >= 1)) return ""
  var target = "window = " + luaQuote("address:" + address(windowAddress))
  return chunk(closeSpecial(activeSpecial).concat([
    "hl.dsp.window.move({ workspace = " + luaQuote(String(Number(workspaceId))) + ", follow = false, " + target + " })",
    "hl.dsp.focus({ " + target + " })",
    "hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })"]))
}

// Omarchy's per-monitor state file: "<block>\t<connector>\t<identity>" lines.
// Connectors become keys, so the map has no prototype (a monitor named
// "constructor" must not reach Object.prototype).
function parseBlocks(text) {
  var blocks = Object.create(null)
  var rows = String(text || "").split("\n")
  for (var i = 0; i < rows.length; i++) {
    var fields = rows[i].split("\t")
    var number = parseInt(fields[0], 10)
    if (fields.length >= 3 && fields[1] && number >= 0) blocks[fields[1]] = number
  }
  return blocks
}

// --- Layouts. Hyprland's built-in tiled layouts plus Omarchy's
// floating mode; Kumiko's Lua layouts join when the optional module is
// loaded. Glyphs follow Omarchy's shapes (square, circle, triangle).
var LAYOUTS = [
  { mode: "dwindle", key: "tiling", glyph: "\u{f14fb}" },
  { mode: "master", key: "master", glyph: "\u{f0bcc}" },
  { mode: "monocle", key: "monocle", glyph: "\u{f0293}" },
  { mode: "scrolling", key: "scrolling", glyph: "\u{f0765}" },
  { mode: "floating", key: "floating", glyph: "\u{f0536}" },
  // Kumiko's own (hypr/kumiko.lua): offered only while that module is loaded.
  { mode: "lua:kumiko-grid", key: "grid", glyph: "\u{f0570}", lua: true },
  { mode: "lua:kumiko-columns", key: "columns", glyph: "\u{f056d}", lua: true },
  { mode: "lua:kumiko-rows", key: "rows", glyph: "\u{f056f}", lua: true }
]

function layoutChoices(luaLoaded) {
  return LAYOUTS.filter(function(l) { return luaLoaded || !l.lua })
}

function layoutInfo(mode) {
  for (var i = 0; i < LAYOUTS.length; i++) if (LAYOUTS[i].mode === mode) return LAYOUTS[i]
  return null
}

function isLayoutMode(mode) { return layoutInfo(mode) !== null }

function layoutGlyph(mode) {
  var info = layoutInfo(mode)
  return info ? info.glyph : ""
}

// A workspace's layout from the two places that know it, with no process
// and no eval (Hyprland's eval and repl empty `hyprctl configerrors`).
// `fileText`: Omarchy's mode file for the workspace
// (workspace-layouts/<id>.lua, `o.workspace_mode({ ..., mode = "..." })`);
// `defaultText`: its default file (`default = "..."`); `tiled`: Hyprland's
// tiledLayout for the workspace (`hyprctl workspaces -j`). Floating is
// Omarchy's mode, so the files decide it. Hyprland is right about its own
// tiled layouts, but names every Lua layout after the first one registered
// (it matches them by C++ type): for a Lua layout, the file says which.
function layoutFrom(fileText, defaultText, tiled) {
  var own = /mode = "([a-z:-]*)"/.exec(String(fileText || ""))
  var fallback = /default = "([a-z]*)"/.exec(String(defaultText || ""))
  var file = own && own[1] ? own[1] : (fallback ? fallback[1] : "")
  if (file === "floating") return "floating"
  tiled = String(tiled || "")
  var builtIn = ["dwindle", "master", "monocle", "scrolling"]
  if (builtIn.indexOf(tiled) !== -1) return tiled
  if (tiled.indexOf("lua:") === 0) {
    var info = layoutInfo(file)
    if (info && info.lua) return file
    if (isLayoutMode(tiled)) return tiled
  }
  return isLayoutMode(file) ? file : "dwindle"
}

// Whether Kumiko's Lua module is loaded, from `hyprctl binds -j` (not an
// eval): it registers its resize keys every time it loads, and a config
// reload without it leaves none. null when the answer isn't a list (no
// answer is not "not loaded").
var MODULE_BIND = "Kumiko: resize in Grid, Columns or Rows"
function moduleLoaded(bindsJson) {
  var list
  try { list = JSON.parse(String(bindsJson || "")) } catch (error) { return null }
  if (!Array.isArray(list)) return null
  return list.some(function(b) { return b && b.description === MODULE_BIND })
}

// A click on an app icon, with iconClickFocusesWindow on: that window,
// focused (which switches to its workspace) and on top. "" for anything that
// isn't a window address.
function focusWindow(windowAddress, activeSpecial) {
  if (!isAddress(windowAddress)) return ""
  var target = "window = " + luaQuote("address:" + address(windowAddress))
  return chunk(closeSpecial(activeSpecial).concat([
    "hl.dsp.focus({ " + target + " })",
    "hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })"]))
}

// --- Names. Renames that bring Hyprland's names in line with the
// settings: [{ id, name }]. `wanted` is the checked names map (Settings.js
// readNames); `applied` is what Kumiko set last time, so a name it gave and
// that's no longer wanted goes back to the number, while a name someone else
// set is left alone.
//
// `guests` ({ currentId: homeId }, Omarchy's merged file): workspaces of an
// unplugged monitor, moved onto another under a free number until it
// returns. A guest keeps its home workspace's name, never the name of
// the number it borrowed, and is never renamed back to that number.
function renames(workspaces, wanted, applied, guests) {
  var out = []
  for (var i = 0; i < workspaces.length; i++) {
    var ws = workspaces[i]
    if (!(ws.id > 0)) continue
    var key = String(ws.id), current = String(ws.name)
    if (guests && Object.prototype.hasOwnProperty.call(guests, key)) {
      var home = String(guests[key])
      var homeName = Object.prototype.hasOwnProperty.call(wanted, home) ? wanted[home] : ""
      if (homeName && current !== homeName) out.push({ id: ws.id, name: homeName })
      continue
    }
    var want = Object.prototype.hasOwnProperty.call(wanted, key) ? wanted[key] : ""
    if (want && current !== want) out.push({ id: ws.id, name: want })
    else if (!want && applied && Object.prototype.hasOwnProperty.call(applied, key) && current === applied[key] && current !== key)
      out.push({ id: ws.id, name: key })
  }
  return out
}

// One dispatch for all of them; "" for none. Names come from readNames (the
// allow-list) and still go through luaQuote.
function renameDispatch(list) {
  var steps = []
  for (var i = 0; i < list.length; i++) {
    var id = Number(list[i].id)
    if (!(id > 0) || Math.floor(id) !== id) continue
    steps.push("hl.dsp.workspace.rename({ workspace = " + luaQuote(String(id)) + ", name = " + luaQuote(String(list[i].name)) + " })")
  }
  return steps.length ? chunk(steps) : ""
}

// Names as Hyprland workspace rules (`default_name`): a workspace is born with
// its name, so visiting an empty named workspace needs no rename (an eval)
// and never shows its number first. The record of what Hyprland has is the
// runtime file kumiko-names ("<id>\t<name>" lines; names have no control
// characters), which hypr/kumiko.lua re-adds at each config load.
function namesFile(wanted) {
  var keys = Object.keys(wanted || {}).filter(function(k) { return /^[1-9][0-9]{0,2}$/.test(k) })
    .sort(function(a, b) { return Number(a) - Number(b) })
  var lines = ["# Kumiko: workspace names, added by hypr/kumiko.lua at each config load"]
  for (var i = 0; i < keys.length; i++) {
    var name = String(wanted[keys[i]])
    if (name !== "" && !/[\u0000-\u001f\u007f]/.test(name)) lines.push(keys[i] + "\t" + name)
  }
  return lines.join("\n") + "\n"
}
function parseNamesFile(text) {
  var out = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = /^([1-9][0-9]{0,2})\t([^\u0000-\u001f\u007f]+)$/.exec(lines[i])
    if (m) out[m[1]] = m[2]
  }
  return out
}
// The Lua for `hyprctl eval` that gives Hyprland `wanted`'s names as rules, and
// takes back those only in `previous` (named after their number again).
function nameRules(wanted, previous) {
  var steps = [], seen = {}
  var keys = Object.keys(wanted || {}).concat(Object.keys(previous || {}))
  for (var i = 0; i < keys.length; i++) {
    var key = keys[i]
    if (seen[key] || !/^[1-9][0-9]{0,2}$/.test(key)) continue
    seen[key] = true
    var name = Object.prototype.hasOwnProperty.call(wanted || {}, key) ? String(wanted[key]) : key
    steps.push("hl.workspace_rule({ workspace = " + luaQuote(key) + ", default_name = " + luaQuote(name) + " })")
  }
  return steps.join("; ")
}

// Omarchy's merged file: "<current id>\t<home id>\t<monitor identity>" for
// each workspace visiting from an unplugged monitor (monitor-workspaces.lua).
function parseMerged(text) {
  var guests = Object.create(null)
  var rows = String(text || "").split("\n")
  for (var i = 0; i < rows.length; i++) {
    var match = /^([1-9][0-9]*)\t([1-9][0-9]*)\t/.exec(rows[i])
    if (match) guests[match[1]] = Number(match[2])
  }
  return guests
}

// --- Patterns. Everything a pattern sends to Hyprland is built
// here. A window class reaches Lua inside a rule's match (escaped for the
// regex, then through luaQuote) or as a plain quoted string the module
// compares with == (reserveCall). Windows by validated address, workspaces by
// number, sizes as plain numbers.

// A class as an exact regex: every character RE2 treats specially escaped.
function escapeRegex(value) {
  return String(value).replace(/[\\.^$|?*+()[\]{}]/g, "\\$&")
}
function isRuleName(name) { return /^kumiko-(keep|claim)-[1-9][0-9]{0,2}-[0-9]{1,3}$/.test(String(name)) }
// One named window rule (Lua for `hyprctl eval`): new windows of `cls` open on
// workspace `workspaceId` (`silent`: without going there). Re-adding a name
// replaces the rule; enabled false turns it off (native spike).
function windowRule(name, cls, workspaceId, silent, enabled) {
  var id = Number(workspaceId)
  if (!isRuleName(name) || !(id >= 1) || Math.floor(id) !== id || typeof cls !== "string" || cls === "") return ""
  return "hl.window_rule({ name = " + luaQuote(name) + ", match = { class = " + luaQuote("^(" + escapeRegex(cls) + ")$")
    + " }, workspace = " + luaQuote(String(id) + (silent ? " silent" : "")) + ", enabled = " + (enabled === false ? "false" : "true") + " })"
}
// A window moved to a workspace without following it (a dispatcher).
function moveWindow(windowAddress, workspaceId) {
  var id = Number(workspaceId)
  if (!isAddress(windowAddress) || !(id >= 1) || Math.floor(id) !== id) return ""
  return "hl.dsp.window.move({ workspace = " + luaQuote(String(id)) + ", follow = false, window = " + luaQuote("address:" + address(windowAddress)) + " })"
}
// Back to a workspace by id (after an app pulled the user away).
function focusWorkspaceId(workspaceId) {
  var id = Number(workspaceId)
  if (!(id >= 1) || Math.floor(id) !== id) return ""
  return "hl.dsp.focus({ workspace = " + luaQuote(String(id)) + " })"
}
// Two windows trade places (a dispatcher; works in every tiled layout).
function swapWindows(a, b) {
  if (!isAddress(a) || !isAddress(b)) return ""
  return "hl.dsp.window.swap({ window = " + luaQuote("address:" + address(a)) + ", target = " + luaQuote("address:" + address(b)) + " })"
}
// Sizes for one of Kumiko's layouts on a workspace (Lua for `hyprctl eval`;
// needs hypr/kumiko.lua). "" unless every number is a positive finite one.
function setWeights(workspaceId, kind, weights) {
  var id = Number(workspaceId)
  if (!(id >= 1) || Math.floor(id) !== id || ["grid", "columns", "rows"].indexOf(kind) === -1) return ""
  var parts = []
  for (var axis in weights) {
    if (!Object.prototype.hasOwnProperty.call(weights, axis)) continue
    if (["cols", "rows", "last"].indexOf(axis) === -1) return ""
    var list = weights[axis]
    if (!Array.isArray(list) || list.length === 0 || list.length > 64) return ""
    for (var i = 0; i < list.length; i++) if (typeof list[i] !== "number" || !(list[i] > 0) || !isFinite(list[i])) return ""
    parts.push(axis + " = { " + list.map(function(n) { return String(n) }).join(", ") + " }")
  }
  return "if kumiko and kumiko.set_weights then kumiko.set_weights(" + id + ", " + luaQuote(kind) + ", { " + parts.join(", ") + " }) end"
}
// A pattern's places held open in Kumiko's layouts while it opens (Lua
// for `hyprctl eval`). Classes go in as plain strings (luaQuote), compared
// exactly by the module; "" for anything it can't vouch for.
// `seconds`: how long the hold lasts if nothing lets go of it (the opening's
// own time, and a little): the module ends it then.
function reserveCall(workspaceId, classes, seconds) {
  var id = Number(workspaceId)
  if (!(id >= 1) || Math.floor(id) !== id || !Array.isArray(classes) || !classes.length || classes.length > 16) return ""
  for (var i = 0; i < classes.length; i++) {
    var c = classes[i]
    if (typeof c !== "string" || c === "" || c.length > 256 || /[\u0000-\u001f\u007f]/.test(c)) return ""
  }
  var life = Number(seconds) >= 5 && Number(seconds) <= 120 ? ", " + Math.floor(Number(seconds)) : ""
  return "if kumiko and kumiko.reserve then kumiko.reserve(" + id + ", { " + classes.map(luaQuote).join(", ") + " }" + life + ") end"
}
// The widget going away, with Kumiko's Lua module loaded: the module turns
// Kumiko's keep rules and names off after `seconds` unless a widget started
// again meanwhile (hypr/kumiko.lua K.leaving).
// A helper's argv: under a deadline, and killed if its parent is (when
// Omarchy unloads the plugin, the shell ends `timeout`; without this the
// command itself would keep running).
function bounded(seconds, argv) {
  return ["timeout", String(seconds), "setpriv", "--pdeathsig", "KILL"].concat(argv)
}
// The last widget leaving, with its run's token (digits only, Live.js).
function leavingCall(seconds, token) {
  var s = Math.floor(Number(seconds))
  if (!(s >= 1 && s <= 30)) s = 20
  var t = String(token === undefined || token === null ? "" : token)
  if (!/^[0-9]{1,24}$/.test(t)) return ""
  return "if kumiko and kumiko.leaving then kumiko.leaving(" + s + ", " + luaQuote(t) + ") end"
}
function releaseCall(workspaceId) {
  var id = Number(workspaceId)
  if (!(id >= 1) || Math.floor(id) !== id) return ""
  return "if kumiko and kumiko.release then kumiko.release(" + id + ") end"
}
// The Lua that asks for a workspace's sizes (plain lines, the sizes file's format).
function weightsQuery(workspaceId) {
  var id = Number(workspaceId)
  if (!(id >= 1) || Math.floor(id) !== id) return ""
  return "return kumiko and kumiko.workspace_weights and kumiko.workspace_weights(" + id + ") or 'none'"
}
