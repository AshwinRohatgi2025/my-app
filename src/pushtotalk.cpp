#include "pushtotalk.h"
#include <QCoreApplication>
#include <QFile>
#include <QUuid>
#ifdef Q_OS_WIN
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
static constexpr int shortcutId = 0x4c50;
#endif
#ifdef Q_OS_LINUX
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
QDBusArgument &operator<<(QDBusArgument &a, const PortalShortcut &s) {
 a.beginStructure(); a << s.id << s.options; a.endStructure(); return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, PortalShortcut &s) {
 a.beginStructure(); a >> s.id >> s.options; a.endStructure(); return a;
}
#endif
PushToTalk::PushToTalk(bool ephemeral, QObject *parent) : QObject(parent), m_ephemeral(ephemeral) {
 if (!ephemeral && m_settings.value("audio/pushToTalk", false).toBool()) {
  m_enabled = true;
  m_status = tr("Push-to-talk is saved. Set up the shortcut to transmit; the microphone remains gated.");
 }
#ifdef Q_OS_WIN
 QCoreApplication::instance()->installNativeEventFilter(this);
 m_releasePoll.setInterval(15);
 connect(&m_releasePoll, &QTimer::timeout, this, [this] {
  if (!(GetAsyncKeyState(VK_SPACE) & 0x8000) || !(GetAsyncKeyState(VK_CONTROL) & 0x8000)
      || !(GetAsyncKeyState(VK_MENU) & 0x8000)) release();
 });
#endif
#ifdef Q_OS_LINUX
 qDBusRegisterMetaType<PortalShortcut>(); qDBusRegisterMetaType<QList<PortalShortcut>>();
 auto bus = QDBusConnection::sessionBus();
 bus.connect("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.GlobalShortcuts", "Activated",
             this, SLOT(activated(QDBusObjectPath,QString,qulonglong,QVariantMap)));
 bus.connect("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.GlobalShortcuts", "Deactivated",
             this, SLOT(deactivated(QDBusObjectPath,QString,qulonglong,QVariantMap)));
#endif
}
PushToTalk::~PushToTalk() {
 stop();
#ifdef Q_OS_WIN
 QCoreApplication::instance()->removeNativeEventFilter(this);
#endif
}
void PushToTalk::setHeld(bool held) {
 held = m_active && held;
 if (m_held == held) return;
 m_held = held;
#ifdef Q_OS_WIN
 if (held) m_releasePoll.start(); else m_releasePoll.stop();
#endif
 emit changed();
}
void PushToTalk::release() { setHeld(false); }
void PushToTalk::fail(const QString &message) { stop(); m_status = message; emit changed(); }
void PushToTalk::stop() {
 m_releasePoll.stop();
#ifdef Q_OS_WIN
 if (m_active) UnregisterHotKey(nullptr, shortcutId);
#endif
#ifdef Q_OS_MACOS
 unregisterMacShortcut();
#endif
#ifdef Q_OS_LINUX
 ++m_generation;
 auto bus = QDBusConnection::sessionBus();
 if (!m_request.isEmpty()) {
  bus.disconnect("org.freedesktop.portal.Desktop", m_request, "org.freedesktop.portal.Request", "Response", this, SLOT(portalResponse(uint,QVariantMap)));
  bus.asyncCall(QDBusMessage::createMethodCall("org.freedesktop.portal.Desktop", m_request, "org.freedesktop.portal.Request", "Close"));
  m_request.clear();
 }
 if (!m_session.isEmpty()) {
  bus.disconnect("org.freedesktop.portal.Desktop", m_session, "org.freedesktop.portal.Session", "Closed", this, SLOT(sessionClosed()));
  bus.asyncCall(QDBusMessage::createMethodCall("org.freedesktop.portal.Desktop", m_session, "org.freedesktop.portal.Session", "Close"));
  m_session.clear();
 }
#endif
 m_active = false; m_held = false; m_busy = false;
}
void PushToTalk::setEnabled(bool enabled) {
 if (m_busy) return;
 if (!enabled) {
  m_enabled = false; stop();
  if (!m_ephemeral) m_settings.setValue("audio/pushToTalk", false);
  m_status = tr("Global push-to-talk is off."); emit changed(); return;
 }
 if (m_active) return;
 m_enabled = true;
 if (!m_ephemeral) m_settings.setValue("audio/pushToTalk", true);
#ifdef Q_OS_WIN
 if (!RegisterHotKey(nullptr, shortcutId, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, VK_SPACE)) {
  fail(tr("Ctrl+Alt+Space could not be registered (Windows error %1).").arg(GetLastError())); return;
 }
 m_active = true; m_status = tr("Hold Ctrl+Alt+Space to transmit."); emit changed();
#elif defined(Q_OS_MACOS)
 if (!registerMacShortcut()) { fail(tr("Control+Option+Space could not be registered. It may already be in use.")); return; }
 m_active = true; m_status = tr("Hold Control+Option+Space to transmit."); emit changed();
#elif defined(Q_OS_LINUX)
 if (!QDBusConnection::sessionBus().isConnected()) { fail(tr("The global shortcuts desktop portal is unavailable.")); return; }
 m_busy = true; m_status = tr("Choose a global push-to-talk shortcut in the desktop prompt."); emit changed();
 requestPortal(false);
#else
 fail(tr("Global shortcuts are not supported on this platform."));
#endif
}
bool PushToTalk::nativeEventFilter(const QByteArray &, void *message, qintptr *result) {
#ifdef Q_OS_WIN
 auto *event = static_cast<MSG *>(message);
 if (m_active && event->message == WM_HOTKEY && int(event->wParam) == shortcutId) {
  setHeld((GetAsyncKeyState(VK_SPACE) & 0x8000) && (GetAsyncKeyState(VK_CONTROL) & 0x8000) && (GetAsyncKeyState(VK_MENU) & 0x8000)); if (result) *result = 0; return true;
 }
#else
 Q_UNUSED(message); Q_UNUSED(result);
#endif
 return false;
}
QString PushToTalk::gateSource(bool enabled, bool held) {
 QFile file(":/microphone-gate.js");
 if (!file.open(QIODevice::ReadOnly)) return {};
 return QString("(function(initial){\n%1\n})({enabled:%2,held:%3});")
   .arg(QString::fromUtf8(file.readAll()), enabled ? "true" : "false", held ? "true" : "false");
}
QWebEngineScript PushToTalk::script() const {
 QWebEngineScript script;
 script.setName("lazycord-microphone-gate");
 script.setWorldId(QWebEngineScript::MainWorld);
 script.setInjectionPoint(QWebEngineScript::DocumentCreation);
 script.setRunsOnSubFrames(true);
 script.setSourceCode(gateSource(m_enabled, false));
 return script;
}
#ifdef Q_OS_LINUX
void PushToTalk::requestPortal(bool bind) {
 m_binding = bind;
 auto bus = QDBusConnection::sessionBus();
 QString sender = bus.baseService().mid(1); sender.replace('.', '_');
 const QString token = "lazycord_" + QUuid::createUuid().toString(QUuid::Id128);
 m_request = "/org/freedesktop/portal/desktop/request/" + sender + "/" + token;
 if (!bus.connect("org.freedesktop.portal.Desktop", m_request, "org.freedesktop.portal.Request", "Response", this, SLOT(portalResponse(uint,QVariantMap)))) {
  fail(tr("Could not subscribe to the desktop shortcut prompt.")); return;
 }
 QVariantMap options{{"handle_token", token}};
 auto message = QDBusMessage::createMethodCall("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
                   "org.freedesktop.portal.GlobalShortcuts", bind ? "BindShortcuts" : "CreateSession");
 if (bind) {
  const QList<PortalShortcut> shortcuts{{"talk", {{"description", tr("Push to talk in Lazycord")}, {"preferred_trigger", "CTRL+ALT+space"}}}};
  message.setArguments({QVariant::fromValue(QDBusObjectPath(m_session)), QVariant::fromValue(shortcuts), QString(), options});
 } else {
  options.insert("session_handle_token", token + "_session");
  message.setArguments({options});
 }
 const auto generation = m_generation;
 const QString expected = m_request;
 auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(message), this);
 connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, generation, expected] {
  QDBusPendingReply<QDBusObjectPath> reply = *watcher; watcher->deleteLater();
  if (generation != m_generation) return;
  if (reply.isError()) fail(tr("Global shortcut setup failed: %1").arg(reply.error().message()));
  else if (reply.value().path() != expected) fail(tr("The desktop returned an unexpected shortcut request."));
 });
 // Do not leave a silent, permanently configuring control if the portal dies.
 QTimer::singleShot(120000, this, [this, generation, expected] {
  if (generation == m_generation && m_request == expected) fail(tr("The global shortcut prompt timed out."));
 });
}
void PushToTalk::portalResponse(uint response, const QVariantMap &results) {
 if (m_request.isEmpty()) return;
 QDBusConnection::sessionBus().disconnect("org.freedesktop.portal.Desktop", m_request, "org.freedesktop.portal.Request", "Response", this, SLOT(portalResponse(uint,QVariantMap)));
 m_request.clear();
 if (response != 0) { fail(tr("Global shortcut permission was not granted.")); return; }
 if (!m_binding) {
  m_session = qdbus_cast<QDBusObjectPath>(results.value("session_handle")).path();
  if (m_session.isEmpty() || m_session == "/") { fail(tr("The desktop did not return a shortcut session.")); return; }
  QDBusConnection::sessionBus().connect("org.freedesktop.portal.Desktop", m_session, "org.freedesktop.portal.Session", "Closed", this, SLOT(sessionClosed()));
  requestPortal(true);
 } else {
  m_busy = false; m_active = true;
  m_status = tr("Hold the shortcut you selected in the desktop prompt to transmit."); emit changed();
 }
}
void PushToTalk::activated(const QDBusObjectPath &session, const QString &id, qulonglong, const QVariantMap &) {
 if (m_active && session.path() == m_session && id == "talk") setHeld(true);
}
void PushToTalk::deactivated(const QDBusObjectPath &session, const QString &id, qulonglong, const QVariantMap &) {
 if (session.path() == m_session && id == "talk") release();
}
void PushToTalk::sessionClosed() { fail(tr("The desktop closed the global shortcut session.")); }
#endif
