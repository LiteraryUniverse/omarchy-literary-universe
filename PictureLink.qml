import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A picture that opens something in LU, with its title underneath. The outline shows on hover and focus.
Item {
  id: link
  property alias source: picture.source
  property alias cover: picture.title
  property string text: ""
  property string detail: ""
  property real ratio: 1.5
  property real pictureHeight: Math.round(width * ratio)
  property int lines: 1
  readonly property bool hot: mouse.containsMouse || activeFocus
  signal clicked()
  Layout.fillWidth: true
  Layout.alignment: Qt.AlignTop
  // Every item in a row gets the same width, whatever its title.
  Layout.preferredWidth: 1
  implicitHeight: labels.y + labels.implicitHeight
  activeFocusOnTab: true
  Keys.onReturnPressed: clicked()
  Keys.onEnterPressed: clicked()
  Keys.onSpacePressed: clicked()
  Accessible.role: Accessible.Link
  Accessible.name: text
  Accessible.onPressAction: clicked()
  Picture { id: picture; width: parent.width; height: link.pictureHeight }
  Rectangle {
    anchors.fill: picture
    color: "transparent"
    radius: picture.radius
    border.width: Math.max(1, Style.space(link.hot ? 2 : 1))
    border.color: link.hot ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.2)
  }
  Column {
    id: labels
    y: picture.height + Style.spacing.sm
    width: parent.width
    PlainText { width: parent.width; text: link.text; font.pixelSize: link.lines > 1 ? Style.font.body : Style.font.bodySmall; font.bold: link.lines > 1; horizontalAlignment: Text.AlignLeft; maximumLineCount: link.lines; elide: Text.ElideRight; color: link.hot ? Commons.Color.accent : Commons.Color.popups.text }
    PlainText { width: parent.width; visible: text !== ""; text: link.detail; font.pixelSize: Style.font.bodySmall; horizontalAlignment: Text.AlignLeft; maximumLineCount: link.lines; elide: Text.ElideRight; color: Util.alpha(Commons.Color.popups.text, 0.7) }
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: link.clicked() }
}
