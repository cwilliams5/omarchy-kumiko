// Patterns (docs/PATTERNS.md): pure decisions, node-testable. The
// pattern engine in Workspaces.qml gathers the facts and sends what
// WorkspaceModel.js builds.

// The kind of one of Kumiko's layouts ("grid"), or "" for any other.
function kumikoKind(layout) {
  var match = /^lua:kumiko-(grid|columns|rows)$/.exec(String(layout || ""))
  return match ? match[1] : ""
}

// The sizes file's lines ("<ws>\t<kind>\t<axis>\t<w,...>") → { axis: [numbers] } for one
// workspace and kind. Lines that don't fit are skipped.
// The answer to the sizes query: {} for "none", the sizes when every line
// reads as one, null for anything else (an error, a cut-off reply).
function weightsAnswer(text, workspaceId, kind) {
  var t = String(text || "").trim()
  if (t === "none") return {}
  var lines = t.split("\n").filter(function(l) { return l !== "" })
  if (!lines.length || !lines.every(function(l) { return /^(-?\d+)\t(grid|columns|rows)\t(cols|rows|last)\t([0-9.eE+\-,]+)$/.test(l) })) return null
  return weightsFromLines(t, workspaceId, kind)
}
function weightsFromLines(text, workspaceId, kind) {
  var out = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var m = /^(-?\d+)\t(grid|columns|rows)\t(cols|rows|last)\t([0-9.eE+\-,]+)$/.exec(lines[i])
    if (!m || Number(m[1]) !== Number(workspaceId) || m[2] !== kind) continue
    var list = m[4].split(",").map(Number)
    if (list.length && list.length <= 64 && list.every(function(n) { return n > 0 && isFinite(n) })) out[m[3]] = list
  }
  return out
}

// A pattern from a workspace as it is: windows [{ address, class, app, x, y,
// w, h }] (tiled ones; positions in pixels), its layout, its sizes. Places in
// reading order (by top-left corner: rows, left to right), each with its centre as
// a fraction of the arrangement's bounding box, so it fits any screen.
function capture(windows, layout, weights) {
  var list = (windows || []).filter(function(w) { return w && w["class"] && w.w > 0 && w.h > 0 })
  var pattern = { alreadyOpen: "new", places: [] }
  if (layout) pattern.layout = layout
  if (kumikoKind(layout) && weights && Object.keys(weights).length) pattern.weights = weights
  if (!list.length) return pattern
  var box = bounds(list)
  // By top-left corners: a row at a time, left to right (tops within a
  // quarter of the shorter window count as one row).
  list = list.slice().sort(function(a, b) {
    if (Math.abs(a.y - b.y) > Math.min(a.h, b.h) / 4) return a.y - b.y
    return a.x - b.x
  })
  pattern.places = list.map(function(w) {
    return { app: w.app || "", "class": w["class"], x: round(fraction(w.x + w.w / 2, box.x, box.w)),
      y: round(fraction(w.y + w.h / 2, box.y, box.h)), keep: "off" }
  })
  return pattern
}
function bounds(list) {
  var x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
  for (var i = 0; i < list.length; i++) {
    x0 = Math.min(x0, list[i].x); y0 = Math.min(y0, list[i].y)
    x1 = Math.max(x1, list[i].x + list[i].w); y1 = Math.max(y1, list[i].y + list[i].h)
  }
  return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 }
}
function fraction(v, start, size) { return size > 0 ? Math.max(0, Math.min(1, (v - start) / size)) : 0.5 }
function round(n) { return Math.round(n * 1000) / 1000 }

