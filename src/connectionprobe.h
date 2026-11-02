#pragma once
#include <QObject>
#include <QNetworkAccessManager>
#include <QJsonObject>
class ConnectionProbe : public QObject {
 Q_OBJECT
 Q_PROPERTY(bool running READ running NOTIFY changed)
 Q_PROPERTY(QString summary READ summary NOTIFY changed)
public:
 explicit ConnectionProbe(QObject *parent = nullptr) : QObject(parent) {}
 bool running() const { return m_running; }
 QString summary() const { return m_summary; }
 Q_INVOKABLE void check();
 static QJsonObject evaluate(int status, const QByteArray &body, const QString &error);
signals:
 void changed();
 void finished(const QJsonObject &result);
private:
 QNetworkAccessManager m_network;
 bool m_running = false;
 QString m_summary;
};
