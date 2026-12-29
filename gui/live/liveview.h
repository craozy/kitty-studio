#pragma once
#include <QObject>
#include <QPointer>
#include <QSize>
#include <QString>
#include <QThread>
#include <QVideoSink>
#include <atomic>

// Shows a camera picture file that is replaced many times a second. The
// kernel announces each replacement, so a frame is on its way to the screen
// as soon as it is complete, with no stream, player or buffer in between.
class LiveView : public QThread {
    Q_OBJECT
    Q_PROPERTY(QString file READ file WRITE setFile NOTIFY fileChanged)
    Q_PROPERTY(QVideoSink *videoSink READ videoSink WRITE setVideoSink NOTIFY videoSinkChanged)
    // Longest side worth decoding, so 4K pictures cost no more than shown.
    Q_PROPERTY(int maxWidth READ maxWidth WRITE setMaxWidth NOTIFY maxWidthChanged)

public:
    explicit LiveView(QObject *parent = nullptr) : QThread(parent) {}
    ~LiveView() override { halt(); }

    QString file() const { return m_file; }
    void setFile(const QString &file);
    QVideoSink *videoSink() const { return m_sink; }
    void setVideoSink(QVideoSink *sink);
    int maxWidth() const { return m_maxWidth; }
    void setMaxWidth(int w) { if (m_maxWidth.exchange(w) != w) emit maxWidthChanged(); }

signals:
    void fileChanged();
    void videoSinkChanged();
    void maxWidthChanged();
    void frameShown();

protected:
    void run() override;

private:
    void halt();
    void resume();
    void show();

    QString m_file;
    QPointer<QVideoSink> m_sink;
    std::atomic<int> m_maxWidth{1920};
    std::atomic<bool> m_stop{false};
};
