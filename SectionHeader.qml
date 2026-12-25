import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Divider, title, and an optional "View" link to the same thing in LU.
ColumnLayout {
  id: header
  property string title: ""
  property string linkText: ""
  // The first section of a column needs no divider above it.
  property bool first: false
  default property alias extra: extras.data
  signal clicked()
  Layout.fillWidth: true
  spacing: Style.spacing.md
  PanelSeparator { visible: !header.first; foreground: Commons.Color.popups.text; Layout.fillWidth: true; Layout.topMargin: Style.spacing.md }
  RowLayout {
    Layout.fillWidth: true
    PlainText { text: header.title; font.bold: true; font.pixelSize: Style.font.subtitle; Layout.fillWidth: true }
    RowLayout { id: extras; visible: children.length > 0 }
    ActionButton {
      visible: header.linkText !== ""
      text: header.linkText
      iconText: "󰏌"
      iconSize: Style.font.body
      foreground: Commons.Color.accent
      bordered: false
      horizontalPadding: Style.spacing.xs
      verticalPadding: Style.spacing.xs
      Accessible.name: header.linkText + ": " + header.title
      onClicked: header.clicked()
    }
  }
}
