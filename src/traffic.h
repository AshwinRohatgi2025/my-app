#pragma once
#include <QWebEngineUrlRequestInterceptor>
#include <QMutex>
#include <QJsonObject>
#include <QMap>
class Traffic : public QWebEngineUrlRequestInterceptor {
 Q_OBJECT
public:
 explicit Traffic(QObject *parent = nullptr) : QWebEngineUrlRequestInterceptor(parent) {}
 void interceptRequest(QWebEngineUrlRequestInfo &info) override;
 QJsonObject snapshot() const;
 Q_INVOKABLE QString report() const;
 Q_INVOKABLE void clear();
private:
 mutable QMutex m_mutex;
 QMap<QString, quint64> m_counts;
};
