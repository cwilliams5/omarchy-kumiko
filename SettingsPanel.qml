pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Settings.js" as SettingsModel

// Kumiko's settings (U8): right-click anywhere on Kumiko. Every row saves to
// ~/.config/omarchy/kumiko.json through the widget's SettingsStore, never to
// the bar entry. Built from Omarchy's own kit (KeyboardPanel, ButtonGroup,
// ToggleSwitch, NumberField, Button), like the layout menu.
//
// Keys: up/down (j/k) move between rows; left/right (h/l) change the row's
// value; Enter flips a switch, steps a choice, or opens the file; Esc closes.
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

  // The rows, in SPEC's order. `options` for choices; `from`/`to` for numbers.
  // Then the Names section (B3): this monitor's workspaces 1..N, by number.
  readonly property var rows: baseRows.concat(nameRows).concat([{ key: "", type: "file", label: t("openSettingsFile") }])
  readonly property var nameRows: {
    var out = [], count = Math.max(5, Number(settings.slots) || 0)
    for (var n = 1; n <= count; n++) {
      var id = hostWidget.block * 10 + n
      out.push({ key: "name:" + id, type: "name", id: id, slot: n, first: n === 1,
        label: t("nameRow").arg(n === 10 ? 0 : n) })
    }
    return out
  }
  readonly property var baseRows: [
    { key: "displayMode", type: "choice", label: t("setDisplayMode"),
      options: [{ value: "icons", label: t("optIcons") }, { value: "text", label: t("optNames") },
                { value: "original", label: t("optColour") }, { value: "none", label: t("optNothing") }] },
    { key: "layoutButtonSide", type: "choice", label: t("setLayoutButtonSide"),
      options: [{ value: "left", label: t("optLeft") }, { value: "right", label: t("optRight") }] },
    { key: "layoutClick", type: "choice", label: t("setLayoutClick"),
      options: [{ value: "menu", label: t("optMenu") }, { value: "cycle", label: t("optCycle") }] },
    { key: "slots", type: "number", label: t("setSlots"), from: 0, to: 10 },
    { key: "showSpecialWorkspaces", type: "toggle", label: t("setShowSpecial") },
    { key: "iconSize", type: "number", label: t("setIconSize"), from: 10, to: 32 },
    { key: "iconSpacing", type: "number", label: t("setIconSpacing"), from: 0, to: 24 },
    { key: "iconClickFocusesWindow", type: "toggle", label: t("setIconClick") }
  ]

  // --- Renaming (B3): Enter (or a click) on a name row edits it in place;
  // Return or leaving the field keeps it, Escape doesn't (as Omarchy's
  // world-clock rows do). An empty name takes the workspace back to its
  // number. A refused name says why and stays open.
  property int editingId: 0
  property string nameError: ""
  function nameOf(id) {
    var names = settings.names || {}
    return Object.prototype.hasOwnProperty.call(names, String(id)) ? names[String(id)] : ""
  }
  function startEdit(id) { nameError = ""; editingId = id }
  function cancelEdit() { editingId = 0; nameError = ""; refocus() }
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
  function refocus() { Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() }) }

  function show(anchor) {
    if (anchor) anchorItem = anchor
    cursor = -1
    editingId = 0
    nameError = ""
    open = true
  }
  function toggle(anchor) { open ? close() : show(anchor) }
  function close() { open = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { panelOwner.popoutSwitchClosing = false })
  }

  function save(key, value) { return hostWidget.saveSetting(key, value) }

  // Up/down between rows, wrapping.
  function moveCursor(step) {
    cursor = cursor < 0 ? 0 : (cursor + step + rows.length) % rows.length
  }
  // Left/right on the row under the cursor.
  function adjust(step) {
    var row = rows[cursor]
    if (!row) return
    var value = settings[row.key]
    if (row.type === "toggle") save(row.key, !value)
    else if (row.type === "number") save(row.key, Math.max(row.from, Math.min(row.to, value + step)))
    else if (row.type === "choice") {
      var values = row.options.map(function(o) { return o.value })
      var index = values.indexOf(value)
      save(row.key, values[(index + step + values.length) % values.length])
    }
  }
  function activate() {
    var row = rows[cursor]
    if (!row) return
    if (row.type === "file") hostWidget.openSettingsFile()
    else if (row.type === "name") startEdit(row.id)
    else adjust(1)
  }

  KeyboardPanel {
    id: panel
    anchorItem: panelOwner.anchorItem || panelOwner.hostWidget
    owner: panelOwner
    bar: panelOwner.bar
    open: panelOwner.open
    focusTarget: panel.loadedContent
    contentWidth: Style.space(380)
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(640))

    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (dy !== 0) panelOwner.moveCursor(dy)
        else if (dx !== 0) panelOwner.adjust(dx)
      }
      onActivateRequested: panelOwner.activate()
      onCloseRequested: panelOwner.close()

      Column {
        id: column
        width: parent.width
        spacing: Style.space(6)

        PanelSectionHeader {
          width: parent.width
          text: "Kumiko"
          foreground: panelOwner.foreground
          fontFamily: panelOwner.fontFamily
        }

        // A file Kumiko can't read, or couldn't save: said here as well as in
        // a notification, for as long as it lasts.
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
          model: panelOwner.rows
          Column {
            id: rowBox
            required property var modelData
            required property int index
            width: column.width
            spacing: Style.space(4)
            PanelSectionHeader {
              visible: rowBox.modelData.type === "name" && rowBox.modelData.first === true
              width: parent.width
              text: panelOwner.t("namesHeader")
              foreground: panelOwner.foreground
              fontFamily: panelOwner.fontFamily
            }
          Item {
            id: rowItem
            readonly property var modelData: rowBox.modelData
            readonly property int index: rowBox.index
            readonly property bool cursored: index === panelOwner.cursor
            width: column.width
            height: Math.max(Style.spacing.controlHeight, label.implicitHeight)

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

            readonly property bool editing: rowItem.modelData.type === "name" && panelOwner.editingId === rowItem.modelData.id

            Text {
              id: label
              visible: rowItem.modelData.type !== "file"
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width * 0.42
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              text: rowItem.modelData.label
              color: panelOwner.foreground
              font.family: panelOwner.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            ButtonGroup {
              visible: rowItem.modelData.type === "choice"
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              options: rowItem.modelData.options || []
              value: String(panelOwner.settings[rowItem.modelData.key])
              foreground: panelOwner.foreground
              fontFamily: panelOwner.fontFamily
              fontSize: Style.font.bodySmall
              focusable: false
              cursorIndex: rowItem.cursored ? (rowItem.modelData.options || []).map(function(o) { return o.value }).indexOf(value) : -1
              onChanged: function(picked) { panelOwner.save(rowItem.modelData.key, picked) }
            }

            ToggleSwitch {
              visible: rowItem.modelData.type === "toggle"
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              checked: panelOwner.settings[rowItem.modelData.key] === true
              hasCursor: rowItem.cursored
              foreground: panelOwner.foreground
              onToggled: panelOwner.save(rowItem.modelData.key, !checked)
            }

            NumberField {
              id: number
              visible: rowItem.modelData.type === "number"
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              from: rowItem.modelData.from || 0
              to: rowItem.modelData.to || 0
              value: Number(panelOwner.settings[rowItem.modelData.key]) || 0
              hasCursor: rowItem.cursored
              foreground: panelOwner.foreground
              fontFamily: panelOwner.fontFamily
              // A wheel or held arrow fires many steps: save once it settles.
              property int pending: 0
              onModified: function(v) { pending = v; settle.restart() }
              Timer { id: settle; interval: 350; onTriggered: panelOwner.save(rowItem.modelData.key, number.pending) }
            }

            // A name row: the name (or a dash), or the field while editing.
            Text {
              visible: rowItem.modelData.type === "name" && !rowItem.editing
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width * 0.55
              horizontalAlignment: Text.AlignRight
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: rowItem.modelData.type === "name" ? (panelOwner.nameOf(rowItem.modelData.id) || "\u2014") : ""
              color: panelOwner.foreground
              opacity: panelOwner.nameOf(rowItem.modelData.id) ? 1 : 0.5
              font.family: panelOwner.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            MouseArea {
              visible: rowItem.modelData.type === "name" && !rowItem.editing
              anchors.fill: parent
              onClicked: panelOwner.startEdit(rowItem.modelData.id)
            }
            TextField {
              id: nameField
              visible: rowItem.editing
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width * 0.55
              verticalPadding: Style.space(3)
              font.pixelSize: Style.font.bodySmall
              font.family: panelOwner.fontFamily
              foreground: panelOwner.foreground
              maximumLength: 32
              placeholderText: String(rowItem.modelData.slot === 10 ? 0 : rowItem.modelData.slot)
              onVisibleChanged: if (visible) {
                text = panelOwner.nameOf(rowItem.modelData.id)
                cursorPosition = text.length
                Qt.callLater(function() { if (nameField.visible) nameField.forceActiveFocus() })
              }
              onAccepted: panelOwner.finishEdit(rowItem.modelData.id, text)
              onEditingFinished: if (rowItem.editing && !activeFocus) panelOwner.finishEdit(rowItem.modelData.id, text)
              Keys.onEscapePressed: panelOwner.cancelEdit()
            }

            Button {
              visible: rowItem.modelData.type === "file"
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              text: rowItem.modelData.label
              foreground: panelOwner.foreground
              fontFamily: panelOwner.fontFamily
              fontSize: Style.font.bodySmall
              bordered: true
              hasCursor: rowItem.cursored
              onClicked: panelOwner.hostWidget.openSettingsFile()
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
  }
}
