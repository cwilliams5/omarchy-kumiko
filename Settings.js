// Kumiko's settings file (~/.config/omarchy/kumiko.json): pure reading,
// merging and migration, node-testable. SettingsStore.qml does the file I/O.
//
// The rules (omarchy-plugin skill, settings.md; Transom's rule 19):
// - A file that isn't a JSON object is a problem: SettingsStore pauses
//   saving until it's fixed, so a click can't replace a file it couldn't read.
// - Keys Kumiko doesn't know, and known keys with bad values, stay in the file
//   exactly as written: a save only replaces the keys it changes. A bad value
//   reads as that key's default and is reported as a warning. Inside names,
//   patterns and assign, entries Kumiko refuses (and pattern fields it
//   doesn't know) are kept as written too (merge's `settings`); a one-window
//   list keeps only the classes it can use.

// What each key takes. The settings panel lists them in its own order
// (SettingsPanel.qml rows).
var SPEC = {
  // The layout button's side of the workspaces (U2).
  layoutButtonSide: { type: "enum", values: ["left", "right"], fallback: "left" },
  // What the layout button shows: the layout's icon, its name ("Floating",
  // as YASB shows it), or both (U7).
  layoutButtonShows: { type: "enum", values: ["icon", "text", "both"], fallback: "icon" },
  // What a left-click on the layout button does: open the layout menu, or
  // cycle like Super+L (U3; the menu is Cody's default).
  layoutClick: { type: "enum", values: ["menu", "cycle"], fallback: "menu" },
  // What a workspace shows: its name and its windows, the name only, or the
  // windows only (a workspace with none to show still shows its name) (U7).
  chipShows: { type: "enum", values: ["both", "name", "windows"], fallback: "both" },
  // Windows as app icons, or as app names.
  windowsAs: { type: "enum", values: ["icons", "names"], fallback: "icons" },
  // A named workspace's number before its name: "1 Main" (U7).
  showNumber: { type: "bool", fallback: false },
  // Which workspaces show (P8): only those in use (with windows, or in
  // view), or also the unused ones from 1 to `slots` (like Omarchy's widget).
  // A file from before P8 with slots 0 reads as "inUse".
  workspacesShown: { type: "enum", values: ["upTo", "inUse"], fallback: "upTo" },
  // Workspaces 1..slots of each monitor always show, empty or not, like
  // Omarchy's widget (0: only those with windows, and the active one).
  slots: { type: "int", min: 0, max: 10, fallback: 5 },
  // Chips for special workspaces (the scratchpad, Quake console and others):
  // their glyph and the icons of the windows in them, the icons only (the
  // glyph when there are none), or no chip. Off by default (Cody, U7: on
  // since U4, "a cool idea, but it should be behind an option").
  specialWorkspaces: { type: "enum", values: ["both", "icons", "none"], fallback: "none" },
  // The workspace in view: a pill (accent border and fill, as YASB draws
  // it), a fill, an outline, or bold text only (U7).
  activeStyle: { type: "enum", values: ["pill", "fill", "outline", "bold"], fallback: "pill" },
  // A faint fill under the workspace the pointer is on.
  hoverHighlight: { type: "bool", fallback: true },
  // Kumiko's tooltips (a workspace's windows, the layout).
  tooltips: { type: "bool", fallback: true },
  // Which windows get an icon: all (a minimized one too, faded, on the
  // workspace it came from), all but minimized ones (those sit together at
  // the end), or only each workspace's active window.
  iconsShown: { type: "enum", values: ["all", "unminimized", "active"], fallback: "unminimized" },
  // Which workspaces show their windows: all, only the one in view, or all
  // but the one in view.
  iconsOn: { type: "enum", values: ["all", "active", "inactive"], fallback: "all" },
  // Icon order: as the windows opened, by app name, or most recently used
  // first.
  iconSort: { type: "enum", values: ["launch", "alpha", "recent"], fallback: "launch" },
  // Which icons are in colour: the focused window's, the workspace in
  // view's, or all. The rest are plain: the bar's text colour, like
  // Omarchy's own glyphs.
  iconColour: { type: "enum", values: ["activeWindow", "activeWorkspace", "all"], fallback: "activeWindow" },
  // What "in colour" means: true colour, grayscale, or shades of the theme's
  // accent (Transom's "themed").
  colourType: { type: "enum", values: ["true", "grayscale", "theme"], fallback: "true" },
  // The focused window's icon in true colour, whatever the two above say.
  focusedTrueColour: { type: "bool", fallback: false },
  // Faded icons: all but the focused window's, those on workspaces not in
  // view, or none. A minimized window's icon is always faded.
  dimIcons: { type: "enum", values: ["allButActive", "inactiveWorkspaces", "none"], fallback: "allButActive" },
  // App icons: their size, in Omarchy's spacing units (U5).
  iconSize: { type: "int", min: 10, max: 32, fallback: 16 },
  // A click on an app icon goes to its workspace and focuses that window,
  // instead of acting like a click on the workspace (U6).
  iconClickFocusesWindow: { type: "bool", fallback: false },
  // Spacing, in Omarchy's spacing units (U5, U7): between icons, between
  // workspaces, inside each workspace's edges, and between a workspace's
  // name and its icons.
  iconSpacing: { type: "int", min: 0, max: 24, fallback: 4 },
  workspaceSpacing: { type: "int", min: 0, max: 24, fallback: 2 },
  chipPadding: { type: "int", min: 0, max: 16, fallback: 5 },
  // How far the highlight (pill, fill, outline, hover) reaches past a
  // workspace's own sides, into the gap beside it (P12): a roomier pill
  // without spreading the bar or making it taller.
  pillPadding: { type: "int", min: 0, max: 12, fallback: 0 },
  labelGap: { type: "int", min: 0, max: 16, fallback: 4 },
  // How wide a window's name may get with windowsAs "names", in Omarchy's
  // spacing units.
  windowNameMaxWidth: { type: "int", min: 40, max: 400, fallback: 100 },
  // Workspace names (B1), by Hyprland's workspace number: { "1": "Main" }.
  // A second monitor's workspaces are 11-20 (Omarchy's blocks). Applied as
  // Hyprland's own names, so every program sees them.
  names: { type: "names", fallback: {} },
  // Patterns (phase E, docs/PATTERNS.md): saved workspace arrangements, by
  // name (readPatterns says what one holds), the workspace each is assigned
  // to ({ "2": "Music" }), and whether assigned ones open at login (otherwise
  // on the first visit to their workspace in a session).
  patterns: { type: "patterns", fallback: {} },
  assign: { type: "assign", fallback: {} },
  patternsAtLogin: { type: "bool", fallback: false },
  // Window classes of apps that only ever have one window (Signal, say):
  // starting one again just shows its window, so a pattern moves it instead.
  // Kumiko adds an app here the first time it sees that happen (learned).
  oneWindowApps: { type: "classes", fallback: [] },
  // P11 (Cody): the user's own lists (always one window; never, so always
  // started again), and the detection: on or off, how long to wait for a new
  // window before deciding, and whether to remember what it learns.
  oneWindowAlways: { type: "classes", fallback: [] },
  oneWindowNever: { type: "classes", fallback: [] },
  oneWindowDetect: { type: "bool", fallback: true },
  oneWindowSeconds: { type: "int", min: 2, max: 60, fallback: 6 },
  oneWindowRemember: { type: "bool", fallback: true }
}

