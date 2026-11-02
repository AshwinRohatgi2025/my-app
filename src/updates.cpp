#include "updates.h"
#include <QCoreApplication>
#include <QNetworkReply>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QVersionNumber>
#include <QTimer>
Updates::Updates(bool demo, QObject *parent) : QObject(parent), m_demo(demo) {
 if (!demo) {
  const QString value = m_settings.value("updates/repository").toString();
  if (validRepository(value)) m_repository = value;
 }
}
bool Updates::validRepository(const QString &repository) {
 static const QRegularExpression valid("^[A-Za-z0-9][A-Za-z0-9_.-]{0,99}/[A-Za-z0-9][A-Za-z0-9_.-]{0,99}$");
 return valid.match(repository).hasMatch();
}
void Updates::setRepository(const QString &value) {
 const QString repository = value.trimmed();
 if (!repository.isEmpty() && !validRepository(repository)) {
  m_summary = tr("Use a GitHub owner/repository name."); emit changed(); return;
 }
 if (m_running) { m_summary = tr("Wait for the current update check to finish."); emit changed(); return; }
 m_repository = repository; m_releasePage.clear(); m_summary.clear();
 if (!m_demo) m_settings.setValue("updates/repository", repository);
 emit changed();
}
QJsonObject Updates::evaluate(const QJsonObject &release, const QString &repository, const QString &current) {
 const QString tag = release.value("tag_name").toString();
 static const QRegularExpression versionPattern("^v?([0-9]+\\.[0-9]+\\.[0-9]+)$");
 const auto match = versionPattern.match(tag);
 const QUrl page(release.value("html_url").toString());
 const QString prefix = "/" + repository + "/releases/tag/";
 const bool valid = validRepository(repository) && match.hasMatch() && !release.value("draft").toBool()
  && !release.value("prerelease").toBool() && page.scheme() == "https" && page.host() == "github.com"
  && page.userInfo().isEmpty() && (page.port() == -1 || page.port() == 443)
  && !page.hasQuery() && !page.hasFragment() && page.path().startsWith(prefix, Qt::CaseInsensitive)
  && page.path().mid(prefix.size()) == tag;
 return {{"valid", valid}, {"available", valid && QVersionNumber::fromString(match.captured(1)) > QVersionNumber::fromString(current)},
         {"version", valid ? match.captured(1) : QString()}, {"page", valid ? page.toString() : QString()}};
}
void Updates::check() {
 if (m_running) return;
 if (!validRepository(m_repository)) { m_summary = tr("Choose a release repository first."); emit changed(); return; }
 m_running = true; m_summary = tr("Checking for a published release…"); m_releasePage.clear(); emit changed();
 QNetworkRequest request(QUrl("https://api.github.com/repos/" + m_repository + "/releases/latest"));
 request.setRawHeader("Accept", "application/vnd.github+json");
 request.setRawHeader("User-Agent", "Lazycord/0.1.0");
 request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
 request.setTransferTimeout(12000);
 auto *reply = m_network.get(request);
 auto *deadline = new QTimer(reply); deadline->setSingleShot(true);
 connect(deadline, &QTimer::timeout, reply, &QNetworkReply::abort); deadline->start(15000);
 connect(reply, &QNetworkReply::finished, this, [this, reply] {
  m_running = false;
  if (reply->error() != QNetworkReply::NoError || reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() != 200)
   m_summary = tr("Could not check releases: %1").arg(reply->errorString());
  else {
   const auto result = evaluate(QJsonDocument::fromJson(reply->read(1048577)).object(), m_repository, QCoreApplication::applicationVersion());
   if (!result.value("valid").toBool()) m_summary = tr("The release metadata could not be verified.");
   else if (result.value("available").toBool()) {
    m_releasePage = QUrl(result.value("page").toString());
    m_summary = tr("Version %1 is available.").arg(result.value("version").toString());
   } else m_summary = tr("You have the latest published version.");
  }
  reply->deleteLater(); emit changed();
 });
}
