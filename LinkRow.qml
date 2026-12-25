import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A whole row that opens something in LU: outline, optional picture and unread dot, text, chevron.
// Explicit AlignLeft follows the interface direction, so a Latin title stays beside its controls in RTL.
CursorSurface {
  id: row
  property string text: ""
  property string detail: ""
  property bool unread: false
  property bool pictured: false
  property string picture: ""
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
    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: row.pictured ? Style.spacing.controlPaddingY : Style.spacing.controlPaddingX; rightMargin: Style.spacing.controlPaddingX }
    spacing: Style.spacing.xl
    Picture {
      visible: row.pictured
      source: row.picture
      implicitWidth: Style.space(38)
      implicitHeight: Style.space(38)
    }
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.spacing.xxs
      PlainText { text: row.text; horizontalAlignment: Text.AlignLeft; font.bold: row.unread; maximumLineCount: 2; elide: Text.ElideRight; Layout.fillWidth: true }
      PlainText { visible: row.detail !== ""; text: row.detail; horizontalAlignment: Text.AlignLeft; color: Util.alpha(Commons.Color.popups.text, 0.7); font.pixelSize: Style.font.bodySmall; Layout.fillWidth: true }
    }
    Rectangle { visible: row.unread; implicitWidth: Style.space(7); implicitHeight: implicitWidth; radius: width / 2; color: Commons.Color.accent }
    PlainText { text: Commons.I18n.rightToLeft ? "󰅁" : "󰅂"; font.pixelSize: Style.font.icon; color: Commons.Color.accent }
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.clicked() }
}
