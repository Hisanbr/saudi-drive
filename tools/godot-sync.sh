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
# g25 "Speed": 3D textures are GPU-compressed with mipmaps (project.godot [importer_defaults]); before, they were
# lossless without mipmaps (bigger files, slow + shimmering far away). 2D screen pictures stay lossless and sharp,
# normal maps get the normal-map compression. An .import with only [params] is filled in by Godot's import.
imp() {  # imp FILE MODE MIPMAPS NORMAL
  f=$1.import
  want="compress/mode=$2 mipmaps/generate=$3 compress/normal_map=$4"
  [ -f "$f" ] && grep -q "^compress/mode=$2$" "$f" && grep -q "^mipmaps/generate=$3$" "$f" && grep -q "^compress/normal_map=$4$" "$f" && return
  printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=%s\nmipmaps/generate=%s\ncompress/normal_map=%s\n' "$2" "$3" "$4" > "$f"
}
for f in $G/textures/hud/*.png $G/textures/ui/*; do case "$f" in *.import) continue;; esac; imp "$f" 0 false 0; done
for f in $G/textures/*/*/*.jpg $G/textures/rooms/*.jpg $G/textures/city/*.jpg $G/textures/palace/*.png $G/textures/*.png; do
  case "$f" in */normal.jpg) imp "$f" 2 true 1;; *) imp "$f" 2 true 0;; esac
done
for f in $G/textures/veg/*.png $G/textures/veg/*.jpg; do imp "$f" 2 true 0; done   # g33: palm frond (alpha) + bark
echo "godot-sync: data + assets copied into godot/"
