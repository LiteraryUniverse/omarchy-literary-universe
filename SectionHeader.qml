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
  signal clicked()
  Layout.fillWidth: true
  spacing: Style.spacing.md
  PanelSeparator { foreground: Commons.Color.popups.text; Layout.fillWidth: true; Layout.topMargin: Style.spacing.md }
  RowLayout {
    Layout.fillWidth: true
    PlainText { text: header.title; font.bold: true; font.pixelSize: Style.font.subtitle; Layout.fillWidth: true }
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
