import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "ApplicationIdentity.js" as Identity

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
  function resolveWindow(window) {
    return Identity.resolve(identity(window), entries, processApplications, defaultTerminalId)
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
    processQuery.command = ["timeout", "3", "find"].concat(unresolvedPids.map(function(pid) { return "/proc/" + pid + "/exe" }))
      .concat(["-maxdepth", "0", "-printf", "%p\t%l\n"])
    processQuery.running = true
  }
  Component.onCompleted: Qt.callLater(queryProcesses)
  onProcessRequestChanged: Qt.callLater(queryProcesses)

  Process {
    command: ["timeout", "3", "xdg-terminal-exec", "--print-id"]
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