// What opening a pattern on workspace `workspaceId` takes. windows: every
// window [{ address, class, workspace (id), special (bool) }]. For each place,
// in order: a window already there of its class ("here"); else, with one open
// elsewhere, by the pattern's alreadyOpen: another started ("launch", the
// default; `probe` is the open one, moved here if no new window comes, since
// then it's a one-window app), brought ("bring"), or left there
// ("elsewhere"). An app known to have one window or with no app to start is
// always brought under "new". `oneWindow`: { single: classes (the user's
// "always" and the learned), never: classes (always started again, never
// tested), detect: whether to test the others } (a plain list = single).
// With none open: its app started ("launch"), or nothing it can do
// ("missing"). Each window serves one place. Never closes or touches
// anything else.
function plan(pattern, windows, workspaceId, oneWindow) {
  var ow = oneWindow || {}
  var singles = Array.isArray(ow) ? ow : (ow.single || [])
  var never = Array.isArray(ow) ? [] : (ow.never || [])
  var detect = Array.isArray(ow) || ow.detect !== false
  var used = {}, steps = []
  var places = (pattern && pattern.places) || []
  var all = windows || []
  // The pattern's windows already here: what `fill` would give each place.
  var owner = fill(places.map(function(p, i) { return { place: i, action: "" } }), places,
    all.filter(function(w) { return w.workspace === workspaceId }))
  for (var i = 0; i < places.length; i++) {
    if (owner[i] !== undefined) used[owner[i]] = true
    steps.push(owner[i] !== undefined ? { place: i, action: "here", address: owner[i] } : { place: i, action: "" })
  }
  for (var j = 0; j < steps.length; j++) {
    if (steps[j].action) continue
    var place = places[j]
    var mode = pattern.alreadyOpen || "new"
    var neverSingle = never.indexOf(place["class"]) !== -1
    var single = singles.indexOf(place["class"]) !== -1 && !neverSingle
    var other = pick(all, place["class"], used, function(w) { return (w.workspace !== workspaceId && w.workspace >= 1) || w.minimized === true })
    // "Start another" moves only an app that can't have a second window; one
    // with nothing to start (no desktop entry) is left where it is.
    if (other && (mode === "bring" || (mode === "new" && single))) steps[j] = { place: j, action: "bring", address: other.address }
    else if (other && (mode === "leave" || !place.app)) steps[j] = { place: j, action: "elsewhere", address: other.address }
    else if (other && detect && !neverSingle) steps[j] = { place: j, action: "launch", app: place.app, "class": place["class"], probe: other.address }
    else if (other) steps[j] = { place: j, action: "launch", app: place.app, "class": place["class"] }
    else if (place.app) steps[j] = { place: j, action: "launch", app: place.app, "class": place["class"] }
    else steps[j] = { place: j, action: "missing" }
  }
  return steps
}
// Which window on the pattern's workspace fills which place, as
// { placeIndex: address }: the window the plan chose for it (one already
// here, or one brought) if it's there, else the first window of its class
// that no other place has. The one answer to "is this place filled, and by
// what": the plan, the progress check, the one-window probe and the final
// arrangement all ask it. Places left elsewhere or missing get none.
function fill(steps, places, windowsHere) {
  var owner = {}, used = {}, present = {}
  var here = windowsHere || []
  for (var w = 0; w < here.length; w++) present[here[w].address] = true
  var counts = function(s) { return s.action !== "elsewhere" && s.action !== "missing" }
  for (var i = 0; i < steps.length; i++) {
    var s = steps[i]
    if (counts(s) && (s.action === "here" || s.action === "bring") && s.address && present[s.address] && !used[s.address]) {
      owner[i] = s.address
      used[s.address] = true
    }
  }
  for (var k = 0; k < steps.length; k++) {
    if (owner[k] !== undefined || !counts(steps[k])) continue
    var cls = places[k] ? places[k]["class"] : ""
    for (var m = 0; m < here.length; m++) {
      if (here[m]["class"] === cls && !used[here[m].address]) { owner[k] = here[m].address; used[here[m].address] = true; break }
    }
  }
  return owner
}
function pick(windows, cls, used, where) {
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (w["class"] === cls && !used[w.address] && where(w)) { used[w.address] = true; return w }
  }
  return null
}

