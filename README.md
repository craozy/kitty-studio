<p align="center"><img src="desktop/kitty-studio.svg" width="180" alt="kitty-studio icon: a cat holding an instant camera"></p>

<h1 align="center">kitty-studio</h1>

<p align="center">A camera studio for Elgato Facecam on Linux: live view, recording, background blur and a prompter that follows your voice.</p>

<p align="center"><b>English</b> · <a href="README.es.md">Español</a></p>

![Main window](docs/screenshots/en/main.png)

The screenshots show the real interface with a drawing in place of the camera.

## Features

- **Live view** at 60 fps, drawn straight from the camera's own frames.
- **Camera controls**: zoom, brightness, contrast, saturation, sharpness, exposure and white balance locks, saved framings.
- **Recording** up to 4K with sound, and instant photos, without interrupting the view.
- **Background blur or replacement**, with no green screen. It applies to the view, photos and recordings.
- **Prompter with Voice Sync**: the script follows you as you read it aloud, waits when you go off script and picks up where you left off. Spanish and English, offline.
- **Live chat reader** for Twitch, Kick and YouTube, from the command line.
- **Local control API** (JSON-RPC over WebSocket) modelled on the one Elgato Studio offers its Stream Deck plugin.

Video, sound and speech are processed on your computer.

| Background blur, recording with Voice Sync | Background image |
|---|---|
| ![Blurred background](docs/screenshots/en/blur.png) | ![Replaced background](docs/screenshots/en/background.png) |

![Script editor](docs/screenshots/en/editor.png)

In these two background pictures the effect was composed by hand, because the model looks for people and does not recognise a cartoon cat.

## Requirements

- Linux with PipeWire or PulseAudio, and an Elgato camera with Motion-JPEG. Developed with a Facecam 4K; other models are untested.
- To build from source, [Blood](https://github.com/anomalyco/blood) 0.0.26 and Clang.
- `ffmpeg`, Python 3, `g++`, `make`, Qt 6 (declarative, multimedia) and libjpeg-turbo.

On Arch Linux:

```sh
sudo pacman -S clang ffmpeg python gcc make qt6-declarative qt6-multimedia qt6-multimedia-ffmpeg libjpeg-turbo libpulse
```

## Install

On Arch Linux and derivatives, with an x86-64 processor with AVX2 and Qt 6.12 or later:

```sh
curl -fsSL https://install.craozy.dev/kitty-studio | bash
```

It downloads the latest release, checks its SHA-256, installs the missing packages and adds kitty-studio to the application launcher. It asks before adding background effects and Voice Sync. The program, your recordings and your scripts live in `~/.local/share/kitty-studio/app`. Run it again to update: recordings and scripts are kept.

### From source

Run these from the project folder:

```sh
blood build -o kitty-studio   # the program
gui/build.sh                  # live video module for the window
fx/setup.sh                   # background effects (downloads about 28 MB)
voice/setup.sh                # Voice Sync (downloads about 90 MB)
desktop/install.sh            # adds it to the application launcher
```

`fx/setup.sh` and `voice/setup.sh` are optional. They install into `~/.local/share/kitty-studio` and check the SHA-256 of every download. Without the first, there are no background effects and the view pauses briefly when a recording starts or stops.

## Use

```sh
./kitty-studio gui
```

| Key | Action |
|---|---|
| `R` | Start or stop recording |
| `F` | Take a photo |
| `V` | Voice Sync on or off |
| `H` or double click | Hide the panels |
| `↑` `↓` | Previous or next paragraph |
| `F11` | Full screen |

The window follows the system language, English or Spanish. The button next to the name switches it and remembers the choice.

Recordings go to `Recordings/` and scripts to `kitty-studio-library/`, inside the folder the program runs from. Recordings have no sound until you choose a microphone.

Other commands:

```sh
./kitty-studio tui              # terminal interface
./kitty-studio record 10        # record ten seconds
./kitty-studio snapshot         # take a photo
./kitty-studio uvc list         # every control the camera has
./kitty-studio voice            # follow the current script by voice
./kitty-studio chat kick NAME   # read a live chat
./kitty-studio serve            # control API only
./kitty-studio help
```

## Known limits

- Background effects use about four CPU cores at 1080p. With a 4K camera mode their output is 2400×1350.
- Objects you hold may be taken for background.
- Capture cards (Cam Link, Game Capture) are detected but untested, and have no background effects.
- The control API has not been tried with the official Stream Deck plugin.
- Twitch and Kick chat is read over an unencrypted connection, because Blood only supports TLS 1.3. No credentials are ever sent.

How it works inside is described in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Development

```sh
blood check
blood test
blood lint
```

## License

Copyright (C) 2026 Adrian Rao. Licensed under the [GNU General Public License v3.0](LICENSE).

## Credits

- The icon is based on the [kitty](https://github.com/kovidgoyal/kitty) terminal logo (GPL-3.0).
- Background separation uses [Robust Video Matting](https://github.com/PeterL1n/RobustVideoMatting) (GPL-3.0) on [ONNX Runtime](https://github.com/microsoft/onnxruntime) (MIT).
- Speech recognition uses [Vosk](https://github.com/alphacep/vosk-api) (Apache-2.0).

An independent project, not affiliated with Elgato or Corsair. Elgato, Facecam and Stream Deck are trademarks of their owners.
