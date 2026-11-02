import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtWebEngine

ApplicationWindow {
 id: auth
 width: 680; height: 780; minimumWidth: 480; minimumHeight: 500
 visible: true; title: qsTr("Account connection — Lazycord")
 Material.theme: Material.Dark
 property alias profile: browser.profile
 property alias browserView: browser
 signal channelRequested(url target)
 ColumnLayout {
  anchors.fill: parent; spacing: 0
  Rectangle {
   Layout.fillWidth: true; Layout.preferredHeight: 64; color: "#13131a"
   ColumnLayout {
    anchors.fill: parent; anchors.margins: 10; spacing: 4
    Label { text: qsTr("Account connection"); color: "#c0caf5" }
    Label { Layout.fillWidth: true; text: browser.url.toString().replace(/^(https:\/\/[^/]+).*$/, "$1"); color: "#7aa2f7"; elide: Text.ElideMiddle }
   }
  }
  WebEngineView {
   id: browser; Layout.fillWidth: true; Layout.fillHeight: true
   backgroundColor: "#1a1b26"
   onNavigationRequested: function(request) {
    if (!request.isMainFrame) return
    const channel = backend.channelUrl(request.url)
    if (channel.toString() !== "") {
     request.action = WebEngineNavigationRequest.IgnoreRequest
     auth.channelRequested(channel); auth.close(); return
    }
    const url = request.url.toString()
    if (url === "about:blank" || (url.startsWith("https://") && backend.externalUrl(request.url))) return
    request.action = WebEngineNavigationRequest.IgnoreRequest
   }
   onNewWindowRequested: function(request) { if (request.userInitiated) backend.openExternal(request.requestedUrl) }
   onPermissionRequested: function(permission) { permission.deny() }
   onWindowCloseRequested: auth.close()
  }
 }
 onClosing: Qt.callLater(function() { auth.destroy() })
}
