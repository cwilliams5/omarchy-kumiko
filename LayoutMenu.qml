pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WorkspaceModel.js" as Policy

// The layout button's dropdown (U3, C1): every layout, the current one marked.
// Picking one sets it for the workspace in view, through Omarchy's own mode
// (bin/kumiko-layout), so Super+L, the bar, the dock and the next login agree.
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

  function toggle() { open ? close() : show() }
  function show() {
    var current = -1
    for (var i = 0; i < layouts.length; i++) if (layouts[i].mode === hostWidget.activeMode) current = i
    cursor = current
    open = true
  }
  function close() { open = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { menu.popoutSwitchClosing = false })
  }
  function move(step) {
    if (!layouts.length) return
    cursor = cursor < 0 ? 0 : (cursor + step + layouts.length) % layouts.length
  }
  function pick(index) {
    if (index < 0 || index >= layouts.length) return
    close()
    hostWidget.setLayout(layouts[index].mode)
  }

  KeyboardPanel {
    id: panel
    anchorItem: menu.anchorItem
    owner: menu
    bar: menu.hostWidget.bar
    open: menu.open
    focusTarget: panel.loadedContent
    contentWidth: Style.space(200)
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(480))

    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { menu.move(dy !== 0 ? dy : dx) }
      onActivateRequested: menu.pick(menu.cursor)
      onCloseRequested: menu.close()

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
          model: menu.layouts
          Button {
            required property var modelData
            required property int index
            width: column.width
            leftAlign: true
            iconText: modelData.glyph
            text: menu.hostWidget.translate(modelData.key)
            foreground: menu.hostWidget.bar ? menu.hostWidget.bar.foreground : Commons.Color.foreground
            fontFamily: menu.hostWidget.bar ? menu.hostWidget.bar.fontFamily : Style.font.family
            active: modelData.mode === menu.hostWidget.activeMode
            hasCursor: index === menu.cursor
            onClicked: menu.pick(index)
            onHovered: function(hovering) { if (hovering) menu.cursor = index }
          }
        }
      }
    }
  }
}
