// Kumiko's settings file (~/.config/omarchy/kumiko.json): pure reading,
// merging and migration, node-testable. SettingsStore.qml does the file I/O.
//
// The rules (omarchy-plugin skill, settings.md; Transom's rule 19):
// - A file that isn't a JSON object is a problem: SettingsStore pauses
//   saving until it's fixed, so a click can't replace a file it couldn't read.
// - Keys Kumiko doesn't know, and known keys with bad values, stay in the file
//   exactly as written: a save only replaces the keys it changes. A bad value
//   reads as that key's default and is reported as a warning.

// The order here is the settings panel's order.
var SPEC = {
  // What each workspace shows for its windows: icons, app names, full-colour
  // icons, or nothing.
  displayMode: { type: "enum", values: ["icons", "text", "original", "none"], fallback: "icons" },
  // The layout button's side of the workspaces (U2).
  layoutButtonSide: { type: "enum", values: ["left", "right"], fallback: "left" },
  // What a left-click on the layout button does: open the layout menu, or
  // cycle like Super+L (U3; the menu is Cody's default).
  layoutClick: { type: "enum", values: ["menu", "cycle"], fallback: "menu" },
  // Workspaces 1..slots of each monitor always show, empty or not, like
  // Omarchy's widget (0: only those with windows, and the active one).
  slots: { type: "int", min: 0, max: 10, fallback: 5 },
  // Chips for special workspaces: the scratchpad, Quake console and others (U4).
  showSpecialWorkspaces: { type: "bool", fallback: true },
  // App icons: their size and the space between them, in Omarchy's spacing
  // units (U5).
  iconSize: { type: "int", min: 10, max: 32, fallback: 16 },
  iconSpacing: { type: "int", min: 0, max: 24, fallback: 8 },
  // A click on an app icon goes to its workspace and focuses that window,
  // instead of acting like a click on the workspace (U6).
  iconClickFocusesWindow: { type: "bool", fallback: false },
  // How wide a window's name may get in "names" mode, in Omarchy's spacing units.
  windowNameMaxWidth: { type: "int", min: 40, max: 400, fallback: 100 }
}

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function has(object, key) { return Object.prototype.hasOwnProperty.call(object, key) }

function defaults() {
  var out = {}
  for (var key in SPEC) out[key] = SPEC[key].fallback
  return out
}

// The value for `key`, or undefined if `value` isn't one it takes.
function valid(key, value) {
  var spec = SPEC[key]
  if (!spec) return undefined
  if (spec.type === "enum") return spec.values.indexOf(value) !== -1 ? value : undefined
  if (spec.type === "bool") return typeof value === "boolean" ? value : undefined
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
  for (var key in SPEC) {
    if (!has(parsed, key)) continue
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
  return out
}

function nextDisplayMode(current) {
  var values = SPEC.displayMode.values
  return values[(values.indexOf(current) + 1) % values.length]
}