// The swaps that put each place's window where the pattern had it, once the
// windows are there: places [{ x, y }] (fractions), owner: { placeIndex:
// address }, windows on the workspace [{ address, x, y, w, h }] (pixels, as
// laid out now). For each place in order: the window now at its point (in
// the current arrangement's bounding box) trades with the place's window: a
// window that isn't the pattern's gives way, as in the design's sorted
// layouts (docs/PATTERNS.md, "How it works"), and stays on the workspace.
// A window already settled into an earlier place is never moved again.
// Returns [[a, b], ...], to run in order.
function arrange(places, owner, windows) {
  var list = (windows || []).map(function(w) { return { address: w.address, x: w.x, y: w.y, w: w.w, h: w.h } })
  if (list.length < 2) return []
  var box = bounds(list), swaps = [], settled = {}
  for (var i = 0; i < places.length; i++) {
    var mine = owner[i]
    var me = find(list, mine)
    if (!me) continue
    var px = box.x + places[i].x * box.w, py = box.y + places[i].y * box.h
    var there = at(list, px, py)
    if (there && there !== me && !settled[there.address]) {
      swaps.push([me.address, there.address])
      var keep = { x: me.x, y: me.y, w: me.w, h: me.h }
      me.x = there.x; me.y = there.y; me.w = there.w; me.h = there.h
      there.x = keep.x; there.y = keep.y; there.w = keep.w; there.h = keep.h
    }
    settled[mine] = true
  }
  return swaps
}
function find(list, address) {
  for (var i = 0; i < list.length; i++) if (list[i].address === address) return list[i]
  return null
}
// The window whose box holds the point, else the one whose centre is nearest.
function at(list, x, y) {
  var best = null, bestD = Infinity
  for (var i = 0; i < list.length; i++) {
    var w = list[i]
    if (x >= w.x && x < w.x + w.w && y >= w.y && y < w.y + w.h) return w
    var d = Math.pow(w.x + w.w / 2 - x, 2) + Math.pow(w.y + w.h / 2 - y, 2)
    if (d < bestD) { bestD = d; best = w }
  }
  return best
}

// How an app is treated: "one" (the user's always list), "several"
// (never), "auto" (Kumiko decides; `learned` says if it has).
function oneWindowMode(cls, settings) {
  if ((settings.oneWindowNever || []).indexOf(cls) !== -1) return "several"
  if ((settings.oneWindowAlways || []).indexOf(cls) !== -1) return "one"
  return "auto"
}
// How an app is treated as edits: one window (the always list), several
// (the never list) or Kumiko decides ("auto": on neither; what it learned
// stays). Setting one or several forgets what was learned.
function oneWindowEdits(cls, mode) {
  var edits = [{ drop: ["oneWindowAlways"], value: cls }, { drop: ["oneWindowNever"], value: cls }]
  if (mode === "one") edits.push({ add: ["oneWindowAlways"], value: cls }, { drop: ["oneWindowApps"], value: cls })
  if (mode === "several") edits.push({ add: ["oneWindowNever"], value: cls }, { drop: ["oneWindowApps"], value: cls })
  return edits
}

// Whether an automatic opening goes ahead on a workspace with these windows
// on it ([{ class }]): "" if so, else why not (the pattern's ifNotEmpty).
// An opening asked for by hand always goes ahead.
function skipReason(pattern, here) {
  var list = here || []
  var mode = (pattern && pattern.ifNotEmpty) || "fill"
  if (mode === "empty" && list.length) return "the workspace isn't empty"
  if (mode === "ownOnly") {
    var classes = ((pattern && pattern.places) || []).map(function(p) { return p["class"] })
    for (var i = 0; i < list.length; i++) if (classes.indexOf(list[i]["class"]) === -1) return "another app's window is there"
  }
  return ""
}

// "Keep here": one rule per kept place of each assigned pattern:
// [{ name, cls, workspace, silent }]. Names kumiko-keep-<workspace>-<place>.
// `guests` ({ currentId: homeId }, Omarchy's merged file): while a monitor is
// unplugged, its workspaces sit on another under borrowed numbers. A number a
// guest holds keeps no rules of its own (they'd send apps into someone
// else's workspace), and a workspace that's away keeps its rules where it
// sits now.
function keepRules(assign, patterns, guests) {
  var rules = [], away = {}
  var own = function(o, k) { return Object.prototype.hasOwnProperty.call(o || {}, k) }
  for (var current in guests || {}) if (own(guests, current)) away[String(guests[current])] = Number(current)
  var keys = Object.keys(assign || {}).sort(function(a, b) { return Number(a) - Number(b) })
  for (var i = 0; i < keys.length; i++) {
    var pattern = patterns[assign[keys[i]]]
    if (!pattern || own(guests, keys[i])) continue
    var target = own(away, keys[i]) ? away[keys[i]] : Number(keys[i])
    for (var j = 0; j < pattern.places.length; j++) {
      var place = pattern.places[j]
      if (place.keep === "follow" || place.keep === "quiet")
        rules.push({ name: "kumiko-keep-" + keys[i] + "-" + (j + 1), cls: place["class"], workspace: target, silent: place.keep === "quiet" })
    }
  }
  return rules
}

