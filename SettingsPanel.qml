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
  readonly property var rows: [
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
    { key: "iconClickFocusesWindow", type: "toggle", label: t("setIconClick") },
    { key: "", type: "file", label: t("openSettingsFile") }
  ]

  function show(anchor) {
    if (anchor) anchorItem = anchor
    cursor = -1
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
          Item {
            id: rowItem
            required property var modelData
            required property int index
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
        }
      }
    }
  }
}
