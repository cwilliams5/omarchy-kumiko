pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "WorkspaceModel.js" as Policy

WidgetButton {
  id: chip
  required property var hostWidget
  required property var group
  property bool shown: false
  readonly property real indicatorOpacity: shown ? 1 : 0.5
  readonly property real naturalContentWidth: content.implicitWidth
  readonly property real naturalContentHeight: content.implicitHeight
  // The windows to show, in order, as { window, minimized } (U7: which ones
  // and their order come from the settings, WorkspaceModel.js shownWindows).
  readonly property var entries: hostWidget.noIconsMode ? []
    : group.minimized ? (group.windows || []).map(function(w) { return { window: w, minimized: true } })
    : hostWidget.chipEntries(group, shown)
  readonly property bool marksShown: entries.length > 0
  readonly property bool overlay: Policy.kind(group.name) === "overlay"
  // chipShows "windows" hides the name, unless there are none to show; a
  // special workspace's glyph goes with specialWorkspaces "icons" the same way.
  readonly property bool nameShown: !group.minimized
    && ((overlay ? hostWidget.specialWorkspaces === "both" : hostWidget.chipShows !== "windows") || !marksShown)
  readonly property string workspaceGlyph: nameShown ? hostWidget.workspaceIcon(group) : ""
  readonly property bool hovered: tooltipHovered
  bar: hostWidget.bar
  text: nameShown ? hostWidget.workspaceLabel(group) : ""
  hasVisualContent: true
  labelVisible: false
  tooltipText: hostWidget.tooltips ? hostWidget.workspaceTooltip(group) : ""
  foreground: bar ? bar.barForeground : Commons.Color.foreground
  horizontalMargin: hostWidget.chipPadding
  verticalPadding: 6
  fixedWidth: hostWidget.vertical ? hostWidget.barSize
    : Math.max(Style.space(14), content.implicitWidth + scaledHorizontalMargin * 2)
  fixedHeight: hostWidget.vertical ? Math.max(hostWidget.barSize, content.implicitHeight + scaledVerticalPadding * 2) : hostWidget.barSize
  // Omarchy's bar lays its own press handler over every widget (to drag
  // widgets around) and only tells this button that it was pressed, never
  // where: a handler inside an icon never sees the click. So each icon notes
  // when the pointer is over it (hover still reaches it), and a press acts on
  // that icon: U6 (iconClickFocusesWindow) focuses its window; a minimized
  // window's icon on its home workspace (iconsShown "all") brings it back.
  property string pointerIcon: ""
  function iconUnderPointer() {
    for (var i = 0; i < windowRepeater.count; i++) {
      var item = windowRepeater.itemAt(i)
      if (item && item.window && pointerIcon !== "" && String(item.window.address) === pointerIcon) return item
    }
    return null
  }
  onWheelMoved: function(delta) { hostWidget.scrollWorkspaces(delta) }
  onPressed: function(button) {
    if (button === Qt.RightButton) { hostWidget.openSettings(chip); return }
    if (button !== Qt.LeftButton) return
    if (group.minimized && windows.length) { hostWidget.restoreWindow(windows[0]); return }
    var icon = iconUnderPointer()
    if (icon && icon.minimized) hostWidget.restoreWindowTo(icon.window, group.id)
    else if (icon && hostWidget.iconClickFocusesWindow) hostWidget.focusWindow(icon.window)
    else hostWidget.selectWorkspace(group)
  }
  readonly property var windows: group.windows || []

  // U7: the workspace in view, highlighted (a pill, fill or outline in the
  // theme's accent), and a faint fill under the pointer on the others.
  readonly property string activeStyle: hostWidget.activeStyle
  readonly property color accent: Commons.Color.accent
  Rectangle {
    id: highlight
    z: -1
    readonly property real inset: Style.space(4)
    anchors.fill: parent
    anchors.topMargin: chip.vertical ? 0 : inset
    anchors.bottomMargin: chip.vertical ? 0 : inset
    // P12: the highlight reaches into the gap beside the workspace (drawn
    // under its neighbours, so it never covers their names).
    anchors.leftMargin: chip.vertical ? inset : -chip.hostWidget.pillPadding
    anchors.rightMargin: chip.vertical ? inset : -chip.hostWidget.pillPadding
    readonly property bool active: chip.shown && !chip.group.minimized && chip.activeStyle !== "bold"
    readonly property bool hover: !chip.shown && chip.hovered && chip.hostWidget.hoverHighlight
    visible: active || hover
    radius: chip.activeStyle === "pill" ? Math.min(width, height) * 0.35 : Math.max(Style.cornerRadius, Style.space(3))
    color: hover ? Qt.rgba(chip.foreground.r, chip.foreground.g, chip.foreground.b, 0.1)
      : chip.activeStyle === "outline" ? "transparent"
      : Qt.rgba(chip.accent.r, chip.accent.g, chip.accent.b, 0.22)
    border.width: active && (chip.activeStyle === "pill" || chip.activeStyle === "outline") ? Math.max(1, Style.space(1.5)) : 0
    border.color: chip.accent
  }

  function windowLabels() {
    var labels = []
    for (var i = 0; i < windowRepeater.count; i++) {
      var item = windowRepeater.itemAt(i)
      if (item && item.window) labels.push({address: item.window.address, text: item.application.name, source: item.application.source, look: item.look, dimmed: item.dimmed, minimized: item.minimized})
    }
    return labels
  }

  function geometry() {
    return {workspace: group.name, shown: shown, width: width, height: height,
      indicatorWidth: indicator.width, windowsX: windowContent.x, nameShown: nameShown,
      contentWidth: content.implicitWidth, layoutGlyph: workspaceGlyph, label: text,
      highlight: highlight.visible ? (highlight.active ? activeStyle : "hover") : "none",
      highlightWidth: highlight.width,
      tooltip: tooltipText !== "",
      icons: entries.map(function(e) { return e.window ? String(e.window.address) : "" })}
  }

  GridLayout {
    id: content
    anchors.centerIn: parent
    columns: chip.hostWidget.vertical || chip.text === "" ? 1 : 2
    columnSpacing: Style.space(chip.hostWidget.labelGap)
    rowSpacing: Style.space(4)

    Item {
      id: indicator
      visible: chip.text !== "" || chip.workspaceGlyph !== ""
      implicitWidth: chip.workspaceGlyph !== "" ? Style.bar.iconCanvas
        : Math.min(indicatorText.implicitWidth, Style.space(chip.hostWidget.vertical ? 32 : 90))
      implicitHeight: Math.max(indicatorText.implicitHeight, Style.bar.iconCanvas)
      Layout.minimumWidth: implicitWidth
      Layout.preferredWidth: implicitWidth
      Layout.maximumWidth: implicitWidth
      Layout.alignment: Qt.AlignCenter

      Text {
        id: indicatorText
        anchors.fill: parent
        visible: chip.text !== "" && chip.workspaceGlyph === ""
        text: chip.text
        textFormat: Text.PlainText
        color: chip.foreground
        opacity: chip.indicatorOpacity
        font.family: chip.fontFamily
        font.pixelSize: chip.fontSize
        font.bold: chip.shown
        renderType: Text.NativeRendering
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }

      Item {
        visible: chip.workspaceGlyph !== ""
        anchors.fill: parent
        opacity: chip.indicatorOpacity
        OpticalGlyph {
          width: Style.bar.iconCanvas
          height: Style.bar.iconCanvas
          anchors.centerIn: parent
          text: chip.workspaceGlyph
          fontFamily: chip.fontFamily
          fontSize: chip.fontSize
          paintedSize: Style.bar.iconSize
          color: chip.foreground
        }
      }
    }

    GridLayout {
      id: windowContent
      visible: chip.marksShown
      columns: chip.hostWidget.vertical ? 1 : Math.max(1, chip.entries.length)
      columnSpacing: chip.hostWidget.iconSpacing
      rowSpacing: Style.space(chip.hostWidget.textMode ? 3 : 5)
      Layout.alignment: Qt.AlignCenter
      Repeater {
        id: windowRepeater
        // Keyed by window address (a Quickshell ScriptModel): a window
        // coming or going adds or removes its own icon only, and a change of
        // focus or order updates the icons in place.
        model: ScriptModel { values: chip.entries; objectProp: "address" }
        Item {
          id: windowItem
          required property int index
          readonly property var modelData: chip.entries[index] || ({})
          Component.onCompleted: chip.hostWidget.iconsCreated++
          // Null for a moment when the window closes, before the list updates.
          readonly property var window: modelData.window || null
          readonly property bool minimized: modelData.minimized === true
          readonly property bool focused: !minimized && !!window && Policy.windowActive(chip.shown, window.activated)
          readonly property var application: chip.hostWidget.resolveWindow(window)
          readonly property string look: Policy.iconLook(chip.hostWidget.settingsValues, focused, chip.shown)
          readonly property bool dimmed: Policy.iconDimmed(chip.hostWidget.settingsValues, focused, chip.shown, minimized || chip.group.minimized)
          readonly property real maxTextWidth: chip.hostWidget.vertical
            ? Math.max(1, chip.hostWidget.barSize - chip.scaledHorizontalMargin * 2)
            : chip.hostWidget.windowNameMaxWidth
          implicitWidth: chip.hostWidget.textMode ? Math.min(windowLabel.implicitWidth, maxTextWidth) : chip.hostWidget.iconSize
          implicitHeight: chip.hostWidget.textMode ? windowLabel.implicitHeight : chip.hostWidget.iconSize
          Layout.preferredWidth: implicitWidth
          Layout.preferredHeight: implicitHeight
          Layout.alignment: Qt.AlignCenter
          Text {
            id: windowLabel
            anchors.fill: parent
            visible: chip.hostWidget.textMode
            text: windowItem.application.name
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            verticalAlignment: Text.AlignVCenter
            color: chip.foreground
            opacity: windowItem.dimmed ? 0.5 : 1
            font.family: chip.fontFamily
            font.pixelSize: chip.fontSize
            font.bold: true
            renderType: Text.NativeRendering
          }
          AppIcon {
            anchors.fill: parent
            visible: !chip.hostWidget.textMode
            source: chip.hostWidget.textMode ? "" : chip.hostWidget.applicationIcon(windowItem.application)
            look: windowItem.look
            dimmed: windowItem.dimmed
            foreground: chip.foreground
            accent: chip.accent
            paddingCompensation: windowItem.application.entryId.replace(/\.desktop$/, "") === "dev.zed.Zed" ? 1.3 : 1
          }
          // U6: with iconClickFocusesWindow on, an icon focuses its own window
          // (and so its workspace) instead of acting like the workspace. A
          // minimized window's icon on its home workspace (iconsShown "all")
          // always brings it back there.
          // Which icon the pointer is over (the press itself comes to the
          // chip: see pointerIcon).
          HoverHandler {
            enabled: !chip.group.minimized
            onHoveredChanged: {
              var address = windowItem.window ? String(windowItem.window.address) : ""
              if (hovered) chip.pointerIcon = address
              else if (chip.pointerIcon === address) chip.pointerIcon = ""
            }
          }
        }
      }
    }
  }
}
