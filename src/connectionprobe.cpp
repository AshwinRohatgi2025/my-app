#include "connectionprobe.h"
#include <QNetworkReply>
#include <QJsonDocument>
#include <QUrl>
#include <QTimer>
QJsonObject ConnectionProbe::evaluate(int status, const QByteArray &body, const QString &error) {
 const auto document = QJsonDocument::fromJson(body);
 const QUrl gateway(document.object().value("url").toString());
 const bool validGateway = gateway.isValid() && gateway.scheme() == "wss" && gateway.host() == "gateway.discord.gg"
   && gateway.userInfo().isEmpty() && (gateway.port() == -1 || gateway.port() == 443);
 const bool ok = error.isEmpty() && status == 200 && validGateway;
 return {{"ok", ok}, {"scope", "unauthenticated_gateway_discovery"}, {"http_status", status},
         {"gateway", ok ? gateway.toString() : QString()},
         {"authenticated_session_verified", false}, {"media_verified", false},
         {"error", ok ? QString() : !error.isEmpty() ? error : QStringLiteral("Unexpected gateway discovery response.")}};
}
void ConnectionProbe::check() {
 if (m_running) return;
 m_running = true; m_summary = tr("Checking Discord's public gateway discovery endpoint…"); emit changed();
 QNetworkRequest request(QUrl("https://discord.com/api/v10/gateway"));
 request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
 request.setTransferTimeout(12000);
 request.setRawHeader("User-Agent", "Lazycord/0.1.0 (connectivity check)");
 auto *reply = m_network.get(request);
 auto *deadline = new QTimer(reply); deadline->setSingleShot(true);
 connect(deadline, &QTimer::timeout, reply, &QNetworkReply::abort); deadline->start(15000);
 // No cookies, credentials, or authentication headers are attached to this probe.
 connect(reply, &QNetworkReply::finished, this, [this, reply] {
  const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
  const auto result = evaluate(status, reply->read(65537), reply->error() == QNetworkReply::NoError ? QString() : reply->errorString());
  m_running = false;
  m_summary = result.value("ok").toBool() ? tr("Discord gateway discovery succeeded. Account actions and media remain untested.")
    : tr("Discord connection check failed: %1").arg(result.value("error").toString());
  reply->deleteLater(); emit changed(); emit finished(result);
 });
}
