#!/bin/sh
# Screenshots of the Godot world (needs xvfb-run). Usage: sh tools/godot-shots.sh [day|sunset|night] [low|medium|high]
cd "$(dirname "$0")/../godot" || exit 1
GODOT=${GODOT:-godot}
$GODOT --headless --import >/dev/null 2>&1
xvfb-run -a -s "-screen 0 1280x600x24" $GODOT --path . --rendering-driver opengl3 --resolution 1280x600 res://tests/shots.tscn -- "$@" 2>&1 | grep -vE "audio|^\s+at: |^$|Godot Engine|OpenGL API"
