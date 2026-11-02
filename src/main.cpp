#include <QApplication>
#include <QCoreApplication>
#include <QJsonDocument>
#include <QTextStream>
#include <QDesktopServices>
#include <QQuickWebEngineProfile>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QDeadlineTimer>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#include "backend.h"
#include "theme.h"
#include "translator.h"
#include "desktop.h"
#include "instance.h"
#include "connectionprobe.h"
#include "traffic.h"
#include "updates.h"
#include "pushtotalk.h"
int main(int argc, char **argv) {
 QStringList raw;
 for (int i = 1; i < argc; ++i) raw << QString::fromLocal8Bit(argv[i]);
 if (raw.contains("--help")) {
  QTextStream(stdout) << "Usage: lazycord [--demo] [channel URL] [--screenshot <path>]\n"
                        "       lazycord check --json\nCtrl+P commands; F1 help; Ctrl+Q quit.\n";
  return 0;
 }
 if (raw.value(0) == "check") {
  QCoreApplication core(argc, argv);
  ConnectionProbe probe;
  QObject::connect(&probe, &ConnectionProbe::finished, &core, [&](const QJsonObject &result) {
   QTextStream(stdout) << QJsonDocument(result).toJson(QJsonDocument::Indented);
   core.exit(result.value("ok").toBool() ? 0 : 1);
  });
  QTimer::singleShot(0, &probe, &ConnectionProbe::check);
  return core.exec();
 }
 QtWebEngineQuick::initialize();
 // Qt Quick still owns the interface. QApplication supplies the cross-platform
 // native tray/menu integration, which requires Qt Widgets' application class.
 QApplication app(argc, argv);
 app.setOrganizationName("Lazycord");
 app.setApplicationName("lazycord");
 app.setApplicationVersion("0.1.0");
 app.setDesktopFileName("lazycord");
 app.setWindowIcon(QIcon(":/lazycord.svg"));
 QQuickStyle::setStyle("Material");
 const auto args = app.arguments();
 const bool demo = args.contains("--demo");
 QUrl channel;
 for (const auto &arg : raw) {
  if (arg.startsWith("https://") || arg.startsWith("discord://") || arg.startsWith("lazycord://")) {
   channel = Backend::channelLink(arg);
   if (channel.isEmpty()) { qCritical("Only valid Discord channel links are accepted."); return 1; }
  }
 }
 Instance instance;
 if (!demo) {
  QString error;
  const int primary = instance.start(channel, &error);
  if (primary <= 0) { if (primary < 0) qCritical().noquote() << error; return primary < 0 ? 1 : 0; }
 }
 Translator translator;
 app.installTranslator(&translator);
 Theme theme;
 Backend backend(demo);
 Desktop desktop;
 ConnectionProbe connection;
 Traffic traffic;
 Updates updates(demo);
 PushToTalk pushToTalk(demo);
 QQmlApplicationEngine engine;
 QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
 engine.rootContext()->setContextProperty("backend", &backend);
 engine.rootContext()->setContextProperty("desktop", &desktop);
 engine.rootContext()->setContextProperty("connectionProbe", &connection);
 engine.rootContext()->setContextProperty("traffic", &traffic);
 engine.rootContext()->setContextProperty("updates", &updates);
 engine.rootContext()->setContextProperty("pushToTalk", &pushToTalk);
 engine.rootContext()->setContextProperty("launchUrl", channel.isEmpty() ? QUrl("https://discord.com/app") : channel);
 engine.rootContext()->setContextProperty("theme", &theme);
 engine.rootContext()->setContextProperty("translator", &translator);
 engine.rootContext()->setContextProperty("isLinux", bool(
#ifdef Q_OS_LINUX
 true
#else
 false
#endif
 ));
 engine.load(QUrl("qrc:/Main.qml"));
 if (engine.rootObjects().isEmpty()) return 1;
 auto *root = engine.rootObjects().first();
 desktop.attach(qobject_cast<QQuickWindow *>(root), !demo);
 auto navigate = [&](const QUrl &url) {
  const QUrl target = Backend::channelUrl(url);
  desktop.showWindow();
  if (!target.isEmpty()) QMetaObject::invokeMethod(root, "navigate", Q_ARG(QVariant, QVariant(target)));
 };
 QObject::connect(&instance, &Instance::activated, &desktop, navigate);
 QObject::connect(&desktop, &Desktop::linkRequested, &desktop, navigate);
 instance.ready();
 QDesktopServices::setUrlHandler("lazycord", &desktop, "receiveUrl");
 if (auto *profile = root->findChild<QQuickWebEngineProfile *>("discordProfile"))
  profile->setUrlRequestInterceptor(&traffic);
 const int shot = args.indexOf("--screenshot");
 if (shot >= 0) {
  if (!demo || shot+1 >= args.size()) { qCritical("Screenshots require --demo and an output path."); return 1; }
  auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
  const QString output = args.at(shot+1);
  auto *captureTimer = new QTimer(&app);
  captureTimer->setInterval(100);
  // Deployment checks must wait for the actual demo rather than capture an
  // empty view on a slow first launch of Chromium.
  QObject::connect(captureTimer, &QTimer::timeout, &app,
   [&, window, output, captureTimer, deadline = QDeadlineTimer(25000)] {
    if (!window || deadline.hasExpired()) {
     qCritical("The offline demo did not finish loading before capture.");
     captureTimer->stop();
     app.exit(1);
     return;
    }
    if (!window->title().contains("the workshop")) return;
    captureTimer->stop();
    QTimer::singleShot(500, &app, [&, window, output] {
     app.exit(window->grabWindow().save(output) ? 0 : 1);
    });
   });
  captureTimer->start();
 }
 return app.exec();
}
