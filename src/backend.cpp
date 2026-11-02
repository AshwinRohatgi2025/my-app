#include "backend.h"
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QJsonArray>
#include <QJsonDocument>
#include <QStandardPaths>
#include <QUuid>
#include <QRegularExpression>
#include <cmath>
#ifdef Q_OS_LINUX
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDBusArgument>
#endif
Backend::Backend(bool demo, QObject *parent) : QObject(parent), m_demo(demo),
 m_themed(true), m_zoom(1.0) {
 if (!demo) {
  m_themed = m_settings.value("appearance/themed", true).toBool();
  const double stored = m_settings.value("appearance/zoom", 1.0).toDouble();
  m_zoom = std::isfinite(stored) ? qBound(0.5, stored, 2.0) : 1.0;
 }
}
void Backend::setThemed(bool value) {
 if (value == m_themed) return;
 m_themed = value;
 if (!m_demo) m_settings.setValue("appearance/themed", value);
 emit changed();
}
void Backend::setZoom(double value) {
 if (!std::isfinite(value)) return;
 value = qBound(0.5, value, 2.0);
 if (qFuzzyCompare(value, m_zoom)) return;
 m_zoom = value;
 if (!m_demo) m_settings.setValue("appearance/zoom", value);
 emit changed();
}
QString Backend::storagePath() const { return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/profile"; }
QString Backend::cachePath() const { return QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + "/web"; }
QString Backend::monospaceFont() const {
 const auto families = QFontDatabase::families();
 for (const auto &family : {QStringLiteral("JetBrains Mono"), QStringLiteral("JetBrainsMono Nerd Font")})
  if (families.contains(family)) return family;
 return QFontDatabase::systemFont(QFontDatabase::FixedFont).family();
}
QString Backend::localFilePath(const QUrl &url) const {
 // Qt handles drive letters, UNC shares, and escaped filename characters.
 return url.isLocalFile() ? url.toLocalFile() : QString();
}
bool Backend::internalUrl(const QUrl &url) {
 return url.isValid() && url.scheme() == "https" && url.host() == "discord.com"
   && url.userInfo().isEmpty() && (url.port() == -1 || url.port() == 443);
}
bool Backend::externalUrl(const QUrl &url) {
 return url.isValid() && (url.scheme() == "https" || url.scheme() == "http")
   && !url.host().isEmpty() && url.userInfo().isEmpty();
}
bool Backend::openExternal(const QUrl &url) {
 if (!externalUrl(url)) { emit error(tr("This link uses an unsupported address.")); return false; }
 if (!QDesktopServices::openUrl(url)) { emit error(tr("Could not open your browser.")); return false; }
 return true;
}
QString Backend::script() const {
 QFile file(":/theme.css");
 if (!file.open(QIODevice::ReadOnly)) return {};
 QString css = QString::fromUtf8(file.readAll());
 const auto json = QString::fromUtf8(QJsonDocument(QJsonArray{css}).toJson(QJsonDocument::Compact));
 return QString(R"JS((function(){
 if(location.hostname!=='discord.com' && location.protocol!=='qrc:') return;
 const id='lazycord-theme';
 let style=document.getElementById(id);
 if(!%1){if(style)style.remove();return;}
 if(!style){style=document.createElement('style');style.id=id;(document.head||document.documentElement).appendChild(style);}
 style.textContent=%2[0];
 })();)JS").arg(m_themed ? "true" : "false", json);
}
QUrl Backend::channelLink(const QString &input) {
 // Discord's '-' authority is rejected by Qt's DNS-host parser. Normalize
 // that exact protocol spelling before parsing, without relaxing HTTPS URLs.
 QString normalized = input;
 if (normalized.startsWith("discord://-/")) normalized.replace(0, 12, "discord:///");
 return channelUrl(QUrl(normalized));
}
QUrl Backend::channelUrl(const QUrl &url) {
 if (!url.isValid() || !url.userInfo().isEmpty() || url.hasQuery() || url.hasFragment()) return {};
 QString path;
 if (internalUrl(url)) path = url.path();
 else if (url.scheme() == "discord" && url.host().isEmpty() && url.port() == -1) path = url.path();
 else if (url.scheme() == "lazycord" && url.host() == "channels" && url.port() == -1) path = "/channels" + url.path();
 static const QRegularExpression channels("^/channels/(@me|[0-9]{1,20})(/[0-9]{1,20}){0,2}/?$");
 if (!channels.match(path).hasMatch()) return {};
 QUrl result("https://discord.com"); result.setPath(path); return result;
}
bool Backend::authPopup(const QUrl &url) {
 if (url == QUrl("about:blank")) return true;
 if (url.scheme() != "https" || !externalUrl(url)) return false;
 static const QRegularExpression flow("/(oauth2?|authorize|login|signin|callback)(/|$)", QRegularExpression::CaseInsensitiveOption);
 return internalUrl(url) || flow.match(url.path()).hasMatch();
}
void Backend::chooseFile(bool save, bool multiple, const QString &suggested, bool directory) {
#ifdef Q_OS_LINUX
 if (!m_requestPath.isEmpty()) { emit error(tr("A file dialog is already open.")); return; }
 auto bus = QDBusConnection::sessionBus();
 const QString token = "lazycord_" + QUuid::createUuid().toString(QUuid::Id128);
 QString sender = bus.baseService().mid(1); sender.replace('.', '_');
 m_requestPath = "/org/freedesktop/portal/desktop/request/" + sender + "/" + token;
 bus.connect("org.freedesktop.portal.Desktop", m_requestPath, "org.freedesktop.portal.Request", "Response",
             this, SLOT(portalResponse(uint,QVariantMap)));
 QDBusInterface portal("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
                      "org.freedesktop.portal.FileChooser", bus);
 QVariantMap options{{"handle_token", token}, {"modal", true}};
 if (save) options.insert("current_name", QFileInfo(suggested).fileName());
 else options.insert("multiple", multiple);
 if (directory) options.insert("directory", true);
 QDBusReply<QDBusObjectPath> reply = portal.call(save ? "SaveFile" : "OpenFile", "",
                                      save ? tr("Save attachment") : tr("Attach files"), options);
 if (!reply.isValid()) {
  bus.disconnect("org.freedesktop.portal.Desktop", m_requestPath, "org.freedesktop.portal.Request", "Response",
                 this, SLOT(portalResponse(uint,QVariantMap)));
  m_requestPath.clear();
  emit error(tr("The desktop file portal is unavailable: %1").arg(reply.error().message()));
  emit filesChosen({});
 }
#else
 Q_UNUSED(save); Q_UNUSED(multiple); Q_UNUSED(suggested); Q_UNUSED(directory);
 emit error(tr("The platform file dialog could not be opened."));
 emit filesChosen({});
#endif
}
#ifdef Q_OS_LINUX
void Backend::portalResponse(uint response, const QVariantMap &results) {
 QDBusConnection::sessionBus().disconnect("org.freedesktop.portal.Desktop", m_requestPath,
   "org.freedesktop.portal.Request", "Response", this, SLOT(portalResponse(uint,QVariantMap)));
 m_requestPath.clear();
 QStringList paths;
 if (response == 0) {
  const auto uris = qdbus_cast<QStringList>(results.value("uris"));
  for (const auto &uri : uris) { const QUrl url(uri); if (url.isLocalFile()) paths << url.toLocalFile(); }
 }
 emit filesChosen(paths);
}
#endif

QWebEngineScript Backend::userScript() const {
 QWebEngineScript result;
 result.setName("lazycord-theme");
 result.setInjectionPoint(QWebEngineScript::DocumentReady);
 result.setWorldId(QWebEngineScript::ApplicationWorld);
 result.setRunsOnSubFrames(false);
 result.setSourceCode(script());
 return result;
}
