#!/bin/sh
# Copies the shared game data + assets into godot/ (those copies are not committed: the web files stay the source).
# Hero models are decompressed (meshopt + quantization removed) because Godot's glTF importer can't read meshopt.
# Needs node + gltf-transform (npm i @gltf-transform/cli@4; pass GLTF=path/to/gltf-transform if not on PATH).
set -e
cd "$(dirname "$0")/.."
GLTF=${GLTF:-gltf-transform}
G=godot
mkdir -p $G/data $G/models/hero $G/models/Textures $G/audio $G/skies $G/textures
cp data/*.json $G/data/
cp models/*.glb $G/models/ && cp models/Textures/* $G/models/Textures/
for f in models/hero/*.glb; do
  o=$G/models/hero/$(basename "$f")
  [ "$o" -nt "$f" ] || $GLTF dequantize "$f" "$o" >/dev/null
done
cp audio/* $G/audio/ ; cp skies/*.hdr $G/skies/
cp -r textures/* $G/textures/
echo "godot-sync: data + assets copied into godot/"
