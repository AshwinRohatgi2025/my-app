#pragma once
#include <QObject>
#include <QSettings>
#include <QUrl>
#include <QWebEngineScript>
#ifdef Q_OS_LINUX
#include <QDBusMessage>
#endif
class Backend : public QObject {
 Q_OBJECT
 Q_PROPERTY(bool themed READ themed WRITE setThemed NOTIFY changed)
 Q_PROPERTY(double zoom READ zoom WRITE setZoom NOTIFY changed)
 Q_PROPERTY(QString script READ script NOTIFY changed)
 Q_PROPERTY(QWebEngineScript userScript READ userScript NOTIFY changed)
 Q_PROPERTY(QString storagePath READ storagePath CONSTANT)
 Q_PROPERTY(QString cachePath READ cachePath CONSTANT)
 Q_PROPERTY(bool demo READ demo CONSTANT)
 Q_PROPERTY(QString monospaceFont READ monospaceFont CONSTANT)
public:
 explicit Backend(bool demo = false, QObject *parent = nullptr);
 bool themed() const { return m_themed; }
 double zoom() const { return m_zoom; }
 bool demo() const { return m_demo; }
 QString script() const;
 QWebEngineScript userScript() const;
 QString storagePath() const;
 QString cachePath() const;
 QString monospaceFont() const;
 Q_INVOKABLE QString localFilePath(const QUrl &url) const;
 void setThemed(bool value);
 void setZoom(double value);
 Q_INVOKABLE static bool internalUrl(const QUrl &url);
 Q_INVOKABLE static bool externalUrl(const QUrl &url);
 Q_INVOKABLE bool openExternal(const QUrl &url);
 Q_INVOKABLE void chooseFile(bool save, bool multiple, const QString &suggested, bool directory = false);
 Q_INVOKABLE static QUrl channelUrl(const QUrl &url);
 static QUrl channelLink(const QString &input);
 Q_INVOKABLE static bool authPopup(const QUrl &url);
signals:
 void changed();
 void filesChosen(const QStringList &paths);
 void error(const QString &message);
private slots:
#ifdef Q_OS_LINUX
 void portalResponse(uint response, const QVariantMap &results);
#endif
private:
 bool m_demo, m_themed;
 double m_zoom;
 QSettings m_settings;
 QString m_requestPath;
};
