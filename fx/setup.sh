#!/bin/sh
# Installs the camera hub (background blur and images, instant recording) for
# the current user: downloads ONNX Runtime (MIT) and the Robust Video Matting
# model (GPL-3.0) and builds kitty-fx. Needs g++ and libjpeg-turbo.
# Usage: fx/setup.sh [DOWNLOAD_DIR]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
dest=${KITTY_STUDIO_FX_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/kitty-studio/fx}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dl=${1:-$tmp}

get() { # URL FILE SHA256
    [ -f "$dl/$2" ] || curl -fL --proto '=https' -o "$dl/$2" "$1"
    echo "$3  $dl/$2" | sha256sum -c -
}
get https://github.com/microsoft/onnxruntime/releases/download/v1.32.0/onnxruntime-linux-x64-1.32.0.tgz \
    ort.tgz bb169b7e374731730d2ae406fb39de7be4b315f413a9132efe896261c31bb503
get https://github.com/PeterL1n/RobustVideoMatting/releases/download/v1.0.0/rvm_mobilenetv3_fp32.onnx \
    rvm.onnx 88d4531297118f595bf2fd60f6f566aec2e559393802d1f436c380f0cbbd2828

mkdir "$tmp/ort"
tar xzf "$dl/ort.tgz" -C "$tmp/ort" --strip-components=1
g++ -std=c++20 -O3 -march=native -fopenmp "$here/kitty-fx.cpp" -I"$tmp/ort/include" -L"$tmp/ort/lib" \
    -lonnxruntime -lturbojpeg -Wl,-rpath,'$ORIGIN' -o "$tmp/kitty-fx"
mkdir -p "$dest"
# Moved into place, so a running hub is not disturbed.
cp -L "$tmp/ort/lib/libonnxruntime.so.1" "$dest/.lib" && mv "$dest/.lib" "$dest/libonnxruntime.so.1"
cp "$dl/rvm.onnx" "$dest/.model" && mv "$dest/.model" "$dest/rvm.onnx"
mv "$tmp/kitty-fx" "$dest/kitty-fx"
echo "Installed in $dest"
