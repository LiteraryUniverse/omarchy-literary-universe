import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A picture cropped to fill its box. Until there is one, a work gets a plain
// book cover with its title, and a person or notification the LU mark.
Item {
  id: root
  // A local file from the helper. Anything else is refused, so Qt never fetches a remote URL.
  property string source: ""
  property string title: ""
  property real radius: Style.cornerRadius
  readonly property bool ready: image.status === Image.Ready

  Item {
    id: art
    anchors.fill: parent
    layer.enabled: root.radius > 0
    layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
    Rectangle {
      anchors.fill: parent
      visible: !root.ready
      color: Commons.Color.popups.background
      Rectangle {
        anchors.fill: parent
        gradient: Gradient {
          GradientStop { position: 0; color: Util.alpha(Commons.Color.accent, 0.35) }
          GradientStop { position: 1; color: Util.alpha(Commons.Color.accent, 0.1) }
        }
      }
      LuLogo {
        readonly property real side: Math.min(parent.width, parent.height) * 0.5
        width: side
        height: side
        opacity: root.title ? 0.35 : 0.8
        color: Commons.Color.accent
        anchors { horizontalCenter: parent.horizontalCenter; bottom: root.title ? parent.bottom : undefined; bottomMargin: Style.spacing.lg; verticalCenter: root.title ? undefined : parent.verticalCenter }
      }
      PlainText {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Style.spacing.lg }
        text: root.title
        font.bold: true
        font.pixelSize: Style.font.bodySmall
        horizontalAlignment: Text.AlignHCenter
        maximumLineCount: 4
        elide: Text.ElideRight
      }
    }
    SizedImage {
      id: image
      anchors.fill: parent
      crop: true
      url: /^file:\/\//.test(root.source) ? root.source : ""
      opacity: root.ready ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(200) } }
    }
  }
  Rectangle { id: mask; anchors.fill: parent; radius: root.radius; visible: false; layer.enabled: root.radius > 0 }
}
