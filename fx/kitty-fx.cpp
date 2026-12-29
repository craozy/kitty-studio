// Camera hub of kitty-studio. Keeps the camera open and hands every frame to
// the window (a JPEG file replaced in place) and, while recording, to the
// recorder (a FIFO). Optionally separates the person from the background and
// blurs or replaces it. Without an effect the camera's own JPEGs pass through
// untouched.
//
// usage: kitty-fx DEVICE WIDTH HEIGHT FPS FRAME_FILE CONTROL_FILE MODEL
//
// CONTROL_FILE is read again whenever it changes. One "key value" per line:
//   effect none|blur|image    strength 0..100    image JPEG    record FIFO
//
// For tests, DEVICE can be a JPEG file, repeated at FPS, and KITTY_FX_STATS=1
// prints once a second how many frames went out and how old they were.
#include <onnxruntime_cxx_api.h>
#include <turbojpeg.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <csignal>
#include <cstdio>
#include <cstring>
#include <deque>
#include <fstream>
#include <memory>
#include <mutex>
#include <optional>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

#include <fcntl.h>
#include <linux/videodev2.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

using Bytes = std::vector<unsigned char>;

static std::atomic<bool> stopping{false};

[[noreturn]] static void die(const std::string &why) {
    fprintf(stderr, "%s\n", why.c_str());
    fflush(stderr);
    _exit(1);
}

struct Control {
    std::string effect = "none", image, record;
    int strength = 50;
};

static std::mutex control_lock;
static Control control_now;

static Control control() {
    std::lock_guard hold(control_lock);
    return control_now;
}

static void watch_control(const std::string &path) {
    timespec seen{};
    while (!stopping) {
        struct stat st{};
        if (!stat(path.c_str(), &st) && (st.st_mtim.tv_sec != seen.tv_sec || st.st_mtim.tv_nsec != seen.tv_nsec)) {
            seen = st.st_mtim;
            Control next;
            std::ifstream in(path);
            for (std::string line; std::getline(in, line);) {
                const auto space = line.find(' ');
                if (space == std::string::npos) continue;
                const std::string key = line.substr(0, space), value = line.substr(space + 1);
                if (key == "effect") next.effect = value;
                else if (key == "strength") next.strength = std::clamp(atoi(value.c_str()), 0, 100);
                else if (key == "image") next.image = value;
                else if (key == "record") next.record = value;
            }
            std::lock_guard hold(control_lock);
            control_now = next;
        }
        usleep(15000);
    }
}

struct Frame {
    Bytes jpeg;             // as the camera made it
    std::chrono::steady_clock::time_point born = std::chrono::steady_clock::now();
    Control want;
    bool effect = false;
    int w = 0, h = 0;       // picture being composed, BGRX
    Bytes full;
    int sw = 0, sh = 0;     // smaller RGB copy for the model
    Bytes small;
    std::vector<float> alpha;
};
using FramePtr = std::unique_ptr<Frame>;

// One-place hand-over between stages. `replace` drops a frame nobody has
// taken yet, which is how the hub sheds load; `put` waits for room.
class Slot {
public:
    void replace(FramePtr f) {
        { std::lock_guard hold(lock); item = std::move(f); }
        change.notify_all();
    }
    void put(FramePtr f) {
        std::unique_lock hold(lock);
        change.wait(hold, [&] { return !item || stopping; });
        item = std::move(f);
        hold.unlock();
        change.notify_all();
    }
    FramePtr take() {
        std::unique_lock hold(lock);
        change.wait_for(hold, std::chrono::milliseconds(200), [&] { return item || stopping; });
        FramePtr f = std::move(item);
        hold.unlock();
        change.notify_all();
        return f;
    }

private:
    std::mutex lock;
    std::condition_variable change;
    FramePtr item;
};

static Slot captured, decoded, matted;

// ---- camera

