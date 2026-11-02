QT += core gui widgets network svg qml quick quickcontrols2 webenginequick testlib
linux: QT += dbus
CONFIG += c++17 testcase
TARGET = lazycord_tests
SOURCES += lazycord_tests.cpp ../src/backend.cpp ../src/theme.cpp ../src/translator.cpp
HEADERS += ../src/backend.h ../src/theme.h ../src/translator.h
RESOURCES += ../src/resources.qrc

SOURCES += ../src/desktop.cpp ../src/instance.cpp ../src/connectionprobe.cpp ../src/traffic.cpp ../src/updates.cpp
HEADERS += ../src/desktop.h ../src/instance.h ../src/connectionprobe.h ../src/traffic.h ../src/updates.h

SOURCES += ../src/pushtotalk.cpp
HEADERS += ../src/pushtotalk.h
macx {
    OBJECTIVE_SOURCES += ../src/pushtotalk_mac.mm
    LIBS += -framework Carbon
}
win32: LIBS += -luser32
