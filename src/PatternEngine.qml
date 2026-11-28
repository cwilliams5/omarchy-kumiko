pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "WorkspaceModel.js" as Policy
import "PatternModel.js" as Patterns
import "Settings.js" as SettingsModel
import "Live.js" as Live

// Patterns (docs/PATTERNS.md): saving the workspace in view as a
// pattern, opening one on a workspace, "keep here" rules, and opening an
// assigned pattern on the first visit to its workspace in a session (or at
// login). One per bar; the automatic part (rules, first visits, login) runs
// on the notifying bar only.
//
// Opening never closes a window and never takes one from another workspace
// that isn't the pattern's: windows already in place stay, ones open
// elsewhere are brought (unless the pattern says to start another), missing
// apps are started the way Omarchy starts them, and a short-lived "claim"
// rule sends each one's first window here. Once they're all there (or after
// 30 s), a few swaps put each in its place (PatternModel.arrange: by geometry,
// in any layout; a window of the user's in a place gives way, on the same
// workspace). Whatever it added to
// Hyprland (claims, held places, keep rules) is taken back when the widget
// goes away.
Item {
  id: engine
  visible: false
  required property var host
  property bool notifier: false
  readonly property var settings: host.settingsValues
  readonly property var patterns: settings.patterns || ({})
  readonly property var assign: settings.assign || ({})
  // Omarchy's guests ({ currentId: homeId }): an unplugged monitor's
  // workspaces, moved onto this one under borrowed numbers.
  readonly property var guests: host.guests || ({})
  // This Hyprland instance's runtime folder: gone with the session.
  readonly property string instanceDir: {
    var dir = Quickshell.env("XDG_RUNTIME_DIR"), signature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    return dir && signature && /^[A-Za-z0-9_.\-]+$/.test(signature) ? dir + "/hypr/" + signature : ""
  }
  // How long an opening waits for its apps. KUMIKO_CLAIM_SECONDS (5-30) is a
  // test seam: the widget test shortens it to reach the deadline paths.
  readonly property int claimSeconds: Math.max(5, Math.min(30, Number(Quickshell.env("KUMIKO_CLAIM_SECONDS")) || 30))
  property string lastError: ""
  property string lastResult: ""
  property var queue: []
  property var job: null
  readonly property bool busy: job !== null || queue.length > 0

  function has(object, key) { return Object.prototype.hasOwnProperty.call(object || {}, key) }

  // --- One command at a time, in order (argv, under a deadline). `done`
  // gets its output and exit code.
  property var commands: []
  function run(argv, done) {
    if (!argv || !argv.length) { if (done) Qt.callLater(function() { done("", -1) }); return }
    commands = commands.concat([{ argv: argv, done: done || null }])
    next()
  }
  function next() {
    if (runner.running || runner.current || !commands.length) return
    var item = commands[0]
    commands = commands.slice(1)
    runner.current = item
    runner.outText = ""
    runner.outDone = false
    runner.exitCode = -1
    runner.command = Policy.bounded(10, item.argv)
    runner.running = true
    watchdog.restart()
  }
  // `timeout 10` ends any command; one that never reports at all (it couldn't
  // start) is given up on, so the queue goes on.
  Timer {
    id: watchdog
    interval: 12000
    onTriggered: {
      if (!runner.current) return
      console.warn("Kumiko patterns: " + runner.current.argv.slice(0, 2).join(" ") + " never answered")
      runner.outDone = true
      runner.exitCode = 125
      runner.settle()
    }
  }
  Process {
    id: runner
    property var current: null
    property string outText: ""
    property bool outDone: false
    property int exitCode: -1
    function settle() {
      if (!outDone || exitCode < 0 || !current) return
      var item = current
      current = null
      watchdog.stop()
      if (exitCode !== 0) console.warn("Kumiko patterns: " + item.argv.slice(0, 2).join(" ") + " exited with code " + exitCode)
      if (item.done) {
        try { item.done(outText, exitCode) } catch (error) { console.warn("Kumiko patterns: " + error) }
      }
      Qt.callLater(engine.next)
    }
    stdout: StdioCollector { onStreamFinished: { runner.outText = text; runner.outDone = true; runner.settle() } }
    onExited: function(code) { exitCode = code; settle() }
  }
  // Through Policy.hyprctl: no "/" ever reaches hyprctl, and no request
  // freezes Hyprland on a 1023-byte boundary.
  function evalLua(lua, done) { if (lua) run(Policy.hyprctl("eval", lua), done) }
  function dispatch(steps, done) {
    var list = steps.filter(function(s) { return !!s })
    if (list.length) run(Policy.hyprctl("dispatch", Policy.chunk(list)), done)
  }

  // The windows on a pattern's workspace (not its special workspaces).
  function windowsHere(windows, ws) { return windows.filter(function(w) { return w.workspace === ws && !w.special }) }
  // Every window, as plain facts (hyprctl clients -j); null when Hyprland
  // didn't answer with a list (a failure is never "no windows").
  function windowsOf(json, code) {
    var list
    if (code !== undefined && code !== 0) return null
    try { list = JSON.parse(json) } catch (error) { return null }
    if (!Array.isArray(list)) return null
    return list.map(function(c) {
      var ws = c.workspace || {}
      return { address: String(c.address || "").replace(/^0x/, ""), "class": String(c["class"] || ""),
        workspace: Number(ws.id) || 0, special: String(ws.name || "").indexOf("special:") === 0,
        minimized: ws.name === "special:minimized", floating: c.floating === true,
        x: (c.at || [0, 0])[0], y: (c.at || [0, 0])[1], w: (c.size || [0, 0])[0], h: (c.size || [0, 0])[1] }
    }).filter(function(w) { return Policy.isAddress(w.address) })
  }

  // --- Saving the workspace in view as a pattern. Its layout, its
  // sizes (Kumiko's layouts), and each window's app and class, in reading
  // order. Saving over a pattern of that name keeps its choices (already
  // open, keep here) for the apps it still has. Returns "" or why not.
  // `done` (optional) runs once it's saved.
  function capture(name, workspaceId, done) {
    var problem = SettingsModel.nameProblem(name)
    if (problem) return host.translate("patternNameProblem").arg(problem)
    if (!(workspaceId >= 1)) return host.translate("patternNoWorkspace")
    var layout = host.modeOf(workspaceId)
    run(["hyprctl", "clients", "-j"], function(out, code) {
      var read = engine.windowsOf(out, code)
      if (!read) { engine.failed(engine.host.translate("patternNotSaved")); return }
      var all = read.filter(function(w) { return w.workspace === workspaceId && !w.special })
      var tiled = all.filter(function(w) { return !w.floating })
      var wins = (layout === "floating" || !tiled.length ? all : tiled).map(function(w) {
        w.app = engine.appOf(w.address)
        return w
      })
      var kind = Patterns.kumikoKind(layout)
      if (kind && host.luaLayouts) {
        engine.run(Policy.hyprctl("repl", Policy.weightsQuery(workspaceId)), function(text, code) {
          // Sizes Hyprland didn't give (a timeout, an error): not saved, so a
          // pattern's sizes are never replaced by none.
          var weights = code === 0 ? Patterns.weightsAnswer(text, workspaceId, kind) : null
          if (!weights) { engine.failed(engine.host.translate("patternSizesUnread")); return }
          if (engine.store(name, Patterns.capture(wins, layout, weights)) && done) done()
        })
      } else if (engine.store(name, Patterns.capture(wins, layout, {})) && done) done()
    })
    return ""
  }
  function appOf(address) {
    var tops = Hyprland.toplevels.values
    for (var i = 0; i < tops.length; i++) {
      if (String(tops[i].address).replace(/^0x/, "") !== address) continue
      var id = String(host.resolveWindow(tops[i]).entryId || "").replace(/\.desktop$/, "")
      return SettingsModel.appProblem(id) ? "" : id
    }
    return ""
  }
  // Saving over a pattern (names ignore case) keeps its name as it was
  // written, so its assignments still point at it, and every choice made for
  // it: what to do with an app open elsewhere, when it opens, on a busy
  // workspace, in the layout menu, and each app's keep here.
  function store(name, pattern) {
    var ok = host.savePatterns(function(current, raw) {
      var saved = Patterns.saveOver(raw.patterns, name, pattern)
      return [{ set: ["patterns", saved.key], value: saved.value }]
    })
    lastResult = ok ? "saved " + name + " (" + pattern.places.length + " places)" : ""
    if (!ok) failed(host.translate("patternNotSaved"))
    return ok
  }
  // Said where the user looks (Omarchy's on-screen display), not only in
  // the status: a save or an opening that couldn't happen.
  function failed(message) {
    lastError = message
    osd(message, 0, 0, 3000)
  }

  // --- Opening.
  // `auto`: opened by a visit or at login (the pattern's ifNotEmpty applies,
  // and nothing is rearranged unless something came); by hand otherwise.
  function open(name, workspaceId, auto) {
    if (!has(patterns, name) || !(workspaceId >= 1)) return false
    queue = queue.concat([{ name: name, ws: workspaceId, auto: auto === true }])
    markOpened(workspaceId)
    startNext()
    return true
  }
  // The desktop entries, read: at login they come a moment after the shell,
  // and an opening before that would find every app missing.
  property bool appsKnown: DesktopEntries.applications.values.length > 0
  onAppsKnownChanged: if (appsKnown) startNext()
  function startNext() {
    if (job || !queue.length || !appsKnown) return
    var item = queue[0]
    queue = queue.slice(1)
    var pattern = patterns[item.name]
    if (!pattern) { startNext(); return }
    job = { name: item.name, ws: item.ws, auto: item.auto, pattern: pattern, steps: [], claims: [], deadline: Date.now() + claimSeconds * 1000 }
    run(["hyprctl", "clients", "-j"], function(out, code) { engine.begin(out, code) })
  }
  function begin(out, code) {
    var ws = job.ws, pattern = job.pattern
    var wins = windowsOf(out, code)
    if (!wins) {
      failed(host.translate("patternNotOpened").arg(job.name))
      job = null
      startNext()
      return
    }
    if (job.auto) {
      var reason = Patterns.skipReason(pattern, wins.filter(function(w) { return w.workspace === ws && !w.special }))
      if (reason) {
        lastResult = "left " + job.name + " on " + ws + " unopened: " + reason
        job = null
        startNext()
        return
      }
    }
    job.steps = Patterns.plan(pattern, wins, ws, {
      single: (settings.oneWindowAlways || []).concat(settings.oneWindowApps || []),
      never: settings.oneWindowNever || [], detect: settings.oneWindowDetect !== false })
    // Where the user is (any monitor), to bring them back if an app pulls
    // them away.
    job.viewing = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : host.activeWorkspaceId
    // Another bar already opening here (its claims are live): leave it.
    if (liveClaimElsewhere(ws)) {
      lastResult = "left " + job.name + " on " + ws + ": another bar is opening it"
      job = null
      startNext()
      return
    }
    // Its layout, through Omarchy's own mode (rule 3), and its sizes; for an
    // automatic opening only when something comes (every visit would
    // otherwise undo a Super+L choice and rewrite Omarchy's mode file).
    var changes = job.steps.some(function(s) { return s.action === "bring" || s.action === "launch" })
    var kind = Patterns.kumikoKind(pattern.layout)
    var acting = !job.auto || changes
    // Without Kumiko's module a Kumiko layout can't run: Omarchy's mode file
    // would name one Hyprland quietly replaces with dwindle.
    if (pattern.layout && acting && !(kind && !host.luaLayouts)) run([host.layoutScript, String(ws), pattern.layout])
    if (acting && kind && host.luaLayouts && Object.keys(pattern.weights || {}).length) evalLua(Policy.setWeights(ws, kind, pattern.weights))
    // In Kumiko's layouts, the places are held open while it opens, so
    // each app lands in its own and nothing moves as they arrive.
    if (acting && kind && host.luaLayouts) {
      var classes = []
      for (var r = 0; r < job.steps.length; r++) {
        var a = job.steps[r].action
        if (a === "here" || a === "bring" || a === "launch") classes.push(pattern.places[job.steps[r].place]["class"])
      }
      var reserve = classes.length ? Policy.reserveCall(ws, classes, claimLife) : ""
      if (reserve) { evalLua(reserve); job.reserved = true; job.reserveLua = reserve }
    }
    // Windows from elsewhere, moved here without following them.
    dispatch(job.steps.filter(function(s) { return s.action === "bring" }).map(function(s) { return Policy.moveWindow(s.address, ws) }))
    // Missing apps: a claim for each first, then the app.
    var rules = [], launches = []
    for (var i = 0; i < job.steps.length; i++) {
      var step = job.steps[i]
      if (step.action !== "launch") continue
      var argv = launchCommand(step.app)
      if (!argv.length) { step.action = "missing"; continue }
      var claim = "kumiko-claim-" + ws + "-" + (step.place + 1)
      var rule = Policy.windowRule(claim, step["class"], ws, true, true)
      if (rule) { rules.push(rule); job.claims.push({ name: claim, cls: step["class"], place: step.place, off: false }) }
      launches.push(argv)
    }
    if (rules.length) {
      noteRules(job.claims.map(function(c) { return c.name }), true)
      evalLua(rules.join("; "))
    }
    // The display shows only when something has to come (an app started or
    // a window moved), so a visit that finds everything there shows nothing.
    // An opening asked for by hand also says so when nothing can come (every
    // app missing), rather than nothing at all.
    job.showing = job.steps.some(function(s) { return s.action === "launch" || s.action === "bring" })
      || (!job.auto && job.steps.some(function(s) { return s.action === "missing" }))
    if (job.showing) osd(host.translate("osdOpening").arg(job.name), job.steps.filter(function(s) { return s.action === "here" }).length, waiting(job).length)
    run(["true"], function() {
      engine.job.launched = true
      for (var k = 0; k < launches.length; k++) Quickshell.execDetached(launches[k])
      if (engine.job.steps.some(function(s) { return s.action === "launch" && s.probe })) probeTimer.restart()
      deadlineTimer.interval = Math.max(1000, engine.job.deadline - Date.now())
      deadlineTimer.restart()
      engine.check()
    })
  }
  // How Omarchy starts an app (its AppLibrary.launch): a terminal app through
  // its TUI launcher, anything else with gtk-launch in a uwsm scope. Argv,
  // never a shell; only an installed entry.
  function launchCommand(app) {
    if (!app || SettingsModel.appProblem(app)) return []
    var entry = DesktopEntries.byId(app)
    if (!entry) return []
    if (entry.runInTerminal) {
      var words = (entry.command || []).filter(function(w) { return !/^%[a-zA-Z]$/.test(String(w)) })
      return words.length ? ["omarchy-launch-tui"].concat(words) : []
    }
    return ["uwsm-app", "--", "gtk-launch", app + ".desktop"]
  }
  // Called on window events while opening: done once every place that can
  // be filled has a window here.
  function check() {
    if (!job || job.finishing) return
    run(["hyprctl", "clients", "-j"], function(out, code) {
      if (!engine.job || engine.job.finishing) return
      var read = engine.windowsOf(out, code)
      // No answer: at the deadline it ends anyway (the arrangement reads
      // again); before it, the next event or the deadline asks again.
      if (!read) { if (Date.now() >= engine.job.deadline) engine.finish(); return }
      var owner = Patterns.fill(engine.job.steps, engine.job.pattern.places, engine.windowsHere(read, engine.job.ws))
      var filled = true, filledPlaces = []
      for (var i = 0; i < engine.job.steps.length; i++) {
        var action = engine.job.steps[i].action
        if (action === "missing" || action === "elsewhere") continue
        if (owner[i] !== undefined) filledPlaces.push(i)
        else filled = false
      }
      engine.progress(engine.job, filledPlaces)
      // A place that has its window lets go of its claim at once: the user's
      // own next window of that app opens where they are.
      engine.claimsOff(engine.job.claims.filter(function(c) { return !c.off && filledPlaces.indexOf(c.place) !== -1 }))
      if (filled || Date.now() >= engine.job.deadline) engine.finish()
    })
  }
  Timer { id: checkTimer; interval: 300; onTriggered: engine.check() }
  // One-window apps: an app started while one of its windows was open
  // elsewhere, with no new window after this long, can't have another (it
  // showed the one it has, maybe taking the user there). The open one is moved
  // here, the user brought back, and the app remembered (oneWindowApps), so
  // next time it's moved without being started.
  readonly property int probeSeconds: settings.oneWindowSeconds || 6
  Timer { id: probeTimer; interval: engine.probeSeconds * 1000; onTriggered: engine.probe() }
  function probe() {
    if (!job || job.finishing) return
    run(["hyprctl", "clients", "-j"], function(out, code) {
      var j = engine.job
      if (!j || j.finishing) return
      var wins = engine.windowsOf(out, code)
      if (!wins) return
      var owner = Patterns.fill(j.steps, j.pattern.places, engine.windowsHere(wins, j.ws))
      var moves = [], learned = [], from = []
      for (var k = 0; k < j.steps.length; k++) {
        var step = j.steps[k]
        if (step.action !== "launch" || !step.probe) continue
        // Its new window came: nothing to learn.
        if (owner[k] !== undefined) continue
        var open = wins.filter(function(w) { return w.address === step.probe })
        if (!open.length) continue
        // One window only if starting it again raised the window it has
        // (focused it, or marked it urgent): what Signal and its kind do. An
        // app that's only slow to open a second one did nothing of the sort,
        // and is neither moved nor learned; its window may still come.
        if (!step.raised) continue
        if (from.indexOf(open[0].workspace) === -1) from.push(open[0].workspace)
        step.action = "bring"
        step.address = step.probe
        step.learned = true
        moves.push(Policy.moveWindow(step.probe, j.ws))
        if (learned.indexOf(step["class"]) === -1) learned.push(step["class"])
      }
      if (!moves.length) return
      if (j.showing) engine.osd(host.translate("osdMoving").arg(learned.map(function(c) {
        for (var p = 0; p < j.pattern.places.length; p++) if (j.pattern.places[p]["class"] === c) return engine.appName(j.pattern.places[p])
        return c
      }).join(", ")), 0, 0)
      // Learned only once the move worked (an app that wasn't moved may
      // still open a window of its own next time).
      var remember = settings.oneWindowRemember !== false
      engine.dispatch(moves, function(out, code) {
        if (remember && code === 0 && String(out).trim() === "ok")
          host.savePatterns(learned.map(function(c) { return { add: ["oneWindowApps"], value: c, max: 64 } }))
      })
      // The app may have pulled the user to its workspace: back to where
      // they were when the pattern started opening. Only then: a user who
      // went somewhere else themselves stays there.
      var now = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : host.activeWorkspaceId
      if (j.viewing >= 1 && now !== j.viewing && from.indexOf(now) !== -1) engine.dispatch([Policy.focusWorkspaceId(j.viewing)])
      engine.check()
    })
  }
  Timer { id: deadlineTimer; onTriggered: engine.check() }
  function finish() {
    job.finishing = true
    deadlineTimer.stop()
    claimsOff(job.claims.filter(function(c) { return !c.off }))
    arrangeTimer.restart()
  }
  // Turns claims off. Their names leave the record only once Hyprland has
  // answered ok; a claim whose turning off failed stays listed, and the
  // notifier's sweep turns it off when it lapses.
  function claimsOff(claims) {
    if (!claims.length) return
    var ws = job.ws
    for (var i = 0; i < claims.length; i++) claims[i].off = true
    var names = claims.map(function(c) { return c.name })
    evalLua(claims.map(function(c) { return Policy.windowRule(c.name, c.cls, ws, true, false) }).join("; "), function(out, code) {
      if (code === 0 && String(out).trim() === "ok") engine.noteRules(names, false)
    })
  }
  // The layout settles first; then the swaps.
  Timer { id: arrangeTimer; interval: 600; onTriggered: engine.arrange() }
  function arrange() {
    run(["hyprctl", "clients", "-j"], function(out, code) {
      var j = engine.job
      if (!j) return
      var onWorkspace = engine.windowsHere(engine.windowsOf(out, code) || [], j.ws)
      var owner = Patterns.fill(j.steps, j.pattern.places, onWorkspace)
      // Only tiled windows are swapped into place.
      var here = onWorkspace.filter(function(w) { return !w.floating })
      // An automatic opening that changed nothing leaves the windows as the
      // user arranged them (Every visit would otherwise undo their swaps).
      var changed = j.steps.some(function(s) { return s.action === "bring" || s.action === "launch" })
      // Held places are already right: the module lines its window order
      // up with them and lets go. Otherwise, swaps by geometry.
      if (j.reserved) engine.evalLua(Policy.releaseCall(j.ws))
      var swaps = j.reserved || (j.auto && !changed) ? [] : Patterns.arrange(j.pattern.places, owner, here)
      engine.dispatch(swaps.map(function(s) { return Policy.swapWindows(s[0], s[1]) }))
      var count = function(action) { return j.steps.filter(function(s) { return s.action === action }).length }
      var learnedCount = j.steps.filter(function(s) { return s.learned }).length
      if (j.showing) {
        var absent = j.steps.filter(function(s) { return s.action !== "elsewhere" && owner[s.place] === undefined })
        engine.osd(absent.length ? engine.host.translate("osdIncomplete").arg(j.name).arg(absent.map(function(s) { return engine.appName(j.pattern.places[s.place]) }).join(", "))
          : engine.host.translate("osdReady").arg(j.name), 0, 0, absent.length ? 4000 : 1500)
      }
      engine.lastResult = "opened " + j.name + " on " + j.ws + ": " + count("here") + " here, " + count("bring") + " brought"
        + (learnedCount ? " (" + learnedCount + " one-window)" : "") + ", "
        + count("launch") + " started, " + count("elsewhere") + " left elsewhere, " + count("missing") + " missing, " + swaps.length + " swaps"
      engine.job = null
      engine.startNext()
    })
  }

  // --- Showing that it's working: Omarchy's own on-screen display
  // (what its launcher shows while an app starts), with a progress bar of
  // the places filled. Only while something is coming; a message is sent
  // only when it changes.
  property string lastOsd: ""
  // A progress message lasts until the opening's deadline (and a little):
  // never forever, so one an ended engine can't replace goes away.
  function osd(message, value, max, duration) {
    if (duration === undefined) duration = job ? Math.max(2000, job.deadline - Date.now() + 5000) : 3000
    var payload = { icon: "\u{f0b2a}", message: message, duration: duration }
    if (max > 0) { payload.value = value; payload.max = max; payload.progressText = host.translate("osdProgress").arg(value).arg(max) }
    var text = JSON.stringify(payload)
    if (text === lastOsd) return
    lastOsd = text
    Quickshell.execDetached(["omarchy-shell", "osd", "show", text])
  }
  function appName(place) {
    var entry = place.app ? DesktopEntries.byId(place.app) : null
    return entry && entry.name ? entry.name : place["class"]
  }
  // The places that wait for a window (not left elsewhere, not missing).
  function waiting(j) { return j.steps.filter(function(s) { return s.action !== "missing" && s.action !== "elsewhere" }) }
  function progress(j, filledPlaces) {
    var total = waiting(j).length, done = 0, missing = []
    for (var i = 0; i < j.steps.length; i++) {
      var s = j.steps[i]
      if (s.action === "missing" || s.action === "elsewhere") continue
      if (filledPlaces.indexOf(i) !== -1) done++
      else missing.push(appName(j.pattern.places[i]))
    }
    if (!j.showing) return
    if (missing.length) osd(host.translate("osdWaiting").arg(j.name).arg(missing.join(", ")), done, total)
  }

  // --- Keep here: one named rule per kept app of each assigned
  // pattern. Rules last until a config reload, so they're added again after
  // each; the names Kumiko has added (claims too) are kept in the instance
  // folder, so one no longer wanted is turned off even after a shell restart.
  // ruleNames: every rule any bar's engine has added (the shared file);
  // ruleTimes: when a claim was added (seconds), so a claim still within its
  // opening's time belongs to a live opening, maybe another bar's.
  property var ruleNames: []
  property var ruleTimes: ({})
  property bool rulesRead: false
  // What Hyprland has of the keep rules is what kumiko-keep says: the
  // notifier writes it when it sends them, Kumiko's Lua module re-adds them
  // from it at each reload, and the teardown empties it. So any bar (one that
  // has just become the notifier, a restarted shell) compares the rules it
  // wants with the file and sends them only if they differ: every eval empties
  // `hyprctl configerrors`, and patterns change on every settings save.
  readonly property int claimLife: claimSeconds + 15
  function nowSeconds() { return Math.floor(Date.now() / 1000) }
  function noteRules(names, add) {
    var list = ruleNames.filter(function(n) { return names.indexOf(n) === -1 })
    var times = {}
    for (var key in ruleTimes) if (list.indexOf(key) !== -1) times[key] = ruleTimes[key]
    if (add) { list = list.concat(names); for (var i = 0; i < names.length; i++) times[names[i]] = nowSeconds() }
    ruleNames = list
    ruleTimes = times
    writeRules(list)
    scheduleSweep()
  }
  // When the oldest listed claim lapses, the notifier turns off any still
  // listed (one whose turning off failed, or a crashed engine's).
  // (Waits for the settings to be read: the sync does nothing before, and
  // the widget asks again once they are.)
  Timer { id: claimSweep; onTriggered: { if (!engine.host.settingsRead) return; engine.syncState(false); engine.scheduleSweep() } }
  function scheduleSweep() {
    var next = Infinity, now = nowSeconds()
    for (var i = 0; i < ruleNames.length; i++) {
      if (ruleNames[i].indexOf("kumiko-claim-") !== 0) continue
      // One that has lapsed already (an engine that crashed long ago): soon.
      var lapse = Math.max(now + 1, (ruleTimes[ruleNames[i]] || 0) + claimLife + 1)
      if (lapse < next) next = lapse
    }
    if (next === Infinity) return
    claimSweep.interval = Math.max(1000, (next - now) * 1000)
    claimSweep.restart()
  }
  function liveClaim(name) {
    return name.indexOf("kumiko-claim-") === 0 && nowSeconds() - (ruleTimes[name] || 0) <= claimLife
  }
  // A live claim on this workspace that isn't this engine's own.
  function liveClaimElsewhere(ws) {
    var own = job ? job.claims.map(function(c) { return c.name }) : []
    return ruleNames.some(function(n) { return n.indexOf("kumiko-claim-" + ws + "-") === 0 && own.indexOf(n) === -1 && engine.liveClaim(n) })
  }
  function keepLua(wanted, enabled) {
    return wanted.map(function(r) { return Policy.windowRule(r.name, r.cls, r.workspace, r.silent, enabled) }).filter(function(l) { return !!l })
  }
  // --- Kumiko's shared state in Hyprland: the assigned patterns' keep rules
  // and the workspace names (as `default_name` rules). Each has a record in
  // the instance folder, what Hyprland has, which the Lua module re-adds at
  // each config load. One function sends what differs from the records, in
  // one eval, and writes them. Each record is read and written through the
  // same view, so a write always lands: a view skips writing the text it
  // already holds, even when the file was emptied behind it.
  FileView { id: keepCheck; blockAllReads: true; printErrors: false }
  FileView { id: namesCheck; blockAllReads: true; printErrors: false }
  Timer { id: keepRetry; interval: 5000; onTriggered: engine.syncState(false) }
  function recordNow(view, file) {
    if (!instanceDir) return ""
    view.path = instanceDir + "/" + file
    view.reload()
    return view.text()
  }
  // `force`: Hyprland has lost them whatever the records say (a reload
  // without the module).
  function syncState(afterReload, force) {
    // Not before the user's settings were read: a file Kumiko can't read at
    // start leaves it on defaults, which would take everything back.
    if (!notifier || !rulesRead) return
    if (!host.settingsRead) {
      // Hyprland lost them all (a reload without the module): the records
      // say so, so the first sync once the settings are read sends them again.
      if (force === true && instanceDir) {
        recordNow(keepCheck, "kumiko-keep"); keepCheck.setText("")
        recordNow(namesCheck, "kumiko-names"); namesCheck.setText("")
      }
      return
    }
    var wanted = Patterns.keepRules(assign, patterns, guests)
    var names = wanted.map(function(r) { return r.name })
    var keepRecord = Patterns.keepFile(wanted), keepNow = recordNow(keepCheck, "kumiko-keep")
    var wantedNames = host.wantedNames || {}
    var namesRecord = Policy.namesFile(wantedNames), namesNow = recordNow(namesCheck, "kumiko-names")
    var off = [], offNames = []
    var live = []
    for (var i = 0; i < ruleNames.length; i++) {
      var name = ruleNames[i]
      if (names.indexOf(name) !== -1) continue
      // A claim of a live opening (this bar's or another's) is its owner's
      // to turn off; a stale one (an engine that ended) is turned off here.
      if (liveClaim(name)) { live.push(name); continue }
      var rule = afterReload ? "" : Policy.windowRule(name, "kumiko-off", Number(name.split("-")[2]), true, false)
      if (rule) { off.push(rule); offNames.push(name) }
    }
    var sendKeep = force === true || keepNow !== keepRecord
    var sendNames = force === true || namesNow !== namesRecord
    var lua = (sendKeep ? keepLua(wanted, true) : []).concat(off)
      .concat(sendNames ? [Policy.nameRules(wantedNames, force === true ? {} : Policy.parseNamesFile(namesNow))] : [])
      .filter(function(l) { return !!l }).join("; ")
    // Hyprland not taking it (a timeout): the rules it should have turned off
    // stay listed, the records sent are cleared so what's wanted goes again,
    // and it's tried again shortly: a rule is never forgotten while it may be
    // on.
    if (lua) evalLua(lua, function(out, code) {
      if (code === 0 && String(out).trim() === "ok") return
      if (offNames.length) engine.noteRules(offNames, true)
      if (engine.instanceDir && sendKeep) keepCheck.setText("")
      if (engine.instanceDir && sendNames) namesCheck.setText("")
      keepRetry.restart()
    })
    if (instanceDir && sendKeep) keepCheck.setText(keepRecord)
    if (instanceDir && sendNames) namesCheck.setText(namesRecord)
    var times = {}
    for (var k = 0; k < live.length; k++) times[live[k]] = ruleTimes[live[k]]
    ruleNames = names.concat(live)
    ruleTimes = times
    writeRules(ruleNames)
  }
  // After a config reload (the widget asks Hyprland's binds first): every
  // rule Kumiko added is gone. Kumiko's Lua module, if loaded, re-added the
  // keep rules itself from kumiko-keep, as part of the config, so no eval is
  // needed (it would empty `hyprctl configerrors`); without it, they're sent.
  // An opening under way gets its claims and held places back.
  function reloaded(moduleLoaded) {
    console.log("Kumiko: config reloaded; the Lua module " + (moduleLoaded ? "re-added the keep rules and names" : "isn't loaded: keep rules and names sent"))
    syncState(true, !moduleLoaded)
    if (job && !job.finishing) {
      var lua = job.claims.filter(function(c) { return !c.off }).map(function(c) { return Policy.windowRule(c.name, c.cls, engine.job.ws, true, true) })
      if (job.reserved) lua.push(job.reserveLua)
      evalLua(lua.filter(function(l) { return !!l }).join("; "))
    }
  }
  // Each file starts with a comment line, so it exists even with nothing
  // listed (an empty write makes no file): the readers skip it. A claim's
  // line carries when it was added.
  function writeRules(names) {
    if (instanceDir) rulesFile.setText("# Kumiko: window rules it has added this session\n"
      + names.map(function(n) { return n + (engine.ruleTimes[n] ? "\t" + engine.ruleTimes[n] : "") + "\n" }).join(""))
  }
  function writeOpened() {
    if (instanceDir) openedFile.setText("# Kumiko: workspaces whose pattern opened this session\n" + opened.map(function(n) { return n + "\n" }).join(""))
  }
  Timer { id: keepTimer; interval: 200; onTriggered: engine.syncState(false) }
  onPatternsChanged: keepTimer.restart()
  onAssignChanged: keepTimer.restart()
  onGuestsChanged: keepTimer.restart()
  onNotifierChanged: { keepTimer.restart(); sessionCheck.restart() }
  // Watched: with two monitors, each bar's engine writes it (claims), and
  // each needs the others' names. Only the first read applies the rules.
  FileView {
    id: rulesFile
    path: engine.instanceDir ? engine.instanceDir + "/kumiko-rules" : ""
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      var read = Patterns.parseRules(text())
      engine.ruleNames = read.names
      engine.ruleTimes = read.times
      engine.scheduleSweep()
      if (!engine.rulesRead) { engine.rulesRead = true; keepTimer.restart() }
    }
    onLoadFailed: { if (!engine.rulesRead) { engine.rulesRead = true; keepTimer.restart() } }
  }

  // --- First visit and login. The session's opened workspaces sit in
  // the instance folder: a shell restart opens nothing again, a new login
  // starts afresh.
  property var opened: []
  property bool openedRead: false
  property bool sessionStart: false
  property bool sessionHandled: false
  function markOpened(workspaceId) {
    if (opened.indexOf(workspaceId) !== -1) return
    opened = opened.concat([workspaceId])
    writeOpened()
  }
  // Watched too: a pattern opened from another monitor's bar counts.
  FileView {
    id: openedFile
    path: engine.instanceDir ? engine.instanceDir + "/kumiko-opened" : ""
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      engine.opened = Patterns.parseOpened(text())
      // The file exists: this session has started, whoever wrote it (the
      // other monitor's bar, at login). A bar that becomes the notifier later
      // (undocking) mustn't run the login openings again. (The watch fires
      // for a file that appears after it started.)
      engine.sessionStart = false
      if (!engine.openedRead) { engine.openedRead = true; sessionCheck.restart() }
    }
    onLoadFailed: { if (!engine.openedRead) { engine.sessionStart = true; engine.openedRead = true; sessionCheck.restart() } }
  }
  Timer { id: sessionCheck; interval: 300; onTriggered: engine.startOfSession() }
  function startOfSession() {
    if (!notifier || !openedRead || sessionHandled) return
    sessionHandled = true
    if (!sessionStart) return
    writeOpened()
    var keys = Object.keys(assign).sort(function(a, b) { return Number(a) - Number(b) })
    // The workspaces in view (Hyprland may not have described the monitors
    // yet: this bar's own then).
    var viewed = host.monitors.map(function(m) { return m.activeWorkspace ? Number(m.activeWorkspace.id) : 0 })
    if (viewed.indexOf(host.activeWorkspaceId) === -1) viewed.push(host.activeWorkspaceId)
    for (var i = 0; i < keys.length; i++) {
      var ws = Number(keys[i]), pattern = patterns[assign[keys[i]]]
      if (!pattern || has(guests, keys[i])) continue
      // At login: every "login" pattern; the workspaces in view count as
      // visited for the ones that open on a visit.
      if (pattern.opens === "login" || ((pattern.opens === "firstVisit" || pattern.opens === "everyVisit") && viewed.indexOf(ws) !== -1))
        open(assign[keys[i]], ws, true)
    }
  }
  // A workspace come into view (Hyprland's workspacev2: "id,name").
  // By the pattern's "opens": the first visit of a session, every visit
  // (not while it's already opening there), or never on a visit ("login",
  // "manual").
  function visited(workspaceId) {
    if (!notifier || !openedRead || !(workspaceId >= 1)) return
    var key = String(workspaceId)
    if (!has(assign, key) || has(guests, key)) return
    var pattern = patterns[assign[key]]
    if (!pattern) return
    if (pattern.opens === "firstVisit" && opened.indexOf(workspaceId) !== -1) return
    if (pattern.opens !== "firstVisit" && pattern.opens !== "everyVisit") return
    var pending = (job && job.ws === workspaceId) || queue.some(function(q) { return q.ws === workspaceId })
    if (pending) return
    open(assign[key], workspaceId, true)
  }

  // A window raised after this opening started its apps: if it's the open
  // window of an app being started again, that app showed what it has.
  function raised(address) {
    var a = address.replace(/^0x/, "")
    for (var i = 0; i < job.steps.length; i++) if (job.steps[i].action === "launch" && job.steps[i].probe === a) job.steps[i].raised = true
  }

  property int pendingVisit: 0
  Timer {
    id: visitTimer
    interval: 400
    onTriggered: {
      var now = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : engine.host.activeWorkspaceId
      if (now === engine.pendingVisit) engine.visited(engine.pendingVisit)
    }
  }

  // Hyprland's events, from the widget.
  function event(name, data) {
    // A visit is a workspace still in view a moment later: one passed
    // through (scrolling the wheel, Super+N in quick succession) isn't.
    if (name === "workspacev2") { pendingVisit = Number(String(data).split(",")[0]); visitTimer.restart() }
    if (job && job.launched && (name === "activewindowv2" || name === "urgent")) raised(String(data))
    if (job && !job.finishing && (name === "openwindow" || name === "movewindowv2" || name === "closewindow" || name === "windowtitlev2") && !checkTimer.running) checkTimer.start()
    // After a config reload: reloaded(), once the widget knows whether the
    // Lua module came back.
  }

  // --- The widget going away (Kumiko turned off or removed, the shell
  // restarting, a plugin reload, a monitor's bar removed): one detached
  // hyprctl (nothing from the plugin folder, which `omarchy plugin remove`
  // deletes at once). Each widget takes back its own opening's claims and
  // held places. What Kumiko shares (keep rules and names) only the last
  // Kumiko widget in the shell takes back: a bar going while another stays
  // leaves it to the other. With Kumiko's Lua module, the last one says it's
  // leaving, and the module waits a moment and turns everything off only if
  // no Kumiko started since (a shell restart or a plugin reload then costs
  // nothing to undo and redo). Without it, they go off now, with their
  // records.
  Component.onDestruction: {
    try {
      var token = Live.leave()
      var lua = []
      if (job) lua = lua.concat(job.claims.filter(function(c) { return !c.off }).map(function(c) { return Policy.windowRule(c.name, c.cls, engine.job.ws, true, false) }))
      if (job && job.reserved) lua.push(Policy.releaseCall(job.ws))
      if (token && host.luaLayouts) lua.push(Policy.leavingCall(engine.leavingSeconds, token))
      else if (token && host.settingsRead) lua = lua.concat(keepLua(Patterns.keepRules(assign, patterns, guests), false), [Policy.nameRules({}, host.wantedNames)])
      var argv = Policy.hyprctl("eval", lua.filter(function(l) { return !!l }).join("; "))
      if (argv.length) Quickshell.execDetached(Policy.bounded(5, argv))
      if (token && !host.luaLayouts && host.settingsRead && instanceDir) Quickshell.execDetached(Policy.bounded(5, ["truncate", "-s", "0", instanceDir + "/kumiko-keep", instanceDir + "/kumiko-names"]))
      if (job && job.showing) Quickshell.execDetached(["omarchy-shell", "osd", "show",
        JSON.stringify({ icon: "\u{f0b2a}", message: host.translate("osdStopped").arg(job.name), duration: 2000 })])
    } catch (error) {
      console.warn("Kumiko patterns: teardown: " + error)
    }
  }

  // This run of Kumiko's mark in kumiko-alive (Live.js), written as each
  // widget starts, for the module's "did Kumiko start again?" after the last
  // one left.
  // Longer than a shell restart takes on a large bar (Omarchy's own restart
  // script waits "well past ten seconds" for plugins). KUMIKO_LEAVING_SECONDS
  // is a test seam.
  readonly property int leavingSeconds: Math.max(1, Math.min(30, Number(Quickshell.env("KUMIKO_LEAVING_SECONDS")) || 20))
  FileView { id: aliveFile; path: engine.instanceDir ? engine.instanceDir + "/kumiko-alive" : ""; printErrors: false }
  Component.onCompleted: {
    var token = Live.arrive()
    if (instanceDir) aliveFile.setText(token + "\n")
  }

  function diagnostics() {
    return { busy: busy, job: job ? { name: job.name, ws: job.ws, steps: job.steps.map(function(s) { return s.action }), claims: job.claims.map(function(c) { return c.name }) } : null,
      queue: queue, widgets: Live.count(), sweeping: claimSweep.running, rules: ruleNames, opened: opened, sessionStart: sessionStart, lastResult: lastResult, lastError: lastError }
  }
}
