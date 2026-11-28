import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A one-line field for a name (a workspace's, a pattern's) that is not a
// native Qt text input. Qt 6.12's editable TextInput/TextField reads
// offered clipboard text by itself, whenever the clipboard changes, with no
// size or time limit, and the marketplace reviewer blocks them for it. This
// field never touches the clipboard: its text lives in a QML string, drawn as
// plain Text, and only typed keys reach it (names are at most 32 characters:
// no paste). From Legato's SignInField.qml, without its paste helper.
//
// It looks like the shell's TextField: the same fill, border and padding.
FocusScope {
  id: root

  property string text: ""
  property string placeholderText: ""
  property int maximumLength: 32
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property real fontSize: Style.font.bodySmall
  property real verticalPadding: Style.spacing.inputPaddingY

  signal accepted()          // Enter
  signal escaped()           // Esc
  signal editingFinished()   // focus lost

  readonly property bool _focused: activeFocus
  readonly property bool _hot: pointer.containsMouse
  readonly property var _borderSpec: Border.controlSpec(_focused ? "focus" : (_hot ? "hover-cursor" : "normal"), foreground, accent)
  readonly property real _padX: Style.spacing.controlPaddingX

  activeFocusOnTab: true
  implicitWidth: Style.space(200)
  implicitHeight: shown.implicitHeight + verticalPadding * 2 + Border.top(_borderSpec) + Border.bottom(_borderSpec)
  opacity: enabled ? 1.0 : 0.6

  onActiveFocusChanged: if (!activeFocus) root.editingFinished()

  // Printable text only: no control characters, no shortcuts.
  function type(chars) {
    if (root.text.length + chars.length <= root.maximumLength) root.text += chars
  }

  Keys.onPressed: function(event) {
    var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.accepted(); event.accepted = true; return }
    if (event.key === Qt.Key_Escape) { root.escaped(); event.accepted = true; return }
    if (event.key === Qt.Key_Backspace) {
      root.text = ctrl ? "" : root.text.slice(0, -1)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) return  // focus moves on
    if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return  // shortcuts aren't text
    if (event.text.length > 0 && !/[\x00-\x1f\x7f]/.test(event.text)) {
      root.type(event.text)
      event.accepted = true
    }
  }

  BorderSurface {
    anchors.fill: parent
    color: Style.controlFill(root._focused, root._hot, root.foreground, root.accent)
    borderSpec: root._borderSpec
    radius: Style.cornerRadius
  }

  Item {
    id: viewport
    anchors.fill: parent
    anchors.leftMargin: root._padX + Border.left(root._borderSpec)
    anchors.rightMargin: root._padX + Border.right(root._borderSpec)
    clip: true

    Text {
      id: shown
      anchors.verticalCenter: parent.verticalCenter
      // The end of a long value stays in view, next to the cursor.
      x: Math.min(0, viewport.width - implicitWidth - caret.width - 1)
      textFormat: Text.PlainText
      text: root.text === "" ? root.placeholderText : root.text
      color: root.text === "" ? Qt.darker(root.foreground, 1.6) : root.foreground
      font.family: root.fontFamily
      font.pixelSize: root.fontSize
    }

    Rectangle {
      id: caret
      visible: root.activeFocus
      width: Math.max(1, Math.round(root.fontSize / 12))
      height: shown.font.pixelSize + 2
      anchors.verticalCenter: parent.verticalCenter
      x: root.text === "" ? 0 : shown.x + shown.implicitWidth + 1
      color: root.accent
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.IBeamCursor
    acceptedButtons: Qt.LeftButton
    onPressed: root.forceActiveFocus()
  }
}
