pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Ui
import "WorkspaceModel.js" as Policy
import "Settings.js" as SettingsModel
import "PatternModel.js" as Patterns

BarWidget {
  id: root
  moduleName: "io.github.cwilliams5.kumiko"
  readonly property real iconSize: Style.space(settingsStore.settings.iconSize)
  readonly property real iconSpacing: Style.space(settingsStore.settings.iconSpacing)
  readonly property bool iconClickFocusesWindow: settingsStore.settings.iconClickFocusesWindow
  // Special workspace chips (U4, U7): "both" (glyph and icons), "icons", "none".
  readonly property string specialWorkspaces: settingsStore.settings.specialWorkspaces
  readonly property bool showSpecialWorkspaces: specialWorkspaces !== "none"
  readonly property bool layoutButtonRight: settingsStore.settings.layoutButtonSide === "right"
  readonly property var shownOverlays: showSpecialWorkspaces ? groups.overlays : []
  // For the settings panel.
  readonly property var settingsValues: settingsStore.settings
  readonly property var settingsWarnings: settingsStore.warnings
  readonly property string settingsProblem: settingsStore.problem
  readonly property string settingsPath: settingsStore.path
  // Settings live in ~/.config/omarchy/kumiko.json (SettingsStore.qml), never
  // in the bar entry, which Omarchy deletes when the widget is removed.
  // U7: what each workspace shows, and how.
  readonly property string chipShows: settingsStore.settings.chipShows
  readonly property bool textMode: settingsStore.settings.windowsAs === "names"
  readonly property bool noIconsMode: chipShows === "name"
  readonly property bool showNumber: settingsStore.settings.showNumber
  readonly property string activeStyle: settingsStore.settings.activeStyle
  readonly property bool hoverHighlight: settingsStore.settings.hoverHighlight
  readonly property bool tooltips: settingsStore.settings.tooltips
  readonly property real chipPadding: settingsStore.settings.chipPadding
  readonly property real pillPadding: Style.space(settingsStore.settings.pillPadding)
  readonly property real labelGap: settingsStore.settings.labelGap
  readonly property real workspaceSpacing: Style.space(settingsStore.settings.workspaceSpacing)
  readonly property real windowNameMaxWidth: Style.space(settingsStore.settings.windowNameMaxWidth)
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"
  readonly property var monitor: {
    var window = root.QsWindow.window
    return window && window.screen ? Hyprland.monitorFor(window.screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: monitor ? monitor.name : ""
  // Each monitor as Hyprland last described it (`hyprctl monitors -j`'s
  // shape: activeWorkspace, specialWorkspace). Quickshell refreshes it on
  // Hyprland.refreshMonitors(), which the event handler below asks for.
  readonly property var monitors: Hyprland.monitors.values.map(function(m) { return m.lastIpcObject || ({ name: m.name }) })
  // Monitor (connector) → its block of ten workspace ids, from Omarchy's state
  // file. The next Omarchy release moves the file (monitors/workspaces); the
  // newer one wins when both exist.
  property var oldBlocks: ({})
  property var newBlocks: ({})
  property bool newBlocksLoaded: false
  readonly property var blocks: newBlocksLoaded ? newBlocks : oldBlocks
  readonly property var currentMonitor: monitors.find(function(m) { return m.name === root.monitorName }) || ({})
  readonly property int activeWorkspaceId: currentMonitor.activeWorkspace ? currentMonitor.activeWorkspace.id
    : (monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : 0)
  readonly property string activeWorkspaceName: currentMonitor.activeWorkspace ? currentMonitor.activeWorkspace.name
    : (monitor && monitor.activeWorkspace ? monitor.activeWorkspace.name : "")
  readonly property string activeSpecial: currentMonitor.specialWorkspace ? currentMonitor.specialWorkspace.name : ""
  readonly property int block: blocks[monitorName] !== undefined ? blocks[monitorName]
    : (activeWorkspaceId > 0 ? Policy.block(activeWorkspaceId) : 0)
  readonly property var workspaceSnapshot: Hyprland.workspaces.values.map(function(ws) {
    return {id: ws.id, name: ws.name, monitorName: ws.monitor ? ws.monitor.name : "", windows: ws.toplevels.values}
  })
  readonly property var groups: Policy.partition(workspaceSnapshot, monitorName, block, activeWorkspaceId, monitors,
    settingsStore.settings.workspacesShown === "inUse" ? 0 : settingsStore.settings.slots, settingsStore.settings.names)
  readonly property var minimizedWindows: Hyprland.toplevels.values.filter(function(window) {
    return window.workspace && Policy.kind(window.workspace.name) === "minimized"
  })
  // The minimized windows at the end of the bar: all of them, or with
  // iconsShown "all", those whose home workspace isn't on this bar (the rest
  // show, faded, on their home workspace).
  readonly property var stripWindows: {
    if (settingsStore.settings.iconsShown !== "all") return minimizedWindows
    var here = groups.regular.map(function(ws) { return ws.id })
    return minimizedWindows.filter(function(w) { return here.indexOf(root.originOf(w)) === -1 })
  }
  function originOf(window) { return Policy.origin((window.lastIpcObject || {}).tags || []) }

  // --- Icon order (U7). Launch order: Hyprland lists windows as they open.
  // Focus order: most recent first, from Hyprland's activewindowv2 events;
  // a window not focused since Kumiko started ranks after those that were,
  // by Hyprland's own focus history.
  readonly property var launchIndex: {
    var map = {}, tops = Hyprland.toplevels.values
    for (var i = 0; i < tops.length; i++) map[String(tops[i].address).replace(/^0x/, "")] = i
    return map
  }
  property var focusOrder: []
  function recentRank(window) {
    var address = String(window.address).replace(/^0x/, "")
    var i = focusOrder.indexOf(address)
    if (i !== -1) return i
    var history = (window.lastIpcObject || {}).focusHistoryID
    return typeof history === "number" && history >= 0 ? 1000 + history : 100000
  }
  // A workspace's windows to show, in order, as { window, minimized }.
  // The focus order is read only for a setting that uses it (otherwise
  // every change of focus would recompute every workspace's icons).
  readonly property bool usesFocusOrder: settingsStore.settings.iconSort === "recent" || settingsStore.settings.iconsShown === "active"
  property int iconsCreated: 0
  function chipEntries(group, viewed) {
    var list = (group.windows || []).map(function(w) { return { window: w, minimized: false } })
    if (settingsStore.settings.iconsShown === "all" && group.id > 0) {
      for (var i = 0; i < minimizedWindows.length; i++) {
        if (originOf(minimizedWindows[i]) === group.id) list.push({ window: minimizedWindows[i], minimized: true })
      }
    }
    var entries = list.map(function(item) {
      var address = String(item.window.address).replace(/^0x/, "")
      return { window: item.window, minimized: item.minimized, address: address,
        name: root.resolveWindow(item.window).name, recent: root.usesFocusOrder ? root.recentRank(item.window) : 0,
        launch: root.launchIndex[address] !== undefined ? root.launchIndex[address] : 100000 }
    })
    return Policy.shownWindows(entries, settingsStore.settings, viewed)
  }
  // C3: the layout of the workspace in view, from Omarchy's mode files
  // (read here, no process) and Hyprland's workspace list (Quickshell's
  // lastIpcObject: no eval, which would empty `hyprctl configerrors`).
  // Policy.layoutFrom has the rules.
  property string modeFileText: ""
  property string defaultModeText: ""
  readonly property string layoutsDir: root.stateHome + "/omarchy/workspace-layouts"
  FileView {
    id: modeFile
    path: root.activeWorkspaceId > 0 ? root.layoutsDir + "/" + root.activeWorkspaceId + ".lua" : ""
    blockLoading: true
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.modeFileText = text()
    onLoadFailed: root.modeFileText = ""
  }
  FileView {
    id: defaultModeFile
    path: root.layoutsDir + "/default.lua"
    blockLoading: true
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.defaultModeText = text()
    onLoadFailed: root.defaultModeText = ""
  }
  readonly property var activeWorkspaceObject: Hyprland.workspaces.values.find(function(w) { return w.id === root.activeWorkspaceId }) || null
  readonly property string tiledLayout: activeWorkspaceObject && activeWorkspaceObject.lastIpcObject
    ? String(activeWorkspaceObject.lastIpcObject.tiledLayout || "") : ""
  readonly property string activeMode: Policy.layoutFrom(modeFileText, defaultModeText, tiledLayout)
  readonly property string layoutGlyph: Policy.layoutGlyph(activeMode)
  readonly property string layoutName: strings.t((Policy.layoutInfo(activeMode) || { key: "tiling" }).key)
  readonly property string layoutButtonShows: settingsStore.settings.layoutButtonShows
  readonly property string layoutButtonText: (root.layoutButtonRight ? layoutButtonRight.text : layoutButton.text)
  // With tooltips off, the layout button still says when the settings file
  // has a problem.
  readonly property string layoutTooltip: Policy.safeTooltip(
    (tooltips ? (activeSpecial ? strings.t("overlayLayout") : strings.t("layout"))
      .arg(strings.t((Policy.layoutInfo(activeMode) || { key: "tiling" }).key)) : "")
    + (settingsStore.problem ? (tooltips ? "\n" : "") + strings.t("settingsProblem").arg(settingsStore.path).arg(settingsStore.problem) : ""))
  readonly property string layoutScript: decodeURIComponent(Qt.resolvedUrl("bin/kumiko-layout").toString().replace(/^file:\/\//, ""))
  readonly property string activeWorkspaceLabel: {
    var current = workspaceSnapshot.find(function(w) { return w.id === root.activeWorkspaceId })
    return current ? workspaceLabel(current) : String(activeWorkspaceId)
  }
  property string actionError: ""
  readonly property bool actionBusy: actionProcess.running

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  SettingsStore {
    id: settingsStore
    // One bar notifies about a broken file: the first monitor's by name.
    notifier: root.monitorName !== "" && root.monitorName === Hyprland.monitors.values.map(function(m) { return m.name }).sort()[0]
  }
  ApplicationResolver { id: applications }
  // Patterns (phase E): saving, opening, keep-here rules, first visits.
  PatternEngine { id: patternEngine; host: root; notifier: settingsStore.notifier }
  readonly property alias patternEngine: patternEngine
  readonly property var patternNames: Object.keys(settingsStore.settings.patterns || {}).sort(function(a, b) { return a.toLowerCase() < b.toLowerCase() ? -1 : 1 })
  // The layout menu lists those that ask to be (showInMenu).
  readonly property var menuPatternNames: patternNames.filter(function(n) { return settingsStore.settings.patterns[n].showInMenu !== false })
  // The layout of a workspace as last read (the one in view: its button's).
  function modeOf(workspaceId) { return workspaceId === activeWorkspaceId ? activeMode : "" }
  function savePatterns(change) { return settingsStore.save(change) }
  // The workspace in view, saved as a pattern: "" or why not.
  function savePattern(name) {
    if (activeSpecial) return strings.t("patternNoWorkspace")
    return patternEngine.capture(String(name || "").trim(), activeWorkspaceId)
  }
  function openPattern(name) {
    if (activeSpecial || activeWorkspaceId <= 0) return false
    return patternEngine.open(name, activeWorkspaceId)
  }
  // P13, hooks for keys of the user's own (Kumiko binds none): the pattern
  // of the workspace in view, opened; and the workspace in view saved into
  // its pattern, or, with none, into a new one named after the workspace
  // and assigned to it.
  function assignedPattern() { return (settingsStore.settings.assign || {})[String(activeWorkspaceId)] || "" }
  function openAssigned() {
    var name = assignedPattern()
    return name ? openPattern(name) : false
  }
  function saveAssigned() {
    if (activeSpecial || activeWorkspaceId <= 0) return strings.t("patternNoWorkspace")
    var name = assignedPattern()
    if (name) return patternEngine.capture(name, activeWorkspaceId)
    var own = (settingsStore.settings.names || {})[String(activeWorkspaceId)] || ""
    name = own && !SettingsModel.nameProblem(own) ? own : strings.t("workspace").arg(Policy.slot(activeWorkspaceId) === 10 ? 0 : Policy.slot(activeWorkspaceId))
    // Never over another workspace's pattern that has this name already.
    name = Patterns.uniqueName(settingsStore.settings.patterns || {}, name)
    if (!name) return strings.t("patternNotSaved")
    var id = activeWorkspaceId
    return patternEngine.capture(name, id, function() { root.assignPattern(id, name) })
  }
  // E6: assigning, the per-pattern choices, deleting: saved like any setting.
  function assignPattern(workspaceId, name) {
    return settingsStore.save(function(current) {
      var assign = {}
      for (var key in current.assign) assign[key] = current.assign[key]
      if (name) assign[String(workspaceId)] = name
      else delete assign[String(workspaceId)]
      return { assign: assign }
    })
  }
  function changePattern(name, edit) {
    return settingsStore.save(function(current) {
      if (!current.patterns[name]) return {}
      var patterns = {}
      for (var key in current.patterns) patterns[key] = current.patterns[key]
      var copy = JSON.parse(JSON.stringify(current.patterns[name]))
      edit(copy)
      patterns[name] = copy
      return { patterns: patterns }
    })
  }
  // P11: how an app is treated (one window, several, or Kumiko decides);
  // forgetting what Kumiko learned about it.
  function setOneWindowMode(cls, mode) {
    return settingsStore.save(function(current) { return Patterns.withOneWindowMode(cls, mode, current) })
  }
  function forgetOneWindow(cls) {
    return settingsStore.save(function(current) { return { oneWindowApps: (current.oneWindowApps || []).filter(function(c) { return c !== cls }) } })
  }
  // The pattern renamed, its assignments with it.
  function renamePattern(old, name) {
    return settingsStore.save(function(current) {
      if (!current.patterns[old]) return {}
      var patterns = {}, assign = {}
      for (var key in current.patterns) patterns[key === old ? name : key] = current.patterns[key]
      for (var ws in current.assign) assign[ws] = current.assign[ws] === old ? name : current.assign[ws]
      return { patterns: patterns, assign: assign }
    })
  }
  function deletePattern(name) {
    return settingsStore.save(function(current) {
      var patterns = {}, assign = {}
      for (var key in current.patterns) if (key !== name) patterns[key] = current.patterns[key]
      for (var ws in current.assign) if (current.assign[ws] !== name) assign[ws] = current.assign[ws]
      return { patterns: patterns, assign: assign }
    })
  }
  function translate(key) { return strings.t(key) }
  // A window that has just closed reads null until the lists catch up.
  readonly property var noApplication: ({ name: "", icon: "", entryId: "", source: "none" })
  function resolveWindow(window) { return window ? applications.resolveWindow(window) : noApplication }

  function workspaceLabel(workspace) { return Policy.label(workspace, block, showNumber) }
  function workspaceIcon(workspace) { return Policy.icon(workspace.name) }
  function workspaceTooltip(workspace) {
    if (workspace.minimized && workspace.windows.length) {
      var window = workspace.windows[0]
      var current = workspaceSnapshot.find(function(w) { return w.name === root.activeWorkspaceName })
      var destination = current ? workspaceLabel(current) : activeWorkspaceName
      return Policy.safeTooltip(resolveWindow(window).name + "\n" + String(window.title || "")
        + "\n" + originLabel(window) + "\n" + strings.t("restoreTo").arg(destination)
        + (actionError ? "\n" + actionError : ""))
    }
    var label = workspace.name === "special:scratchpad" ? strings.t("scratchpad")
      : workspace.name === "special:qconsole" ? strings.t("console")
      : strings.t("workspace").arg(workspaceLabel(workspace))
    return Policy.safeTooltip(label + (workspace.windows.length ? "\n" + workspace.windows.map(function(w) { return w.title }).join("\n") : ""))
  }
  function applicationIcon(application) {
    var icon = application.icon || ""
    return icon.indexOf("/") === 0 ? Util.fileUrl(icon) : (icon ? Quickshell.iconPath(icon, true) : "") || Quickshell.iconPath("application-x-executable")
  }
  function originLabel(window) {
    var origin = Policy.origin((window.lastIpcObject || {}).tags || [])
    if (!origin) return strings.t("unknownOrigin")
    var ws = workspaceSnapshot.find(function(w) { return w.id === origin })
    var label = ws ? workspaceLabel(ws) : String(origin)
    if (ws && ws.monitorName && ws.monitorName !== monitorName) label += " · " + ws.monitorName
    return strings.t("origin").arg(label)
  }
  function saveSetting(key, value) {
    var change = {}
    change[key] = value
    return settingsStore.save(change)
  }
  function openSettings(anchor) { settingsPanel.toggle(anchor) }
  // B3: a workspace's name from the settings panel; "" removes it.
  function saveName(id, name) {
    return settingsStore.save(function(current) {
      var names = {}
      for (var key in current.names) names[key] = current.names[key]
      if (name) names[String(id)] = name
      else delete names[String(id)]
      return { names: names }
    })
  }
  readonly property alias settingsPanel: settingsPanel
  // Opens kumiko.json in the user's editor (Omarchy's own launcher), creating
  // it first if there's none yet.
  function openSettingsFile() {
    if (!settingsStore.fileExists && !settingsStore.save({})) return
    settingsPanel.close()
    editorProcess.command = ["omarchy", "launch", "config", "editor", settingsStore.path]
    editorProcess.running = true
  }
  // U6: a click on an app icon, with iconClickFocusesWindow on.
  function focusWindow(window) {
    if (window) dispatch(Policy.focusWindow(window.address, activeSpecial))
  }
  // The next value of a choice (or a flipped switch), worked out from the
  // file as it is when saving.
  function cycleSetting(key) {
    return settingsStore.save(function(current) {
      var change = {}
      change[key] = SettingsModel.nextValue(key, current[key])
      return change
    })
  }
  // Runs one command (argv, never a shell string) under a deadline, and
  // `after` (argv) once it has succeeded; a click while the last one is still
  // running is dropped.
  function runCommand(command, after) {
    if (actionBusy || !command.length) return
    actionError = ""
    actionProcess.after = after || []
    actionProcess.command = ["timeout", "10"].concat(command)
    actionProcess.running = true
  }
  function dispatch(expression) { if (expression) runCommand(Policy.hyprctl("dispatch", expression)) }
  // A click on another monitor's bar: that monitor focused first (Omarchy's
  // toggle and title bars act on the focused one). Hyprland's own focused
  // monitor, which Quickshell keeps from its events, not a possibly stale
  // monitor description.
  readonly property bool monitorFocused: !Hyprland.focusedMonitor || Hyprland.focusedMonitor.name === monitorName
  function focusThisMonitor() { return Policy.hyprctl("dispatch", Policy.focusMonitor(monitorName)) }
  function selectWorkspace(workspace) {
    if (!monitorName) return
    var type = Policy.kind(workspace.name)
    if (type === "overlay") dispatch(Policy.toggleOverlay(workspace.name, monitorName))
    else if (type === "regular") dispatch(Policy.focusWorkspace(workspace, block, monitorName, activeSpecial))
  }
  // The wheel (or a touchpad's swipe) moves along the row, as on
  // Omarchy's own widget: a notch a workspace, holding at either end.
  property real wheelAccumulator: 0
  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(wheelAccumulator, delta)
    wheelAccumulator = wheel.remainder
    if (wheel.steps === 0 || activeSpecial) return
    var list = groups.regular
    var index = -1
    for (var i = 0; i < list.length; i++) if (list[i].id === activeWorkspaceId) index = i
    if (index === -1) return
    var target = list[Util.clamp(index - wheel.steps, 0, list.length - 1)]
    if (target && target.id !== activeWorkspaceId) selectWorkspace(target)
  }
  function restoreWindow(window) {
    dispatch(Policy.restoreWindow(window.address, activeWorkspaceId, activeSpecial))
  }
  // U7: a minimized window's icon on its home workspace brings it back there.
  function restoreWindowTo(window, workspaceId) {
    dispatch(Policy.restoreWindow(window.address, workspaceId, activeSpecial))
  }
  // Omarchy's own layout toggle (what Super+L runs), on the focused workspace:
  // a click on another monitor's bar focuses that monitor first.
  function cycleLayout() {
    if (!monitorName || activeSpecial || activeWorkspaceId <= 0) return
    if (!monitorFocused) runCommand(focusThisMonitor(), ["omarchy-hyprland-workspace-layout-toggle"])
    else runCommand(["omarchy-hyprland-workspace-layout-toggle"])
  }
  // Kumiko's Lua layouts (hypr/kumiko.lua) are offered only while the module
  // is loaded in Hyprland: asked at start and after every config reload, by
  // its resize keys in `hyprctl binds` (not an eval). `afterReload`: the
  // pattern engine re-adds keep rules then if the module didn't.
  property bool luaLayouts: false
  property bool luaProbed: false
  Process {
    id: luaProbe
    property bool afterReload: false
    command: ["timeout", "3", "hyprctl", "binds", "-j"]
    property int tries: 0
    stdout: StdioCollector {
      onStreamFinished: {
        var loaded = Policy.moduleLoaded(text)
        // No usable answer (Hyprland busy, a timeout): asked once more, then
        // the last answer stands.
        if (loaded === null && luaProbe.tries === 0) { luaProbe.tries = 1; luaRetry.restart(); return }
        luaProbe.tries = 0
        if (loaded !== null) root.luaLayouts = loaded
        root.luaProbed = true
        if (luaProbe.afterReload) { luaProbe.afterReload = false; patternEngine.reloaded(root.luaLayouts); root.namesReloaded(root.luaLayouts) }
      }
    }
  }
  Timer { id: luaRetry; interval: 1000; onTriggered: if (!luaProbe.running) luaProbe.running = true }
  function probeLua(afterReload) {
    if (afterReload) luaProbe.afterReload = true
    if (!luaProbe.running) luaProbe.running = true
  }

  // Sets the layout of the workspace in view (the layout menu), through
  // bin/kumiko-layout: Omarchy's own mode, like Super+L but to a chosen one.
  function setLayout(mode) {
    if (!monitorName || activeSpecial || activeWorkspaceId <= 0 || !Policy.isLayoutMode(mode)) return
    var command = [layoutScript, String(activeWorkspaceId), mode]
    if (!monitorFocused) runCommand(focusThisMonitor(), command)
    else runCommand(command)
  }
  // The layout button: left-click opens the layout menu, or cycles like
  // Super+L (setting layoutClick); right-click opens the settings panel.
  readonly property alias layoutMenu: layoutMenu
  function layoutButtonPressed(button, anchor) {
    if (button === Qt.RightButton) openSettings(anchor || null)
    else if (button === Qt.LeftButton) {
      if (settingsStore.settings.layoutClick === "cycle") cycleLayout()
      else layoutMenu.toggle()
    }
  }
  function refreshState() { monitorRefresh.restart() }
  // The layout may have changed (Super+L, a layout picked, a reload): its
  // files read again, Hyprland's list asked again (a socket request, no
  // process).
  function refreshMode() {
    modeFile.reload(); defaultModeFile.reload()
    Hyprland.refreshWorkspaces()
  }
  // Also re-reads Omarchy's block files: a file that didn't exist when the
  // widget loaded isn't watched (a refresh comes on every config reload).
  function refresh() {
    oldBlocksFile.reload(); newBlocksFile.reload(); oldMergedFile.reload(); newMergedFile.reload()
    refreshState(); refreshMode()
  }
  // The chip of a workspace (by its name), for the widget test.
  function chipItem(name) {
    for (var i = 0; i < workspaceRepeater.count; i++) {
      var item = workspaceRepeater.itemAt(i)
      if (item && String(item.group.name) === String(name)) return item
    }
    return null
  }
  function diagnostics() {
    var result = applications.diagnostics()
    result.chipShows = chipShows
    result.patterns = patternEngine.diagnostics()
    result.focusOrder = focusOrder.slice(0, 10)
    result.iconsCreated = iconsCreated
    result.monitor = monitorName
    result.activeWorkspace = activeWorkspaceId
    result.activeSpecial = activeSpecial
    result.layout = activeMode
    result.block = block
    result.luaLayouts = luaLayouts
    result.settings = settingsStore.settings
    result.settingsProblem = settingsStore.problem
    result.tiledLayout = tiledLayout
    result.luaProbed = luaProbed
    result.regular = groups.regular.map(function(ws) { return {id: ws.id, name: ws.name, label: root.workspaceLabel(ws), viewed: Policy.isViewed(ws, root.activeWorkspaceId, root.activeSpecial)} })
    result.overlays = groups.overlays.map(function(ws) { return {id: ws.id, name: ws.name, label: root.workspaceLabel(ws), icon: root.workspaceIcon(ws), viewed: Policy.isViewed(ws, root.activeWorkspaceId, root.activeSpecial)} })
    result.minimized = minimizedWindows.map(function(w) { return {address: w.address, origin: Policy.origin((w.lastIpcObject || {}).tags || [])} })
    result.minimizedDisplay = "inline"
    result.minimizedLabels = minimizedStrip.windowLabels()
    result.actionError = actionError
    result.labels = []
    result.geometry = []
    var chips = []
    for (var i = 0; i < workspaceRepeater.count; i++) chips.push(workspaceRepeater.itemAt(i))
    for (var j = 0; j < overlayRepeater.count; j++) chips.push(overlayRepeater.itemAt(j))
    for (var k = 0; k < chips.length; k++) {
      if (chips[k]) {
        result.labels = result.labels.concat(chips[k].windowLabels())
        result.geometry.push(chips[k].geometry())
      }
    }
    return result
  }

  ShellIpc {
    target: "kumiko"
    function status(): string { return JSON.stringify(root.diagnostics()) }
    function refresh(): void { root.broadcast("refresh") }
    // Opens (or closes) the settings panel on the focused monitor's bar, for
    // a key of the user's own: omarchy-shell kumiko settings.
    function settings(): void { root.toggleSettingsOnFocusedMonitor() }
    // The settings at a page: "patterns", "pattern:<name>", "ws:<id>".
    function settingsAt(page: string): void { var w = root.focusedInstance(); w.settingsPanel.show(null); w.settingsPanel.go(page) }
    // The layout menu (layouts and patterns), for a key of the user's own.
    function layoutMenu(): void { root.focusedInstance().layoutMenu.toggle() }
    // Patterns, for keys of the user's own: on the focused monitor's
    // workspace in view.
    function openPattern(name: string): string { return root.focusedInstance().openPattern(name) ? "opening " + name : "no pattern " + name + " (or no workspace)" }
    function savePattern(name: string): string { var problem = root.focusedInstance().savePattern(name); return problem || "saving " + name }
    function openAssigned(): string { var w = root.focusedInstance(); return w.openAssigned() ? "opening " + w.assignedPattern() : "this workspace has no pattern" }
    function saveAssigned(): string { var problem = root.focusedInstance().saveAssigned(); return problem || "saving" }
  }
  function focusedInstance() {
    var focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    var items = bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : [root]
    for (var i = 0; i < items.length; i++) if (items[i] && items[i].monitorName === focused) return items[i]
    return items[0] || root
  }
  function toggleSettingsOnFocusedMonitor() { focusedInstance().openSettings(null) }
  // Omarchy's layout scripts end with `omarchy-shell -q omarchy.workspaces
  // refresh`. Kumiko declares `clonedFrom: omarchy.workspaces`, so it stands
  // in for that widget on the bar and answers its refresh: the layout button
  // learns about Super+L the way the stock widget does, without a watcher.
  ShellIpc {
    target: "omarchy.workspaces"
    function refresh(): void { root.broadcast("refresh") }
  }

  FileView {
    id: oldBlocksFile
    path: root.stateHome + "/omarchy/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.oldBlocks = Policy.parseBlocks(text())
    onLoadFailed: root.oldBlocks = ({})
  }
  FileView {
    id: newBlocksFile
    path: root.stateHome + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { root.newBlocks = Policy.parseBlocks(text()); root.newBlocksLoaded = true }
    onLoadFailed: { root.newBlocks = ({}); root.newBlocksLoaded = false }
  }
  // Hyprland's events arrive in bursts; one refresh after them.
  Timer {
    id: monitorRefresh
    interval: 30
    onTriggered: Hyprland.refreshMonitors()
  }
  Process { id: editorProcess }

  // --- Names (B1): Hyprland's own workspace names, from kumiko.json. One bar
  // applies them (the notifying one), at start, when a workspace is created
  // (Hyprland forgets a name with its workspace), after a config reload, and
  // when the names change. `appliedNames` is what Kumiko set, so a name it
  // gave that's no longer wanted goes back to the number, and one someone
  // else set is left alone.
  property var appliedNames: ({})
  // Workspaces visiting from an unplugged monitor: { currentId: homeId }, from
  // Omarchy's merged file (both paths, like the block file; the newer wins).
  property var oldGuests: ({})
  property var newGuests: ({})
  property bool newGuestsLoaded: false
  readonly property var guests: newGuestsLoaded ? newGuests : oldGuests
  onGuestsChanged: namesTimer.restart()
  FileView {
    id: oldMergedFile
    path: root.stateHome + "/omarchy/monitor-workspaces-merged"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.oldGuests = Policy.parseMerged(text())
    onLoadFailed: root.oldGuests = ({})
  }
  FileView {
    id: newMergedFile
    path: root.stateHome + "/omarchy/monitors/workspaces-merged"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { root.newGuests = Policy.parseMerged(text()); root.newGuestsLoaded = true }
    onLoadFailed: { root.newGuests = ({}); root.newGuestsLoaded = false }
  }
  readonly property var wantedNames: settingsStore.settings.names
  onWantedNamesChanged: namesTimer.restart()
  function applyNames() {
    if (!settingsStore.notifier) return
    if (renameProcess.running) { renameProcess.again = true; return }
    syncNameRules()
    var list = Policy.renames(workspaceSnapshot, wantedNames, appliedNames, guests)
    // A name no longer wanted is put back in this pass, or its workspace is
    // gone and the name with it: what Kumiko has set is now just the wanted.
    var next = {}
    for (var key in wantedNames) next[key] = wantedNames[key]
    appliedNames = next
    var expression = Policy.renameDispatch(list)
    if (!expression) return
    var argv = Policy.hyprctl("dispatch", expression)
    if (!argv.length) return
    renameProcess.command = ["timeout", "5"].concat(argv)
    renameProcess.running = true
  }
  Timer { id: namesTimer; interval: 60; onTriggered: root.applyNames() }
  // The names as `default_name` workspace rules, so a workspace is born with
  // its name (Policy.namesFile). Sent only when they differ from the record
  // in kumiko-names, which Kumiko's Lua module re-adds at each config load;
  // after a reload without the module they're sent again (`namesLost`).
  readonly property string runtimeDir: patternEngine.instanceDir
  property bool namesLost: false
  FileView { id: namesCheck; blockAllReads: true; printErrors: false }
  FileView { id: namesRecord; path: root.runtimeDir ? root.runtimeDir + "/kumiko-names" : ""; printErrors: false }
  function syncNameRules() {
    var record = Policy.namesFile(wantedNames)
    var current = ""
    if (runtimeDir) { namesCheck.path = runtimeDir + "/kumiko-names"; namesCheck.reload(); current = namesCheck.text() }
    if (!namesLost && current === record) return
    var lua = Policy.nameRules(wantedNames, namesLost ? {} : Policy.parseNamesFile(current))
    namesLost = false
    var argv = Policy.hyprctl("eval", lua)
    if (argv.length) Quickshell.execDetached(["timeout", "5"].concat(argv))
    if (runtimeDir) namesRecord.setText(record)
  }
  function namesReloaded(moduleLoaded) {
    if (!moduleLoaded && Object.keys(wantedNames || {}).length) namesLost = true
    namesTimer.restart()
  }
  // Turned off: the module mustn't name new workspaces at the next reload.
  // (Names already given stay until their workspace closes.)
  Component.onDestruction: {
    if (settingsStore.notifier && runtimeDir) Quickshell.execDetached(["timeout", "5", "truncate", "-s", "0", runtimeDir + "/kumiko-names"])
  }
  Process {
    id: renameProcess
    property bool again: false
    stdout: StdioCollector {
      onStreamFinished: if (text.trim() && text.trim() !== "ok") console.warn("Kumiko: renaming workspaces: " + text.trim())
    }
    onExited: {
      Hyprland.refreshWorkspaces()
      if (again) { again = false; namesTimer.restart() }
    }
  }
  Process {
    id: actionProcess
    property var after: []
    // hyprctl answers errors on stdout with exit 0; anything but "ok" (or a
    // script's silence) is reported.
    stdout: StdioCollector {
      onStreamFinished: {
        var reply = text.trim()
        if (reply && reply !== "ok") root.actionError = reply
      }
    }
    stderr: StdioCollector { onStreamFinished: if (text.trim()) root.actionError = text.trim() }
    onExited: function(code) {
      var after = actionProcess.after
      actionProcess.after = []
      if (code !== 0) {
        if (!root.actionError) root.actionError = "Action exited with code " + code
        console.warn("Kumiko action:", root.actionError)
      } else if (after.length && !root.actionError) {
        // Started once this handler is done (the process is still winding up).
        Qt.callLater(function() { root.runCommand(after) })
        return
      }
      Hyprland.refreshMonitors()
      Hyprland.refreshWorkspaces()
      Hyprland.refreshToplevels()
      root.refresh()
    }
  }
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name.indexOf("activespecial") === 0 || name.indexOf("focusedmon") === 0 || name.indexOf("monitor") === 0
          || name === "workspacev2" || name === "moveworkspacev2" || name === "changeworkspaceid") {
        root.refreshState()
        Hyprland.refreshMonitors()
        if (name === "moveworkspacev2" || name === "changeworkspaceid") Hyprland.refreshWorkspaces()
      }
      if (name === "configreloaded") { root.refresh(); namesTimer.restart(); root.probeLua(true) }
      patternEngine.event(name, event ? String(event.data || "") : "")
      // A workspace's name dies with it, and Omarchy renumbers workspaces when
      // a monitor leaves or comes back (B4): names are checked again after each.
      if (name === "createworkspacev2" || name === "renameworkspace" || name === "changeworkspaceid"
          || name === "moveworkspacev2" || name.indexOf("monitoradded") === 0 || name.indexOf("monitorremoved") === 0) namesTimer.restart()
      // A just-mapped window can reach the Wayland list before IPC metadata.
      // Moves also change minimized-origin tags; refresh identities on these
      // events rather than retaining the initial PID/class/tag snapshot.
      if (name === "openwindow" || name === "movewindowv2" || name === "closewindow") Hyprland.refreshToplevels()
      // U7: focus order, for "most recently used" and each workspace's
      // active window. The event's data is the window's address.
      if (name === "activewindowv2") root.focusOrder = Policy.focusOrder(root.focusOrder, String(event.data || ""), 256)
      if (name === "closewindow") {
        var gone = String(event.data || "").replace(/^0x/, "")
        if (root.focusOrder.indexOf(gone) !== -1) root.focusOrder = root.focusOrder.filter(function(a) { return a !== gone })
      }
    }
  }
  Component.onCompleted: { refresh(); namesTimer.restart(); probeLua(false) }
  onMonitorNameChanged: Qt.callLater(root.refresh)
  // A workspace Hyprland hasn't described yet (just created): asked once.
  // Others are known; a layout change always comes with a refresh.
  onActiveWorkspaceIdChanged: if (activeWorkspaceId > 0 && tiledLayout === "") Hyprland.refreshWorkspaces()

  implicitWidth: grid.implicitWidth + (vertical ? 0 : Style.spaceReal(1.5))
  implicitHeight: grid.implicitHeight
  GridLayout {
    id: grid
    anchors.fill: parent
    columns: root.vertical ? 1 : Math.max(1, 1 + root.groups.regular.length + root.shownOverlays.length
      + (!root.noIconsMode && root.stripWindows.length ? 1 : 0))
    columnSpacing: root.vertical ? 0 : root.workspaceSpacing
    rowSpacing: root.vertical ? root.workspaceSpacing : 0
    LayoutButton { id: layoutButton; hostWidget: root; visible: !root.layoutButtonRight }
    Repeater {
      id: workspaceRepeater
      model: root.groups.regular
      WorkspaceChip {
        required property var modelData
        hostWidget: root
        group: modelData
        shown: Policy.isViewed(group, root.activeWorkspaceId, root.activeSpecial)
      }
    }
    Repeater {
      id: overlayRepeater
      model: root.shownOverlays
      WorkspaceChip {
        required property var modelData
        hostWidget: root
        group: modelData
        shown: Policy.isViewed(group, root.activeWorkspaceId, root.activeSpecial)
      }
    }
    LayoutMenu {
      id: layoutMenu
      hostWidget: root
      anchorItem: root.layoutButtonRight ? layoutButtonRight : layoutButton
    }
    SettingsPanel {
      id: settingsPanel
      hostWidget: root
    }
    MinimizedStrip {
      id: minimizedStrip
      hostWidget: root
      windows: root.noIconsMode ? [] : root.stripWindows
    }
    LayoutButton { id: layoutButtonRight; hostWidget: root; visible: root.layoutButtonRight }
  }

}
