#pragma once
#include <QObject>
#include <QNetworkAccessManager>
#include <QJsonObject>
#include <QSettings>
#include <QUrl>
class Updates : public QObject {
 Q_OBJECT
 Q_PROPERTY(QString repository READ repository WRITE setRepository NOTIFY changed)
 Q_PROPERTY(bool running READ running NOTIFY changed)
 Q_PROPERTY(QString summary READ summary NOTIFY changed)
 Q_PROPERTY(QUrl releasePage READ releasePage NOTIFY changed)
public:
 explicit Updates(bool demo = false, QObject *parent = nullptr);
 QString repository() const { return m_repository; }
 void setRepository(const QString &repository);
 bool running() const { return m_running; }
 QString summary() const { return m_summary; }
 QUrl releasePage() const { return m_releasePage; }
 Q_INVOKABLE void check();
 static bool validRepository(const QString &repository);
 static QJsonObject evaluate(const QJsonObject &release, const QString &repository, const QString &currentVersion);
signals:
 void changed();
private:
 QNetworkAccessManager m_network;
 QSettings m_settings;
 bool m_demo, m_running = false;
 QString m_repository, m_summary;
 QUrl m_releasePage;
};
