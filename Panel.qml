import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "literaryuniverse.companion"
  ipcTarget: "literaryuniverse.companion"
  // The host owns plugin IPC; this avoids duplicate handlers across monitors.
  manageIpc: false
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property Item panelContent: panel.loadedContent
  property var snapshot: ({ signedIn: false })
  property string errorCode: ""
  property double nextRefresh: 0
  property var queue: []
  property var current: ({})
  property bool loadingDraft: false
  property bool dirtyDraft: false
  property string taskId: ""
  property bool accountMenuOpen: false
  property bool allTasks: false
  // Not bridge.running: that turns true only once the helper has started, and an
  // action invoked before then would replace the one being sent.
  property bool busy: false
  readonly property var editor: panel.loadedContent ? panel.loadedContent.editor : null
  readonly property int shownTasks: 5
  readonly property color dim: Util.alpha(Commons.Color.popups.text, 0.7)
  readonly property int unread: snapshot.notifications ? snapshot.notifications.items.filter(function(n) { return !n.read }).length : 0

  function isQueued(action, id) {
    return (busy ? [current] : []).concat(queue).some(function(q) { return q.action === action && q.id === id })
  }
  function invoke(action, args) {
    if (Date.now() < nextRefresh && action !== "draft" && action !== "open") { errorCode = "rate_limited"; return }
    var item = Object.assign({action: action, userId: snapshot.userId}, args || {})
    // Buttons stay usable during a refresh, so a second click must not repeat the action.
    if (action !== "draft" && isQueued(action, item.id)) return
    // Coalesce draft saves so typing cannot build an unbounded queue.
    if (action === "draft") queue = queue.filter(function(q) { return q.action !== "draft" })
    if (action === "refresh" && (busy || queue.length)) return
    queue = queue.concat([item])
    pump()
  }
  function pump() {
    if (busy || !queue.length) return
    current = queue[0]
    queue = queue.slice(1)
    errorCode = ""
    busy = true
    bridge.stdinEnabled = true
    bridge.running = true
  }
  function refresh(background) {
    if (Date.now() < nextRefresh) return
    invoke("refresh", {background: background, diaryLabel: strings.t("diary"), messageLabel: strings.t("messageBanner"), releaseLabel: strings.t("releaseBanner"), preferences: {
      diary: setting("diaryReminders", false), messages: setting("messageBanners", false), releases: setting("releaseBanners", false)
    }})
  }
  function apply(line) {
    var result
    try { result = JSON.parse(line) } catch (_) { errorCode = "response"; return }
    if (result.error) {
      if (result.error === "signed_out") {
        // Save the outgoing account's unsent typing before removing its view.
        if (!result.pending && dirtyDraft && editor && snapshot.userId) invoke("draft", {text: editor.text, userId: snapshot.userId})
        snapshot = {signedIn: false}
        if (editor) { loadingDraft = true; editor.text = ""; loadingDraft = false }
        dirtyDraft = false
      }
      else errorCode = result.error
      if (result.pending) snapshot = Object.assign({}, snapshot, {pending: true})
      if (result.retryAfter) nextRefresh = Date.now() + result.retryAfter * 1000
      return
    }
    // Keep the panel until the browser has the page, then get out of its way.
    if (result.ok) { close(); return }
    if (result.draftSaved) { dirtyDraft = (editor && editor.text !== current.text) || queue.some(function(q) { return q.action === "draft" }); return }
    if (result.signedIn !== undefined) {
      var accountChanged = snapshot.userId !== result.userId
      if (accountChanged || !result.signedIn) accountMenuOpen = allTasks = false
      snapshot = result
      if (result.errors && result.errors.length) errorCode = "unavailable: " + result.errors.join(", ")
      if (result.retryAfter) nextRefresh = Date.now() + result.retryAfter * 1000
      if (current.action === "capture" && panel.loadedContent) Qt.callLater(function() {
        var view = panel.loadedContent ? panel.loadedContent.notesView.contentItem : null
        if (view) view.contentY = Math.max(0, view.contentHeight - view.height)
      })
      if (current.action === "taskAdd" && panel.loadedContent && panel.loadedContent.taskEditor.text === current.text) { panel.loadedContent.taskEditor.text = ""; taskId = "" }
      if (editor && (!dirtyDraft || accountChanged || current.action === "capture" || !result.signedIn)) {
        loadingDraft = true
        editor.text = result.draft || ""
        loadingDraft = false
        dirtyDraft = false
      }
    }
  }
  function localToday() { return Qt.formatDate(new Date(), "yyyy-MM-dd") }
  function openPath(path) { invoke("open", {path: path}) }
  Process {
    id: bridge
    command: ["node", Qt.resolvedUrl("src/bridge.mjs").toString().replace(/^file:\/\//, "")]
    stdinEnabled: true
    onStarted: { write(JSON.stringify(root.current) + "\n"); stdinEnabled = false }
    stdout: SplitParser { onRead: function(line) { root.apply(line) } }
    // Also fires when node is missing and the helper never starts.
    onRunningChanged: if (!running) { root.busy = false; Qt.callLater(root.pump) }
  }
  Timer { interval: 60000; repeat: true; running: root.snapshot.signedIn && root.setting("backgroundRefresh", true); onTriggered: root.refresh(true) }
  Component.onCompleted: refresh(false)
  onOpenedChanged: {
    accountMenuOpen = allTasks = false
    if (opened) refresh(false)
    else if (dirtyDraft && editor && snapshot.userId && !snapshot.pending && !(busy && current.action === "capture"))
      invoke("draft", {text: editor.text})
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    active: root.opened
    // The active color is the theme's alert red. An open panel is not an alert.
    useActiveColor: false
    iconComponent: Component { LuLogo { color: button.foreground } }
    labelText: root.unread ? Commons.I18n.formatNumber(root.unread) : ""
    tooltipText: "Literary Universe"
    onPressed: root.toggle()
  }
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    contentWidth: fittedContentWidth(Style.space(420))
    contentHeight: fittedContentHeight(loadedContentHeight)
    content: FocusScope {
      id: content
      property alias editor: capture
      property alias taskEditor: newTask
      property alias notesView: notesScroll
      implicitHeight: column.implicitHeight
      Keys.onEscapePressed: root.close()
      // Tab must not move the focus out of sight.
      readonly property Item focusedItem: Window.activeFocusItem
      onFocusedItemChanged: {
        var view = scroll.contentItem, item = focusedItem
        for (var p = item; p && p !== column; p = p.parent) {}
        if (!p) return
        var top = item.mapToItem(column, 0, 0).y
        if (top < view.contentY) view.contentY = top
        else if (top + item.height > view.contentY + view.height) view.contentY = top + item.height - view.height
      }
      Controls.ScrollView {
        id: scroll
        anchors.fill: parent
        contentWidth: availableWidth
        ColumnLayout {
          id: column
          width: scroll.availableWidth
          spacing: Style.spacing.lg
          RowLayout {
            visible: root.snapshot.signedIn
            Layout.fillWidth: true
            spacing: Style.spacing.lg
            LuLogo { color: Commons.Color.accent; Layout.preferredWidth: Style.space(32); Layout.preferredHeight: Style.space(32) }
            ColumnLayout {
              Layout.fillWidth: true
              spacing: 0
              PlainText { text: "Literary Universe"; font.pixelSize: Style.font.title; font.bold: true; Layout.fillWidth: true }
              PlainText { text: (root.snapshot.account ? root.snapshot.account.username : root.snapshot.userId) || ""; color: root.dim; font.pixelSize: Style.font.bodySmall; maximumLineCount: 1; elide: Text.ElideRight; Layout.fillWidth: true }
            }
            ActionButton { iconText: "󰑐"; iconSpinning: root.busy; tooltipText: strings.t(root.busy ? "loading" : "refresh"); bordered: false; onClicked: root.refresh(false) }
            ActionButton { iconText: "󰍃"; tooltipText: strings.t("logout"); bordered: false; active: root.accountMenuOpen; onClicked: root.accountMenuOpen = !root.accountMenuOpen }
          }
          // Logging in again needs the browser, so logging out takes a second click.
          ActionButton { visible: root.snapshot.signedIn && root.accountMenuOpen; Layout.fillWidth: true; iconText: "󰍃"; text: strings.t("logout"); ready: !root.dirtyDraft; enabled: ready && !root.busy; onClicked: root.invoke("logout") }
          RowLayout {
            visible: root.errorCode !== ""
            Layout.fillWidth: true
            spacing: Style.spacing.controlGap
            PlainText { text: "󰀦"; font.pixelSize: Style.font.icon; color: Commons.Color.urgent }
            PlainText { text: strings.t("error") + " (" + root.errorCode + ")"; color: Commons.Color.urgent; Layout.fillWidth: true }
          }
          ColumnLayout {
            visible: !root.snapshot.signedIn
            Layout.fillWidth: true
            Layout.topMargin: Style.spacing.huge
            Layout.bottomMargin: Style.spacing.huge
            spacing: Style.spacing.xxxl
            LuLogo { color: Commons.Color.accent; Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: Style.space(64); Layout.preferredHeight: Style.space(64) }
            PlainText { text: "Literary Universe"; font.pixelSize: Style.font.heading; font.bold: true; horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true }
            ActionButton { primary: true; Layout.alignment: Qt.AlignHCenter; text: strings.t(root.busy ? "loading" : "login"); ready: !root.busy; onClicked: root.invoke("login") }
          }
          ColumnLayout {
            visible: root.snapshot.signedIn
            Layout.fillWidth: true
            spacing: Style.spacing.lg
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.spacing.xl
              // The helper downloads and checks covers; this only shows its private local copy.
              Image {
                Layout.preferredWidth: Style.space(48)
                Layout.preferredHeight: Style.space(72)
                source: root.snapshot.resume && /^file:\/\//.test(root.snapshot.resume.cover || "") ? root.snapshot.resume.cover : ""
                sourceSize.width: Style.space(96)
                sourceSize.height: Style.space(144)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: status === Image.Ready
              }
              PlainText { visible: !!root.snapshot.resume; text: root.snapshot.resume ? root.snapshot.resume.title : ""; font.bold: true; font.pixelSize: Style.font.subtitle; horizontalAlignment: Text.AlignLeft; maximumLineCount: 3; elide: Text.ElideRight; Layout.fillWidth: true }
              ActionButton { primary: true; iconText: "󰏫"; Layout.fillWidth: !root.snapshot.resume; text: strings.t(root.snapshot.resume ? "continue" : "start"); onClicked: root.openPath(root.snapshot.resume ? root.snapshot.resume.path : "/workshop") }
            }
            SectionHeader { title: strings.t("scratchpad"); linkText: strings.t("open"); onClicked: root.openPath("/user/scratchpad") }
            // The notes scroll in their own box, so a long scratchpad stays readable without pushing the rest away.
            Controls.ScrollView {
              id: notesScroll
              visible: notes.text !== ""
              Layout.fillWidth: true
              Layout.preferredHeight: Math.min(notes.implicitHeight, Style.space(170))
              contentWidth: availableWidth
              clip: true
              Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
              Controls.ScrollBar.vertical.policy: notes.implicitHeight > height ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff
              PlainText { id: notes; width: notesScroll.availableWidth; text: root.snapshot.scratchpad ? root.snapshot.scratchpad.text : "" }
            }
            // Omarchy's kit has no multiline editor. Use the Qt control with its palette and spacing.
            Controls.TextArea {
              id: capture
              Layout.fillWidth: true
              // Two lines at rest, then as tall as the note being written.
              Layout.preferredHeight: Math.max(implicitHeight, Style.space(56))
              wrapMode: TextEdit.Wrap
              textFormat: TextEdit.PlainText
              color: Commons.Color.popups.text
              selectionColor: Style.selectionFillFor(Commons.Color.popups.text, Commons.Color.accent)
              selectedTextColor: Commons.Color.popups.text
              leftPadding: Style.spacing.controlPaddingX + Border.left(captureBorder.borderSpec)
              rightPadding: Style.spacing.controlPaddingX + Border.right(captureBorder.borderSpec)
              topPadding: Style.spacing.inputPaddingY + Border.top(captureBorder.borderSpec)
              bottomPadding: Style.spacing.inputPaddingY + Border.bottom(captureBorder.borderSpec)
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              placeholderText: strings.t("capture")
              placeholderTextColor: Qt.darker(Commons.Color.popups.text, 1.6)
              enabled: !root.snapshot.pending && !(root.busy && root.current.action === "capture")
              background: BorderSurface {
                id: captureBorder
                color: Style.controlFill(capture.activeFocus, capture.hovered, Commons.Color.popups.text, Commons.Color.accent)
                borderSpec: Border.controlSpec(capture.activeFocus ? "focus" : (capture.hovered ? "hover-cursor" : "normal"), Commons.Color.popups.text, Commons.Color.accent)
                radius: Style.cornerRadius
              }
              Component.onCompleted: { root.loadingDraft = true; text = root.snapshot.draft || ""; root.loadingDraft = false }
              onTextChanged: if (!root.loadingDraft && root.snapshot.signedIn) { root.dirtyDraft = true; draftTimer.restart() }
              Keys.onPressed: function(event) { if (saveCapture.enabled && event.key === Qt.Key_Return && event.modifiers & Qt.ControlModifier) { saveCapture.clicked(); event.accepted = true } }
              Timer { id: draftTimer; interval: 400; onTriggered: root.invoke("draft", {text: capture.text}) }
            }
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.spacing.controlGap
              PlainText {
                text: root.snapshot.pending ? strings.t("pending") : "Ctrl+Enter"
                color: root.snapshot.pending ? Commons.Color.urgent : root.dim
                font.pixelSize: Style.font.bodySmall
                horizontalAlignment: Text.AlignRight
                Layout.fillWidth: true
              }
              ActionButton { id: saveCapture; text: strings.t("add"); iconText: "󰐕"; iconSize: Style.font.body; primary: ready; ready: capture.text.trim() !== ""; enabled: ready && !root.busy; onClicked: { draftTimer.stop(); root.invoke("capture", {text: capture.text}) } }
            }
            SectionHeader { title: strings.t("diary") }
            Repeater {
              model: root.snapshot.diary ? root.snapshot.diary.entries || [] : []
              RowLayout {
                id: entry
                required property var modelData
                // LU's diary day is UTC. Say "Today" only when it is also today here.
                readonly property bool today: modelData.date === root.localToday()
                Layout.fillWidth: true
                PlainText {
                  text: entry.today ? strings.t("today") : new Date(entry.modelData.date + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), Locale.LongFormat)
                  Layout.fillWidth: true
                }
                ActionButton { text: strings.t(entry.modelData.started ? "continue" : "start"); primary: root.snapshot.diary.due && entry.modelData.date === root.snapshot.diary.date; onClicked: root.openPath(entry.modelData.path) }
              }
            }
            // Snoozing only delays the desktop reminder, so offer it only while one can come.
            ActionButton {
              visible: !!root.snapshot.diary && root.snapshot.diary.due && !root.snapshot.diary.snoozed && !root.isQueued("snooze", undefined) && root.setting("diaryReminders", false) && root.setting("backgroundRefresh", true)
              Layout.alignment: Qt.AlignRight
              iconText: "󰒲"
              text: strings.t("snooze")
              onClicked: root.invoke("snooze")
            }
            SectionHeader { title: strings.t("tasks"); linkText: strings.t("open"); onClicked: root.openPath("/user/tasks") }
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.spacing.controlGap
              TextField { id: newTask; foreground: Commons.Color.popups.text; Layout.fillWidth: true; maximumLength: 500; placeholderText: strings.t("taskAdd"); onTextEdited: root.taskId = ""; onAccepted: if (addTask.ready) addTask.clicked() }
              ActionButton { id: addTask; text: strings.t("add"); iconText: "󰐕"; iconSize: Style.font.body; primary: ready; ready: newTask.text.trim() !== ""; onClicked: root.invoke("taskAdd", {id: root.taskId || (root.taskId = "desktop-" + Date.now() + "-" + Math.random().toString(36).slice(2)), text: newTask.text}) }
            }
            Repeater {
              model: (root.snapshot.tasks || []).slice(0, root.allTasks ? undefined : root.shownTasks)
              RowLayout {
                id: task
                required property var modelData
                readonly property string due: (modelData.dueDate || "").slice(0, 10)
                readonly property bool completing: root.isQueued("taskComplete", modelData.id)
                Layout.fillWidth: true
                spacing: Style.spacing.controlGap
                PanelActionButton {
                  iconText: task.completing ? "󰄲" : "󰄱"
                  fontSize: Style.font.iconLarge
                  // Line the box itself up with the text above, not its hit area.
                  Layout.leftMargin: Commons.I18n.rightToLeft ? 0 : -Math.floor((size - fontSize) / 2)
                  Layout.rightMargin: Commons.I18n.rightToLeft ? -Math.floor((size - fontSize) / 2) : 0
                  foreground: Commons.Color.accent
                  focusable: true
                  tooltipText: strings.t("done")
                  Accessible.role: Accessible.CheckBox
                  Accessible.name: strings.t("done") + ": " + task.modelData.title
                  Accessible.onPressAction: clicked()
                  onClicked: root.invoke("taskComplete", {id: task.modelData.id, version: task.modelData.version})
                }
                PlainText { text: task.modelData.title; horizontalAlignment: Text.AlignLeft; font.strikeout: task.completing; color: task.completing ? root.dim : Commons.Color.popups.text; Layout.fillWidth: true }
                PlainText {
                  visible: task.due !== ""
                  text: task.due === root.localToday() ? strings.t("today") : new Date(task.due + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
                  color: task.due < root.localToday() ? Commons.Color.urgent : root.dim
                  font.pixelSize: Style.font.bodySmall
                  wrapMode: Text.NoWrap
                }
              }
            }
            ActionButton {
              readonly property int hidden: (root.snapshot.tasks || []).length - root.shownTasks
              visible: hidden > 0
              Layout.fillWidth: true
              iconText: root.allTasks ? "󰅃" : "󰅀"
              text: root.allTasks ? "" : "+" + Commons.I18n.formatNumber(hidden)
              Accessible.name: strings.t("open") + ": " + strings.t("tasks") + " " + text
              bordered: false
              onClicked: root.allTasks = !root.allTasks
            }
            SectionHeader { title: strings.t("notifications"); linkText: strings.t("open"); onClicked: root.openPath("/user/notifications") }
            PlainText { visible: !!root.snapshot.notifications && !root.snapshot.notifications.available; text: strings.t("unavailable"); color: root.dim; Layout.fillWidth: true }
            PlainText { visible: !!root.snapshot.notifications && root.snapshot.notifications.available && !root.snapshot.notifications.items.length; text: strings.t("noNotifications"); color: root.dim; Layout.fillWidth: true }
            Repeater {
              model: root.snapshot.notifications ? root.snapshot.notifications.items.slice(0, 3) : []
              RowLayout {
                id: notification
                required property var modelData
                readonly property bool unread: !modelData.read && !root.isQueued("read", modelData.id)
                Layout.fillWidth: true
                LinkRow { text: notification.modelData.title; unread: notification.unread; onClicked: root.openPath(notification.modelData.path) }
                ActionButton { visible: notification.unread; Layout.fillHeight: true; iconText: "󰄬"; tooltipText: strings.t("read"); onClicked: root.invoke("read", {id: notification.modelData.id}) }
              }
            }
            SectionHeader { title: strings.t("blog") }
            PlainText { visible: !root.snapshot.article; text: strings.t("unavailable"); color: root.dim; Layout.fillWidth: true }
            LinkRow { visible: !!root.snapshot.article; text: root.snapshot.article ? root.snapshot.article.title : ""; onClicked: root.openPath(root.snapshot.article.path) }
          }
        }
      }
    }
  }
}
