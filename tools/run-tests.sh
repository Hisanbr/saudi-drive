#!/bin/sh
# Usage: sh tools/run-tests.sh   (from the repository root)
# Needs: Google Chrome at /usr/bin/google-chrome and `npm i puppeteer-core@22` (in tools/ or any parent folder).
cd "$(dirname "$0")/.." || exit 1
node tools/build.js || exit 1
python3 -m http.server 8766 --directory . >/tmp/sdz_server.log 2>&1 &
SRV=$!; sleep 1
echo "== full mission on autopilot (must end: state result, fines [], mistakes []) =="; node tools/mission.js run | grep -E "result|PAGEERR" | tail -2
echo "== violations (each line must show the expected fine) =="; node tools/violations.js
echo "== road network: rules on any road, either direction =="; node tools/network.js
echo "== free drive (Jeddah) =="; node tools/free.js
echo "== Jeddah missions on autopilot (each must end: result, no fines, no mistakes) + re-route =="; node tools/jeddah_missions.js
echo "== network traffic (Jeddah) =="; node tools/traffic.js
echo "== touch: buttons, sliding, editor =="; node tools/touch.js | grep -vE "DBG|top element"
echo "== moved buttons still work =="; node tools/saved_layout.js | tail -1
echo "== wheel + horn rule =="; node tools/wheel_horn.js
echo "== assets (textures, sky light, time of day) + places =="; node tools/assets.js
echo "== hero car + engine sound (hero on for cls/pickup/sedan, rpm climbs + drops at shifts, boost; limiterWithBrake false = brake beats gas) =="; node tools/hero.js
echo "== crashes (physical, no teleport; tap = mistake, crash = accident; other car stops with hazards) =="; node tools/crash.js
echo "== city: palace start, landmarks, GPS to a place, food delivery, hitchhiker, garage at home =="; node tools/city.js
echo "== Jolt physics vs Classic per car (t100 / stop100 close; jolt true) =="; node tools/jolt.js
echo "== highway: limits step 100-140/none, autopilot, traffic lane changes, right-pass fine, keep right, tailgating =="; node tools/highway.js
echo "== practice ground + controls (start in lot, no traffic, brake box, cones, gas curve, brake beats gas, early shifts) =="; node tools/practice.js
echo "== v0.40 palace + Grand Mamu Gate, off-road sand, personalities, quick look, pause tabs, garage reload, hold point =="; node tools/palace.js
echo "== ignition + gears + creep + pedal (engine off in P, brake + key, brake to leave P, creep ~6 km/h, rpm ~1,900 at 100) =="; node tools/ignition.js
kill $SRV
