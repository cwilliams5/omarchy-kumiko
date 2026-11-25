// Kumiko's settings file (~/.config/omarchy/kumiko.json): pure reading,
// merging and migration, node-testable. SettingsStore.qml does the file I/O.
//
// The rules (omarchy-plugin skill, settings.md; Transom's rule 19):
// - A file that isn't a JSON object is a problem: SettingsStore pauses
//   saving until it's fixed, so a click can't replace a file it couldn't read.
// - Keys Kumiko doesn't know, and known keys with bad values, stay in the file
//   exactly as written: a save only replaces the keys it changes. A bad value
//   reads as that key's default and is reported as a warning.

// What each key takes. The settings panel lists them in its own order
// (SettingsPanel.qml rows).
var SPEC = {
  // The layout button's side of the workspaces (U2).
  layoutButtonSide: { type: "enum", values: ["left", "right"], fallback: "left" },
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
  labelGap: { type: "int", min: 0, max: 16, fallback: 4 },
  // How wide a window's name may get with windowsAs "names", in Omarchy's
  // spacing units.
  windowNameMaxWidth: { type: "int", min: 40, max: 400, fallback: 100 },
  // Workspace names (B1), by Hyprland's workspace number: { "1": "Main" }.
  // A second monitor's workspaces are 11-20 (Omarchy's blocks). Applied as
  // Hyprland's own names, so every program sees them.
  names: { type: "names", fallback: {} }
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

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function has(object, key) { return Object.prototype.hasOwnProperty.call(object, key) }

function defaults() {
  var out = {}
  for (var key in SPEC) out[key] = SPEC[key].type === "names" ? {} : SPEC[key].fallback
  return out
}

// The value for `key`, or undefined if `value` isn't one it takes.
function valid(key, value) {
  var spec = SPEC[key]
  if (!spec) return undefined
  if (spec.type === "enum") return spec.values.indexOf(value) !== -1 ? value : undefined
  if (spec.type === "bool") return typeof value === "boolean" ? value : undefined
  if (spec.type === "names") return isPlainObject(value) && readNames(value).warnings.length === 0 ? value : undefined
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
    var value = valid(key, parsed[key])
    if (value === undefined) warnings.push(key + " has a value Kumiko can't use: " + JSON.stringify(parsed[key]) + "; using " + JSON.stringify(SPEC[key].fallback))
    else settings[key] = value
  }
  return { settings: settings, raw: parsed, problems: [], warnings: warnings }
}

// The file's object with `changes` applied: a key set to undefined is
// removed, every other key is kept as it was. Changes to unknown keys or
// with bad values are refused (null).
function merge(raw, changes) {
  var out = {}
  for (var key in raw) if (has(raw, key)) out[key] = raw[key]
  for (var name in changes) {
    if (!has(changes, name)) continue
    if (changes[name] === undefined) { delete out[name]; continue }
    // Only a Konospaces bar entry's migration brings the old key in.
    if (name === "displayMode" && has(LEGACY_DISPLAY_MODES, changes[name])) { out[name] = changes[name]; continue }
    if (valid(name, changes[name]) === undefined) return null
    out[name] = changes[name]
  }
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
