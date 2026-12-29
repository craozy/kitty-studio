TEMPLATE = lib
TARGET = kittylive
CONFIG += plugin c++20 release
QT += qml multimedia
HEADERS += liveview.h
SOURCES += liveview.cpp plugin.cpp
LIBS += -lturbojpeg
