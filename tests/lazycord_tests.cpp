#include <QtTest>
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlComponent>
#include <QJSEngine>
#include <QQuickWindow>
#include <QQuickStyle>
#include <QWebEngineScript>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#include <QTemporaryDir>
#include <QFile>
#include <QStandardPaths>
#include <limits>
#include "../src/backend.h"
#include "../src/theme.h"
#include "../src/translator.h"
#include "../src/desktop.h"
#include "../src/connectionprobe.h"
#include "../src/updates.h"
#include "../src/traffic.h"
#include "../src/pushtotalk.h"

class LazycordTests : public QObject {
 Q_OBJECT
public slots:
 void receive(const QVariant &value) { m_result = value; m_received = true; }
private:
 QVariant m_result;
 bool m_received = false;
 QVariant js(QQmlApplicationEngine &engine, QObject *view, const QString &source) {
  m_received = false;
  auto callback = engine.evaluate("(function(value){testResult.receive(value);})");
  const bool called = QMetaObject::invokeMethod(view, "runJavaScript", Q_ARG(QString, source), Q_ARG(QJSValue, callback));
  if (!called) return {};
  QElapsedTimer timer; timer.start();
  while (!m_received && timer.elapsed() < 5000) QTest::qWait(20);
  if (!m_received) QTest::qFail("JavaScript callback timed out", __FILE__, __LINE__);
  return m_received ? m_result : QVariant();
 }
private slots:
 void navigationPolicy_data() {
  QTest::addColumn<QString>("url"); QTest::addColumn<bool>("internal"); QTest::addColumn<bool>("external");
  QTest::newRow("discord") << "https://discord.com/channels/@me" << true << true;
  QTest::newRow("standard port") << "https://discord.com:443/login" << true << true;
  QTest::newRow("host suffix spoof") << "https://discord.com.evil.example/login" << false << true;
  QTest::newRow("userinfo spoof") << "https://discord.com@evil.example/" << false << false;
  QTest::newRow("userinfo on discord") << "https://evil@discord.com/" << false << false;
  QTest::newRow("subdomain") << "https://support.discord.com/" << false << true;
  QTest::newRow("http") << "http://discord.com/" << false << true;
  QTest::newRow("nonstandard port") << "https://discord.com:444/" << false << true;
  QTest::newRow("javascript") << "javascript:alert(1)" << false << false;
  QTest::newRow("local file") << "file:///etc/passwd" << false << false;
  QTest::newRow("empty") << "" << false << false;
 }
 void navigationPolicy() {
  QFETCH(QString,url); QFETCH(bool,internal); QFETCH(bool,external);
  QCOMPARE(Backend::internalUrl(QUrl(url)),internal); QCOMPARE(Backend::externalUrl(QUrl(url)),external);
 }
 void zoomBounds() {
  Backend backend(true);
  backend.setZoom(99); QCOMPARE(backend.zoom(),2.0);
  backend.setZoom(-1); QCOMPARE(backend.zoom(),0.5);
  backend.setZoom(std::numeric_limits<double>::quiet_NaN()); QCOMPARE(backend.zoom(),0.5);
 }
 void localFilePaths() {
  Backend backend(true);
#ifdef Q_OS_WIN
  const QString local = "C:/Users/Example/Downloads/chat #1 100%.png";
#else
  const QString local = "/tmp/chat #1 100%.png";
#endif
  QCOMPARE(backend.localFilePath(QUrl::fromLocalFile(local)), local);
  QCOMPARE(backend.localFilePath(QUrl("https://discord.com/attachment.png")), QString());
  QCOMPARE(backend.localFilePath(QUrl()), QString());
  // A remote Windows share must keep its server name when leaving the dialog.
  const QUrl share("file://fileserver/shared/chat%20%231.png");
  QCOMPARE(backend.localFilePath(share), QString("//fileserver/shared/chat #1.png"));
  QVERIFY(!backend.monospaceFont().isEmpty());
 }
 void injectedScript() {
  Backend backend(true);
  QJSEngine engine;
  auto stub = engine.evaluate(R"JS(
   var location={hostname:'discord.com',protocol:'https:'};
   var document={style:null,getElementById:function(){return this.style;},
    createElement:function(){return {remove:function(){document.style=null;}};},
    head:{appendChild:function(style){document.style=style;}}};
  )JS");
  QVERIFY(!stub.isError());
  QVERIFY(!engine.evaluate(backend.script()).isError());
  QVERIFY(engine.evaluate("document.style.textContent.includes('#1a1b26')").toBool());
  backend.setThemed(false);
  QVERIFY(!engine.evaluate(backend.script()).isError());
  QVERIFY(engine.evaluate("document.style===null").toBool());
  backend.setThemed(true);
  engine.evaluate("location.hostname='example.com'");
  QVERIFY(!engine.evaluate(backend.script()).isError());
  QVERIFY(engine.evaluate("document.style===null").toBool());
 }
 void qmlEnums() {
  QQmlEngine engine;
  QQmlComponent component(&engine);
  component.setData(R"QML(import QtQuick
   import QtWebEngine
   QtObject {
    property int microphone: WebEnginePermission.PermissionType.MediaAudioCapture
    property int clipboard: WebEnginePermission.PermissionType.ClipboardReadWrite
    property int world: WebEngineScript.ApplicationWorld
    property int completed: WebEngineDownloadRequest.DownloadCompleted
   })QML", QUrl());
  QScopedPointer<QObject> object(component.create());
  QVERIFY2(object, qPrintable(component.errorString()));
  QVERIFY(object->property("microphone").toInt()>0);
  QVERIFY(object->property("clipboard").toInt()>0);
  QCOMPARE(object->property("world").toInt(),1);
  QCOMPARE(object->property("completed").toInt(),2);
 }
 void qmlSyntax() {
  QQmlEngine engine;
  for (const auto &path : {"qrc:/Main.qml", "qrc:/AuthWindow.qml"}) {
   QQmlComponent component(&engine, QUrl(QString::fromLatin1(path)));
   QTRY_VERIFY2(component.status() != QQmlComponent::Loading, qPrintable(component.errorString()));
   QVERIFY2(component.isReady(), qPrintable(component.errorString()));
  }
 }
 void channelLinks() {
  const QString target = "https://discord.com/channels/123/456/789";
  QCOMPARE(Backend::channelLink("discord://-/channels/123/456/789").toString(), target);
  QCOMPARE(Backend::channelUrl(QUrl("lazycord://channels/123/456/789")).toString(), target);
  QCOMPARE(Backend::channelUrl(QUrl(target)).toString(), target);
  QCOMPARE(Backend::channelUrl(QUrl("lazycord://channels/@me")).toString(), QString("https://discord.com/channels/@me"));
  for (const auto &bad : {"https://discord.com.evil/channels/123/456", "discord://evil/channels/123/456",
      "lazycord://channels/../login", "lazycord://user@channels/123", "https://discord.com/login",
      "lazycord://channels/123?redirect=https://evil.test", "discord://-/channels/123#secret",
      "javascript:alert(1)", "file:///tmp/test"})
   QVERIFY2(Backend::channelUrl(QUrl(QString::fromLatin1(bad))).isEmpty(), bad);
 }
 void authPopups() {
  const QStringList allowed{QStringLiteral("about:blank"), QStringLiteral("https://accounts.example.test/oauth2/authorize?state=example"), QStringLiteral("https://discord.com/oauth2/authorize")};
  for (const auto &url : allowed) QCOMPARE(Backend::authPopup(QUrl(url)), true);
  const QStringList blocked{QStringLiteral("https://example.test/article"), QStringLiteral("http://example.test/login"), QStringLiteral("https://discord.com@example.test/login"), QStringLiteral("javascript:alert(1)")};
  for (const auto &url : blocked) QCOMPARE(Backend::authPopup(QUrl(url)), false);
 }
 void gatewayResponses() {
  auto response = ConnectionProbe::evaluate(200, "{\"url\":\"wss://gateway.discord.gg\"}", {});
  QVERIFY(response.value("ok").toBool());
  QVERIFY(!response.value("authenticated_session_verified").toBool());
  QVERIFY(!response.value("media_verified").toBool());
  QVERIFY(!ConnectionProbe::evaluate(403, "{\"url\":\"wss://gateway.discord.gg\"}", {}).value("ok").toBool());
  QVERIFY(!ConnectionProbe::evaluate(200, "{\"url\":\"wss://gateway.discord.gg.evil.test\"}", {}).value("ok").toBool());
  QVERIFY(!ConnectionProbe::evaluate(200, "{\"url\":\"wss://secret@gateway.discord.gg\"}", {}).value("ok").toBool());
  QVERIFY(!ConnectionProbe::evaluate(200, "{\"url\":\"ws://gateway.discord.gg\"}", {}).value("ok").toBool());
  QVERIFY(!ConnectionProbe::evaluate(200, "not JSON", {}).value("ok").toBool());
  QVERIFY(!ConnectionProbe::evaluate(200, "{\"url\":\"wss://gateway.discord.gg\"}", "TLS failure").value("ok").toBool());
 }
 void releaseMetadata() {
  const QString repo = "example/lazycord";
  QJsonObject release{{"tag_name", "v0.2.0"}, {"html_url", "https://github.com/example/lazycord/releases/tag/v0.2.0"}};
  auto result = Updates::evaluate(release, repo, "0.1.0");
  QVERIFY(result.value("valid").toBool()); QVERIFY(result.value("available").toBool());
  QVERIFY(!Updates::evaluate(release, repo, "1.0.0").value("available").toBool());
  release.insert("html_url", "https://github.com.evil.test/example/lazycord/releases/tag/v0.2.0");
  QVERIFY(!Updates::evaluate(release, repo, "0.1.0").value("valid").toBool());
  release.insert("html_url", "https://github.com/other/repo/releases/tag/v0.2.0");
  QVERIFY(!Updates::evaluate(release, repo, "0.1.0").value("valid").toBool());
  release.insert("html_url", "https://github.com/example/lazycord/releases/tag/v0.2.0");
  release.insert("draft", true);
  QVERIFY(!Updates::evaluate(release, repo, "0.1.0").value("valid").toBool());
  QVERIFY(!Updates::validRepository("example/repo?redirect=evil"));
  QVERIFY(!Updates::validRepository("../repo"));
 }
 void desktopFallback() {
  Desktop desktop;
  QVERIFY(!desktop.trayAvailable());
  QVERIFY(!desktop.notificationsAvailable());
  QObject invalid;
  QVERIFY(!desktop.present(&invalid));
  QSignalSpy links(&desktop, &Desktop::linkRequested);
  const QUrl pending("lazycord://channels/@me");
  desktop.receiveUrl(pending);
  QCOMPARE(links.count(), 0);
  QQuickWindow window;
  desktop.attach(&window, false);
  QTRY_COMPARE(links.count(), 1);
  QCOMPARE(links.at(0).at(0).toUrl(), pending);
  desktop.showWindow();
  QVERIFY(window.isVisible());
  window.hide();
 }
 void pushToTalkDefaults() {
  PushToTalk control(true);
  QVERIFY(!control.enabled());
  QVERIFY(!control.active());
  QVERIFY(!control.held());
  control.setHeld(true);
  QVERIFY(!control.held());
  control.setEnabled(false);
  QVERIFY(!control.enabled());
  const auto script = control.script();
  QCOMPARE(script.worldId(), uint(QWebEngineScript::MainWorld));
  QCOMPARE(script.injectionPoint(), QWebEngineScript::DocumentCreation);
  QVERIFY(script.runsOnSubFrames());
  QVERIFY(!script.sourceCode().isEmpty());
 }
 void interface() {
  QTemporaryDir temp;
  Theme theme(temp.path());
  Translator translator(temp.filePath("language"));
  Backend backend(true);
  Desktop desktop;
  ConnectionProbe connection;
  Updates updates(true);
  PushToTalk pushToTalk(true);
  Traffic traffic;
  QQmlApplicationEngine engine;
  engine.rootContext()->setContextProperty("desktop", &desktop);
  engine.rootContext()->setContextProperty("connectionProbe", &connection);
  engine.rootContext()->setContextProperty("updates", &updates);
  engine.rootContext()->setContextProperty("pushToTalk", &pushToTalk);
  engine.rootContext()->setContextProperty("traffic", &traffic);
  engine.rootContext()->setContextProperty("launchUrl", QUrl("https://discord.com/app"));
  engine.rootContext()->setContextProperty("backend", &backend);
  engine.rootContext()->setContextProperty("theme", &theme);
  engine.rootContext()->setContextProperty("translator", &translator);
  engine.rootContext()->setContextProperty("isLinux", bool(
#ifdef Q_OS_LINUX
   true
#else
   false
#endif
  ));
  engine.globalObject().setProperty("testResult", engine.newQObject(this));
  QQmlEngine::setObjectOwnership(this, QQmlEngine::CppOwnership);
  engine.load(QUrl("qrc:/Main.qml"));
  QVERIFY(!engine.rootObjects().isEmpty());
  auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first()); QVERIFY(window);
  auto *view = window->findChild<QObject *>("discordView"); QVERIFY(view);
  QTRY_VERIFY_WITH_TIMEOUT(view->property("title").toString().contains("workshop"),10000);
  QVERIFY(js(engine,view,"!!document.getElementById('lazycord-theme')").toBool());
  backend.setThemed(false);
  QTRY_VERIFY(!js(engine,view,"!!document.getElementById('lazycord-theme')").toBool());
  backend.setThemed(true);
  QTRY_VERIFY(js(engine,view,"!!document.getElementById('lazycord-theme')").toBool());
  // The offline composer must treat message text as text, never markup.
  js(engine,view,"document.querySelector('textarea').value='<img src=x onerror=alert(1)>';send({key:'Enter',shiftKey:false,preventDefault(){}})");
  QCOMPARE(js(engine,view,"document.querySelector('#thread .message:last-child p').textContent").toString(),QString("<img src=x onerror=alert(1)>"));
  QCOMPARE(js(engine,view,"document.querySelectorAll('#thread img').length").toInt(),0);
  auto *palette=window->findChild<QObject *>("commandPalette"); QVERIFY(palette);
  QMetaObject::invokeMethod(palette,"open");
  QTRY_VERIFY(palette->property("visible").toBool());
  auto *query=window->findChild<QObject *>("commandQuery"); QVERIFY(query);
  query->setProperty("text","zoom");
  auto *choices=window->findChild<QObject *>("commandChoices"); QVERIFY(choices);
  QTRY_COMPARE(choices->property("count").toInt(),3);
  QTest::keyClick(window,Qt::Key_Return);
  QTRY_COMPARE(backend.zoom(),1.1);
  QMetaObject::invokeMethod(palette,"close");
  js(engine,view,"selectChannel('design')");
  QCOMPARE(js(engine,view,"document.getElementById('channel-title').textContent").toString(),QString("design"));
  window->setProperty("allowClose",true);
 }
};
int main(int argc,char **argv) {
 QtWebEngineQuick::initialize(); QApplication app(argc,argv);
 QCoreApplication::setOrganizationName("LazycordTests"); QCoreApplication::setApplicationName("lazycord-tests");
 QStandardPaths::setTestModeEnabled(true);
 QQuickStyle::setStyle("Material");
 LazycordTests tests; return QTest::qExec(&tests,argc,argv);
}
#include "lazycord_tests.moc"
