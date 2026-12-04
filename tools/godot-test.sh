#!/bin/sh
# Godot tests (G1+). Usage: sh tools/godot-test.sh [test names]   — needs GODOT=path/to/godot (4.7.2) and a synced godot/ (tools/godot-sync.sh)
cd "$(dirname "$0")/../godot" || exit 1
GODOT=${GODOT:-godot}
$GODOT --headless --import >/dev/null 2>&1   # also refreshes the class list (new class_name scripts)
$GODOT --headless -s res://tests/run.gd -- "$@" 2>&1 | grep --line-buffered -E "^(PASS|FAIL|==|RESULT|  )|SCRIPT ERROR|Parse Error|Invalid"
