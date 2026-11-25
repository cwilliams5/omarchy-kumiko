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
  // U7: the layout's icon, its name, or both (layoutButtonShows). Text sits
  // in a label (the icon too, then), so the button takes its width.
  readonly property string shows: hostWidget.vertical ? "icon" : hostWidget.layoutButtonShows
  text: shows === "icon" ? hostWidget.layoutGlyph
    : shows === "text" ? hostWidget.layoutName
    : hostWidget.layoutGlyph + "  " + hostWidget.layoutName
  keepSpace: true
  horizontalMargin: shows === "icon" ? 6 : hostWidget.chipPadding + 2
  verticalPadding: 6
  fixedWidth: hostWidget.vertical ? hostWidget.barSize : shows === "icon" ? Style.space(20) : -1
  fixedHeight: hostWidget.barSize
  opacity: hostWidget.activeSpecial || hostWidget.activeWorkspaceId <= 0 ? 0.4 : 1
  tooltipText: hostWidget.layoutTooltip
  onPressed: function(pressed) { hostWidget.layoutButtonPressed(pressed, button) }
}
