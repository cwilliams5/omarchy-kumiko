import QtQuick
import Quickshell
import Quickshell.Io
import "Settings.js" as Settings

// Kumiko's settings file, ~/.config/omarchy/kumiko.json: one per widget
// instance (one per bar), all on the same file. Adapted from Transom's
// reviewed settings block (its Service.qml, rule 19); the omarchy-plugin
// skill's settings.md has the reasons.
//
// - It lives outside the plugin folder (Omarchy reloads a plugin when its
//   folder changes) and outside shell.json (Omarchy deletes a widget's bar
//   entry when it's removed or disabled: the settings would be forgotten).
// - A file Kumiko can't fully read pauses saving (`settingsError`); keys it
//   doesn't know, and bad values, are kept as written.
// - The file is read again right before every save (`refreshFromDisk`), so a
//   change the watcher missed (a replaced symlink) is never saved over.
// - A failed save rolls back to what's on disk and says so (`saveError`).
// - A save is a list of edits on the file as it is (Settings.applyEdits): one
//   change each, nothing else rebuilt; a failed write re-points the view.
Item {
  id: store
  visible: false

  // Only one instance notifies (two monitors, two bars, one file).
  property bool notifier: false

  readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/kumiko.json"
  property var settings: Settings.defaults()
  // The file's object as read: unknown keys and bad values kept.
  property var raw: ({})
  // The file's text as last read or saved.
  property string diskText: ""
  property bool fileExists: false
  // A good file has been read this session.
  property bool readGood: false
  // The first read has finished (the file read, or found missing): until
  // then the defaults in memory aren't the user's.
  property bool firstRead: false
  property string settingsError: ""
  property string saveError: ""
  // What the reader refused: kept in the file, shown in the panel; each said
  // once in the journal.
  property var warnings: []
  readonly property var logged: ({})
  readonly property string problem: settingsError !== "" ? settingsError : saveError

  function apply(text) {
    var read = Settings.read(text)
    store.diskText = text
    for (var i = 0; i < read.warnings.length; i++) {
      if (store.logged[read.warnings[i]]) continue
      store.logged[read.warnings[i]] = true
      console.warn("Kumiko: " + store.path + ": " + read.warnings[i])
    }
    if (read.problems.length > 0) {
      store.settingsError = read.problems.join("; ")
      // Nothing good read yet: the defaults. Otherwise the last good ones stay.
      if (!store.readGood) store.settings = Settings.defaults()
      return
    }
    store.settingsError = ""
    store.readGood = true
    store.raw = read.raw
    store.settings = read.settings
    store.warnings = read.warnings
  }

  // Reads the file again before a save; anything new is applied first.
  // While Kumiko's own write is still landing, the file on disk is the one
  // from before it: reading it then would take it for someone else's edit and
  // save over the write (two saves in a row lost the first: a pattern saved,
  // then assigned). So the re-read waits for no write of ours to be pending.
  property int writesPending: 0
  // In case a write's signal never comes: never stop re-reading for long.
  Timer { id: pendingReset; interval: 2000; onTriggered: store.writesPending = 0 }
  function refreshFromDisk() {
    if (store.writesPending > 0) return
    diskCheck.path = store.path
    diskCheck.reload()
    var text = diskCheck.text()
    // Found on disk: it exists, even if the first load hasn't landed yet (a
    // save then must build on it, never on nothing).
    if (text !== "") store.fileExists = true
    if (text !== "" && text !== store.diskText) {
      console.log("Kumiko: " + store.path + " changed on disk unseen; read it again before saving")
      store.apply(text)
      store.reattach()
    }
  }

  // Points the watching FileView at the path afresh after a change it missed
  // (it was watching a replaced symlink's old target).
  property bool reattaching: false
  function reattach() {
    store.reattaching = true
    userFile.path = ""
    userFile.path = Qt.binding(function() { return store.path })
    store.reattaching = false
  }

  // Applies `changes` and saves: a list of edits (Settings.applyEdits), a
  // `{ key: value }` change (undefined removes), or a function from the
  // settings and the file's object as read to either, for a change that
  // depends on them: it's called after the file is read again, so it builds
  // on what's really there. False, and nothing saved, while the file has a
  // problem or for a change it can't take.
  function save(changes) {
    store.refreshFromDisk()
    if (store.settingsError !== "") {
      console.warn("Kumiko: not saved: " + store.path + ": " + store.settingsError)
      return false
    }
    if (typeof changes === "function") changes = changes(store.settings, store.fileExists ? store.raw : {})
    var edits = Array.isArray(changes) ? changes : Settings.editsFromChanges(changes || {})
    var next = Settings.applyEdits(store.fileExists ? store.raw : {}, edits)
    if (next === null) {
      console.warn("Kumiko: not saved: a change Kumiko can't take: " + JSON.stringify(changes))
      return false
    }
    var text = Settings.serialize(next)
    store.apply(text)
    store.fileExists = true
    store.writesPending++
    pendingReset.restart()
    userFile.setText(text)
    return true
  }

  property bool missingConfirmed: false
  Timer {
    id: missingCheck
    interval: 1000
    onTriggered: {
      diskCheck.path = store.path
      diskCheck.reload()
      var text = diskCheck.text()
      if (text !== "") { store.apply(text); store.reattach(); return }
      store.missingConfirmed = true
      userFile.reload()
    }
  }

  // blockAllReads: text() waits for the read (blockLoading alone doesn't make
  // reload() wait).
  FileView {
    id: diskCheck
    blockAllReads: true
    printErrors: false
  }

  FileView {
    id: userFile
    path: store.path
    blockLoading: true
    watchChanges: true
    printErrors: false
    onLoaded: {
      store.fileExists = true
      store.apply(text())
      store.firstRead = true
    }
    onLoadFailed: function(error) {
      if (store.reattaching) return
      // Only a missing file means "no settings yet". One that's there but
      // can't be read is a problem: nothing is saved over it.
      store.firstRead = true
      if (error !== FileViewError.FileNotFound) {
        store.fileExists = true
        store.diskText = ""
        store.settingsError = "it couldn't be read (" + FileViewError.toString(error) + ")"
        if (!store.readGood) store.settings = Settings.defaults()
        return
      }
      // Gone mid-session: maybe an editor saving by rename. Looked at again
      // in a moment before anything resets.
      if (store.readGood && !store.missingConfirmed) { missingCheck.restart(); return }
      store.missingConfirmed = false
      store.fileExists = false
      store.diskText = ""
      store.settingsError = ""
      store.warnings = []
      store.raw = ({})
      store.settings = Settings.defaults()
    }
    onFileChanged: reload()
    onSaved: { store.writesPending = Math.max(0, store.writesPending - 1); store.saveError = "" }
    onSaveFailed: function(error) {
      store.writesPending = Math.max(0, store.writesPending - 1)
      // The view now holds the text that didn't land: pointed at the file
      // afresh, so the same change tried again is written, not skipped.
      Qt.callLater(store.reattach)
      // Back to what's on disk (memory had moved on), then say so.
      diskCheck.path = store.path
      diskCheck.reload()
      var disk = diskCheck.text()
      if (disk !== "") store.apply(disk)
      else { store.fileExists = false; store.raw = ({}); store.settings = Settings.defaults(); store.diskText = "" }
      store.saveError = "it couldn't be saved (is it, or its folder, read-only?)"
    }
  }

  // A problem is notified once it has lasted half a second (an editor saving
  // in place empties the file for a moment), and a later one again once the
  // first has cleared.
  property string notifiedProblem: ""
  onProblemChanged: {
    if (store.problem === "") {
      store.notifiedProblem = ""
      problemNotice.stop()
    } else {
      problemNotice.restart()
    }
  }
  Timer {
    id: problemNotice
    interval: 500
    onTriggered: {
      var problem = store.problem
      if (problem === "" || problem === store.notifiedProblem) return
      store.notifiedProblem = problem
      console.warn("Kumiko: " + store.path + ": " + problem)
      if (!store.notifier) return
      var effect = store.settingsError !== "" ? "Kumiko won't save changes until it's fixed." : "Kumiko's changes can't be saved."
      notify.command = ["notify-send", "-a", "Kumiko", "Kumiko's settings file has a problem",
        store.path + ": " + problem + ". " + effect]
      notify.running = true
    }
  }
  Process { id: notify }
}