// Saving `pattern` (a capture) as `name`, over the file's patterns as written:
// { key, value }. Over one of that name (ignoring case) it keeps that name as
// written (assignments point at it) and everything about it but the
// arrangement: its choices, each app's keep here, and fields Kumiko doesn't
// know. The layout, sizes and places are the new capture's.
function saveOver(patterns, name, pattern) {
  var key = String(name), old = null
  for (var k in patterns || {}) {
    if (Object.prototype.hasOwnProperty.call(patterns, k) && k.toLowerCase() === key.toLowerCase()) { key = k; old = patterns[k] }
  }
  if (!old || typeof old !== "object" || Array.isArray(old)) return { key: key, value: pattern }
  var value = JSON.parse(JSON.stringify(old))
  var oldPlaces = Array.isArray(old.places) ? old.places : []
  value.places = pattern.places.map(function(place) {
    var copy = JSON.parse(JSON.stringify(place))
    for (var j = 0; j < oldPlaces.length; j++) {
      if (oldPlaces[j] && oldPlaces[j]["class"] === place["class"] && oldPlaces[j].keep !== undefined) { copy.keep = oldPlaces[j].keep; break }
    }
    return copy
  })
  if (pattern.layout) value.layout = pattern.layout; else delete value.layout
  if (pattern.weights) value.weights = pattern.weights; else delete value.weights
  return { key: key, value: value }
}

// A name for a new pattern from `base` that no pattern has yet (names ignore
// case): "Code", else "Code 2", "Code 3"... within the 32 characters a name
// may have.
function uniqueName(patterns, base) {
  var taken = {}
  for (var key in patterns) if (Object.prototype.hasOwnProperty.call(patterns, key)) taken[key.toLowerCase()] = true
  if (!taken[String(base).toLowerCase()]) return base
  for (var n = 2; n < 100; n++) {
    var suffix = " " + n
    var name = Array.from(String(base)).slice(0, 32 - suffix.length).join("") + suffix
    if (!taken[name.toLowerCase()]) return name
  }
  return ""
}

// The keep rules for Kumiko's Lua module (hypr/kumiko.lua reads them at each
// config reload, so the rules come back with the config itself, with no eval
// afterwards). One rule a line, "name<TAB>workspace<TAB>0|1<TAB>class"
// (1: quietly); classes have no control characters (classProblem), so a tab
// can't be part of one. A comment line first, so the file exists when empty.
function keepFile(rules) {
  var lines = ["# Kumiko: keep-here rules, re-added by hypr/kumiko.lua at each config reload"]
  for (var i = 0; i < (rules || []).length; i++) {
    var r = rules[i]
    if (!/^kumiko-keep-[1-9][0-9]{0,2}-[0-9]{1,3}$/.test(String(r.name)) || !(r.workspace >= 1) || Math.floor(r.workspace) !== r.workspace) continue
    if (typeof r.cls !== "string" || r.cls === "" || r.cls.length > 256 || /[\u0000-\u001f\u007f]/.test(r.cls)) continue
    lines.push(r.name + "\t" + r.workspace + "\t" + (r.silent ? "1" : "0") + "\t" + r.cls)
  }
  return lines.join("\n") + "\n"
}

// The session's opened workspaces file: one workspace number a line.
function parseOpened(text) {
  var out = []
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length && out.length < 200; i++) {
    var n = Number(lines[i])
    if (/^[1-9][0-9]{0,2}$/.test(lines[i]) && out.indexOf(n) === -1) out.push(n)
  }
  return out
}
// Rule names file (one a line): only names Kumiko gives. A claim's line
// carries when it was added ("name<TAB>seconds").
function parseRules(text) {
  var names = [], times = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length && names.length < 2000; i++) {
    var m = /^(kumiko-(keep|claim)-[1-9][0-9]{0,2}-[0-9]{1,3})(\t([0-9]{1,12}))?$/.exec(lines[i])
    if (!m || names.indexOf(m[1]) !== -1) continue
    names.push(m[1])
    if (m[4]) times[m[1]] = Number(m[4])
  }
  return { names: names, times: times }
}
