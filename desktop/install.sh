#!/bin/sh
# Adds kitty-studio to the application launcher for the current user. Run it
# again after moving the project folder.
set -eu
app=$(cd "$(dirname "$0")/.." && pwd)
data=${XDG_DATA_HOME:-$HOME/.local/share}
[ -x "$app/kitty-studio" ] || { echo "build it first: blood build -o kitty-studio" >&2; exit 1; }
mkdir -p "$data/applications" "$data/icons/hicolor/scalable/apps"
cp "$app/desktop/kitty-studio.svg" "$data/icons/hicolor/scalable/apps/kitty-studio.svg"
# The icon is a full path because launchers already running do not notice new
# theme icons. Path keeps recordings and scripts in the project folder.
cat > "$data/applications/kitty-studio.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=kitty-studio
Comment=Camera, recording and prompter
Comment[es]=Cámara, grabación y prompter
Exec="$app/kitty-studio" gui
Path=$app
Icon=$data/icons/hicolor/scalable/apps/kitty-studio.svg
StartupWMClass=kitty-studio
Terminal=false
Categories=AudioVideo;Video;Recorder;
Keywords=camara;webcam;facecam;grabar;prompter;elgato;
EOF
command -v update-desktop-database >/dev/null && update-desktop-database "$data/applications" || true
echo "Installed: $data/applications/kitty-studio.desktop"
