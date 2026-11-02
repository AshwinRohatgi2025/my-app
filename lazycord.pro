QT += core gui widgets network qml quick quickcontrols2 webenginequick svg
linux: QT += dbus
CONFIG += c++17 release
TARGET = lazycord
VERSION = 0.1.0
TEMPLATE = app
SOURCES += src/main.cpp src/backend.cpp src/theme.cpp src/translator.cpp
HEADERS += src/backend.h src/theme.h src/translator.h
SOURCES += src/desktop.cpp src/instance.cpp src/connectionprobe.cpp src/traffic.cpp src/updates.cpp
HEADERS += src/desktop.h src/instance.h src/connectionprobe.h src/traffic.h src/updates.h
RESOURCES += src/resources.qrc
win32 {
    QMAKE_TARGET_PRODUCT = Lazycord
    QMAKE_TARGET_DESCRIPTION = Discord with a LazyVim aesthetic
    QMAKE_TARGET_COPYRIGHT = Copyright 2026 asrohatg
}
macx {
    CONFIG += app_bundle
    QMAKE_INFO_PLIST = packaging/macos/Info.plist
    QMAKE_TARGET_BUNDLE_PREFIX = app.lazycord
    entitlements.files = packaging/macos/lazycord.entitlements
    entitlements.path = Contents/Resources
    QMAKE_BUNDLE_DATA += entitlements
    # Keep Qt's supported minimum OS rather than lowering it below the SDK.
}

SOURCES += src/pushtotalk.cpp
HEADERS += src/pushtotalk.h
macx {
    OBJECTIVE_SOURCES += src/pushtotalk_mac.mm
    LIBS += -framework Carbon
}
win32: LIBS += -luser32
