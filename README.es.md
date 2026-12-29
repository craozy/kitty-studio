<p align="center"><img src="desktop/kitty-studio.svg" width="180" alt="Ícono de kitty-studio: un gato con una cámara instantánea"></p>

<h1 align="center">kitty-studio</h1>

<p align="center">Un estudio de cámara para Elgato Facecam en Linux: vista en vivo, grabación, fondo desenfocado y un prompter que sigue tu voz.</p>

<p align="center"><a href="README.md">English</a> · <b>Español</b></p>

![Ventana principal](docs/screenshots/es/main.png)

Las capturas muestran la interfaz real con un dibujo en lugar de la cámara.

## Qué hace

- **Vista en vivo** a 60 fps, dibujada directamente con los fotogramas de la cámara.
- **Controles de cámara**: zoom, brillo, contraste, saturación, nitidez, bloqueo de exposición y de balance de blancos, y encuadres guardados.
- **Grabación** hasta 4K con sonido, y fotos al instante, sin interrumpir la vista.
- **Fondo desenfocado o reemplazado**, sin pantalla verde. Se aplica a la vista, las fotos y las grabaciones.
- **Prompter con Voice Sync**: el guion avanza mientras lo lees en voz alta, espera si improvisas y retoma donde ibas. En español e inglés, sin conexión.
- **Lector de chat en vivo** de Twitch, Kick y YouTube, desde la terminal.
- **API de control local** (JSON-RPC por WebSocket), basada en la que Elgato Studio ofrece a su plugin de Stream Deck.

El vídeo, el sonido y la voz se procesan en tu equipo.

| Fondo desenfocado, grabando con Voice Sync | Imagen de fondo |
|---|---|
| ![Fondo desenfocado](docs/screenshots/es/blur.png) | ![Fondo reemplazado](docs/screenshots/es/background.png) |

![Editor de guiones](docs/screenshots/es/editor.png)

En esas dos imágenes con fondo el efecto está compuesto a mano, porque el modelo busca personas y no reconoce a un gato de caricatura.

## Requisitos

- Linux con PipeWire o PulseAudio, y una cámara Elgato con Motion-JPEG. Está desarrollado con una Facecam 4K; otros modelos no se han probado.
- Para compilarlo, [Blood](https://github.com/anomalyco/blood) 0.0.26 y Clang.
- `ffmpeg`, Python 3, `g++`, `make`, Qt 6 (declarative, multimedia) y libjpeg-turbo.

En Arch Linux:

```sh
sudo pacman -S clang ffmpeg python gcc make qt6-declarative qt6-multimedia qt6-multimedia-ffmpeg libjpeg-turbo libpulse
```

## Instalación

En Arch Linux y derivados, con un procesador x86-64 con AVX2 y Qt 6.12 o posterior:

```sh
curl -fsSL https://install.craozy.dev/kitty-studio | bash
```

Descarga la última versión publicada, comprueba su SHA-256, instala los paquetes que falten y añade kitty-studio al launcher. Pregunta antes de añadir los efectos de fondo y Voice Sync. El programa, las grabaciones y los guiones quedan en `~/.local/share/kitty-studio/app`. Ejecútalo otra vez para actualizar: las grabaciones y los guiones se conservan.

### Desde el código

Desde la carpeta del proyecto:

```sh
blood build -o kitty-studio   # el programa
gui/build.sh                  # módulo de vídeo en vivo para la ventana
fx/setup.sh                   # efectos de fondo (descarga unos 28 MB)
voice/setup.sh                # Voice Sync (descarga unos 90 MB)
desktop/install.sh            # lo añade al launcher
```

`fx/setup.sh` y `voice/setup.sh` son opcionales. Se instalan en `~/.local/share/kitty-studio` y comprueban el SHA-256 de cada descarga. Sin el primero no hay efectos de fondo y la vista se detiene un momento al empezar o parar de grabar.

## Uso

```sh
./kitty-studio gui
```

| Tecla | Acción |
|---|---|
| `R` | Empezar o parar de grabar |
| `F` | Sacar una foto |
| `V` | Activar o parar Voice Sync |
| `H` o doble clic | Ocultar los paneles |
| `↑` `↓` | Párrafo anterior o siguiente |
| `F11` | Pantalla completa |

La ventana usa el idioma del sistema, español o inglés. El botón junto al nombre lo cambia y recuerda la elección.

Las grabaciones van a `Recordings/` y los guiones a `kitty-studio-library/`, dentro de la carpeta desde la que se ejecuta. Las grabaciones no tienen sonido hasta que eliges un micrófono.

Otros comandos:

```sh
./kitty-studio tui              # interfaz de terminal
./kitty-studio record 10        # graba diez segundos
./kitty-studio snapshot         # saca una foto
./kitty-studio uvc list         # todos los controles de la cámara
./kitty-studio voice            # sigue el guion actual por voz
./kitty-studio chat kick NOMBRE # lee un chat en vivo
./kitty-studio serve            # solo la API de control
./kitty-studio help
```

## Límites conocidos

- Los efectos de fondo usan unos cuatro núcleos de CPU a 1080p. Con la cámara en 4K, su resultado sale a 2400×1350.
- Los objetos que tengas en la mano pueden tomarse por fondo.
- Las capturadoras (Cam Link, Game Capture) se detectan pero no se han probado, y no tienen efectos de fondo.
- La API de control no se ha probado con el plugin oficial de Stream Deck.
- El chat de Twitch y Kick se lee por una conexión sin cifrar, porque Blood solo admite TLS 1.3. Nunca se envían credenciales.

El funcionamiento interno está en [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) (en inglés).

## Desarrollo

```sh
blood check
blood test
blood lint
```

## Licencia

Copyright (C) 2026 Adrian Rao. Publicado bajo la [Licencia Pública General de GNU v3.0](LICENSE).

## Créditos

- El ícono se basa en el logo de la terminal [kitty](https://github.com/kovidgoyal/kitty) (GPL-3.0).
- La separación del fondo usa [Robust Video Matting](https://github.com/PeterL1n/RobustVideoMatting) (GPL-3.0) sobre [ONNX Runtime](https://github.com/microsoft/onnxruntime) (MIT).
- El reconocimiento de voz usa [Vosk](https://github.com/alphacep/vosk-api) (Apache-2.0).

Proyecto independiente, sin relación con Elgato ni Corsair. Elgato, Facecam y Stream Deck son marcas de sus dueños.
