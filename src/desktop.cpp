#include "desktop.h"
#include "backend.h"
#include <QApplication>
#include <QQuickWindow>
#include <QWebEngineNotification>
#include <QFileOpenEvent>
Desktop::Desktop(QObject *parent) : QObject(parent) {
 qApp->installEventFilter(this);
 m_tray.setIcon(QIcon(":/lazycord.svg"));
 m_tray.setToolTip(tr("Lazycord — running in the background"));
 m_menu.addAction(tr("Show Lazycord"), this, &Desktop::showWindow);
 m_menu.addSeparator();
 m_menu.addAction(tr("Quit"), this, &Desktop::quitRequested);
 m_tray.setContextMenu(&m_menu);
 connect(&m_tray, &QSystemTrayIcon::activated, this, [this](auto reason) {
  if (reason == QSystemTrayIcon::Trigger || reason == QSystemTrayIcon::DoubleClick) showWindow();
 });
 connect(&m_tray, &QSystemTrayIcon::messageClicked, this, [this] {
  showWindow();
  if (m_notification) m_notification->click();
 });
 m_poll.setInterval(2500);
 connect(&m_poll, &QTimer::timeout, this, &Desktop::refresh);
}
Desktop::~Desktop() { dismissNotification(); m_tray.hide(); }
void Desktop::attach(QQuickWindow *window, bool enabled) {
 m_window = window; m_enabled = enabled;
 if (enabled) { refresh(); m_poll.start(); }
 if (!m_pendingLink.isEmpty()) {
  const QUrl pending = m_pendingLink; m_pendingLink.clear();
  QTimer::singleShot(0, this, [this, pending] { emit linkRequested(pending); });
 }
}
void Desktop::refresh() {
 const bool available = QSystemTrayIcon::isSystemTrayAvailable();
 if (available != m_trayAvailable) {
  m_trayAvailable = available;
  if (available) m_tray.show();
  else if (m_window && !m_window->isVisible()) showWindow();
  emit capabilitiesChanged();
 }
 // Keep the event loop alive only while the tray supplies a way back in.
 QApplication::setQuitOnLastWindowClosed(!trayAvailable());
}
void Desktop::showWindow() {
 if (!m_window) return;
 m_window->showNormal(); m_window->raise(); m_window->requestActivate();
}
bool Desktop::present(QObject *object) {
 auto *notification = qobject_cast<QWebEngineNotification *>(object);
 if (!notification || !Backend::internalUrl(notification->origin())) return false;
 if (!notificationsAvailable()) {
  notification->close();
  emit error(tr("Desktop notifications are unavailable on this system."));
  return false;
 }
 // Qt's tray API has no per-message click identifier. Replace the current
 // presentation instead of associating a click with an arbitrary older item.
 dismissNotification();
 m_notification = notification;
 connect(notification, &QWebEngineNotification::closed, this, [this, notification] {
  if (m_notification == notification) m_notification.clear();
 });
 notification->show();
 m_tray.showMessage(notification->title(), notification->message(), QSystemTrayIcon::Information, 10000);
 return true;
}
void Desktop::dismissNotification() {
 auto previous = m_notification;
 m_notification.clear();
 if (previous) previous->close();
}
void Desktop::receiveUrl(const QUrl &url) {
 if (!m_window) m_pendingLink = url;
 else emit linkRequested(url);
}
bool Desktop::eventFilter(QObject *object, QEvent *event) {
 if (object == qApp && event->type() == QEvent::FileOpen) {
  receiveUrl(static_cast<QFileOpenEvent *>(event)->url()); return true;
 }
 return QObject::eventFilter(object, event);
}
