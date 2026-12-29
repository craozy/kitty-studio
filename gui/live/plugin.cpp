#include "liveview.h"
#include <QGuiApplication>
#include <QQmlExtensionPlugin>
#include <qqml.h>

class LivePlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        // Otherwise the desktop takes the window for a generic QML program
        // and shows neither its name nor its icon.
        QGuiApplication::setDesktopFileName(QStringLiteral("kitty-studio"));
        qmlRegisterType<LiveView>(uri, 1, 0, "LiveView");
    }
};

#include "plugin.moc"
