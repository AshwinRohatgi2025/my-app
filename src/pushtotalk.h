#pragma once
#include <QObject>
#include <QAbstractNativeEventFilter>
#include <QTimer>
#include <QWebEngineScript>
#include <QSettings>
#ifdef Q_OS_LINUX
#include <QDBusArgument>
#include <QDBusObjectPath>
struct PortalShortcut { QString id; QVariantMap options; };
Q_DECLARE_METATYPE(PortalShortcut)
Q_DECLARE_METATYPE(QList<PortalShortcut>)
QDBusArgument &operator<<(QDBusArgument &argument, const PortalShortcut &shortcut);
const QDBusArgument &operator>>(const QDBusArgument &argument, PortalShortcut &shortcut);
#endif
class PushToTalk : public QObject, public QAbstractNativeEventFilter {
 Q_OBJECT
 Q_PROPERTY(bool enabled READ enabled NOTIFY changed)
 Q_PROPERTY(bool active READ active NOTIFY changed)
 Q_PROPERTY(bool held READ held NOTIFY changed)
 Q_PROPERTY(bool busy READ busy NOTIFY changed)
 Q_PROPERTY(QString status READ status NOTIFY changed)
 Q_PROPERTY(QWebEngineScript script READ script NOTIFY changed)
public:
 explicit PushToTalk(bool ephemeral = false, QObject *parent = nullptr);
 ~PushToTalk() override;
 bool enabled() const { return m_enabled; }
 bool active() const { return m_active; }
 bool held() const { return m_held; }
 bool busy() const { return m_busy; }
 QString status() const { return m_status; }
 QWebEngineScript script() const;
 Q_INVOKABLE void setEnabled(bool enabled);
 Q_INVOKABLE void release();
 void setHeld(bool held);
 bool nativeEventFilter(const QByteArray &type, void *message, qintptr *result) override;
 static QString gateSource(bool enabled = false, bool held = false);
#ifdef Q_OS_MACOS
 bool registerMacShortcut();
 void unregisterMacShortcut();
#endif
signals:
 void changed();
private slots:
#ifdef Q_OS_LINUX
 void portalResponse(uint response, const QVariantMap &results);
 void activated(const QDBusObjectPath &session, const QString &id, qulonglong timestamp, const QVariantMap &options);
 void deactivated(const QDBusObjectPath &session, const QString &id, qulonglong timestamp, const QVariantMap &options);
 void sessionClosed();
#endif
private:
 void fail(const QString &message);
 void stop();
#ifdef Q_OS_LINUX
 void requestPortal(bool bind);
 QString m_request, m_session;
 bool m_binding = false;
 quint64 m_generation = 0;
#endif
#ifdef Q_OS_MACOS
 void *m_mac = nullptr;
#endif
 QTimer m_releasePoll;
 QSettings m_settings;
 bool m_ephemeral;
 bool m_enabled = false, m_active = false, m_held = false, m_busy = false;
 QString m_status;
};
