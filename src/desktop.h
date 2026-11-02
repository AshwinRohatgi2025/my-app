#pragma once
#include <QObject>
#include <QPointer>
#include <QSystemTrayIcon>
#include <QMenu>
#include <QTimer>
#include <QUrl>
class QQuickWindow;
class QWebEngineNotification;
class Desktop : public QObject {
 Q_OBJECT
 Q_PROPERTY(bool trayAvailable READ trayAvailable NOTIFY capabilitiesChanged)
 Q_PROPERTY(bool notificationsAvailable READ notificationsAvailable NOTIFY capabilitiesChanged)
public:
 explicit Desktop(QObject *parent = nullptr);
 ~Desktop() override;
 void attach(QQuickWindow *window, bool enabled);
 bool trayAvailable() const { return m_enabled && m_trayAvailable; }
 bool notificationsAvailable() const { return trayAvailable() && QSystemTrayIcon::supportsMessages(); }
 Q_INVOKABLE void showWindow();
 Q_INVOKABLE bool present(QObject *notification);
 Q_INVOKABLE void dismissNotification();
public slots:
 void receiveUrl(const QUrl &url);
signals:
 void capabilitiesChanged();
 void quitRequested();
 void error(const QString &message);
 void linkRequested(const QUrl &url);
protected:
 bool eventFilter(QObject *object, QEvent *event) override;
private:
 void refresh();
 QPointer<QQuickWindow> m_window;
 QPointer<QWebEngineNotification> m_notification;
 QSystemTrayIcon m_tray;
 QMenu m_menu;
 QTimer m_poll;
 bool m_enabled = false, m_trayAvailable = false;
 QUrl m_pendingLink;
};