static int request(int fd, unsigned long what, void *arg) {
    int r;
    do r = ioctl(fd, what, arg); while (r < 0 && errno == EINTR);
    return r;
}

static void replay(const char *file, int fps) {
    std::ifstream in(file, std::ios::binary);
    const Bytes jpeg((std::istreambuf_iterator<char>(in)), {});
    if (jpeg.empty()) die(std::string("cannot open ") + file);
    for (auto next = std::chrono::steady_clock::now(); !stopping; next += std::chrono::microseconds(1000000 / fps)) {
        std::this_thread::sleep_until(next);
        auto f = std::make_unique<Frame>();
        f->jpeg = jpeg;
        f->want = control();
        captured.replace(std::move(f));
    }
}

static void capture(const char *device, int width, int height, int fps) {
    if (strncmp(device, "/dev/", 5)) return replay(device, fps);
    const int fd = open(device, O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) die(std::string("cannot open ") + device + ": " + strerror(errno));
    v4l2_format format{};
    format.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    format.fmt.pix.width = width;
    format.fmt.pix.height = height;
    format.fmt.pix.pixelformat = V4L2_PIX_FMT_MJPEG;
    if (request(fd, VIDIOC_S_FMT, &format)) die(std::string("camera: ") + strerror(errno));
    if (format.fmt.pix.pixelformat != V4L2_PIX_FMT_MJPEG) die("the camera has no Motion-JPEG mode");
    v4l2_streamparm rate{};
    rate.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    rate.parm.capture.timeperframe = {1, static_cast<unsigned>(fps)};
    request(fd, VIDIOC_S_PARM, &rate);

    v4l2_requestbuffers ask{};
    ask.count = 4;
    ask.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    ask.memory = V4L2_MEMORY_MMAP;
    if (request(fd, VIDIOC_REQBUFS, &ask)) die(std::string("camera: ") + strerror(errno));
    std::vector<void *> maps(ask.count);
    for (unsigned i = 0; i < ask.count; i++) {
        v4l2_buffer b{};
        b.type = ask.type;
        b.memory = ask.memory;
        b.index = i;
        if (request(fd, VIDIOC_QUERYBUF, &b)) die("camera: no buffers");
        maps[i] = mmap(nullptr, b.length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, b.m.offset);
        if (maps[i] == MAP_FAILED || request(fd, VIDIOC_QBUF, &b)) die("camera: no buffers");
    }
    int type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    if (request(fd, VIDIOC_STREAMON, &type)) die(std::string("camera: ") + strerror(errno));

    int quiet = 0;
    while (!stopping) {
        pollfd p{fd, POLLIN, 0};
        if (poll(&p, 1, 500) <= 0) {
            if (++quiet > 10) die("the camera stopped sending pictures");
            continue;
        }
        v4l2_buffer b{};
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        b.memory = V4L2_MEMORY_MMAP;
        if (request(fd, VIDIOC_DQBUF, &b)) {
            if (errno == EAGAIN) continue;
            die(std::string("camera: ") + strerror(errno));
        }
        quiet = 0;
        // Cameras pad or cut frames now and then; a JPEG starts with FF D8.
        const auto *data = static_cast<unsigned char *>(maps[b.index]);
        if (!(b.flags & V4L2_BUF_FLAG_ERROR) && b.bytesused > 1000 && data[0] == 0xFF && data[1] == 0xD8) {
            auto f = std::make_unique<Frame>();
            f->jpeg.assign(data, data + b.bytesused);
            f->want = control();
            captured.replace(std::move(f));
        }
        request(fd, VIDIOC_QBUF, &b);
    }
    request(fd, VIDIOC_STREAMOFF, &type);
    close(fd);
}

// ---- decoding

// Largest n/8 scale that keeps `size` within `limit`.
static tjscalingfactor scale_for(int size, int limit) {
    for (int n = 8; n > 1; n--)
        if (TJSCALED(size, (tjscalingfactor{n, 8})) <= limit) return {n, 8};
    return {1, 8};
}

