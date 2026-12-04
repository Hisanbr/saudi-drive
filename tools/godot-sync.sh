#!/bin/sh
# Copies the shared game data + assets into godot/ (those copies are not committed: the web files stay the source).
# Hero models are decompressed (meshopt + quantization removed) because Godot's glTF importer can't read meshopt.
# Needs node + gltf-transform (npm i @gltf-transform/cli@4; pass GLTF=path/to/gltf-transform if not on PATH).
set -e
cd "$(dirname "$0")/.."
GLTF=${GLTF:-gltf-transform}
G=godot
mkdir -p $G/data $G/models/hero $G/models/traffic $G/audio $G/skies $G/textures
cp data/*.json $G/data/
# v0.85: the Kenney cars are not in the app any more (models/*.glb stay for the frozen web version only)
rm -f $G/models/*.glb $G/models/*.glb.import; rm -rf $G/models/Textures
for f in models/hero/*.glb models/traffic/*.glb; do
  o=$G/models/$(basename "$(dirname "$f")")/$(basename "$f")
  [ "$o" -nt "$f" ] || $GLTF dequantize "$f" "$o" >/dev/null
done
cp audio/* $G/audio/ ; cp skies/*.hdr $G/skies/
cp -r textures/* $G/textures/
echo "godot-sync: data + assets copied into godot/"
