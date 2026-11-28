import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "ApplicationIdentity.js" as Identity
import "WorkspaceModel.js" as Policy

Item {
  id: root
  visible: false

  readonly property var entries: DesktopEntries.applications.values.map(function(entry) {
    return {
      id: entry.id, name: entry.name, icon: entry.icon,
      startupClass: entry.startupClass, command: Array.from(entry.command),
      execString: entry.execString, workingDirectory: entry.workingDirectory || ""
    }
  })
  readonly property var windows: Hyprland.toplevels.values.map(function(window) {
    return root.identity(window)
  })
  // PIDs of the windows no desktop entry matched by id. Only these are looked
  // up by executable, and only when the set changes (usually it's empty).
  readonly property var unresolvedPids: {
    var pids = []
    for (var i = 0; i < windows.length; i++) {
      var w = windows[i]
      if (w.pid > 0 && pids.indexOf(w.pid) === -1
          && Identity.resolve(w, entries, ({}), defaultTerminalId).source === "unresolved") pids.push(w.pid)
    }
    return pids.sort(function(a, b) { return a - b })
  }
  readonly property string processRequest: unresolvedPids.join(" ")
  property var processApplications: ({})
  property string processError: ""
  property string defaultTerminalId: ""
  property string terminalError: ""
  property bool queryPending: false

  function identity(window) {
    var ipc = window.lastIpcObject || {}
    return {
      address: window.address, pid: ipc.pid || 0,
      appId: window.wayland ? window.wayland.appId : "",
      className: ipc.class || "", initialClass: ipc.initialClass || ""
    }
  }
  // One lookup per window identity, not one per binding on every
  // change. `resolved` is replaced (so bindings ask again) only from signal
  // handlers, when the apps, the process matches or the terminal change;
  // a lookup only adds to the object and counts in a plain one, never writing
  // a property while a binding runs (that would be a binding loop).
  property var resolved: ({})
  readonly property var resolvedCount: ({ n: 0 })
  onEntriesChanged: forget()
  onProcessApplicationsChanged: forget()
  onDefaultTerminalIdChanged: forget()
  function forget() { resolvedCount.n = 0; resolved = ({}) }
  function resolveWindow(window) {
    var id = identity(window)
    var key = [id.address, id.pid, id.appId, id.className, id.initialClass].join("\u0001")
    var cache = resolved
    if (Object.prototype.hasOwnProperty.call(cache, key)) return cache[key]
    var out = Identity.resolve(id, entries, processApplications, defaultTerminalId)
    if (resolvedCount.n >= 1024) {
      for (var old in cache) delete cache[old]
      resolvedCount.n = 0
    }
    cache[key] = out
    resolvedCount.n++
    return out
  }
  function diagnostics() {
    return {
      processError: processError,
      terminalError: terminalError,
      defaultTerminalId: defaultTerminalId,
      queryRunning: processQuery.running,
      windows: windows.map(function(window) {
        return {window: window, application: Identity.resolve(window, root.entries, root.processApplications, root.defaultTerminalId)}
      })
    }
  }
  function queryProcesses() {
    if (processQuery.running) {
      queryPending = true
      return
    }
    queryPending = false
    processError = ""
    processQuery.request = processRequest
    if (!unresolvedPids.length) {
      processApplications = ({})
      return
    }
    processQuery.command = Policy.bounded(3, ["find"].concat(unresolvedPids.map(function(pid) { return "/proc/" + pid + "/exe" }))
      .concat(["-maxdepth", "0", "-printf", "%p\t%l\n"]))
    processQuery.running = true
  }
  Component.onCompleted: Qt.callLater(queryProcesses)
  onProcessRequestChanged: Qt.callLater(queryProcesses)

  Process {
    command: Policy.bounded(3, ["xdg-terminal-exec", "--print-id"])
    running: true
    stdout: StdioCollector {
      onStreamFinished: root.defaultTerminalId = text.trim().split(":")[0]
    }
    stderr: StdioCollector {
      onStreamFinished: if (text.trim()) {
        root.terminalError = text.trim()
        console.warn("Kumiko", "Default terminal discovery:", root.terminalError)
      }
    }
    onExited: function(code) {
      if (code !== 0) {
        root.defaultTerminalId = ""
        root.terminalError = "Default terminal discovery exited with code " + code
        console.warn("Kumiko", root.terminalError)
      }
    }
  }

  Process {
    id: processQuery
    property string request: ""
    // A process that ended or isn't ours to read prints an error and is left
    // out; find then exits 1, which is expected. Only stdout counts.
    stdout: StdioCollector {
      onStreamFinished: {
        // Never publish results for a superseded set of windows.
        if (processQuery.request !== root.processRequest) return
        root.processApplications = Identity.processMatches(root.entries, Identity.parseExecutables(text))
      }
    }
    onExited: function(code) {
      if (code === 124) {
        root.processError = "Process lookup timed out"
        console.warn("Kumiko", root.processError)
      }
      if (root.queryPending) Qt.callLater(root.queryProcesses)
    }
  }
}
