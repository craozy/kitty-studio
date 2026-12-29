# Architecture

kitty-studio is a Blood program that owns the hardware and all state. The windows and remote clients only show that state and ask for changes.

```
camera ── kitty-fx ──┬── newest frame (tmpfs) ── KittyLive ── window
   │                 └── FIFO ── ffmpeg ── Recordings/*.mp4
   └── V4L2 controls ── kitty-studio (Blood) ── HTTP / WebSocket ── window, clients
microphone ── listen.py (Vosk) ── last words ──┘
```

## Modules

| Files | Role |
|---|---|
| `model.blood` | Domain model, with no side effects |
| `host.blood` | Side effects: recorder, camera feed, disk space, backgrounds. Callers change the model, then `apply` carries out the difference or puts it back |
| `devices.blood`, `usb.blood`, `uvc.blood` | Finding Elgato devices through sysfs, and camera controls through V4L2 |
| `server.blood`, `rpc.blood`, `plugin.blood` | WebSocket and HTTP server, own methods, and the Stream Deck plugin API |
| `gui.blood`, `gui/*.qml`, `gui/live/` | Desktop window, its state, and the C++ item that draws frames |
| `fx/kitty-fx.cpp` | Camera hub: keeps the camera open, shares frames, applies background effects |
| `voice.blood`, `voice/listen.py` | Matching speech to the script, and local speech recognition |
| `library.blood`, `store.blood` | Scripts as Markdown files, and settings |
| `chat.blood` | Twitch, Kick and YouTube chat |
| `tuiapp.blood`, `ui.blood`, `app.blood`, `main.blood` | Terminal interface and commands |

`main.blood` holds only `main()`: with more functions in that namespace, `blood build` does not find the entry.

## Video path

The camera sends JPEG frames. The hub puts each one in `$XDG_RUNTIME_DIR` with an atomic rename, and `KittyLive` learns of it through inotify and draws it. Nothing is queued, so a slow reader skips frames instead of falling behind.

Delay measured with a synthetic 60 fps source, from the frame entering the program to it reaching the window's video sink:

| | 1080p | 4K |
|---|---|---|
| H.264 over UDP to a media player (first version) | 145 ms | 223 ms |
| Current path | 23 ms | 45 ms |

Background effects add about 20 ms at 1080p. The hub runs Robust Video Matting at 960 pixels wide, blurs the room without the person so that their colours do not bleed, and composes at full size.

Recordings read frames from the hub through a FIFO, so starting and stopping does not reopen the camera. The hub removes the FIFO after its last frame. MP4 files are fragmented and stay playable if the recorder is killed. When kitty-studio dies, a watcher ends every process it started and removes the last frame.

Without the hub, or with a capture card, `ffmpeg` holds the camera and is restarted for each recording.

## Voice Sync

`listen.py` limits Vosk's vocabulary to the words in the script and publishes the last twelve words heard. The matcher looks for them near the reading position: the next word needs no further proof, a jump ahead needs a phrase, and going back needs a longer one. Sound is never stored.

## Server

It listens on `127.0.0.1` only and refuses requests from web pages: WebSocket clients by `Origin`, and `POST /rpc` by `Origin` and `Host`. Messages are limited to 1 MiB.

## Stream Deck plugin API

Recovered from the Swift metadata and code of Elgato Studio 2.1.0 (2482) for macOS, for interoperability:

- Ports 1864 to 1874, taking the first free one. Accepts the origin `streamdeck://`.
- Methods: `getApplicationInfo`, `getRecordingInformation`, `setIsRecording`, `takeSnapshot`, `getLastRecordingItemInformation`, `getSignalInformation`, `getPreviewInformation`, `setPreviewInformation`, `getDevices`, `getSupportedProperties`, `getSupportedActions`, `getProperty`, `setProperty`, `invokeAction`, `resetProperty`, `resetCategory`, `setSubscription`.
- Notifications: `recordingInformationChanged`, `lastRecordingItemInformationChanged`, `signalInformationChanged`, `previewInformationChanged`, `devicesChanged`, `propertyChanged`. Subscriptions to `supportedPropertiesChanged` and `supportedActionsChanged` are accepted, but those are never sent.
- Errors: -32601, -32602, and -32001 for requests the current state does not allow.

Assumed rather than seen in the binary: the `type` key in `valueInfo`, the numeric order of enumerated values (including `voiceSyncStatus`), the values of `recordingItemType`, and the reply to `setSubscription`.

Not implemented: item thumbnails, audio levels, `openStorageLocation`, and the prompter's brightness, overlay and chat properties.

## Out of scope

- The physical Prompter, which needs DisplayLink's proprietary driver.
- Marketplace, accounts, telemetry and firmware updates, which are Elgato services.
