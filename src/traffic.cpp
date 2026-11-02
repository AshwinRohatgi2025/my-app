#include "traffic.h"
#include <QWebEngineUrlRequestInfo>
#include <QMutexLocker>
#include <QJsonDocument>
void Traffic::interceptRequest(QWebEngineUrlRequestInfo &info) {
 const QUrl url = info.requestUrl();
 if (url.scheme() != "https" && url.scheme() != "wss") return;
 // Keep aggregate origins only. Paths, queries, headers, bodies and account
 // identifiers never enter this diagnostic record.
 QMutexLocker lock(&m_mutex);
 if (m_counts.size() < 256 || m_counts.contains(url.scheme()+"://"+url.host()))
  ++m_counts[url.scheme()+"://"+url.host()];
}
QJsonObject Traffic::snapshot() const {
 QMutexLocker lock(&m_mutex);
 QJsonObject counts;
 for (auto it = m_counts.cbegin(); it != m_counts.cend(); ++it) counts.insert(it.key(), double(it.value()));
 return {{"scope", "request_attempts_by_origin"}, {"origins", counts},
         {"proves_http_success", false}, {"proves_feature_parity", false}};
}
void Traffic::clear() { QMutexLocker lock(&m_mutex); m_counts.clear(); }
QString Traffic::report() const { return QString::fromUtf8(QJsonDocument(snapshot()).toJson(QJsonDocument::Indented)); }
