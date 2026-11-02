#include "instance.h"
#include "backend.h"
#include <QCryptographicHash>
#include <QDir>
#include <QLocalSocket>
#include <QStandardPaths>
#include <QTimer>
#include <QDeadlineTimer>
Instance::Instance(QObject *parent) : QObject(parent) {
 m_server.setSocketOptions(QLocalServer::UserAccessOption);
 connect(&m_server, &QLocalServer::newConnection, this, [this] {
  while (m_server.hasPendingConnections()) {
   auto *socket = m_server.nextPendingConnection();
   connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
   // Bound each message's lifetime and size; only channel links cross IPC.
   QTimer::singleShot(2000, socket, &QLocalSocket::disconnectFromServer);
   connect(socket, &QLocalSocket::readyRead, this, [this, socket] {
    if (socket->bytesAvailable() > 4096) { socket->disconnectFromServer(); return; }
    if (!socket->canReadLine()) return;
    const QByteArray line = socket->readLine(4096).trimmed();
    const QUrl url = Backend::channelUrl(QUrl(QString::fromUtf8(line)));
    if (line.isEmpty() || !url.isEmpty()) {
     if (m_ready) emit activated(url);
     else { m_pending = url; m_hasPending = true; }
    }
    socket->write("ok\n"); socket->flush(); socket->disconnectFromServer();
   });
  }
 });
}
void Instance::ready() {
 m_ready = true;
 if (m_hasPending) { m_hasPending = false; emit activated(m_pending); }
}
int Instance::start(const QUrl &url, QString *error) {
 const QString directory = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
 if (!QDir().mkpath(directory)) { *error = tr("Could not create the application data directory."); return -1; }
 const QString name = "lazycord-" + QString::fromLatin1(QCryptographicHash::hash(directory.toUtf8(), QCryptographicHash::Sha256).toHex().left(24));
 m_lock = std::make_unique<QLockFile>(directory + "/instance.lock");
 if (!m_lock->tryLock()) {
  if (m_lock->error() != QLockFile::LockFailedError) { *error = tr("Could not lock the browser profile."); return -1; }
  QLocalSocket socket; socket.connectToServer(name);
  if (!socket.waitForConnected(2000)) { *error = tr("Lazycord is already running, but its window could not be reached."); return -1; }
  if (socket.write(url.toEncoded() + '\n') < 0 || (socket.bytesToWrite() > 0 && !socket.waitForBytesWritten(2000))) {
   *error = tr("Could not send the link to the running process."); return -1;
  }
  QDeadlineTimer deadline(2000);
  while (!socket.canReadLine() && !deadline.hasExpired())
   if (!socket.waitForReadyRead(int(deadline.remainingTime()))) break;
  if (!socket.canReadLine() || socket.readLine().trimmed() != "ok") {
   *error = tr("The running Lazycord process did not acknowledge the link."); return -1;
  }
  return 0;
 }
 QLocalServer::removeServer(name);
 if (!m_server.listen(name)) { *error = m_server.errorString(); return -1; }
 return 1;
}
