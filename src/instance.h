#pragma once
#include <QObject>
#include <QUrl>
#include <QLocalServer>
#include <QLockFile>
#include <memory>
class Instance : public QObject {
 Q_OBJECT
public:
 explicit Instance(QObject *parent = nullptr);
 // Returns 1 for the primary process, 0 after forwarding, and -1 on failure.
 int start(const QUrl &url, QString *error);
 void ready();
signals:
 void activated(const QUrl &url);
private:
 std::unique_ptr<QLockFile> m_lock;
 QLocalServer m_server;
 bool m_ready = false, m_hasPending = false;
 QUrl m_pending;
};
