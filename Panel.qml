import QtQuick
import QtQuick.Effects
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
  // Who typed the unsent task. It must not show up for another account.
  property string taskOwner: ""
  readonly property bool addingTask: isQueued("taskAdd", taskId)
  property bool accountMenuOpen: false
  property bool allTasks: false
  // Remote picture URL to its local file, or "" when it could not be downloaded.
  property var pictures: ({})
  // The URLs the picture helper was last started for.
  property var askedPictures: []
  // Not bridge.running: that turns true only once the helper has started, and an
  // action invoked before then would replace the one being sent.
  property bool busy: false
  readonly property var editor: panel.loadedContent ? panel.loadedContent.editor : null
  readonly property int shownTasks: 5
  readonly property color dim: Util.alpha(Commons.Color.popups.text, 0.7)
  readonly property int unread: snapshot.notifications ? snapshot.notifications.items.filter(function(n) { return !n.read }).length : 0

  function isQueued(action, id) {
    return (busy ? [current] : []).concat(queue).some(function(q) { return q.action === action && (q.id || q.path) === id })
  }
  function rateLimited(action) { return Date.now() < nextRefresh && action !== "draft" && action !== "open" }
  function invoke(action, args) {
    var item = Object.assign({action: action, userId: snapshot.userId, language: Commons.I18n.language}, args || {})
    // Whether the note was changed here since it was last stored. If not, the helper sends what is stored now.
    if (action === "capture") { item.unsaved = dirtyDraft; item.retry = !!snapshot.pending }
    if (rateLimited(action)) { errorCode = "rate_limited"; keepNote(item); return }
    // Buttons stay usable during a refresh, so a second click must not repeat the action.
    if (action !== "draft" && isQueued(action, item.id || item.path)) return
    // Coalesce draft saves so typing cannot build an unbounded queue.
    if (action === "draft") queue = queue.filter(function(q) { return q.action !== "draft" || q.userId !== item.userId })
    if (action === "refresh" && (busy || queue.length)) return
    queue = queue.concat([item])
    pump()
  }
  // The helper stores a note before sending it. One that never got that far becomes a draft again,
  // unless it already is one: another monitor may have a newer version by now.
  function keepNote(item) { if (item.unsaved && !(snapshot.pending && snapshot.userId === item.userId)) invoke("draft", {text: item.text, userId: item.userId}) }
  // The account may change while someone types. Their text goes to their own draft.
  function keepTyping() { if (dirtyDraft && editor && snapshot.userId) invoke("draft", {text: editor.text, userId: snapshot.userId}) }
  function pump() {
    if (busy || !queue.length) return
    current = queue[0]
    queue = queue.slice(1)
    // The wait may have started while this action was queued.
    if (rateLimited(current.action)) { errorCode = "rate_limited"; keepNote(current); Qt.callLater(pump); return }
    // Storing a draft says nothing about the action that failed before it.
    if (current.action !== "draft") errorCode = ""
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
        if (!result.pending) keepTyping()
        snapshot = {signedIn: false}
        if (editor) { loadingDraft = true; editor.text = ""; loadingDraft = false }
        dirtyDraft = false
      }
      else { errorCode = result.error; if (!result.pending) keepNote(current) }
      if (result.pending) {
        snapshot = Object.assign({}, snapshot, {pending: true})
        // The helper stored that note, so it no longer counts as changed here. Text typed since still does.
        if (editor && editor.text.trim() === result.draft) dirtyDraft = false
      }
      if (result.retryAfter) nextRefresh = Date.now() + result.retryAfter * 1000
      return
    }
    // Keep the panel until the browser has the page, then get out of its way.
    if (result.ok) { close(); return }
    if (result.draftSaved) { if (current.userId === snapshot.userId) dirtyDraft = (editor && editor.text !== current.text) || queue.some(function(q) { return q.action === "draft" && q.userId === snapshot.userId }); return }
    if (result.signedIn !== undefined) {
      var accountChanged = snapshot.userId !== result.userId
      if (accountChanged && !snapshot.pending) keepTyping()
      if (accountChanged || !result.signedIn) accountMenuOpen = allTasks = false
      if (result.signedIn && taskOwner && taskOwner !== result.userId) { if (panel.loadedContent) panel.loadedContent.taskEditor.text = ""; taskId = taskOwner = "" }
      snapshot = result
      fetchPictures()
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
  function picture(url) { return url && pictures[url] || "" }
  function fetchPictures() {
    if (pictureHelper.running || !(snapshot.pictures || []).some(function(url) { return !(url in pictures) })) return
    askedPictures = snapshot.pictures
    pictureHelper.stdinEnabled = true
    pictureHelper.running = true
  }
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
  // Pictures load beside the queue, so a slow one never delays an action.
  Process {
    id: pictureHelper
    command: bridge.command
    stdinEnabled: true
    onStarted: { write(JSON.stringify({action: "pictures", urls: root.askedPictures}) + "\n"); stdinEnabled = false }
    stdout: SplitParser { onRead: function(line) { try { root.pictures = JSON.parse(line).pictures || root.pictures } catch (_) {} } }
    // A refresh meanwhile may have brought other pictures. Only then: a failing helper must not restart itself.
    onRunningChanged: if (!running && (root.snapshot.pictures || []).some(function(url) { return root.askedPictures.indexOf(url) < 0 })) Qt.callLater(root.fetchPictures)
  }
  Timer { interval: 60000; repeat: true; running: root.snapshot.signedIn && root.setting("backgroundRefresh", true); onTriggered: root.refresh(true) }
  Component.onCompleted: refresh(false)
  onOpenedChanged: {
    accountMenuOpen = allTasks = false
    if (opened) {
      // Try failed pictures again.
      var loaded = {}
      for (var url in pictures) if (pictures[url]) loaded[url] = pictures[url]
      pictures = loaded
      refresh(false)
    }
    else if (dirtyDraft && editor && snapshot.userId && !snapshot.pending && !isQueued("capture"))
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
    // Two columns where the screen allows it, one on a narrow or vertical screen.
    readonly property bool wide: root.snapshot.signedIn && availableCardWidth >= Style.space(820)
    contentWidth: fittedContentWidth(Style.space(wide ? 820 : 420))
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
      // Under the pictures in two columns, and last in one.
      Component {
        id: blogSection
        ColumnLayout {
          spacing: Style.spacing.lg
          SectionHeader { title: strings.t("blog") }
          PlainText { visible: !root.snapshot.article; text: strings.t("unavailable"); color: root.dim; Layout.fillWidth: true }
          PictureLink {
            visible: !!root.snapshot.article && !!root.snapshot.article.cover
            source: visible ? root.picture(root.snapshot.article.cover) : ""
            ratio: 0.4
            lines: 2
            text: root.snapshot.article ? root.snapshot.article.title : ""
            detail: root.snapshot.article && root.snapshot.article.intro || ""
            onClicked: root.openPath(root.snapshot.article.path)
          }
          LinkRow { visible: !!root.snapshot.article && !root.snapshot.article.cover; text: root.snapshot.article ? root.snapshot.article.title : ""; onClicked: root.openPath(root.snapshot.article.path) }
        }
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
            LuLogo { color: Commons.Color.accent; Layout.preferredWidth: Style.space(28); Layout.preferredHeight: Style.space(28) }
            PlainText { text: "Literary Universe"; font.pixelSize: Style.font.title; font.bold: true; horizontalAlignment: Text.AlignLeft; maximumLineCount: 1; elide: Text.ElideRight; Layout.fillWidth: true }
            PlainText { text: (root.snapshot.account ? root.snapshot.account.username : root.snapshot.userId) || ""; color: root.dim; maximumLineCount: 1; elide: Text.ElideRight; Layout.maximumWidth: Style.space(panel.wide ? 300 : 120) }
            Picture { visible: !!root.snapshot.account && !!root.snapshot.account.avatar; source: visible ? root.picture(root.snapshot.account.avatar) : ""; radius: width / 2; Layout.preferredWidth: Style.space(28); Layout.preferredHeight: Style.space(28) }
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
          GridLayout {
            visible: root.snapshot.signedIn
            // A hidden field would keep the focus and take what is typed after the session expired.
            enabled: root.snapshot.signedIn
            Layout.fillWidth: true
            Layout.topMargin: Style.spacing.md
            columns: panel.wide ? 2 : 1
            columnSpacing: Style.spacing.huge * 1.5
            rowSpacing: Style.spacing.lg
            ColumnLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              Layout.alignment: Qt.AlignTop
              spacing: Style.spacing.lg
              // The latest work: its cover, and the same cover blurred behind the card.
              Item {
                id: hero
                readonly property var work: root.snapshot.resume
                readonly property string cover: work ? root.picture(work.cover) : ""
                Layout.fillWidth: true
                implicitHeight: heroRow.implicitHeight + Style.spacing.xxl * 2
                Item {
                  anchors.fill: parent
                  clip: true
                  layer.enabled: Style.cornerRadius > 0
                  layer.effect: MultiEffect { maskEnabled: true; maskSource: heroMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                  Rectangle { anchors.fill: parent; color: Style.selectedAccentFill }
                  Picture {
                    anchors { fill: parent; margins: -Style.space(24) }
                    visible: ready
                    source: hero.cover
                    radius: 0
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 48; autoPaddingEnabled: false }
                  }
                  // Keeps the text readable on any cover and any theme.
                  Rectangle { anchors.fill: parent; color: Util.alpha(Commons.Color.popups.background, 0.62) }
                  Rectangle { anchors.fill: parent; radius: Style.cornerRadius; color: "transparent"; border.width: 1; border.color: Util.alpha(Commons.Color.popups.text, 0.2) }
                }
                Rectangle { id: heroMask; anchors.fill: parent; radius: Style.cornerRadius; visible: false; layer.enabled: Style.cornerRadius > 0 }
                RowLayout {
                  id: heroRow
                  anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Style.spacing.xxl }
                  spacing: Style.spacing.xxxl
                  Picture { visible: !!hero.work; source: hero.cover; title: hero.work ? hero.work.title : ""; Layout.preferredWidth: Style.space(100); Layout.preferredHeight: Style.space(150) }
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Style.spacing.md
                    PlainText { visible: !!hero.work; text: hero.work ? hero.work.title : ""; horizontalAlignment: Text.AlignLeft; font.bold: true; font.pixelSize: Style.font.heading; maximumLineCount: 3; elide: Text.ElideRight; Layout.fillWidth: true }
                    PlainText { visible: text !== ""; text: hero.work && hero.work.when || ""; horizontalAlignment: Text.AlignLeft; color: root.dim; font.pixelSize: Style.font.bodySmall; Layout.fillWidth: true }
                    ActionButton { primary: true; Layout.topMargin: Style.spacing.md; Layout.fillWidth: true; iconText: "󰏫"; text: strings.t(hero.work ? "continue" : "start"); onClicked: root.openPath(hero.work ? hero.work.path : "/workshop") }
                  }
                }
              }
              RowLayout {
                id: shelf
                readonly property var works: root.snapshot.recent || []
                visible: works.length > 0
                Layout.fillWidth: true
                Layout.topMargin: Style.spacing.md
                spacing: Style.spacing.xxl
                Repeater {
                  model: shelf.works
                  PictureLink {
                    required property var modelData
                    // From the shelf, because rounding gives neighbors different widths.
                    pictureHeight: Math.max(0, Math.round((shelf.width - shelf.spacing * 3) / 4 * 1.5))
                    source: root.picture(modelData.cover)
                    cover: modelData.title
                    text: modelData.title
                    detail: modelData.when || ""
                    onClicked: root.openPath(modelData.path)
                  }
                }
                // Keep one or two covers at shelf size instead of stretching them.
                Repeater { model: Math.max(0, 4 - shelf.works.length); Item { Layout.fillWidth: true; Layout.preferredWidth: 1 } }
              }
              SectionHeader {
                title: strings.t("diary")
                PlainText { visible: !!root.snapshot.diary && root.snapshot.diary.streak > 1; text: "󰈸 " + (visible ? Commons.I18n.formatNumber(root.snapshot.diary.streak) : ""); color: Commons.Color.accent; font.bold: true }
              }
              // Oldest day first. LU servers before the week view send only today and yesterday.
              RowLayout {
                id: week
                readonly property var days: root.snapshot.diary ? (root.snapshot.diary.week || root.snapshot.diary.entries || []).slice().reverse() : []
                readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
                Layout.fillWidth: true
                Layout.fillHeight: false
                spacing: Style.spacing.md
                Repeater {
                  model: week.days
                  ActionButton {
                    required property var modelData
                    readonly property var day: new Date(modelData.date + "T12:00:00")
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    horizontalPadding: Style.spacing.xs
                    text: week.locale.dayName(day.getDay(), Locale.ShortFormat)
                    iconText: modelData.started ? "󰄬" : ""
                    iconSize: Style.font.body
                    fontSize: Style.font.bodySmall
                    foreground: modelData.started ? Commons.Color.accent : root.dim
                    background: modelData.started ? Style.selectedAccentFill : "transparent"
                    tooltipText: day.toLocaleDateString(week.locale, Locale.LongFormat)
                    Accessible.name: tooltipText + ": " + strings.t(modelData.started ? "continue" : "start")
                    onClicked: root.openPath(modelData.path)
                  }
                }
              }
              RowLayout {
                id: today
                readonly property var entry: week.days.length ? week.days[week.days.length - 1] : null
                visible: !!entry
                Layout.fillWidth: true
                spacing: Style.spacing.controlGap
                ActionButton { Layout.fillWidth: true; iconText: "󰃭"; primary: !!root.snapshot.diary && root.snapshot.diary.due; text: (today.entry && today.entry.date === root.localToday() ? strings.t("today") + ": " : "") + strings.t(today.entry && today.entry.started ? "continue" : "start"); onClicked: root.openPath(today.entry.path) }
              }
              // Snoozing only delays the desktop reminder, so offer it only while one can come.
              ActionButton {
                visible: !!root.snapshot.diary && root.snapshot.diary.due && !root.snapshot.diary.snoozed && !root.isQueued("snooze", undefined) && root.setting("diaryReminders", false) && root.setting("backgroundRefresh", true)
                Layout.alignment: Qt.AlignRight
                iconText: "󰒲"
                text: strings.t("snooze")
                onClicked: root.invoke("snooze")
              }
              Loader { active: panel.wide; visible: active; sourceComponent: blogSection; Layout.fillWidth: true }
            }
            ColumnLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              Layout.alignment: Qt.AlignTop
              spacing: Style.spacing.lg
              SectionHeader { first: panel.wide; title: strings.t("scratchpad"); linkText: strings.t("open"); onClicked: root.openPath("/user/scratchpad") }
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
                enabled: !root.snapshot.pending && !root.isQueued("capture")
                background: BorderSurface {
                  id: captureBorder
                  color: Style.controlFill(capture.activeFocus, capture.hovered, Commons.Color.popups.text, Commons.Color.accent)
                  borderSpec: Border.controlSpec(capture.activeFocus ? "focus" : (capture.hovered ? "hover-cursor" : "normal"), Commons.Color.popups.text, Commons.Color.accent)
                  radius: Style.cornerRadius
                }
                Component.onCompleted: { root.loadingDraft = true; text = root.snapshot.draft || ""; root.loadingDraft = false }
                onTextChanged: if (!root.loadingDraft && root.snapshot.signedIn) { root.dirtyDraft = true; draftTimer.restart() }
                Keys.onTabPressed: nextItemInFocusChain().forceActiveFocus(Qt.TabFocusReason)
                Keys.onPressed: function(event) { if (saveCapture.enabled && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && event.modifiers & Qt.ControlModifier) { saveCapture.clicked(); event.accepted = true } }
                Timer { id: draftTimer; interval: 400; onTriggered: if (root.dirtyDraft) root.invoke("draft", {text: capture.text}) }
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
                ActionButton { id: saveCapture; text: strings.t("add"); Accessible.name: strings.t("capture"); iconText: "󰐕"; iconSize: Style.font.body; primary: ready; ready: capture.text.trim() !== "" && !root.isQueued("capture"); onClicked: { draftTimer.stop(); root.invoke("capture", {text: capture.text}) } }
              }
              SectionHeader { title: strings.t("tasks"); linkText: strings.t("open"); onClicked: root.openPath("/user/tasks") }
              RowLayout {
                Layout.fillWidth: true
                spacing: Style.spacing.controlGap
                TextField { id: newTask; foreground: Commons.Color.popups.text; Layout.fillWidth: true; maximumLength: 500; placeholderText: strings.t("taskAdd"); readOnly: root.addingTask; onTextEdited: { root.taskId = ""; root.taskOwner = root.snapshot.userId || "" } onAccepted: if (addTask.ready) addTask.clicked() }
                ActionButton { id: addTask; text: strings.t("add"); Accessible.name: strings.t("taskAdd"); iconText: "󰐕"; iconSize: Style.font.body; primary: ready; ready: newTask.text.trim() !== "" && !root.addingTask; onClicked: root.invoke("taskAdd", {id: root.taskId || (root.taskId = "desktop-" + Date.now() + "-" + Math.random().toString(36).slice(2)), text: newTask.text}) }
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
                    // Mirroring swaps the side in RTL.
                    Layout.leftMargin: -Math.floor((size - fontSize) / 2)
                    foreground: Commons.Color.accent
                    focusable: true
                    tooltipText: strings.t("done")
                    Accessible.role: Accessible.CheckBox
                    Accessible.checkable: true
                    Accessible.checked: task.completing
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
                Accessible.name: strings.t("tasks") + " " + text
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
                  Layout.fillHeight: false
                  LinkRow { pictured: true; picture: root.picture(notification.modelData.image); text: notification.modelData.title; detail: notification.modelData.when || ""; unread: notification.unread; onClicked: root.openPath(notification.modelData.path) }
                  ActionButton { visible: notification.unread; Layout.fillHeight: true; iconText: "󰄬"; tooltipText: strings.t("read"); Accessible.name: tooltipText + ": " + notification.modelData.title; onClicked: root.invoke("read", {id: notification.modelData.id}) }
                }
              }
              Loader { active: !panel.wide; visible: active; sourceComponent: blogSection; Layout.fillWidth: true }
            }
          }
        }
      }
    }
  }
}