static bool decode_jpeg(tjhandle tj, const Bytes &jpeg, int limit, int format, Bytes &out, int &w, int &h) {
    int sampling, colors;
    if (tjDecompressHeader3(tj, jpeg.data(), jpeg.size(), &w, &h, &sampling, &colors)) return false;
    const auto scale = scale_for(w, limit);
    w = TJSCALED(w, scale);
    h = TJSCALED(h, scale);
    out.resize(size_t(w) * h * tjPixelSize[format]);
    return !tjDecompress2(tj, jpeg.data(), jpeg.size(), out.data(), w, 0, h, format, TJFLAG_FASTDCT) || tjGetErrorCode(tj) != TJERR_FATAL;
}

static void decode() {
    const tjhandle tj = tjInitDecompress(), half = tjInitDecompress();
    while (!stopping) {
        FramePtr f = captured.take();
        if (!f) continue;
        f->effect = f->want.effect == "blur" || (f->want.effect == "image" && !f->want.image.empty());
        if (f->effect) {
            bool small_ok = false;
            std::thread other([&] { small_ok = decode_jpeg(half, f->jpeg, 960, TJPF_RGB, f->small, f->sw, f->sh); });
            const bool full_ok = decode_jpeg(tj, f->jpeg, 2560, TJPF_BGRX, f->full, f->w, f->h);
            other.join();
            if (!small_ok || !full_ok) continue;
        }
        decoded.put(std::move(f));
    }
}

// ---- person matting (Robust Video Matting, recurrent)

class Matting {
public:
    explicit Matting(const std::string &model) : env(ORT_LOGGING_LEVEL_ERROR) {
        Ort::SessionOptions o;
        o.SetIntraOpNumThreads(6);
        // Waiting threads sleep instead of burning a core each.
        o.AddConfigEntry("session.intra_op.allow_spinning", "0");
        o.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_ALL);
        session.emplace(env, model.c_str(), o);
    }

    void run(Frame &f) {
        if (f.sw != w || f.sh != h) {
            w = f.sw;
            h = f.sh;
            input.resize(size_t(w) * h * 3);
            forget();
        }
        const size_t n = size_t(w) * h;
        for (int c = 0; c < 3; c++) {
            float *to = input.data() + n * c;
            const unsigned char *from = f.small.data() + c;
            for (size_t i = 0; i < n; i++) to[i] = from[i * 3] * (1.f / 255);
        }
        const int64_t shape[] = {1, 3, h, w}, one[] = {1};
        float ratio = 384.f / w;
        std::vector<Ort::Value> in;
        in.push_back(Ort::Value::CreateTensor<float>(memory, input.data(), input.size(), shape, 4));
        for (auto &m : state) in.push_back(std::move(m));
        in.push_back(Ort::Value::CreateTensor<float>(memory, &ratio, 1, one, 1));
        static const char *names[] = {"src", "r1i", "r2i", "r3i", "r4i", "downsample_ratio"}, *results[] = {"pha", "r1o", "r2o", "r3o", "r4o"};
        auto out = session->Run(Ort::RunOptions{}, names, in.data(), in.size(), results, 5);
        const float *a = out[0].GetTensorData<float>();
        f.alpha.resize(n);
        // Pulls the edge in slightly: the outermost pixels are mostly wall.
        for (size_t i = 0; i < n; i++) f.alpha[i] = std::clamp((a[i] - 0.08f) * (1 / 0.88f), 0.f, 1.f);
        state.clear();
        for (int i = 1; i < 5; i++) state.push_back(std::move(out[i]));
    }

    void forget() {
        static const int64_t shape[] = {1, 1, 1, 1};
        state.clear();
        for (float &z : zero) state.push_back(Ort::Value::CreateTensor<float>(memory, &z, 1, shape, 4));
    }

