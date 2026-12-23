import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A whole row that opens something in LU: outline, optional unread dot, text, chevron.
// Explicit AlignLeft follows the interface direction, so a Latin title stays beside its controls in RTL.
CursorSurface {
  id: row
  property string text: ""
  property bool unread: false
  signal clicked()
  Layout.fillWidth: true
  implicitHeight: content.implicitHeight + Style.spacing.controlPaddingY * 2
  foreground: Commons.Color.popups.text
  bordered: true
  hasCursor: mouse.containsMouse || activeFocus
  activeFocusOnTab: true
  Keys.onReturnPressed: clicked()
  Keys.onEnterPressed: clicked()
  Keys.onSpacePressed: clicked()
  Accessible.role: Accessible.Link
  Accessible.name: text
  Accessible.onPressAction: clicked()
  RowLayout {
    id: content
    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Style.spacing.controlPaddingX; rightMargin: Style.spacing.controlPaddingX }
    spacing: Style.spacing.controlGap
    Rectangle { visible: row.unread; implicitWidth: Style.space(6); implicitHeight: implicitWidth; radius: width / 2; color: Commons.Color.accent }
    PlainText { text: row.text; horizontalAlignment: Text.AlignLeft; font.bold: row.unread; maximumLineCount: 3; elide: Text.ElideRight; Layout.fillWidth: true }
    PlainText { text: Commons.I18n.rightToLeft ? "󰅁" : "󰅂"; font.pixelSize: Style.font.icon; color: Commons.Color.accent }
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.clicked() }
}
