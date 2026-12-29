#include "liveview.h"
#include <QFile>
#include <QFileInfo>
#include <QVideoFrame>
#include <QVideoFrameFormat>
#include <poll.h>
#include <sys/inotify.h>
#include <turbojpeg.h>
#include <unistd.h>

void LiveView::setFile(const QString &file) {
    if (file == m_file) return;
    halt();
    m_file = file;
    resume();
    emit fileChanged();
}

void LiveView::setVideoSink(QVideoSink *sink) {
    if (sink == m_sink) return;
    halt();
    m_sink = sink;
    resume();
    emit videoSinkChanged();
}

void LiveView::halt() {
    m_stop = true;
    wait();
    m_stop = false;
}

void LiveView::resume() {
    if (!m_file.isEmpty() && m_sink) start(QThread::TimeCriticalPriority);
}

void LiveView::run() {
    const QFileInfo info(m_file);
    const QByteArray name = info.fileName().toLocal8Bit();
    const int fd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (fd < 0) return;
    inotify_add_watch(fd, info.path().toLocal8Bit().constData(), IN_MOVED_TO);

    alignas(inotify_event) char buffer[8192];
    while (!m_stop) {
        pollfd p{fd, POLLIN, 0};
        if (poll(&p, 1, 100) <= 0) continue;
        // Several frames may have come while one was decoded: only the
        // newest is on disk, so they are shown once and never queue up.
        bool fresh = false;
        for (ssize_t n; (n = read(fd, buffer, sizeof buffer)) > 0;)
            for (char *at = buffer; at < buffer + n;) {
                const auto *event = reinterpret_cast<const inotify_event *>(at);
                if (event->len && name == event->name) fresh = true;
                at += sizeof(inotify_event) + event->len;
            }
        if (fresh) show();
    }
    close(fd);
}

void LiveView::show() {
    QFile f(m_file);
    if (!f.open(QIODevice::ReadOnly)) return;
    const QByteArray jpeg = f.readAll();
    const auto *data = reinterpret_cast<const unsigned char *>(jpeg.constData());

    static thread_local const tjhandle decoder = tjInitDecompress();
    int width = 0, height = 0, sampling = 0, colors = 0;
    if (tjDecompressHeader3(decoder, data, jpeg.size(), &width, &height, &sampling, &colors)) return;

    // The decoder can halve or quarter the picture almost for free.
    int divide = 1;
    while (divide < 4 && width / (divide * 2) >= m_maxWidth) divide *= 2;
    const tjscalingfactor scale{1, divide};
    const int w = TJSCALED(width, scale), h = TJSCALED(height, scale);

    QVideoFrameFormat format(QSize(w, h), QVideoFrameFormat::Format_BGRX8888);
    QVideoFrame frame(format);
    if (!frame.map(QVideoFrame::WriteOnly)) return;
    const int failed = tjDecompress2(decoder, data, jpeg.size(), frame.bits(0), w, frame.bytesPerLine(0), h, TJPF_BGRX, TJFLAG_FASTDCT | TJFLAG_FASTUPSAMPLE);
    frame.unmap();
    // A warning still leaves a usable picture.
    if (failed && tjGetErrorCode(decoder) == TJERR_FATAL) return;
    m_sink->setVideoFrame(frame);
    emit frameShown();
}
