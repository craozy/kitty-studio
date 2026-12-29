#!/bin/sh
# Builds the live video module the window needs into gui/modules/KittyLive.
# Needs g++, make, qt6-base, qt6-declarative, qt6-multimedia, libjpeg-turbo.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
qmake6 "$here/live/live.pro" >/dev/null
make -j"$(nproc)" >/dev/null
mkdir -p "$here/modules/KittyLive"
# Replaced, not rewritten: a running window keeps the one it loaded.
cp libkittylive.so "$here/modules/KittyLive/.new" && mv "$here/modules/KittyLive/.new" "$here/modules/KittyLive/libkittylive.so"
cp "$here/live/qmldir" "$here/modules/KittyLive/qmldir"
echo "Built $here/modules/KittyLive"