// Before U7, one key, displayMode, chose icons, app names, full-colour icons
// or nothing, and showSpecialWorkspaces (true/false) the special workspace
// chips. A file (or a Konospaces bar entry) that still has them reads as what
// they meant, for each key the file doesn't set itself. They stay in the
// file, untouched, like any key Kumiko doesn't use.
var LEGACY_DISPLAY_MODES = {
  icons: {},
  text: { windowsAs: "names" },
  original: { iconColour: "all", colourType: "true" },
  none: { chipShows: "name" }
}
function legacy(parsed) {
  var out = {}
  if (has(parsed, "displayMode") && has(LEGACY_DISPLAY_MODES, parsed.displayMode)) {
    var mapped = LEGACY_DISPLAY_MODES[parsed.displayMode]
    for (var key in mapped) out[key] = mapped[key]
  }
  if (typeof parsed.showSpecialWorkspaces === "boolean") out.specialWorkspaces = parsed.showSpecialWorkspaces ? "both" : "none"
  if (parsed.slots === 0) out.workspacesShown = "inUse"
  return out
}

// --- Workspace names (B1). An allow-list, checked before anything else: a
// name only reaches Hyprland's Lua (through luaQuote) once it has passed.
// Hyprland reads some words as workspace selectors (numbers, "special",
// "name:", "empty", "prev"/"previous", "e+1", "r-1", "m~1", "+1"), so a name
// that could look like one is refused rather than repaired.
var NAME_MAX = 32
function nameProblem(name) {
  if (typeof name !== "string") return "isn't text"
  var trimmed = name.trim()
  if (trimmed === "") return "is empty"
  if (trimmed !== name) return "starts or ends with a space"
  if (Array.from(name).length > NAME_MAX) return "is longer than " + NAME_MAX + " characters"
  if (/[\u0000-\u001f\u007f]/.test(name)) return "has a control character"
  if (/["\\]/.test(name)) return "has a quote or backslash"
  if (/^[0-9+\-~]/.test(name)) return "starts with a digit, +, - or ~ (Hyprland would read it as a number)"
  if (/^(special|name:|empty|prev|previous)/i.test(name)) return "starts with a word Hyprland reads as a selector"
  if (/^[erm][+\-~]/i.test(name)) return "looks like a relative selector (e+1, r-1, m~1)"
  return ""
}
function isWorkspaceKey(key) { return /^[1-9][0-9]?$/.test(key) || key === "100" }

// { names: {id: name}, warnings: [...] }: the usable ones. Names must be
// unique (ignoring case): a duplicate keeps the lowest workspace's.
function readNames(value) {
  var names = {}, warnings = []
  if (!isPlainObject(value)) return { names: names, warnings: value === undefined ? [] : ["names isn't an object ({ \"1\": \"Main\" })"] }
  var keys = Object.keys(value).sort(function(a, b) { return Number(a) - Number(b) })
  var seen = {}
  for (var i = 0; i < keys.length; i++) {
    var key = keys[i], name = value[key]
    if (!isWorkspaceKey(key)) { warnings.push("names: \"" + key + "\" isn't a workspace number (1-100)"); continue }
    var problem = nameProblem(name)
    if (problem) { warnings.push("names: workspace " + key + "'s name " + problem); continue }
    var folded = name.toLowerCase()
    if (has(seen, folded)) { warnings.push("names: \"" + name + "\" is already workspace " + seen[folded] + "'s"); continue }
    seen[folded] = key
    names[key] = name
  }
  return { names: names, warnings: warnings }
}

// --- Patterns (E1). Checked before use; anything that would reach a command
// or Hyprland's Lua passes an allow-list here first, and the rest is dropped
// with a warning, never repaired.
//   patterns: { "<name>": {
//     layout: one of LAYOUT_MODES (optional),
//     weights: { cols|rows|last: [positive numbers] } (Kumiko's layouts),
//     alreadyOpen: "new" (the default: start another; a one-window app,
//                  which can't, is moved here instead: oneWindowApps) |
//                  "bring" (move it here) | "leave" (leave it where it is;
//                  only apps open nowhere are started),
//     opens: "firstVisit" (the first time its workspace comes into view in a
//            session, the default) | "everyVisit" | "login" (when the session
//            starts) | "manual" (only when asked: menu or command),
//     ifNotEmpty: what an automatic opening does on a workspace with windows:
//            "fill" (fill in what's missing, the default) | "ownOnly" (only
//            if they're all its own apps) | "empty" (only on an empty one),
//     showInMenu: true (the default) | false: listed in the layout menu,
//     places: [ { app: desktop entry id ("" for none), class: the window
//                 class, x, y: its centre (0..1 of the arrangement),
//                 keep: "off" | "follow" | "quiet" } ] } }
//   assign: { "<workspace number>": "<pattern name>" }
var LAYOUT_MODES = ["dwindle", "master", "monocle", "scrolling", "floating", "lua:kumiko-grid", "lua:kumiko-columns", "lua:kumiko-rows"]
var MAX_PATTERNS = 32, MAX_PLACES = 16, MAX_WEIGHTS = 64
// A desktop entry id, without ".desktop": started as an argument, never
// through a shell, and looked up among the installed entries first. Spaces
// and @ are fine (web apps have them); paths, quotes, control characters and
// a leading "-" (an option) are not.
function appProblem(app) {
  if (typeof app !== "string") return "isn't text"
  if (app === "") return ""
  if (app.length > 128) return "is too long"
  if (/^[\s\-.]/.test(app)) return "starts with a space, - or ."
  if (/[\/\\"'`$\u0000-\u001f\u007f]/.test(app)) return "has a character an app id can't have"
  if (/\.desktop$/.test(app)) return "ends with .desktop (leave it off)"
  return ""
}
// A window class: matched exactly (Kumiko escapes it for the rule).
function classProblem(cls) {
  if (typeof cls !== "string" || cls === "") return "isn't text"
  if (cls.length > 256) return "is too long"
  if (/[\u0000-\u001f\u007f]/.test(cls)) return "has a control character"
  return ""
}
function readWeights(value) {
  if (value === undefined) return {}
  if (!isPlainObject(value)) return null
  var out = {}
  for (var axis in value) {
    if (!has(value, axis)) continue
    if (["cols", "rows", "last"].indexOf(axis) === -1) return null
    var list = value[axis]
    if (!Array.isArray(list) || list.length === 0 || list.length > MAX_WEIGHTS) return null
    for (var i = 0; i < list.length; i++) if (typeof list[i] !== "number" || !(list[i] > 0) || !isFinite(list[i])) return null
    out[axis] = list.slice()
  }
  return out
}
function readPattern(value) {
  if (!isPlainObject(value)) return { problem: "isn't an object" }
  var out = { layout: "", weights: {}, alreadyOpen: "new", opens: "firstVisit", ifNotEmpty: "fill", places: [] }
  var choices = { opens: ["firstVisit", "everyVisit", "login", "manual"], ifNotEmpty: ["fill", "ownOnly", "empty"] }
  out.showInMenu = true
  if (has(value, "showInMenu")) {
    if (typeof value.showInMenu !== "boolean") return { problem: "showInMenu isn't true or false" }
    out.showInMenu = value.showInMenu
  }
  for (var field in choices) {
    if (!has(value, field)) continue
    if (choices[field].indexOf(value[field]) === -1) return { problem: field + " isn't one of " + choices[field].join(", ") }
    out[field] = value[field]
  }
  // "" (or none): the workspace keeps its own layout.
  if (has(value, "layout") && value.layout !== "") {
    if (LAYOUT_MODES.indexOf(value.layout) === -1) return { problem: "has a layout Kumiko doesn't set" }
    out.layout = value.layout
  }
  var weights = readWeights(value.weights)
  if (weights === null) return { problem: "has sizes (weights) Kumiko can't use" }
  out.weights = weights
  if (has(value, "alreadyOpen")) {
    if (["leave", "bring", "new"].indexOf(value.alreadyOpen) === -1) return { problem: "alreadyOpen isn't \"leave\", \"bring\" or \"new\"" }
    out.alreadyOpen = value.alreadyOpen
  }
  var places = has(value, "places") ? value.places : []
  if (!Array.isArray(places) || places.length > MAX_PLACES) return { problem: "places isn't a list of up to " + MAX_PLACES }
  for (var i = 0; i < places.length; i++) {
    var p = places[i], n = i + 1
    if (!isPlainObject(p)) return { problem: "place " + n + " isn't an object" }
    var app = has(p, "app") ? p.app : ""
    var problem = appProblem(app)
    if (problem) return { problem: "place " + n + "'s app " + problem }
    problem = classProblem(p["class"])
    if (problem) return { problem: "place " + n + "'s class " + problem }
    var x = has(p, "x") ? p.x : 0.5, y = has(p, "y") ? p.y : 0.5
    if (typeof x !== "number" || typeof y !== "number" || !(x >= 0 && x <= 1) || !(y >= 0 && y <= 1)) return { problem: "place " + n + "'s position isn't 0 to 1" }
    var keep = has(p, "keep") ? p.keep : "off"
    if (["off", "follow", "quiet"].indexOf(keep) === -1) return { problem: "place " + n + "'s keep isn't off, follow or quiet" }
    out.places.push({ app: app, "class": p["class"], x: x, y: y, keep: keep })
  }
  return { pattern: out }
}
// { patterns: {name: pattern}, warnings }
// A list of window classes ([] and a warning for anything else).
function readClasses(value) {
  if (value === undefined) return { classes: [], warnings: [] }
  if (!Array.isArray(value) || value.length > 64) return { classes: [], warnings: ["a one-window list isn't a list of up to 64 window classes"] }
  var out = [], warnings = []
  for (var i = 0; i < value.length; i++) {
    var problem = classProblem(value[i])
    if (problem) { warnings.push("a one-window list: entry " + (i + 1) + " " + problem); continue }
    if (out.indexOf(value[i]) === -1) out.push(value[i])
  }
  return { classes: out, warnings: warnings }
}
function readPatterns(value) {
  var patterns = {}, warnings = []
  if (value === undefined) return { patterns: patterns, warnings: warnings }
  if (!isPlainObject(value)) return { patterns: patterns, warnings: ["patterns isn't an object ({ \"Music\": { ... } })"] }
  var seen = {}, count = 0
  for (var name in value) {
    if (!has(value, name)) continue
    var problem = nameProblem(name)
    if (problem) { warnings.push("patterns: the name \"" + name + "\" " + problem); continue }
    if (has(seen, name.toLowerCase())) { warnings.push("patterns: \"" + name + "\" is already a pattern (names ignore case)"); continue }
    if (count >= MAX_PATTERNS) { warnings.push("patterns: more than " + MAX_PATTERNS + "; \"" + name + "\" skipped"); continue }
    var read = readPattern(value[name])
    if (read.problem) { warnings.push("patterns: \"" + name + "\" " + read.problem); continue }
    seen[name.toLowerCase()] = true
    count++
    patterns[name] = read.pattern
  }
  return { patterns: patterns, warnings: warnings }
}
// { assign: {id: name}, warnings }: only workspace numbers, only patterns
// that exist.
function readAssign(value, patterns) {
  var assign = {}, warnings = []
  if (value === undefined) return { assign: assign, warnings: warnings }
  if (!isPlainObject(value)) return { assign: assign, warnings: ["assign isn't an object ({ \"2\": \"Music\" })"] }
  for (var key in value) {
    if (!has(value, key)) continue
    if (!isWorkspaceKey(key)) { warnings.push("assign: \"" + key + "\" isn't a workspace number (1-100)"); continue }
    if (typeof value[key] !== "string" || !has(patterns, value[key])) { warnings.push("assign: workspace " + key + "'s pattern isn't one of the patterns"); continue }
    assign[key] = value[key]
  }
  return { assign: assign, warnings: warnings }
}

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function has(object, key) { return Object.prototype.hasOwnProperty.call(object, key) }

function defaults() {
  var out = {}
  for (var key in SPEC) out[key] = ["names", "patterns", "assign"].indexOf(SPEC[key].type) !== -1 ? {} : SPEC[key].type === "classes" ? [] : SPEC[key].fallback
  return out
}

// The value for `key`, or undefined if `value` isn't one it takes.
function valid(key, value) {
  var spec = SPEC[key]
  if (!spec) return undefined
  if (spec.type === "enum") return spec.values.indexOf(value) !== -1 ? value : undefined
  if (spec.type === "bool") return typeof value === "boolean" ? value : undefined
  if (spec.type === "names") return isPlainObject(value) && readNames(value).warnings.length === 0 ? value : undefined
  if (spec.type === "patterns") return isPlainObject(value) && readPatterns(value).warnings.length === 0 ? value : undefined
  if (spec.type === "classes") return Array.isArray(value) && readClasses(value).warnings.length === 0 ? value : undefined
  // A pattern name for each workspace number; whether the pattern exists is
  // checked when the file is read (the two keys are saved together).
  if (spec.type === "assign") {
    if (!isPlainObject(value)) return undefined
    for (var key in value) if (has(value, key) && (!isWorkspaceKey(key) || typeof value[key] !== "string" || nameProblem(value[key]))) return undefined
    return value
  }
  if (spec.type === "int") {
    return typeof value === "number" && Math.floor(value) === value && value >= spec.min && value <= spec.max
      ? value : undefined
  }
  return undefined
}

// { settings, raw, problems, warnings }. With problems, raw is null.
function read(text) {
  var parsed
  try {
    parsed = JSON.parse(String(text))
  } catch (error) {
    return { settings: defaults(), raw: null, problems: ["it isn't valid JSON"], warnings: [] }
  }
  if (!isPlainObject(parsed)) {
    return { settings: defaults(), raw: null, problems: ["it isn't a JSON object ({ ... })"], warnings: [] }
  }
  var settings = defaults(), warnings = []
  var old = legacy(parsed)
  for (var name in old) if (!has(parsed, name)) settings[name] = old[name]
  for (var key in SPEC) {
    if (!has(parsed, key)) continue
    if (SPEC[key].type === "names") {
      var read = readNames(parsed[key])
      settings[key] = read.names
      warnings = warnings.concat(read.warnings)
      continue
    }
    if (SPEC[key].type === "patterns") {
      var readP = readPatterns(parsed[key])
      settings[key] = readP.patterns
      warnings = warnings.concat(readP.warnings)
      continue
    }
    if (SPEC[key].type === "assign") continue
    if (SPEC[key].type === "classes") {
      var readC = readClasses(parsed[key])
      settings[key] = readC.classes
      warnings = warnings.concat(readC.warnings)
      continue
    }
    var value = valid(key, parsed[key])
    if (value === undefined) warnings.push(key + " has a value Kumiko can't use: " + JSON.stringify(parsed[key]) + "; using " + JSON.stringify(SPEC[key].fallback))
    else settings[key] = value
  }
  // Before patterns had their own "opens", one switch opened every assigned
  // one at login: a pattern that doesn't say reads that way.
  if (parsed.patternsAtLogin === true) {
    for (var pname in settings.patterns) {
      if (isPlainObject(parsed.patterns) && isPlainObject(parsed.patterns[pname]) && !has(parsed.patterns[pname], "opens")) settings.patterns[pname].opens = "login"
    }
  }
  // After patterns: an assignment names one.
  if (has(parsed, "assign")) {
    var readA = readAssign(parsed.assign, settings.patterns)
    settings.assign = readA.assign
    warnings = warnings.concat(readA.warnings)
  }
  return { settings: settings, raw: parsed, problems: [], warnings: warnings }
}

// The file's object with `changes` applied: a key set to undefined is
// removed, every other key is kept as it was. Changes to unknown keys or
// with bad values are refused (null).
//
// `settings` (what was read from `raw`; optional): for names, patterns and
// assign, a change is a whole map built from what was read, so on its own it
// would drop every entry the reader refused (a typo in a hand-edited pattern,
// a name used twice) and every field a pattern has that this Kumiko doesn't
// know (a newer one's). With `settings`, those are kept as written: an
// entry the change left as it was read is written as it is in the file, an
// edited pattern keeps the fields Kumiko doesn't know, and a refused entry
// stays unless the change sets that key itself.
function merge(raw, changes, settings) {
  var out = {}
  for (var key in raw) if (has(raw, key)) out[key] = raw[key]
  for (var name in changes) {
    if (!has(changes, name)) continue
    if (changes[name] === undefined) { delete out[name]; continue }
    // Only a Konospaces bar entry's migration brings the old key in.
    if (name === "displayMode" && has(LEGACY_DISPLAY_MODES, changes[name])) { out[name] = changes[name]; continue }
    if (valid(name, changes[name]) === undefined) return null
    var type = SPEC[name].type
    out[name] = settings && (type === "names" || type === "patterns" || type === "assign")
      ? keepAsWritten(raw ? raw[name] : undefined, settings[name], changes[name], type === "patterns") : changes[name]
  }
  return out
}
var PATTERN_FIELDS = ["layout", "weights", "alreadyOpen", "opens", "ifNotEmpty", "showInMenu", "places"]
function sameValue(a, b) { return JSON.stringify(a) === JSON.stringify(b) }
function keepAsWritten(written, read, changed, patterns) {
  if (!isPlainObject(written)) return changed
  read = isPlainObject(read) ? read : {}
  var out = {}
  for (var key in changed) {
    if (!has(changed, key)) continue
    if (has(written, key) && has(read, key) && sameValue(changed[key], read[key])) { out[key] = written[key]; continue }
    var value = changed[key]
    if (patterns && has(written, key) && isPlainObject(written[key]) && isPlainObject(value)) {
      var merged = {}
      for (var f in written[key]) if (has(written[key], f) && PATTERN_FIELDS.indexOf(f) === -1) merged[f] = written[key][f]
      for (var g in value) if (has(value, g)) merged[g] = value[g]
      value = merged
    }
    out[key] = value
  }
  for (var w in written) if (has(written, w) && !has(read, w) && !has(changed, w)) out[w] = written[w]
  return out
}

function serialize(raw) { return JSON.stringify(raw, null, 2) + "\n" }

// What a Konospaces-era bar entry (shell.json) held that Kumiko keeps: only
// known keys with good values. {} when there's nothing to bring over.
function fromBarEntry(entry) {
  var out = {}
  if (!isPlainObject(entry)) return out
  for (var key in SPEC) {
    if (has(entry, key) && valid(key, entry[key]) !== undefined) out[key] = entry[key]
  }
  if (has(entry, "displayMode") && has(LEGACY_DISPLAY_MODES, entry.displayMode)) out.displayMode = entry.displayMode
  return out
}

// The next value of a choice, wrapping (a toggle flips).
function nextValue(key, current) {
  var spec = SPEC[key]
  if (!spec) return undefined
  if (spec.type === "bool") return !current
  if (spec.type !== "enum") return undefined
  return spec.values[(spec.values.indexOf(current) + 1) % spec.values.length]
}
