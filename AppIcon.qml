import QtQuick
import qs.Commons
import qs.Commons as Commons

// One app icon on a workspace chip (U7), in one of four looks
// (WorkspaceModel.js iconLook):
//   "true"       as it is
//   "grayscale"  shades of gray (shaders/tint.frag, white)
//   "theme"      shades of the theme's accent (shaders/tint.frag)
//   "plain"      the bar's text colour, like Omarchy's own glyphs
//                (shaders/monochrome.frag)
// and `dimmed`, faded (WorkspaceModel.js iconDimmed).
Item {
  id: icon
  property url source: ""
  property string look: "true"
  property bool dimmed: false
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  // Zed's artwork is padded: drawn a little larger to match the others.
  property real paddingCompensation: 1

  // Shades go toward light on a dark bar, toward dark on a light one (Transom).
  readonly property color barColor: Commons.Color.bar.background
  readonly property bool darkBar: 0.2126 * barColor.r + 0.7152 * barColor.g + 0.0722 * barColor.b < 0.5
  readonly property bool tinted: look === "grayscale" || look === "theme"

  opacity: dimmed ? 0.45 : 1
  Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

  Image {
    id: image
    anchors.centerIn: parent
    width: parent.width * icon.paddingCompensation
    height: parent.height * icon.paddingCompensation
    visible: icon.look === "true"
    source: icon.source
    sourceSize.width: width
    sourceSize.height: height
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
  }
  ShaderEffect {
    anchors.fill: image
    visible: icon.look === "plain"
    property var source: image
    property color foreground: icon.foreground
    property real minimumOpacity: 0.55
    property real maximumOpacity: 1.0
    fragmentShader: Qt.resolvedUrl("shaders/monochrome.frag.qsb")
  }
  ShaderEffect {
    anchors.fill: image
    visible: icon.tinted
    property var source: image
    property color tint: icon.look === "theme" ? icon.accent : "white"
    property real low: icon.look === "theme" ? (icon.darkBar ? 0.6 : 0.45) : (icon.darkBar ? 0.42 : 0.05)
    property real high: icon.look === "theme" ? (icon.darkBar ? 1.2 : 0.95) : (icon.darkBar ? 1.0 : 0.5)
    fragmentShader: Qt.resolvedUrl("shaders/tint.frag.qsb")
  }
}
