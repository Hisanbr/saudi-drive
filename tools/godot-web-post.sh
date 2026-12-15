#!/bin/sh
# chat #09: after `--export-release "Web"`: make the browser game keep ALL its files from the very first visit.
# Godot's own service worker only stores the big files (index.wasm, index.pck) the SECOND time they load, so a player
# would download ~80 MB twice. Here the worker stores everything when it installs and takes over the page at once,
# so the next start works from the laptop's own copy (also offline). A new export = new cache name = fresh download once.
# Usage: sh tools/godot-web-post.sh godot/build/web
set -e
D=${1:-godot/build/web}
SW="$D/index.service.worker.js"
[ -f "$SW" ] || { echo "no $SW"; exit 1; }
sed -i 's/cache.addAll(CACHED_FILES)/cache.addAll(FULL_CACHE)).then(() => self.skipWaiting()/' "$SW"
grep -q "self.skipWaiting()" "$SW" || { echo "service worker patch failed (Godot changed the file?)"; exit 1; }
sed -i 's/return (.navigationPreload. in self.registration)/self.clients.claim(); return (\x27navigationPreload\x27 in self.registration)/' "$SW"
grep -q "self.clients.claim()" "$SW" || { echo "service worker claim patch failed"; exit 1; }
# the page title / home-screen name
sed -i 's/"name":"[^"]*"/"name":"Minhajur Rukhsah","short_name":"Rukhsah"/' "$D/index.manifest.json"
sed -i 's|<title>[^<]*</title>|<title>Minhajur Rukhsah</title>|' "$D/index.html"
echo "web post-process ok"
