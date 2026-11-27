pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Settings.js" as SettingsModel
import "PatternModel.js" as Patterns

// Kumiko's settings (U8, P7): right-click anywhere on Kumiko, or
// `omarchy-shell kumiko settings`. Every row saves to ~/.config/omarchy/
// kumiko.json through the widget's SettingsStore, never to the bar entry.
// Built from Omarchy's own kit (KeyboardPanel, ButtonGroup, ToggleSwitch,
// Button), with Kumiko's own NameField and Stepper for names and numbers (no
// native text input), like the layout menu.
//
// Pages: the main one (the bar, one row per workspace, the look, the
// windows, colour, spacing, and Patterns ›), a workspace's (its name and
// pattern), the patterns list, and a pattern's own. The row under the cursor
// (or pointer) is explained at the bottom.
//
// Keys: up/down (j/k) move between rows; left/right (h/l) change a value, or
// on a row with › go in (right) and back (left); Enter changes, edits or goes
// in; Tab on a workspace goes to its pattern; x deletes a pattern (twice);
// Esc goes back, then closes.
Item {
  id: panelOwner
  visible: false
  required property var hostWidget
  property Item anchorItem: null

  property bool open: false
  property bool popoutSwitchClosing: false
  property int cursor: -1
  readonly property var settings: hostWidget.settingsValues
  readonly property var bar: hostWidget.bar
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  function t(key) { return hostWidget.translate(key) }
  function help(key) { return hostWidget.translate("help." + key) }

  // --- Pages (P7).
  property string page: "main"
  property var history: []
  function go(to) {
    if (!to || to === page) return
    // The main page is the root: going there leaves no way "back".
    if (to === "main") { history = []; page = "main"; resetPage(); return }
    history = history.concat([page])
    page = to
    resetPage()
  }
  function back() {
    if (!history.length) { close(); return }
    page = history[history.length - 1]
    history = history.slice(0, -1)
    resetPage()
  }
  // The page shown now becomes `to` without a step back to it (a rename).
  function replacePage(to) { page = to; resetPage() }
  function resetPage() {
    cursor = -1
    editingId = 0
    renaming = ""
    nameError = ""
    confirmDelete = ""
    confirmForget = false
    fieldFocused = false
    if (scroller) scroller.contentY = 0
  }
  readonly property string patternPage: page.indexOf("pattern:") === 0 ? page.slice(8) : ""
  readonly property int workspacePage: page.indexOf("ws:") === 0 ? Number(page.slice(3)) : 0
  readonly property string pageTitle: page === "main" ? "Kumiko" : page === "patterns" ? t("sectionPatterns") : page === "oneWindow" ? t("oneWindowApps")
    : groupTitles[page] ? t(groupTitles[page])
    : workspacePage ? workspaceTitle(workspacePage) : patternPage
  readonly property string pageHelp: patternPage ? help("pagePattern") + " " + t("patternKeyHint").arg(patternPage)
    : groupTitles[page] ? help("pageGroup")
    : help(page === "main" ? "pageMain" : page === "patterns" ? "pagePatterns" : page === "oneWindow" ? "pageOneWindow" : "pageWorkspace")

  // --- What the rows show.
  readonly property var patternNames: hostWidget.patternNames
  readonly property var patterns: settings.patterns || ({})
  readonly property var assign: settings.assign || ({})
  readonly property var rows: page === "main" ? mainRows
    : page === "patterns" ? patternListRows
    : page === "oneWindow" ? oneWindowRows
    : groupRows[page] ? groupRows[page]
    : workspacePage ? workspaceRows(workspacePage)
    : patternPage ? patternRows(patternPage) : []

  function choice(key, label, options, section) {
    return { key: key, type: "choice", label: t(label), help: help(key), section: section ? t(section) : "",
      options: options.map(function(o) { return { value: o[0], label: t(o[1]) } }) }
  }
  function switchRow(key, label, section) { return { key: key, type: "toggle", label: t(label), help: help(key), section: section ? t(section) : "" } }
  function numberRow(key, label, from, to, section) { return { key: key, type: "number", label: t(label), help: help(key), from: from, to: to, section: section ? t(section) : "" } }
  function slotOf(id) { var s = (id - 1) % 10 + 1; return s === 10 ? "0" : String(s) }
  function workspaceTitle(id) {
    var name = (settings.names || {})[String(id)]
    return name ? slotOf(id) + " " + name : t("workspace").arg(slotOf(id))
  }
  readonly property int workspaceCount: Math.max(5, Number(settings.slots) || 0)

  // The main page holds what's changed often (the workspaces, how many show,
  // patterns); each set-and-forget group is one row with a summary of its
  // values, leading to its own page (Cody, after P7: "it mixes items likely
  // to be edited often with ones likely to be set and forgotten").
  readonly property var groupRows: ({
    bar: [
      choice("layoutButtonSide", "setLayoutButtonSide", [["left", "optLeft"], ["right", "optRight"]]),
      choice("layoutButtonShows", "setLayoutButtonShows", [["icon", "optIcon"], ["text", "optText"], ["both", "optBoth"]]),
      choice("layoutClick", "setLayoutClick", [["menu", "optMenu"], ["cycle", "optCycle"]]),
      choice("specialWorkspaces", "setShowSpecial", [["both", "optBoth"], ["icons", "optIcons"], ["none", "optOff"]])
    ],
    look: [
      choice("chipShows", "setChipShows", [["both", "optBoth"], ["name", "optName"], ["windows", "optWindows"]]),
      switchRow("showNumber", "setShowNumber"),
      choice("activeStyle", "setActiveStyle", [["pill", "optPill"], ["fill", "optFill"], ["outline", "optOutline"], ["bold", "optBold"]]),
      switchRow("hoverHighlight", "setHover"),
      switchRow("tooltips", "setTooltips")
    ],
    icons: [
      choice("windowsAs", "setWindowsAs", [["icons", "optIcons"], ["names", "optNames"]]),
      choice("iconsShown", "setIconsShown", [["all", "optAll"], ["unminimized", "optUnminimized"], ["active", "optActive"]]),
      choice("iconsOn", "setIconsOn", [["all", "optAll"], ["active", "optActive"], ["inactive", "optInactive"]]),
      choice("iconSort", "setIconSort", [["launch", "optLaunch"], ["alpha", "optAlpha"], ["recent", "optRecent"]]),
      switchRow("iconClickFocusesWindow", "setIconClick"),
      choice("iconColour", "setIconColour", [["activeWindow", "optFocusedWindow"], ["activeWorkspace", "optActiveWorkspace"], ["all", "optAll"]], "sectionColour"),
      choice("colourType", "setColourType", [["true", "optTrue"], ["grayscale", "optGrayscale"], ["theme", "optTheme"]]),
      switchRow("focusedTrueColour", "setFocusedTrue"),
      choice("dimIcons", "setDimIcons", [["allButActive", "optUnfocused"], ["inactiveWorkspaces", "optInactive"], ["none", "optNone"]])
    ],
    spacing: [
      numberRow("iconSize", "setIconSize", 10, 32),
      numberRow("iconSpacing", "setIconSpacing", 0, 24),
      numberRow("workspaceSpacing", "setWorkspaceSpacing", 0, 24),
      numberRow("chipPadding", "setChipPadding", 0, 16),
      numberRow("pillPadding", "setPillPadding", 0, 12),
      numberRow("labelGap", "setLabelGap", 0, 16)
    ]
  })
  readonly property var groupTitles: ({ bar: "pageBar", look: "pageLook", icons: "pageIcons", spacing: "pageSpacing" })
  // A choice's current value, as its button reads.
  function shown(group, key) {
    var rows = groupRows[group]
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].key !== key) continue
      var opts = rows[i].options || []
      for (var j = 0; j < opts.length; j++) if (opts[j].value === settings[key]) return opts[j].label
      return String(settings[key])
    }
    return ""
  }
  function summary(group) {
    if (group === "bar") return [shown("bar", "layoutButtonSide"), shown("bar", "layoutButtonShows"), shown("bar", "layoutClick")].join(" \u00b7 ")
    if (group === "look") return [shown("look", "chipShows"), shown("look", "activeStyle")].join(" \u00b7 ")
    if (group === "icons") return [shown("icons", "iconsShown"), shown("icons", "colourType"), shown("icons", "iconSort")].join(" \u00b7 ")
    return [settings.iconSize, settings.iconSpacing, settings.workspaceSpacing, settings.chipPadding, settings.pillPadding, settings.labelGap].join(" \u00b7 ")
  }
  readonly property var mainRows: {
    var out = [
      choice("workspacesShown", "setWorkspacesShown", [["inUse", "optInUse"], ["upTo", "optUpTo"]], "sectionWorkspaces"),
      Object.assign(numberRow("slots", "setSlots", 1, 10), { dim: settings.workspacesShown === "inUse" })
    ]
    // One row per workspace: its name and its pattern (P7).
    for (var n = 1; n <= workspaceCount; n++) {
      var id = hostWidget.block * 10 + n
      out.push({ key: "ws:" + id, type: "workspace", id: id, label: slotOf(id), help: help("workspaceRow"), section: "" })
    }
    out.push({ key: "nav:patterns", type: "nav", target: "patterns", label: t("patternsRow"), help: help("patternsRow"),
      value: patternNames.length ? String(patternNames.length) : t("noneYet") })
    var groups = ["bar", "look", "icons", "spacing"]
    for (var g = 0; g < groups.length; g++)
      out.push({ key: "nav:" + groups[g], type: "nav", target: groups[g], label: t(groupTitles[groups[g]]), help: help(groupTitles[groups[g]]),
        value: summary(groups[g]), section: g === 0 ? t("sectionAppearance") : "" })
    // What Kumiko can't use in the file is kept there as written, and
    // said here, not only in the journal.
    var warnings = hostWidget.settingsWarnings || []
    if (warnings.length) out.push({ key: "warnings", type: "hint", label: t("settingsIgnored").arg(warnings.length),
      help: warnings.slice(0, 4).join("; ") + (warnings.length > 4 ? "; \u2026" : ""), section: " " })
    out.push({ key: "file", type: "file", label: t("openSettingsFile"), help: help("file"), section: warnings.length ? "" : " " })
    return out
  }

  function workspaceRows(id) {
    var name = assign[String(id)] || ""
    var out = [
      { key: "name:" + id, type: "name", id: id, label: t("setName"), help: help("name") },
      { key: "assign:" + id, type: "assign", id: id, label: t("setPattern"), help: help("assign") }
    ]
    if (name && patterns[name]) out.push({ key: "nav:pattern:" + name, type: "nav", target: "pattern:" + name, label: t("editPattern").arg(name), help: help("editPattern"), value: "" })
    return out
  }

  readonly property var patternListRows: {
    var out = []
    if (!patternNames.length) out.push({ key: "patternsHint", type: "hint", label: t("patternsHint"), help: "" })
    for (var i = 0; i < patternNames.length; i++)
      out.push({ key: "pattern:" + patternNames[i], type: "patternItem", name: patternNames[i], label: patternNames[i], help: help("patternItem"),
        value: confirmDelete === patternNames[i] ? t("patternDeleteConfirm").arg(patternNames[i]) : whereAssigned(patternNames[i]) })
    var known = (settings.oneWindowAlways || []).concat(settings.oneWindowApps || [])
    out.push({ key: "nav:oneWindow", type: "nav", target: "oneWindow", label: t("oneWindowApps"), help: help("oneWindow"), section: " ",
      value: known.length ? known.map(appLabelForClass).join(", ") : t("noneYet") })
    return out
  }
  // P11: the detection, then every app the patterns have (or the lists
  // name): Auto | One window | Several windows.
  readonly property var oneWindowRows: {
    var out = [
      { key: "oneWindowDetect", type: "toggle", label: t("setOneWindowDetect"), help: help("oneWindowDetect") },
      { key: "oneWindowSeconds", type: "number", label: t("setOneWindowSeconds"), help: help("oneWindowSeconds"), from: 2, to: 60 },
      { key: "oneWindowRemember", type: "toggle", label: t("setOneWindowRemember"), help: help("oneWindowRemember") }
    ]
    var classes = []
    var add = function(c) { if (c && classes.indexOf(c) === -1) classes.push(c) }
    for (var name in patterns) for (var i = 0; i < patterns[name].places.length; i++) add(patterns[name].places[i]["class"])
    var lists = [settings.oneWindowAlways || [], settings.oneWindowNever || [], settings.oneWindowApps || []]
    for (var l = 0; l < lists.length; l++) for (var k = 0; k < lists[l].length; k++) add(lists[l][k])
    for (var j = 0; j < classes.length; j++) {
      var learned = (settings.oneWindowApps || []).indexOf(classes[j]) !== -1
      out.push({ key: "app:" + classes[j], type: "oneWindowApp", cls: classes[j], help: help("oneWindowApp"), section: j === 0 ? t("sectionApps") : "",
        label: appLabelForClass(classes[j]) + (learned ? " \u00b7 " + t("learnedOne") : ""),
        options: [{ value: "auto", label: t("optAuto") }, { value: "one", label: t("optOneWindow") }, { value: "several", label: t("optSeveral") }] })
    }
    return out
  }
  function whereAssigned(name) {
    var list = []
    for (var key in assign) if (assign[key] === name) list.push(workspaceTitle(Number(key)))
    return list.length ? t("onWorkspaces").arg(list.join(", ")) : t("notAssigned")
  }
  function appLabel(place) {
    var entry = place.app ? DesktopEntries.byId(place.app) : null
    return entry && entry.name ? entry.name : place["class"]
  }
  function appLabelForClass(cls) {
    for (var name in patterns) {
      var places = patterns[name].places
      for (var i = 0; i < places.length; i++) if (places[i]["class"] === cls) return appLabel(places[i])
    }
    return cls
  }

  function field(name, key, label, options) {
    return { key: "field:" + name + ":" + key, type: "patternField", name: name, field: key, label: t(label), help: help(key), stacked: true,
      options: options.map(function(o) { return { value: o[0], label: t(o[1]) } }) }
  }
  function patternRows(name) {
    var pattern = patterns[name]
    if (!pattern) return []
    var out = [
      { key: "rename:" + name, type: "rename", name: name, label: t("setName"), help: help("rename") },
      field(name, "opens", "setOpens", [["firstVisit", "optFirstVisit"], ["everyVisit", "optEveryVisit"], ["login", "optLogin"], ["manual", "optManual"]]),
      field(name, "ifNotEmpty", "setIfNotEmpty", [["fill", "optFillIn"], ["ownOnly", "optOwnOnly"], ["empty", "optOnlyEmpty"]]),
      field(name, "alreadyOpen", "setAlreadyOpen", [["new", "optNew"], ["bring", "optBring"], ["leave", "optLeave"]]),
      { key: "menu:" + name, type: "patternSwitch", name: name, field: "showInMenu", label: t("setShowInMenu"), help: help("showInMenu") }
    ]
    for (var j = 0; j < pattern.places.length; j++) {
      out.push({ key: "keep:" + name + ":" + j, type: "keep", name: name, place: j, label: t("placeKeep").arg(appLabel(pattern.places[j])),
        help: help("keep"), section: j === 0 ? t("sectionApps") : "",
        options: [{ value: "off", label: t("optOff") }, { value: "follow", label: t("optFollow") }, { value: "quiet", label: t("optQuiet") }] })
    }
    out.push({ key: "open:" + name, type: "action", name: name, label: t("openHere"), help: help("openHere"), section: " " })
    out.push({ key: "delete:" + name, type: "delete", name: name, label: t("patternDelete").arg(name), help: help("delete") })
    return out
  }

  function rowValue(row) {
    if (!row) return undefined
    if (row.type === "assign") return assign[String(row.id)] || ""
    if (row.type === "patternField" || row.type === "patternSwitch") return patterns[row.name] ? patterns[row.name][row.field] : ""
    if (row.type === "oneWindowApp") return Patterns.oneWindowMode(row.cls, settings)
    if (row.type === "keep") return patterns[row.name] && patterns[row.name].places[row.place] ? patterns[row.name].places[row.place].keep : "off"
    if (row.type === "number" && Object.prototype.hasOwnProperty.call(pendingNumbers, row.key)) return pendingNumbers[row.key]
    return settings[row.key]
  }
  // A number steps at once on screen and is saved once it settles (a
  // held arrow key or a turned wheel would otherwise rewrite kumiko.json on
  // every step), and on closing.
  property var pendingNumbers: ({})
  function setNumber(key, value) {
    var next = Object.assign({}, pendingNumbers)
    next[key] = value
    pendingNumbers = next
    numberSettle.restart()
  }
  function flushNumbers() {
    numberSettle.stop()
    var list = pendingNumbers
    pendingNumbers = ({})
    for (var key in list) save(key, list[key])
  }
  Timer { id: numberSettle; interval: 350; onTriggered: panelOwner.flushNumbers() }
  function setRow(row, value) {
    if (row.type === "assign") return hostWidget.assignPattern(row.id, value)
    if (row.type === "patternField" || row.type === "patternSwitch") return hostWidget.changePattern(row.name, [row.field], value)
    if (row.type === "oneWindowApp") return hostWidget.setOneWindowMode(row.cls, value)
    if (row.type === "keep") return hostWidget.changePattern(row.name, ["places", row.place, "keep"], value)
    return save(row.key, value)
  }
  function save(key, value) { return hostWidget.saveSetting(key, value) }

  // --- Editing a name in place: a workspace's (B3) or a pattern's (E6).
  // Enter (or a click) edits; Return or leaving the field keeps it, Escape
  // doesn't. A refused name says why and stays open.
  property int editingId: 0
  property string renaming: ""
  property string nameError: ""
  // While a text field has focus, keys go to it: Omarchy's key catcher would
  // otherwise take j/k/h/l/x/space as moves (PanelKeyCatcher's `blocked`).
  property bool fieldFocused: false
  readonly property bool keysToField: panel.loadedContent ? panel.loadedContent.blocked === true : false
  function nameOf(id) {
    var names = settings.names || {}
    return Object.prototype.hasOwnProperty.call(names, String(id)) ? names[String(id)] : ""
  }
  function startEdit(id) { nameError = ""; renaming = ""; editingId = id }
  function startRename(name) { nameError = ""; editingId = 0; renaming = name }
  function cancelEdit() { editingId = 0; renaming = ""; nameError = ""; refocus() }
  function finishEdit(id, text) {
    if (editingId !== id) return false
    var name = String(text).trim()
    var problem = name === "" ? "" : SettingsModel.nameProblem(name)
    if (!problem && name !== "") {
      var names = settings.names || {}
      for (var key in names) if (key !== String(id) && names[key].toLowerCase() === name.toLowerCase()) problem = t("nameTaken").arg(key)
    }
    if (problem) { nameError = problem; return false }
    if (!hostWidget.saveName(id, name)) { nameError = t("nameNotSaved"); return false }
    editingId = 0
    nameError = ""
    refocus()
    return true
  }
  // A pattern's new name: the workspace-name allow-list, unique ignoring
  // case. Its assignments move with it, and its page with it.
  function finishRename(old, text) {
    if (renaming !== old) return false
    var name = String(text).trim()
    if (name === old) { cancelEdit(); return true }
    var problem = name === "" ? t("patternNeedsName") : SettingsModel.nameProblem(name)
    if (!problem) {
      for (var key in patterns) if (key !== old && key.toLowerCase() === name.toLowerCase()) problem = t("patternTaken")
    }
    if (problem) { nameError = problem; return false }
    if (!hostWidget.renamePattern(old, name)) { nameError = t("patternNotSaved"); return false }
    renaming = ""
    nameError = ""
    if (page === "pattern:" + old) replacePage("pattern:" + name)
    refocus()
    return true
  }
  function refocus() { Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() }) }

  // --- Deleting asks twice: the first press arms it, the second deletes. A
  // key held down repeats (Omarchy's key catcher passes the repeats on as
  // presses): only a press after a pause counts, so holding the key arms and
  // never deletes.
  property string confirmDelete: ""
  property real lastDestructiveKey: 0
  function freshPress() {
    var now = Date.now(), fresh = now - lastDestructiveKey > 250
    lastDestructiveKey = now
    return fresh
  }
  // x (or Delete) on the row under the cursor.
  function deleteKey() {
    if (!freshPress()) return
    var row = rows[cursor]
    if (row && (row.type === "patternItem" || row.type === "delete")) pressDelete(row.name)
    else if (row && row.type === "oneWindowApp") hostWidget.forgetOneWindow(row.cls)
  }
  function pressDelete(name) {
    if (confirmDelete !== name) { confirmDelete = name; return false }
    confirmDelete = ""
    var ok = hostWidget.deletePattern(name)
    if (ok && page === "pattern:" + name) back()
    return ok
  }
  property bool confirmForget: false
  function pressForget() {
    if (!(settings.oneWindowApps || []).length) return false
    if (!confirmForget) { confirmForget = true; return false }
    confirmForget = false
    return hostWidget.saveSetting("oneWindowApps", [])
  }

  function show(anchor) {
    if (anchor) anchorItem = anchor
    history = []
    page = "main"
    resetPage()
    open = true
  }
  function toggle(anchor) { open ? close() : show(anchor) }
  function close() { open = false }
  onOpenChanged: if (!open) flushNumbers()
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { panelOwner.popoutSwitchClosing = false })
  }

  // --- The cursor. The panel scrolls (its rows outgrow a screen): the
  // cursor's row stays in view.
  property Flickable scroller: null
  property Item rowRepeater: null
  onCursorChanged: { confirmDelete = ""; confirmForget = false; Qt.callLater(ensureVisible) }
  function moveCursor(step) { cursor = cursor < 0 ? 0 : (cursor + step + rows.length) % rows.length }
  function ensureVisible() {
    if (!scroller || !rowRepeater || cursor < 0) return
    var item = rowRepeater.itemAt(cursor)
    if (!item) return
    var top = item.y, bottom = item.y + item.height
    if (top < scroller.contentY) scroller.contentY = Math.max(0, top)
    else if (bottom > scroller.contentY + scroller.height)
      scroller.contentY = Math.min(Math.max(0, scroller.contentHeight - scroller.height), bottom - scroller.height)
  }
  function drillable(row) { return row && (row.type === "workspace" || row.type === "nav" || row.type === "patternItem") }
  // Left/right on the row under the cursor: change its value; on a row that
  // leads somewhere, right goes in; left goes back.
  function adjust(step) {
    var row = rows[cursor]
    if (!row) { if (step < 0 && page !== "main") back(); return }
    if (drillable(row)) { if (step > 0) activate(); else if (page !== "main") back(); return }
    var value = rowValue(row)
    if (row.type === "toggle") save(row.key, !value)
    else if (row.type === "patternSwitch") setRow(row, !value)
    else if (row.type === "number") setNumber(row.key, Math.max(row.from, Math.min(row.to, value + step)))
    else if (["choice", "patternField", "keep", "assign", "oneWindowApp"].indexOf(row.type) !== -1) {
      var values = row.type === "assign" ? [""].concat(patternNames) : row.options.map(function(o) { return o.value })
      var index = values.indexOf(value)
      setRow(row, values[(index + step + values.length) % values.length])
    } else if (step < 0 && page !== "main") back()
  }
  function activate() {
    var row = rows[cursor]
    if (!row) return
    if (row.type === "file") hostWidget.openSettingsFile()
    else if (row.type === "workspace") go("ws:" + row.id)
    else if (row.type === "nav") go(row.target)
    else if (row.type === "patternItem") go("pattern:" + row.name)
    else if (row.type === "name") startEdit(row.id)
    else if (row.type === "rename") startRename(row.name)
    else if (row.type === "delete") { if (freshPress()) pressDelete(row.name) }
    else if (row.type === "oneWindow") pressForget()
    else if (row.type === "action") { close(); hostWidget.openPattern(row.name) }
    else if (row.type !== "hint") adjust(1)
  }
  // Tab on a workspace: straight to its pattern's page.
  function jumpToPattern() {
    var row = rows[cursor]
    if (!row || row.type !== "workspace") return false
    var name = assign[String(row.id)] || ""
    if (!name || !patterns[name]) return false
    go("pattern:" + name)
    return true
  }
  readonly property string helpText: cursor >= 0 && rows[cursor] && rows[cursor].help ? rows[cursor].help : pageHelp

  KeyboardPanel {
    id: panel
    anchorItem: panelOwner.anchorItem || panelOwner.hostWidget
    owner: panelOwner
    bar: panelOwner.bar
    open: panelOwner.open
    focusTarget: panel.loadedContent
    contentWidth: Style.space(460)
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(660))

    content: PanelKeyCatcher {
      id: catcher
      implicitHeight: header.implicitHeight + column.implicitHeight + footer.implicitHeight + Style.space(12)
      anchors.fill: parent
      blocked: panelOwner.fieldFocused
      onMoveRequested: function(dx, dy) {
        if (dy !== 0) panelOwner.moveCursor(dy)
        else if (dx !== 0) panelOwner.adjust(dx)
      }
      onActivateRequested: panelOwner.activate()
      onCloseRequested: panelOwner.back()
      onDeleteRequested: panelOwner.deleteKey()
      onTabRequested: function(direction) { panelOwner.jumpToPattern() }

      // The page's title, and the way back.
      Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        implicitHeight: Math.max(title.implicitHeight, backButton.visible ? backButton.implicitHeight : 0)
        height: implicitHeight
        Button {
          id: backButton
          visible: panelOwner.page !== "main"
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          iconText: "\u{f0141}"
          text: panelOwner.t("back")
          foreground: panelOwner.foreground
          fontFamily: panelOwner.fontFamily
          fontSize: Style.font.bodySmall
          onClicked: panelOwner.back()
        }
        PanelSectionHeader {
          id: title
          anchors.left: backButton.visible ? backButton.right : parent.left
          anchors.leftMargin: backButton.visible ? Style.space(8) : 0
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: panelOwner.pageTitle
          foreground: panelOwner.foreground
          fontFamily: panelOwner.fontFamily
        }
      }

      Flickable {
        id: flick
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.topMargin: Style.space(6)
        anchors.bottom: footer.top
        anchors.bottomMargin: Style.space(6)
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Component.onCompleted: { panelOwner.scroller = flick; panelOwner.rowRepeater = rowRepeater }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(6)

          // A file Kumiko can't read, or couldn't save: said here as well as
          // in a notification, for as long as it lasts.
          Text {
            visible: panelOwner.hostWidget.settingsProblem !== ""
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: panelOwner.t("settingsProblem").arg(panelOwner.hostWidget.settingsPath).arg(panelOwner.hostWidget.settingsProblem)
            color: Commons.Color.urgent
            font.family: panelOwner.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Repeater {
            id: rowRepeater
            model: panelOwner.rows
            Column {
              id: rowBox
              required property var modelData
              required property int index
              width: column.width
              spacing: Style.space(4)
              PanelSectionHeader {
                visible: !!rowBox.modelData.section && rowBox.modelData.section.trim() !== ""
                width: parent.width
                text: rowBox.modelData.section || ""
                foreground: panelOwner.foreground
                fontFamily: panelOwner.fontFamily
              }
              Item {
                visible: rowBox.modelData.section === " "
                width: parent.width
                height: Style.space(6)
              }
              Item {
                id: rowItem
                readonly property var modelData: rowBox.modelData
                readonly property int index: rowBox.index
                readonly property bool cursored: index === panelOwner.cursor
                readonly property string type: modelData.type
                readonly property bool stacked: modelData.stacked === true
                readonly property bool editing: (type === "name" && panelOwner.editingId === modelData.id)
                  || (type === "rename" && panelOwner.renaming === modelData.name)
                width: column.width
                opacity: modelData.dim === true ? 0.45 : 1
                height: stacked ? label.implicitHeight + Style.space(4) + Style.spacing.controlHeight
                  : Math.max(Style.spacing.controlHeight, label.implicitHeight)

                Rectangle {
                  anchors.fill: parent
                  anchors.margins: -Style.space(2)
                  radius: Style.cornerRadius
                  color: Commons.Color.menu.selectedBackground
                  visible: rowItem.cursored
                }
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.NoButton
                  onEntered: panelOwner.cursor = rowItem.index
                }

                Text {
                  id: label
                  visible: ["file", "delete", "action"].indexOf(rowItem.type) === -1
                  anchors.left: parent.left
                  anchors.top: rowItem.stacked ? parent.top : undefined
                  anchors.verticalCenter: rowItem.stacked ? undefined : parent.verticalCenter
                  width: rowItem.type === "hint" || rowItem.stacked ? parent.width : rowItem.type === "workspace" ? Style.space(28) : parent.width * 0.42
                  wrapMode: Text.Wrap
                  textFormat: Text.PlainText
                  text: rowItem.modelData.label
                  color: panelOwner.foreground
                  opacity: rowItem.type === "hint" ? 0.7 : 1
                  font.family: panelOwner.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: rowItem.type === "workspace"
                }

                // Choices: Omarchy's ButtonGroup.
                ButtonGroup {
                  visible: ["choice", "patternField", "keep", "oneWindowApp"].indexOf(rowItem.type) !== -1
                  anchors.right: parent.right
                  anchors.bottom: rowItem.stacked ? parent.bottom : undefined
                  anchors.verticalCenter: rowItem.stacked ? undefined : parent.verticalCenter
                  options: rowItem.modelData.options || []
                  value: String(panelOwner.rowValue(rowItem.modelData))
                  foreground: panelOwner.foreground
                  fontFamily: panelOwner.fontFamily
                  fontSize: Style.font.bodySmall
                  focusable: false
                  cursorIndex: rowItem.cursored ? (rowItem.modelData.options || []).map(function(o) { return o.value }).indexOf(value) : -1
                  onChanged: function(picked) { panelOwner.setRow(rowItem.modelData, picked) }
                }

                ToggleSwitch {
                  visible: rowItem.type === "toggle" || rowItem.type === "patternSwitch"
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  checked: panelOwner.rowValue(rowItem.modelData) === true
                  hasCursor: rowItem.cursored
                  foreground: panelOwner.foreground
                  onToggled: rowItem.type === "toggle" ? panelOwner.save(rowItem.modelData.key, !checked) : panelOwner.setRow(rowItem.modelData, !checked)
                }

                Stepper {
                  id: number
                  visible: rowItem.type === "number"
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  from: rowItem.modelData.from || 0
                  to: rowItem.modelData.to || 0
                  value: Number(panelOwner.rowValue(rowItem.modelData)) || 0
                  hasCursor: rowItem.cursored
                  foreground: panelOwner.foreground
                  fontFamily: panelOwner.fontFamily
                  onModified: function(v) { panelOwner.setNumber(rowItem.modelData.key, v) }
                }

                // A workspace on the main page: its name, then its pattern (a
                // click on the pattern goes straight to it).
                Text {
                  id: wsName
                  visible: rowItem.type === "workspace"
                  anchors.left: label.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width * 0.4
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: rowItem.type === "workspace" ? (panelOwner.nameOf(rowItem.modelData.id) || "—") : ""
                  color: panelOwner.foreground
                  opacity: panelOwner.nameOf(rowItem.modelData.id) ? 1 : 0.5
                  font.family: panelOwner.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                MouseArea {
                  visible: rowItem.type === "workspace"
                  anchors.fill: parent
                  onClicked: { panelOwner.cursor = rowItem.index; panelOwner.activate() }
                }
                Text {
                  id: wsPattern
                  visible: rowItem.type === "workspace"
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width * 0.4
                  horizontalAlignment: Text.AlignRight
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  readonly property string patternName: rowItem.type === "workspace" ? (panelOwner.assign[String(rowItem.modelData.id)] || "") : ""
                  text: patternName ? "\u{f0b2a} " + patternName + "  ›" : panelOwner.t("noPattern") + "  ›"
                  color: panelOwner.foreground
                  opacity: patternName ? 1 : 0.5
                  font.family: panelOwner.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  MouseArea {
                    anchors.fill: parent
                    enabled: wsPattern.patternName !== ""
                    onClicked: { panelOwner.cursor = rowItem.index; panelOwner.jumpToPattern() }
                  }
                }

                // Rows that lead somewhere, and the learned list: a value and ›.
                Text {
                  visible: ["nav", "patternItem", "oneWindow", "assign"].indexOf(rowItem.type) !== -1
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width * 0.55
                  horizontalAlignment: Text.AlignRight
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: rowItem.type === "assign" ? "‹ " + (panelOwner.rowValue(rowItem.modelData) || panelOwner.t("noPattern")) + " ›"
                    : rowItem.type === "oneWindow" ? (panelOwner.confirmForget && rowItem.cursored ? panelOwner.t("forgetConfirm") : (rowItem.modelData.value || ""))
                    : (rowItem.modelData.value || "") + "  ›"
                  color: rowItem.type === "oneWindow" && panelOwner.confirmForget && rowItem.cursored ? Commons.Color.urgent : panelOwner.foreground
                  opacity: rowItem.type === "assign" && !panelOwner.rowValue(rowItem.modelData) ? 0.5 : 0.85
                  font.family: panelOwner.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                MouseArea {
                  visible: ["nav", "patternItem", "oneWindow", "assign"].indexOf(rowItem.type) !== -1
                  anchors.fill: parent
                  onClicked: { panelOwner.cursor = rowItem.index; panelOwner.activate() }
                }

                // A name, or the field while editing it.
                Text {
                  visible: (rowItem.type === "name" || rowItem.type === "rename") && !rowItem.editing
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width * 0.55
                  horizontalAlignment: Text.AlignRight
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: rowItem.type === "rename" ? rowItem.modelData.name : (panelOwner.nameOf(rowItem.modelData.id) || "—")
                  color: panelOwner.foreground
                  opacity: rowItem.type === "name" && !panelOwner.nameOf(rowItem.modelData.id) ? 0.5 : 1
                  font.family: panelOwner.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                MouseArea {
                  visible: (rowItem.type === "name" || rowItem.type === "rename") && !rowItem.editing
                  anchors.fill: parent
                  onClicked: rowItem.type === "rename" ? panelOwner.startRename(rowItem.modelData.name) : panelOwner.startEdit(rowItem.modelData.id)
                }
                NameField {
                  id: nameField
                  visible: rowItem.editing
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width * 0.55
                  verticalPadding: Style.space(3)
                  fontSize: Style.font.bodySmall
                  fontFamily: panelOwner.fontFamily
                  foreground: panelOwner.foreground
                  maximumLength: 32
                  readonly property bool forPattern: rowItem.type === "rename"
                  placeholderText: forPattern ? rowItem.modelData.name : panelOwner.slotOf(rowItem.modelData.id || 1)
                  onVisibleChanged: if (visible) {
                    text = forPattern ? rowItem.modelData.name : panelOwner.nameOf(rowItem.modelData.id)
                    Qt.callLater(function() { if (nameField.visible) nameField.forceActiveFocus() })
                  }
                  onActiveFocusChanged: panelOwner.fieldFocused = activeFocus
                  onAccepted: forPattern ? panelOwner.finishRename(rowItem.modelData.name, text) : panelOwner.finishEdit(rowItem.modelData.id, text)
                  onEditingFinished: if (rowItem.editing && !activeFocus) {
                    if (forPattern) panelOwner.finishRename(rowItem.modelData.name, text)
                    else panelOwner.finishEdit(rowItem.modelData.id, text)
                  }
                  onEscaped: panelOwner.cancelEdit()
                }

                // Buttons: open the pattern here, delete it, open the file.
                Button {
                  visible: ["file", "delete", "action"].indexOf(rowItem.type) !== -1
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  readonly property bool arming: rowItem.type === "delete" && panelOwner.confirmDelete === rowItem.modelData.name
                  text: arming ? panelOwner.t("patternDeleteConfirm").arg(rowItem.modelData.name) : rowItem.modelData.label
                  foreground: arming ? Commons.Color.urgent : panelOwner.foreground
                  fontFamily: panelOwner.fontFamily
                  fontSize: Style.font.bodySmall
                  bordered: true
                  hasCursor: rowItem.cursored
                  onClicked: { panelOwner.cursor = rowItem.index; panelOwner.activate() }
                }
              }
              Text {
                visible: rowItem.editing && panelOwner.nameError !== ""
                width: parent.width
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignRight
                text: panelOwner.nameError
                color: Commons.Color.urgent
                font.family: panelOwner.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }

      // What the row under the cursor does (P7: every option explained).
      Text {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        wrapMode: Text.Wrap
        maximumLineCount: 4
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: panelOwner.helpText
        color: panelOwner.foreground
        opacity: 0.7
        font.family: panelOwner.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
