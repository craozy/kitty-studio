"""Local speech listener for Voice Sync.

Transcribes a microphone (or an audio file, for tests) with Vosk and keeps
the last few words in a small state file that kitty-studio polls. Audio never
leaves this process and nothing is recorded.

usage: listen.py ENGINE_DIR MODEL_DIR STATE_FILE WORDS_FILE OWNER_PID SOURCE
  SOURCE: "" for the default microphone, a PulseAudio source name, or file:PATH
"""
import ctypes
import json
import os
import signal
import subprocess
import sys

RATE = 16000
CHUNK = RATE * 2 // 10  # 100 ms of s16le mono
KEEP = 12

engine, model_dir, state_file, words_file, owner, source = sys.argv[1:7]
seq = 0
audio = None


def publish(status, text=""):
    global seq
    seq += 1
    tmp = state_file + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"seq": seq, "status": status, "text": text}, f, ensure_ascii=False)
    os.replace(tmp, state_file)


def finish(*_):
    if audio is not None:
        audio.kill()
    for path in (state_file, state_file + ".tmp", words_file):
        try:
            os.unlink(path)
        except FileNotFoundError:
            pass
    os._exit(0)


def owner_alive():
    try:
        os.kill(int(owner), 0)
        return True
    except ProcessLookupError:
        return False


def load():
    lib = ctypes.CDLL(os.path.join(engine, "libvosk.so"))
    lib.vosk_model_new.restype = ctypes.c_void_p
    lib.vosk_model_new.argtypes = [ctypes.c_char_p]
    lib.vosk_model_find_word.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
    for name in ("vosk_recognizer_new", "vosk_recognizer_new_grm"):
        getattr(lib, name).restype = ctypes.c_void_p
    lib.vosk_recognizer_new.argtypes = [ctypes.c_void_p, ctypes.c_float]
    lib.vosk_recognizer_new_grm.argtypes = [ctypes.c_void_p, ctypes.c_float, ctypes.c_char_p]
    lib.vosk_recognizer_accept_waveform.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
    for name in ("vosk_recognizer_result", "vosk_recognizer_partial_result"):
        getattr(lib, name).restype = ctypes.c_char_p
        getattr(lib, name).argtypes = [ctypes.c_void_p]
    lib.vosk_set_log_level(-1)
    model = lib.vosk_model_new(model_dir.encode())
    if not model:
        raise RuntimeError("the speech model could not be loaded")
    with open(words_file, encoding="utf-8") as f:
        words = sorted(set(f.read().split()))
    known = [w for w in words if lib.vosk_model_find_word(model, w.encode()) >= 0]
    # Limiting the vocabulary to the script makes recognition of it far more
    # reliable; anything else is heard as [unk].
    if known:
        grammar = json.dumps(known + ["[unk]"], ensure_ascii=False).encode()
        rec = lib.vosk_recognizer_new_grm(model, RATE, grammar)
    else:
        rec = lib.vosk_recognizer_new(model, RATE)
    if not rec:
        raise RuntimeError("the speech recognizer could not be created")
    return lib, rec


def open_audio():
    if source.startswith("file:"):
        cmd = ["ffmpeg", "-nostdin", "-loglevel", "error", "-re", "-i", source[5:],
               "-ac", "1", "-ar", str(RATE), "-f", "s16le", "-"]
    else:
        cmd = ["parec", "--format=s16le", f"--rate={RATE}", "--channels=1",
               "--latency-msec=50", "--client-name=kitty-studio Voice Sync"]
        if source:
            # parec waits forever for a source that does not exist.
            listed = subprocess.run(["pactl", "list", "short", "sources"], capture_output=True, text=True)
            if source not in [line.split("\t")[1] for line in listed.stdout.splitlines() if "\t" in line]:
                raise RuntimeError(f"there is no microphone named {source}")
            cmd.append("--device=" + source)
    return subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)


def main():
    global audio
    os.umask(0o077)
    signal.signal(signal.SIGTERM, finish)
    signal.signal(signal.SIGINT, finish)
    publish("loading")
    try:
        lib, rec = load()
        audio = open_audio()
    except (OSError, RuntimeError) as e:
        publish("error", str(e))
        return
    publish("ready")
    done, shown = [], None
    while True:
        data = audio.stdout.read(CHUNK)
        if not data:
            publish("error", "the microphone stopped")
            return
        if lib.vosk_recognizer_accept_waveform(rec, data, len(data)):
            done = (done + json.loads(lib.vosk_recognizer_result(rec))["text"].split())[-KEEP:]
            partial = []
        else:
            partial = json.loads(lib.vosk_recognizer_partial_result(rec))["partial"].split()
        text = " ".join((done + partial)[-KEEP:])
        if text != shown:
            shown = text
            publish("ready", text)
        if not owner_alive():
            finish()


main()
