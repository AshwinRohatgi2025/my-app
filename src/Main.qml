import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQuick.Dialogs
import QtWebEngine

ApplicationWindow {
 id: win
 visible: true
 width: 1320; height: 860
 minimumWidth: 800; minimumHeight: 540
 title: "lazycord" + (web.title ? " — " + web.title : "")
 color: "#1a1b26"
 Material.theme: Material.Dark
 Material.accent: theme.accent
 Material.roundedScale: theme.radius
 font.family: backend.monospaceFont
 font.pixelSize: 12
 property string notice: ""
 property bool loadFailed: false
 property var fileRequest: null
 property var transfers: []
 property var permissionQueue: []
 property var activePermission: null
 property var captureRequest: null
 property bool allowClose: false
 property bool pttArming: false
 property int pageGeneration: 0
 property var commands: [
  {label: qsTr("Focus message composer"), key: "Ctrl+L", action: "compose"},
  {label: qsTr("Direct messages"), key: "Alt+Home", action: "home"},
  {label: qsTr("Toggle LazyVim theme"), key: "Ctrl+Shift+T", action: "theme"},
  {label: qsTr("Reload Discord"), key: "Ctrl+R", action: "reload"},
  {label: qsTr("Zoom in"), key: "Ctrl++", action: "in"},
  {label: qsTr("Zoom out"), key: "Ctrl+-", action: "out"},
  {label: qsTr("Reset zoom"), key: "Ctrl+0", action: "reset"},
  {label: qsTr("Keyboard shortcuts"), key: "F1", action: "help"},
  {label: qsTr("Open Discord in browser"), key: "", action: "browser"},
  {label: qsTr("Global push-to-talk"), key: "", action: "ptt"},
  {label: qsTr("Downloads"), key: "Ctrl+J", action: "downloads"},
  {label: qsTr("Connection diagnostics"), key: "", action: "diagnostics"},
  {label: qsTr("Check for updates"), key: "", action: "updates"},
  {label: qsTr("Quit"), key: "Ctrl+Q", action: "quit"}
 ]
 function tell(message) { notice = message; noticeTimer.restart() }
 function home() { if (!backend.demo) web.url = "https://discord.com/channels/@me" }
 function execute(action) {
  commandMenu.close()
  switch(action) {
   case "compose": web.runJavaScript("document.querySelector('[role=textbox][contenteditable=true],textarea')?.focus()"); web.forceActiveFocus(); break
   case "home": home(); break
   case "theme": backend.themed = !backend.themed; break
   case "reload": web.reload(); break
   case "in": backend.zoom += 0.1; break
   case "out": backend.zoom -= 0.1; break
   case "reset": backend.zoom = 1; break
   case "help": help.open(); break
   case "browser": backend.openExternal(backend.internalUrl(web.url) ? web.url : "https://discord.com/app"); break
   case "ptt": pttDialog.open(); break
   case "downloads": downloadsDialog.open(); break
   case "diagnostics": diagnosticsText.text = traffic.report(); diagnostics.open(); break
   case "updates": updateRepository.text = updates.repository; updatesDialog.open(); break
   case "quit": quitDialog.open(); break
  }
 }
 function nextPermission() {
  if (activePermission || permissionQueue.length === 0) return
  activePermission = permissionQueue.shift()
  permissionDialog.open()
 }
 function permissionName(type) {
  switch(type) {
   case WebEnginePermission.PermissionType.MediaAudioCapture: return qsTr("microphone")
   case WebEnginePermission.PermissionType.MediaVideoCapture: return qsTr("camera")
   case WebEnginePermission.PermissionType.MediaAudioVideoCapture: return qsTr("microphone and camera")
   case WebEnginePermission.PermissionType.DesktopVideoCapture: return qsTr("screen capture")
   case WebEnginePermission.PermissionType.DesktopAudioVideoCapture: return qsTr("screen and audio capture")
   case WebEnginePermission.PermissionType.Notifications: return qsTr("desktop notifications")
   case WebEnginePermission.PermissionType.ClipboardReadWrite: return qsTr("clipboard")
   default: return qsTr("requested device")
  }
 }
 function chosen(paths) {
  if (fileRequest) {
   if (paths.length) fileRequest.dialogAccept(paths); else fileRequest.dialogReject()
   fileRequest = null
  }
 }
 function pickFile(save, multiple, suggested, directory) {
  if (isLinux) backend.chooseFile(save, multiple, suggested, directory)
  else if (directory) folderPicker.open()
  else {
   platformPicker.fileMode = save ? FileDialog.SaveFile : multiple ? FileDialog.OpenFiles : FileDialog.OpenFile
   platformPicker.open()
  }
 }
 function navigate(url) {
  const target = backend.channelUrl(url)
  if (target.toString() !== "") web.url = target
 }
 function newWindow(request) {
  if (!request.userInitiated) return
  if (!backend.authPopup(request.requestedUrl)) { backend.openExternal(request.requestedUrl); return }
  const window = authComponent.createObject(win, {profile: web.profile}) as AuthWindow
  if (!window) { tell(qsTr("Could not open the account connection window.")); return }
  window.channelRequested.connect(win.navigate)
  request.openIn(window.browserView)
 }
 onClosing: function(close) {
  if (allowClose) return
  close.accepted = false
  if (desktop.trayAvailable) win.hide()
  else quitDialog.open()
 }
 function setPushToTalk(enabled) {
  if (!enabled) { pushToTalk.setEnabled(false); return }
  if (web.loading || !backend.internalUrl(web.url)) { tell(qsTr("Wait for Discord to finish loading first.")); return }
  const generation = pageGeneration
  pttArming = true
  web.runJavaScript("Boolean(window.__lazycordMicrophoneGate && window.__lazycordMicrophoneGate.configure(true,false))", WebEngineScript.MainWorld, function(ready) {
   win.pttArming = false
   if (generation !== win.pageGeneration) return
   if (ready) pushToTalk.setEnabled(true)
   else win.tell(qsTr("Leave voice and microphone preview before enabling push-to-talk, then try again."))
  })
 }
 function syncPushToTalk() {
  const enabled = pushToTalk.enabled ? "true" : "false"
  const held = pushToTalk.held ? "true" : "false"
  web.runJavaScript("Boolean(window.__lazycordMicrophoneGate && window.__lazycordMicrophoneGate.configure(" + enabled + "," + held + "))", WebEngineScript.MainWorld, function(applied) {
   if (!applied && pushToTalk.enabled && !web.loading) win.tell(qsTr("The microphone gate is not ready. Leave voice before enabling this mode."))
  })
 }
 Connections {
  target: pushToTalk
  function onChanged() { win.syncPushToTalk() }
 }
 Component { id: authComponent; AuthWindow {} }
 Connections {
  target: desktop
  function onQuitRequested() { desktop.showWindow(); quitDialog.open() }
  function onError(message) { win.tell(message) }
 }
 FolderDialog {
  id: folderPicker
  onAccepted: win.chosen([backend.localFilePath(selectedFolder)])
  onRejected: win.chosen([])
 }
 Timer { id: noticeTimer; interval: 7000; onTriggered: notice = "" }
 Connections {
  target: backend
  function onChanged() { web.runJavaScript(backend.script, WebEngineScript.ApplicationWorld) }
  function onError(message) { win.tell(message) }
  function onFilesChosen(paths) { win.chosen(paths) }
 }
 FileDialog {
  id: platformPicker
  onAccepted: win.chosen(selectedFiles.map(function(url) { return backend.localFilePath(url) }))
  onRejected: win.chosen([])
 }
 Shortcut { sequence: "Ctrl+J"; context: Qt.ApplicationShortcut; onActivated: execute("downloads") }
 Shortcut { sequence: "Ctrl+P"; context: Qt.ApplicationShortcut; onActivated: commandMenu.open() }
 Shortcut { sequence: "Ctrl+K"; context: Qt.ApplicationShortcut; onActivated: commandMenu.open() }
 Shortcut { sequence: "Ctrl+L"; context: Qt.ApplicationShortcut; onActivated: execute("compose") }
 Shortcut { sequence: "Ctrl+R"; context: Qt.ApplicationShortcut; onActivated: execute("reload") }
 Shortcut { sequence: "Ctrl+Shift+T"; context: Qt.ApplicationShortcut; onActivated: execute("theme") }
 Shortcut { sequence: "Ctrl+Q"; context: Qt.ApplicationShortcut; onActivated: execute("quit") }
 Shortcut { sequence: "F1"; context: Qt.ApplicationShortcut; onActivated: help.open() }
 Shortcut { sequence: "Alt+Home"; context: Qt.ApplicationShortcut; onActivated: home() }
 Shortcut { sequence: "Alt+Left"; context: Qt.ApplicationShortcut; onActivated: web.goBack() }
 Shortcut { sequence: "Alt+Right"; context: Qt.ApplicationShortcut; onActivated: web.goForward() }
 Shortcut { sequences: ["Ctrl+=", "Ctrl++"]; context: Qt.ApplicationShortcut; onActivated: execute("in") }
 Shortcut { sequence: "Ctrl+-"; context: Qt.ApplicationShortcut; onActivated: execute("out") }
 Shortcut { sequence: "Ctrl+0"; context: Qt.ApplicationShortcut; onActivated: execute("reset") }

 ColumnLayout {
  anchors.fill: parent
  spacing: 0
  LayoutMirroring.enabled: (translator.language, Qt.locale().textDirection === Qt.RightToLeft)
  LayoutMirroring.childrenInherit: true
  Rectangle {
   Layout.fillWidth: true; Layout.preferredHeight: 48; color: "#13131a"
   RowLayout {
    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 12; spacing: 14
    Label { text: ">_"; color: "#9ece6a"; font.pixelSize: 18 }
    Label { text: "lazycord"; color: "#c0caf5"; font.bold: true; font.pixelSize: 15 }
    Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 20; color: "#292e42" }
    Label { text: backend.demo ? qsTr("~/discord / offline demo") : "~/discord / " + (backend.internalUrl(web.url) ? web.url.toString().replace("https://discord.com/", "") : qsTr("connecting")); color: "#7982a9"; Layout.fillWidth: true; elide: Text.ElideMiddle }
    ToolButton { text: "←"; enabled: web.canGoBack; onClicked: web.goBack(); Accessible.name: qsTr("Back") }
    ToolButton { text: "↻"; onClicked: web.reload(); Accessible.name: qsTr("Reload") }
    Button { text: qsTr("Commands") + "  Ctrl+P"; flat: true; onClicked: commandMenu.open() }
   }
  }
  Item {
   Layout.fillWidth: true; Layout.fillHeight: true
   WebEngineView {
    id: web
    objectName: "discordView"
    anchors.fill: parent
    backgroundColor: "#1a1b26"
    url: backend.demo ? "qrc:/demo.html" : launchUrl
    zoomFactor: backend.zoom
    profile: WebEngineProfile {
     objectName: "discordProfile"
     storageName: backend.demo ? "" : "lazycord"
     offTheRecord: backend.demo
     persistentStoragePath: backend.demo ? "" : backend.storagePath
     cachePath: backend.demo ? "" : backend.cachePath
     persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
     persistentPermissionsPolicy: WebEngineProfile.StoreInMemory
     onPresentNotification: function(notification) { desktop.present(notification) }
     onDownloadRequested: function(item) {
      win.transfers = win.transfers.filter(function(download) { return !download.isFinished }).concat([item])
      // Qt requires the request to be accepted during this signal.
      // Keep its default Downloads path and collision-safe suggested name.
      item.accept()
      win.tell(qsTr("Downloading %1 to %2").arg(item.downloadFileName).arg(item.downloadDirectory))
     }
     onDownloadFinished: function(item) {
      win.tell(item.state === WebEngineDownloadRequest.DownloadCompleted ? qsTr("Saved %1").arg(item.downloadFileName) : qsTr("Download stopped: %1").arg(item.interruptReasonString))
      // Completed requests remain owned by the profile; retain the active list only.
      win.transfers = win.transfers.filter(function(download) { return download !== item })
     }
    }
    userScripts.collection: [backend.userScript, pushToTalk.script]
    settings.fullScreenSupportEnabled: true
    settings.screenCaptureEnabled: true
    settings.playbackRequiresUserGesture: false
    settings.localContentCanAccessRemoteUrls: false
    settings.localContentCanAccessFileUrls: false
    onNavigationRequested: function(request) {
     if (!request.isMainFrame) return
     if (backend.internalUrl(request.url) || (backend.demo && request.url.toString() === "qrc:/demo.html")) return
     request.action = WebEngineNavigationRequest.IgnoreRequest
     if (request.navigationType === WebEngineNavigationRequest.LinkClickedNavigation) backend.openExternal(request.url)
     else win.tell(qsTr("Navigation outside Discord was blocked. Open the link in your browser."))
    }
    onNewWindowRequested: function(request) { win.newWindow(request) }
    onLoadingChanged: function(request) {
     if (request.status === WebEngineView.LoadStartedStatus) { win.loadFailed = false; win.pageGeneration++; win.pttArming = false; pushToTalk.release() }
     if (request.status === WebEngineView.LoadSucceededStatus) win.syncPushToTalk()
     if (request.status === WebEngineView.LoadFailedStatus && request.errorCode !== -3) {
      win.loadFailed = true
      win.tell(qsTr("Could not load Discord: %1").arg(request.errorString))
     }
    }
    onRenderProcessTerminated: function(status, code) { pushToTalk.release(); win.loadFailed = true; win.tell(qsTr("Discord's renderer stopped (%1). Reload to reconnect.").arg(code)) }
    onPermissionRequested: function(permission) {
     const allowed = [WebEnginePermission.PermissionType.MediaAudioCapture, WebEnginePermission.PermissionType.MediaVideoCapture,
      WebEnginePermission.PermissionType.MediaAudioVideoCapture, WebEnginePermission.PermissionType.DesktopVideoCapture,
      WebEnginePermission.PermissionType.DesktopAudioVideoCapture, WebEnginePermission.PermissionType.ClipboardReadWrite,
      WebEnginePermission.PermissionType.Notifications]
     if (!backend.internalUrl(permission.origin) || allowed.indexOf(permission.permissionType) < 0) { permission.deny(); return }
     if (permission.permissionType === WebEnginePermission.PermissionType.Notifications && !desktop.notificationsAvailable) {
      permission.deny(); win.tell(qsTr("Desktop notifications are unavailable on this system.")); return
     }
     win.permissionQueue.push(permission); win.nextPermission()
    }
    onDesktopMediaRequested: function(request) {
     if (win.captureRequest || !backend.internalUrl(web.url)) { request.cancel(); return }
     win.captureRequest = request; screenDialog.open()
    }
    onFileDialogRequested: function(request) {
     request.accepted = true
     if (win.fileRequest) { request.dialogReject(); win.tell(qsTr("Finish the current file operation first.")); return }
     win.fileRequest = request
     win.pickFile(request.mode === FileDialogRequest.FileModeSave, request.mode === FileDialogRequest.FileModeOpenMultiple, request.defaultFileName, request.mode === FileDialogRequest.FileModeUploadFolder)
    }
    onFullScreenRequested: function(request) { request.accept(); if (request.toggleOn) win.showFullScreen(); else win.showNormal() }
   }
   Rectangle { anchors.top: parent.top; width: parent.width * web.loadProgress / 100; height: 2; visible: web.loading; color: "#7aa2f7" }
   Rectangle {
    anchors.fill: parent; visible: win.loadFailed; color: "#1a1b26"
    Column {
     anchors.centerIn: parent; spacing: 18; width: Math.min(520, parent.width - 80)
     Label { text: qsTr("Connection interrupted"); font.pixelSize: 24; color: "#c0caf5" }
     Label { width: parent.width; text: qsTr("Discord could not be reached. Check your connection and try again."); wrapMode: Text.WordWrap; color: "#7982a9" }
     Button { text: qsTr("Reconnect"); onClicked: web.reload() }
    }
   }
  }
  Rectangle {
   Layout.fillWidth: true; Layout.preferredHeight: win.notice ? 58 : 29; color: "#16161e"
   ColumnLayout {
    anchors.fill: parent; spacing: 0
    Label { visible: win.notice !== ""; text: win.notice; color: "#e0af68"; Layout.fillWidth: true; Layout.leftMargin: 14; elide: Text.ElideRight }
    RowLayout {
     Layout.fillWidth: true; Layout.leftMargin: 0; Layout.rightMargin: 14; spacing: 14
     Rectangle { Layout.preferredWidth: 100; Layout.fillHeight: true; color: backend.themed ? "#7aa2f7" : "#565f89"; Label { anchors.centerIn: parent; text: backend.themed ? "LAZYVIM" : "DEFAULT"; color: "#13131a"; font.bold: true } }
     Label { text: backend.demo ? qsTr("DEMO · sample messages") : web.loading ? qsTr("CONNECTING") : qsTr("DISCORD WEB"); color: "#9ece6a" }
     Item { Layout.fillWidth: true }
     ToolButton { visible: pushToTalk.enabled; text: pushToTalk.active ? (pushToTalk.held ? qsTr("PTT: LIVE") : qsTr("PTT: MUTED")) : qsTr("PTT: SETUP"); onClicked: pttDialog.open(); font.pixelSize: 11 }
     Label { text: "Qt / WebEngine"; color: "#565f89" }
     Label { text: Math.round(backend.zoom*100).toLocaleString(Qt.locale(), 'f', 0) + "%"; color: "#bb9af7" }
     Label { text: "F1 " + qsTr("help"); color: "#7982a9" }
    }
   }
  }
 }
 Popup {
  id: commandMenu
  objectName: "commandPalette"
  width: Math.min(640, win.width-80); x: (win.width-width)/2; y: Math.min(130, win.height/5)
  modal: true; focus: true; padding: 16
  background: Rectangle { color: "#1f2335"; border.color: "#7aa2f7"; radius: theme.radius }
  onOpened: { query.text = ""; query.forceActiveFocus() }
  onClosed: web.forceActiveFocus()
  ColumnLayout {
   width: parent.width; spacing: 10
   Label { text: qsTr("COMMANDS"); color: "#7aa2f7"; font.bold: true }
   TextField {
    id: query; objectName: "commandQuery"; Layout.fillWidth: true; placeholderText: qsTr("Find a command…")
    Keys.onDownPressed: choices.currentIndex = Math.min(choices.count-1, choices.currentIndex+1)
    Keys.onUpPressed: choices.currentIndex = Math.max(0, choices.currentIndex-1)
    onTextChanged: choices.currentIndex = 0
    onAccepted: { if (choices.count) win.execute(choices.model[choices.currentIndex].action) }
   }
   ListView {
    id: choices; objectName: "commandChoices"; Layout.fillWidth: true; Layout.preferredHeight: Math.min(330, count*38); clip: true
    model: win.commands.filter(function(c) { return c.label.toLowerCase().includes(query.text.toLowerCase()) })
    currentIndex: 0
    delegate: Rectangle {
     required property var modelData
     required property int index
     width: choices.width; height: 38; color: index === choices.currentIndex ? "#292e42" : "transparent"
     RowLayout {
      anchors.fill: parent; anchors.margins: 8
      Label { text: modelData.label; color: index === choices.currentIndex ? "#c0caf5" : "#a9b1d6"; Layout.fillWidth: true }
      Label { text: modelData.key; color: "#7982a9" }
     }
     MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: choices.currentIndex = index; onClicked: win.execute(modelData.action) }
    }
   }
   Label { visible: choices.count === 0; text: qsTr("No matching commands"); color: "#7982a9" }
   Label { text: qsTr("↑ ↓ select    Enter run    Esc close"); color: "#565f89" }
  }
 }
 Dialog {
  id: help; anchors.centerIn: parent; width: Math.min(620, win.width-60); modal: true; title: qsTr("Keyboard shortcuts"); standardButtons: Dialog.Close
  contentItem: ColumnLayout {
   Repeater {
    model: win.commands.filter(function(c) { return c.key !== "" })
    RowLayout { required property var modelData; Label { text: modelData.label; Layout.fillWidth: true } Label { text: modelData.key; color: "#7aa2f7" } }
   }
   Label { text: qsTr("Alt+← / Alt+→  Back / forward\nDiscord's own shortcuts also work inside the page."); color: "#7982a9"; wrapMode: Text.WordWrap; Layout.fillWidth: true }
  }
 }
 Dialog {
  id: permissionDialog; anchors.centerIn: parent; width: Math.min(520, win.width-60); modal: true
  title: qsTr("Allow access?"); standardButtons: Dialog.Yes | Dialog.No; closePolicy: Popup.NoAutoClose
  Label { width: parent.width; wrapMode: Text.WordWrap; text: qsTr("Discord is requesting access to your %1. Allow it for this session?").arg(win.activePermission ? win.permissionName(win.activePermission.permissionType) : "") }
  onAccepted: { if (win.activePermission) win.activePermission.grant(); win.activePermission = null; Qt.callLater(win.nextPermission) }
  onRejected: { if (win.activePermission) win.activePermission.deny(); win.activePermission = null; Qt.callLater(win.nextPermission) }
 }
 Dialog {
  id: screenDialog; anchors.centerIn: parent; width: Math.min(580, win.width-60); modal: true; title: qsTr("Choose what to share"); standardButtons: Dialog.Cancel
  onRejected: { if (win.captureRequest) win.captureRequest.cancel(); win.captureRequest = null }
  contentItem: ColumnLayout {
   Label { text: qsTr("Only the source you choose will be shared."); color: "#7982a9" }
   Repeater {
    model: win.captureRequest ? win.captureRequest.screensModel : null
    Button { required property var model; required property int index; text: model.display; Layout.fillWidth: true; onClicked: { win.captureRequest.selectScreen(win.captureRequest.screensModel.index(index,0)); win.captureRequest = null; screenDialog.close() } }
   }
   Repeater {
    model: win.captureRequest ? win.captureRequest.windowsModel : null
    Button { required property var model; required property int index; text: model.display; Layout.fillWidth: true; onClicked: { win.captureRequest.selectWindow(win.captureRequest.windowsModel.index(index,0)); win.captureRequest = null; screenDialog.close() } }
   }
  }
 }
 Dialog {
  id: pttDialog; anchors.centerIn: parent; width: Math.min(650, win.width-60); modal: true
  title: qsTr("Global push-to-talk (experimental)"); standardButtons: Dialog.Close
  contentItem: ColumnLayout {
   Label { text: qsTr("Enable this mode before joining voice. Keep Discord's input mode set to Voice Activity. Audio is silenced until you hold the registered shortcut; Discord's own mute still applies."); Layout.fillWidth: true; wrapMode: Text.WordWrap }
   Button { text: pushToTalk.enabled ? qsTr("Turn off push-to-talk") : qsTr("Set up global shortcut"); enabled: !pushToTalk.busy && !win.pttArming && !backend.demo; onClicked: win.setPushToTalk(!pushToTalk.enabled) }
   Button { text: qsTr("Retry shortcut setup"); visible: pushToTalk.enabled && !pushToTalk.active; enabled: !pushToTalk.busy && !win.pttArming && !backend.demo; onClicked: win.setPushToTalk(true) }
   Label { text: pushToTalk.status; Layout.fillWidth: true; wrapMode: Text.WordWrap }
   Label { visible: pushToTalk.enabled; text: pushToTalk.active ? (pushToTalk.held ? qsTr("TRANSMITTING") : qsTr("MICROPHONE GATED")) : qsTr("Shortcut unavailable. Microphone stays gated until you turn this mode off."); color: pushToTalk.held ? "#9ece6a" : "#e0af68"; Layout.fillWidth: true; wrapMode: Text.WordWrap }
   Label { text: qsTr("Windows: Ctrl+Alt+Space. macOS: Control+Option+Space. Linux: select the shortcut in the desktop portal. Device compatibility and background transmission need live testing."); color: "#7982a9"; Layout.fillWidth: true; wrapMode: Text.WordWrap }
  }
 }
 Dialog {
  id: downloadsDialog; anchors.centerIn: parent; width: Math.min(620, win.width-60); modal: true
  title: qsTr("Downloads"); standardButtons: Dialog.Close
  contentItem: ColumnLayout {
   Label { visible: win.transfers.length === 0; text: qsTr("No active downloads. Completed files are in your Downloads folder."); wrapMode: Text.WordWrap; Layout.fillWidth: true }
   Repeater {
    model: win.transfers
    ColumnLayout {
     required property var modelData
     Layout.fillWidth: true
     Label { text: modelData.downloadFileName; Layout.fillWidth: true; elide: Text.ElideMiddle }
     ProgressBar { Layout.fillWidth: true; indeterminate: modelData.totalBytes <= 0; from: 0; to: Math.max(1, modelData.totalBytes); value: modelData.receivedBytes }
     RowLayout {
      Label { text: qsTr("%1 KiB received").arg(Math.round(modelData.receivedBytes/1024)); Layout.fillWidth: true }
      Button { text: modelData.isPaused ? qsTr("Resume") : qsTr("Pause"); onClicked: modelData.isPaused ? modelData.resume() : modelData.pause() }
      Button { text: qsTr("Cancel"); onClicked: modelData.cancel() }
     }
    }
   }
  }
 }
 Dialog {
  id: diagnostics; anchors.centerIn: parent; width: Math.min(720, win.width-60); modal: true
  title: qsTr("Connection diagnostics"); standardButtons: Dialog.Close
  contentItem: ColumnLayout {
   Label { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: qsTr("Check access to Discord without sending credentials. This does not test messages or calls.") }
   Button { text: qsTr("Check Discord connection"); enabled: !connectionProbe.running; onClicked: connectionProbe.check() }
   Label { text: connectionProbe.summary; Layout.fillWidth: true; wrapMode: Text.WordWrap }
   Label { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: qsTr("Request counts include only origins, without tokens, message contents, or URL paths. Request attempts do not establish successful responses."); color: "#7982a9" }
   ScrollView {
    Layout.fillWidth: true; Layout.preferredHeight: 220
    TextArea { id: diagnosticsText; readOnly: true; selectByMouse: true; font.family: backend.monospaceFont; wrapMode: TextEdit.WrapAnywhere }
   }
   RowLayout {
    Button { text: qsTr("Refresh"); onClicked: diagnosticsText.text = traffic.report() }
    Button { text: qsTr("Clear counts"); onClicked: { traffic.clear(); diagnosticsText.text = traffic.report() } }
   }
  }
 }
 Dialog {
  id: updatesDialog; anchors.centerIn: parent; width: Math.min(600, win.width-60); modal: true
  title: qsTr("Updates"); standardButtons: Dialog.Close
  contentItem: ColumnLayout {
   Label { text: qsTr("Choose the GitHub repository that publishes your Lazycord builds."); Layout.fillWidth: true; wrapMode: Text.WordWrap }
   TextField { id: updateRepository; Layout.fillWidth: true; placeholderText: qsTr("owner/repository"); enabled: !updates.running }
   Button { text: qsTr("Check for updates"); enabled: !updates.running; onClicked: { updates.repository = updateRepository.text; if (updates.repository === updateRepository.text.trim()) updates.check() } }
   Label { text: updates.summary; Layout.fillWidth: true; wrapMode: Text.WordWrap }
   Button { text: qsTr("Open release downloads"); visible: updates.releasePage.toString() !== ""; onClicked: backend.openExternal(updates.releasePage) }
   Label { text: qsTr("Updates open in your browser for installation. Automatic replacement is not configured."); color: "#7982a9"; Layout.fillWidth: true; wrapMode: Text.WordWrap }
  }
 }
 Dialog {
  id: quitDialog; anchors.centerIn: parent; modal: true; title: qsTr("Quit lazycord?"); standardButtons: Dialog.Yes | Dialog.No
  Label { text: qsTr("Active calls and uploads will stop.") }
  onAccepted: { win.allowClose = true; desktop.dismissNotification(); Qt.quit() }
 }
}