private:
    Ort::Env env;
    std::optional<Ort::Session> session;
    Ort::MemoryInfo memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    std::vector<float> input;
    std::vector<Ort::Value> state;
    float zero[4] = {};
    int w = 0, h = 0;
};

static void matte(const std::string &model) {
    std::unique_ptr<Matting> matting;
    bool broken = false, was = false;
    while (!stopping) {
        FramePtr f = decoded.take();
        if (!f) continue;
        if (f->effect && !matting && !broken) {
            try {
                matting = std::make_unique<Matting>(model);
                matting->forget();
            } catch (const std::exception &e) {
                broken = true;
                fprintf(stderr, "background effects are off: %s\n", e.what());
            }
        }
        if (f->effect && !matting) f->effect = false;
        if (f->effect) {
            if (!was) matting->forget();
            matting->run(*f);
        }
        was = f->effect;
        matted.put(std::move(f));
    }
}

// ---- composing

// Linear interpolation positions from `from` samples to `to`.
struct Steps {
    std::vector<int> at;
    std::vector<float> part;
    void set(int from, int to) {
        if (int(at.size()) == to && last == from) return;
        last = from;
        at.resize(to);
        part.resize(to);
        for (int i = 0; i < to; i++) {
            const float p = std::clamp((i + 0.5f) * from / to - 0.5f, 0.f, from - 1.001f);
            at[i] = int(p);
            part[i] = p - at[i];
        }
    }
    int last = 0;
};

class Background {
public:
    // Four floats a pixel (B, G, R, unused), scaled up while composing.
    std::vector<float> pixels;
    int w = 0, h = 0;

    // Blurs the room only: the person is left out and the gap filled from
    // around it, or a glow of their colours would surround them.
    void blur(const Frame &f, int strength) {
        w = f.sw / 2;
        h = f.sh / 2;
        pixels.resize(size_t(w) * h * 4);
#pragma omp parallel for schedule(static) num_threads(4)
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++) {
                const size_t i = size_t(y * 2) * f.sw + x * 2;
                const float room = 1 - f.alpha[i] + 0.002f;
                float *p = &pixels[(size_t(y) * w + x) * 4];
                for (int c = 0; c < 3; c++) p[c] = f.small[i * 3 + 2 - c] * room;
                p[3] = room;
            }
        const int radius = 1 + strength * w / 2600;
        for (int pass = 0; pass < 3; pass++) {
            box(w, h, 4, size_t(w) * 4, radius);
            box(h, w, size_t(w) * 4, 4, radius);
        }
#pragma omp parallel for schedule(static) num_threads(4)
        for (int i = 0; i < w * h; i++) {
            const float k = 1 / pixels[i * 4 + 3];
            for (int c = 0; c < 3; c++) pixels[i * 4 + c] *= k;
        }
        loaded.clear();
    }

    bool image(const std::string &path) {
        if (path == loaded) return w > 0;
        loaded = path;
        w = 0;
        std::ifstream in(path, std::ios::binary);
        const Bytes jpeg((std::istreambuf_iterator<char>(in)), {});
        Bytes raw;
        const tjhandle tj = tjInitDecompress();
        const bool ok = !jpeg.empty() && decode_jpeg(tj, jpeg, 2560, TJPF_BGR, raw, w, h);
        tjDestroy(tj);
        if (!ok) {
            w = 0;
            fprintf(stderr, "cannot read the background image\n");
            return false;
        }
        pixels.resize(size_t(w) * h * 4);
        for (size_t i = 0; i < size_t(w) * h; i++)
            for (int c = 0; c < 3; c++) pixels[i * 4 + c] = raw[i * 3 + c];
        return true;
    }

