import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A whole number with − and + buttons (and the mouse wheel), for the
// settings panel. Not Omarchy's NumberField: that is an editable SpinBox with
// a native TextInput inside, which Qt 6.12 fills from the clipboard by itself
// and the marketplace reviewer blocks. Arrow keys on the row step it too
// (the panel's own keyboard path).
Row {
  id: root
  property int from: 0
  property int to: 100
  property int value: 0
  property bool hasCursor: false
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  signal modified(int value)

  spacing: Style.space(2)

  function step(n) {
    var next = Math.max(root.from, Math.min(root.to, root.value + n))
    if (next !== root.value) root.modified(next)
  }

  Button {
    text: "−"
    foreground: root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.bodySmall
    bordered: true
    hasCursor: root.hasCursor
    opacity: root.value > root.from ? 1 : 0.4
    onClicked: root.step(-1)
  }
  Text {
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(24)
    horizontalAlignment: Text.AlignHCenter
    textFormat: Text.PlainText
    text: String(root.value)
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
  Button {
    text: "+"
    foreground: root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.bodySmall
    bordered: true
    hasCursor: root.hasCursor
    opacity: root.value < root.to ? 1 : 0.4
    onClicked: root.step(1)
  }
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(event) { if (event.angleDelta.y !== 0) root.step(event.angleDelta.y > 0 ? 1 : -1) }
  }
}
