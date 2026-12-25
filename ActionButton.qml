import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The host button is borderless at rest and looks the same when disabled.
// Here every action has an outline, the next step has an accent fill, and
// `ready: false` dims a button that has nothing to act on yet.
Button {
  property bool primary: false
  property bool ready: true
  foreground: Commons.Color.popups.text
  background: primary ? Style.selectedAccentFill : "transparent"
  bordered: true
  focusable: true
  enabled: ready
  opacity: ready ? 1 : 0.5
  Accessible.role: Accessible.Button
  Accessible.name: text || tooltipText
  Accessible.onPressAction: if (enabled) clicked()
}
