pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WorkspaceModel.js" as Policy

// The layout button's dropdown (U3, C1): every layout, the current one marked.
// Picking one sets it for the workspace in view, through Omarchy's own mode
// (bin/kumiko-layout), so Super+L, the bar, the dock and the next login agree.
// Below them, patterns (E6): open one here, or save this workspace as one
// (the row turns into a name field).
//
// Built on Omarchy's KeyboardPanel (a layer-shell popup with its outside-click
// dismissal and keyboard focus) and Button rows, so it looks and moves like
// Omarchy's own panels. This item is the popup's owner for the bar's popup
// coordinator, which needs close() and closeForPopoutSwitch().
Item {
  id: menu
  visible: false
  required property var hostWidget
  required property Item anchorItem

  property bool open: false
  property bool popoutSwitchClosing: false
  property int cursor: -1
  readonly property var layouts: Policy.layoutChoices(hostWidget.luaLayouts)
  // Every row the cursor moves over: the layouts, then the patterns.
  readonly property var items: layouts.map(function(l) { return { type: "layout", mode: l.mode, glyph: l.glyph, key: l.key } })
    .concat(hostWidget.menuPatternNames.map(function(n) { return { type: "open", name: n } }))
    .concat([{ type: "save" }])
  property bool naming: false
  property string nameError: ""
  // While the name field has focus, keys go to it, not to the cursor.
  property bool fieldFocused: false

  function toggle() { open ? close() : show() }
  function show() {
    var current = -1
    for (var i = 0; i < layouts.length; i++) if (layouts[i].mode === hostWidget.activeMode) current = i
    cursor = current
    naming = false
    nameError = ""
    open = true
  }
  function close() { open = false; naming = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { menu.popoutSwitchClosing = false })
  }
  function move(step) {
    if (!items.length || naming) return
    cursor = cursor < 0 ? 0 : (cursor + step + items.length) % items.length
  }
  function pick(index) {
    var item = items[index]
    if (!item) return
    if (item.type === "save") { nameError = ""; naming = true; return }
    close()
    if (item.type === "layout") hostWidget.setLayout(item.mode)
    else if (item.type === "open") hostWidget.openPattern(item.name)
  }
  // Save the workspace in view under `name`: false (and why) if it can't.
  function saveAs(name) {
    var problem = hostWidget.savePattern(name)
    if (problem) { nameError = problem; return false }
    close()
    return true
  }

  KeyboardPanel {
    id: panel
    anchorItem: menu.anchorItem
    owner: menu
    bar: menu.hostWidget.bar
    open: menu.open
    focusTarget: panel.loadedContent
    contentWidth: Style.space(240)
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(480))

    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      blocked: menu.fieldFocused
      onMoveRequested: function(dx, dy) { menu.move(dy !== 0 ? dy : dx) }
      onActivateRequested: menu.pick(menu.cursor)
      onCloseRequested: menu.close()

      // Scrolls once the patterns outgrow the card; the cursor's row stays
      // in view.
      Flickable {
        id: scroller
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        function keepCursorInView() {
          var item = menu.cursor >= 0 ? entries.itemAt(menu.cursor) : null
          if (!item) return
          if (item.y < contentY) contentY = item.y
          else if (item.y + item.height > contentY + height)
            contentY = Math.min(item.y + item.height - height, Math.max(0, column.implicitHeight - height))
        }
        Connections { target: menu; function onCursorChanged() { Qt.callLater(scroller.keepCursorInView) } }
      Column {
        id: column
        width: parent.width
        spacing: Style.space(4)

        PanelSectionHeader {
          width: parent.width
          text: menu.hostWidget.translate("layoutMenuTitle").arg(menu.hostWidget.activeWorkspaceLabel)
          foreground: menu.hostWidget.bar ? menu.hostWidget.bar.foreground : Commons.Color.foreground
          fontFamily: menu.hostWidget.bar ? menu.hostWidget.bar.fontFamily : Style.font.family
        }

        Repeater {
          id: entries
          model: menu.items
          Column {
            id: entry
            required property var modelData
            required property int index
            width: column.width
            spacing: Style.space(4)
            readonly property color fg: menu.hostWidget.bar ? menu.hostWidget.bar.foreground : Commons.Color.foreground
            readonly property string font: menu.hostWidget.bar ? menu.hostWidget.bar.fontFamily : Style.font.family
            PanelSectionHeader {
              visible: entry.modelData.type !== "layout" && (entry.index === 0 || menu.items[entry.index - 1].type === "layout")
              width: parent.width
              text: menu.hostWidget.translate("patternsHeader")
              foreground: entry.fg
              fontFamily: entry.font
            }
            Button {
              visible: !(entry.modelData.type === "save" && menu.naming)
              width: parent.width
              leftAlign: true
              iconText: entry.modelData.type === "layout" ? entry.modelData.glyph : entry.modelData.type === "open" ? "\u{f0b2a}" : "\u{f0193}"
              text: entry.modelData.type === "layout" ? menu.hostWidget.translate(entry.modelData.key)
                : entry.modelData.type === "open" ? menu.hostWidget.translate("patternOpenHere").arg(entry.modelData.name)
                : menu.hostWidget.translate("patternSave")
              foreground: entry.fg
              fontFamily: entry.font
              active: entry.modelData.type === "layout" && entry.modelData.mode === menu.hostWidget.activeMode
              hasCursor: entry.index === menu.cursor
              onClicked: menu.pick(entry.index)
              onHovered: function(hovering) { if (hovering && !menu.naming) menu.cursor = entry.index }
            }
            NameField {
              id: nameField
              visible: entry.modelData.type === "save" && menu.naming
              width: parent.width
              verticalPadding: Style.space(3)
              fontSize: Style.font.bodySmall
              fontFamily: entry.font
              foreground: entry.fg
              maximumLength: 32
              placeholderText: menu.hostWidget.translate("patternNamePlaceholder")
              onVisibleChanged: if (visible) { text = ""; Qt.callLater(function() { if (nameField.visible) nameField.forceActiveFocus() }) }
              onActiveFocusChanged: menu.fieldFocused = activeFocus
              onAccepted: menu.saveAs(text)
              onEscaped: { menu.naming = false; menu.nameError = "" }
            }
            Text {
              visible: entry.modelData.type === "save" && menu.naming && menu.nameError !== ""
              width: parent.width
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              text: menu.nameError
              color: Commons.Color.urgent
              font.family: entry.font
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
      }
    }
  }
}