private:
    std::string loaded;

    // Running-sum box blur along lines of `n` pixels `step` floats apart.
    void box(int n, int lines, size_t step, size_t next, int radius) {
        const float k = 1.f / (2 * radius + 1);
#pragma omp parallel for schedule(static) num_threads(4)
        for (int l = 0; l < lines; l++) {
            thread_local std::vector<float> line;
            line.resize(size_t(n) * 4);
            float *base = &pixels[l * next];
            for (int i = 0; i < n; i++) memcpy(&line[size_t(i) * 4], base + i * step, 16);
            float sum[4] = {};
            for (int i = -radius; i <= radius; i++)
                for (int c = 0; c < 4; c++) sum[c] += line[size_t(std::clamp(i, 0, n - 1)) * 4 + c];
            for (int i = 0; i < n; i++) {
                float *to = base + i * step;
                const float *in = &line[size_t(std::min(i + radius + 1, n - 1)) * 4], *out = &line[size_t(std::max(i - radius, 0)) * 4];
                for (int c = 0; c < 4; c++) {
                    to[c] = sum[c] * k;
                    sum[c] += in[c] - out[c];
                }
            }
        }
    }
};

static void compose(Frame &f, const Background &bg) {
    static Steps ax, ay, bx, by;
    ax.set(f.sw, f.w);
    ay.set(f.sh, f.h);
    bx.set(bg.w, f.w);
    by.set(bg.h, f.h);
#pragma omp parallel for schedule(static) num_threads(6)
    for (int y = 0; y < f.h; y++) {
        thread_local std::vector<float> a, b;
        a.resize(f.sw);
        b.resize(size_t(bg.w) * 4);
        const float *a0 = &f.alpha[size_t(ay.at[y]) * f.sw], *a1 = a0 + f.sw;
        for (int i = 0; i < f.sw; i++) a[i] = a0[i] + (a1[i] - a0[i]) * ay.part[y];
        const float *b0 = &bg.pixels[size_t(by.at[y]) * bg.w * 4], *b1 = b0 + size_t(bg.w) * 4;
        for (int i = 0; i < bg.w * 4; i++) b[i] = b0[i] + (b1[i] - b0[i]) * by.part[y];
        unsigned char *p = &f.full[size_t(y) * f.w * 4];
        for (int x = 0; x < f.w; x++, p += 4) {
            const float *s = &a[ax.at[x]];
            const float k = s[0] + (s[1] - s[0]) * ax.part[x];
            if (k > 0.996f) continue;
            const float *q = &b[size_t(bx.at[x]) * 4], t = bx.part[x];
            for (int c = 0; c < 3; c++) {
                const float back = q[c] + (q[c + 4] - q[c]) * t;
                p[c] = static_cast<unsigned char>(back + (p[c] - back) * k + 0.5f);
            }
        }
    }
}

// ---- recorder

class Recorder {
public:
    void push(std::shared_ptr<const Bytes> jpeg, const std::string &fifo) {
        {
            std::lock_guard hold(lock);
            path = fifo;
            if (fifo.empty()) return (void)change.notify_all();
            // A second of slack; past that the disk or encoder cannot keep up.
            if (queue.size() < 60) queue.push_back(std::move(jpeg));
        }
        change.notify_all();
    }

    void run() {
        int fd = -1;
        std::string open_path;
        while (true) {
            std::shared_ptr<const Bytes> jpeg;
            std::string want;
            {
                std::unique_lock hold(lock);
                change.wait_for(hold, std::chrono::milliseconds(100), [&] { return !queue.empty() || path != open_path || stopping; });
                want = path;
                if (!queue.empty()) {
                    jpeg = queue.front();
                    queue.pop_front();
                }
                if (stopping && queue.empty()) want.clear();
            }
            if (want.empty() && !jpeg && fd >= 0) {
                // Everything is written. The missing FIFO says so: a recorder
                // with a microphone does not end when the pictures do.
                close(fd);
                fd = -1;
                unlink(open_path.c_str());
            }
            if (want.empty()) open_path.clear();
            if (!want.empty() && fd < 0 && want != open_path) {
                fd = open(want.c_str(), O_WRONLY | O_NONBLOCK | O_CLOEXEC);
                if (fd < 0) continue; // the recorder is not reading yet
                fcntl(fd, F_SETFL, 0);
                open_path = want;
            }
            if (jpeg && fd >= 0) {
                char head[96];
                const int n = snprintf(head, sizeof head, "--ffmpeg\r\nContent-type: image/jpeg\r\nContent-length: %zu\r\n\r\n", jpeg->size());
                if (!send(fd, head, n) || !send(fd, jpeg->data(), jpeg->size()) || !send(fd, "\r\n", 2)) {
                    close(fd); // the recorder ended; do not reopen its FIFO
                    fd = -1;
                }
            }
            if (stopping && fd < 0) return;
        }
    }

private:
    std::mutex lock;
    std::condition_variable change;
    std::deque<std::shared_ptr<const Bytes>> queue;
    std::string path;

