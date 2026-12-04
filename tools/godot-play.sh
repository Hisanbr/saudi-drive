#!/bin/sh
# Plays the Godot game for a few seconds with screenshots in /tmp/sdz-shots (needs xvfb-run). Usage: sh tools/godot-play.sh [day|night] [touch] [WxH]
cd "$(dirname "$0")/../godot" || exit 1
GODOT=${GODOT:-godot}
RES=${3:-1280x600}
$GODOT --headless --import >/dev/null 2>&1
xvfb-run -a -s "-screen 0 ${RES}x24" $GODOT --path . --rendering-driver opengl3 --resolution $RES res://tests/play.tscn -- "$@" 2>&1 | grep -vE "ALSA|audio|^\s+at: |^$|Godot Engine|OpenGL API"
