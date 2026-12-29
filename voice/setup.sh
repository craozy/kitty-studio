#!/bin/sh
# Installs the Voice Sync speech engine (Vosk) and its Spanish and English
# models for the current user. Usage: voice/setup.sh [DOWNLOAD_DIR]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
dest=${KITTY_STUDIO_VOICE_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/kitty-studio/voice}
if [ $# -gt 0 ]; then dl=$1; else dl=$(mktemp -d); trap 'rm -rf "$dl"' EXIT; fi

get() { # URL FILE SHA256
    [ -f "$dl/$2" ] || curl -fL --proto '=https' -o "$dl/$2" "$1"
    echo "$3  $dl/$2" | sha256sum -c -
}
get https://files.pythonhosted.org/packages/fc/ca/83398cfcd557360a3d7b2d732aee1c5f6999f68618d1645f38d53e14c9ff/vosk-0.3.45-py3-none-manylinux_2_12_x86_64.manylinux2010_x86_64.whl \
    vosk.whl 25e025093c4399d7278f543568ed8cc5460ac3a4bf48c23673ace1e25d26619f
get https://alphacephei.com/vosk/models/vosk-model-small-es-0.42.zip \
    vosk-model-small-es-0.42.zip 09b239888f633ef2f0b4e09736e3d9936acfd810bc65d53fad45261762c6511f
get https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip \
    vosk-model-small-en-us-0.15.zip 30f26242c4eb449f948e42cb302dd7a686cb29a3423a8367f99ff41780942498

mkdir -p "$dest"
python3 - "$dl" "$dest" <<'PY'
import os, shutil, sys, zipfile
dl, dest = sys.argv[1:]
with zipfile.ZipFile(f"{dl}/vosk.whl") as z, open(f"{dest}/libvosk.so", "wb") as f:
    shutil.copyfileobj(z.open("vosk/libvosk.so"), f)
for name, lang in (("vosk-model-small-es-0.42", "es"), ("vosk-model-small-en-us-0.15", "en")):
    if not os.path.isdir(f"{dest}/{lang}"):
        with zipfile.ZipFile(f"{dl}/{name}.zip") as z:
            z.extractall(dest)
        os.rename(f"{dest}/{name}", f"{dest}/{lang}")
PY
cp "$here/listen.py" "$dest/listen.py"
echo "Voice Sync installed in $dest"