    static bool send(int fd, const void *data, size_t n) {
        const char *at = static_cast<const char *>(data);
        while (n) {
            const ssize_t w = write(fd, at, n);
            if (w < 0 && errno == EINTR) continue;
            if (w <= 0) return false;
            at += w;
            n -= w;
        }
        return true;
    }
};

static void publish(const Bytes &jpeg, const std::string &path) {
    const std::string tmp = path + ".tmp";
    const int fd = open(tmp.c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    if (fd < 0) return;
    const bool whole = write(fd, jpeg.data(), jpeg.size()) == ssize_t(jpeg.size());
    close(fd);
    if (whole) rename(tmp.c_str(), path.c_str());
}

int main(int argc, char **argv) {
    if (argc != 8) die("usage: kitty-fx DEVICE WIDTH HEIGHT FPS FRAME_FILE CONTROL_FILE MODEL");
    signal(SIGPIPE, SIG_IGN);
    for (int s : {SIGTERM, SIGINT}) signal(s, [](int) { stopping = true; });
    const std::string frame_file = argv[5];

    Recorder recorder;
    std::vector<std::thread> threads;
    threads.emplace_back(watch_control, std::string(argv[6]));
    threads.emplace_back(capture, argv[1], atoi(argv[2]), atoi(argv[3]), atoi(argv[4]));
    threads.emplace_back(decode);
    threads.emplace_back(matte, std::string(argv[7]));
    threads.emplace_back([&] { recorder.run(); });

    const tjhandle tj = tjInitCompress();
    Background background;
    unsigned char *packed = nullptr;
    unsigned long room = 0;
    const bool stats = getenv("KITTY_FX_STATS");
    int count = 0;
    double age = 0;
    auto since = std::chrono::steady_clock::now();
    while (!stopping) {
        FramePtr f = matted.take();
        if (!f) continue;
        std::shared_ptr<const Bytes> out;
        bool ready = f->effect;
        if (ready) {
            if (f->want.effect == "blur") background.blur(*f, f->want.strength);
            else ready = background.image(f->want.image);
        }
        if (ready) {
            compose(*f, background);
            unsigned long size = room;
            if (!tjCompress2(tj, f->full.data(), f->w, 0, f->h, TJPF_BGRX, &packed, &size, TJSAMP_420, 93, TJFLAG_FASTDCT)) out = std::make_shared<Bytes>(packed, packed + size);
            room = std::max(room, size);
        }
        if (!out) out = std::make_shared<Bytes>(std::move(f->jpeg));
        publish(*out, frame_file);
        if (stats) {
            const auto now = std::chrono::steady_clock::now();
            count++;
            age += std::chrono::duration<double, std::milli>(now - f->born).count();
            if (now - since > std::chrono::seconds(1)) {
                fprintf(stderr, "%d fps, %.1f ms\n", count, age / count);
                count = 0;
                age = 0;
                since = now;
            }
        }
        // The newest choice, not the one from when the frame was taken.
        recorder.push(out, control().record);
    }
    for (auto &t : threads) t.join();
    unlink((frame_file + ".tmp").c_str());
    return 0;
}
