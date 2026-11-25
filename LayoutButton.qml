import QtQuick
import qs.Commons
import qs.Ui

// The layout button: the workspace in view's layout as a glyph. Kumiko has
// two, left and right of the workspaces, and shows one (layoutButtonSide, U2).
// Left-click: the layout menu (or a cycle); right-click: Kumiko's settings.
WidgetButton {
  id: button
  required property var hostWidget
  bar: hostWidget.bar
  text: hostWidget.layoutGlyph
  keepSpace: true
  horizontalMargin: 6
  verticalPadding: 6
  fixedWidth: hostWidget.vertical ? hostWidget.barSize : Style.space(20)
  fixedHeight: hostWidget.barSize
  opacity: hostWidget.activeSpecial || hostWidget.activeWorkspaceId <= 0 ? 0.4 : 1
  tooltipText: hostWidget.layoutTooltip
  onPressed: function(pressed) { hostWidget.layoutButtonPressed(pressed, button) }
}
