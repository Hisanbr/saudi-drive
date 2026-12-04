# Road to KSA: Rukhsa — Godot version

Engine: **Godot 4.7.2**, Compatibility renderer (GLES3: fastest on phones, and testable here with software rendering).
Status: **v0.50** (G1) and **v0.60** (G2: rules, signs, lights, GPS, map, End drive) on the owner's phone. **v0.70 Roads + Cockpit**: curved road engine (g3-a) + cockpit/HUD redesign, sign cards, one speeding fine per street, frame-pacing switch (g3-b) = **v0.70 passed**. **v0.75** (g3-c): one-language cards + sign pills, dash styles/size/position, each car's own bonnet + engine sound, wheel/pedal art, speed-test diagnosis phases. Plan to v1.0: box at the top of docs/HANDOVER.md.
The web game stays live until the Godot version passes the parity gate.

## Rules
- **Numbers come from `data/*.json`** (made by `tools/export-data.js` from the web js files). Never type a tuning number
  into GDScript; if one is missing, add it to `js/tuning.js` first.
- Coordinates are the web game's: x = east, y = north, heading 0 = north (+ clockwise); 3D = Vector3(x, height, −y).
- Every feature gets a headless test in `tests/run.gd` (same checks as the web's `tools/*.js`).

## Files
| File | What |
|---|---|
| `scripts/g.gd` | data loader, settings (user://settings.json), maths helpers |
| `scripts/net.gd` | road network = port of `js/net.js` mapToNet (checked against `data/net-check.json`); v0.70: curved roads (`via` + `r`), junctions at any angle — use `Net.at / hd / at_dir / hd_dir`, never `e.a` |
| `scripts/world.gd` + `building.gdshader` | 3D map: roads, junction boxes with rounded corners, roundabouts, medians, kerbs, pavements, markings, lane arrows, buildings, palms, street lamps (merged per 250 m cell) |
| `scripts/atmos.gd` | sky, sun + shadows, fog, day / sunset / night |
| `scripts/car_sim.gd` | your car's physics (exact port of the web Classic model), gearbox, ignition + P R N D |
| `scripts/drive.gd` | car on the network: kerbs / walls / island, sand, off-road chip, out of bounds |
| `scripts/player.gd` | your car's 3D model: hero glTF (wheels on pivots, paint, glass, lamps) or Kenney model, body lean |
| `scripts/controls.gd` | touch (web layout) + keyboard, layout editor |
| `scripts/engine_audio.gd` | engine loops by rpm, filter, cuts, pops, turbo, wind, rumble, squeal, horn, tick, starter |
| `scripts/ui.gd` | main menu, pause tabs, HUD (v0.70 layout: status block · mirrors · GPS + mini-map; toast column; slim dash strip), mirrors |
| `scripts/rules.gd` | (G2) road rules = port of the web's 07-rules (no traffic parts): fines, mistakes, good moves, light cycles, pedestrian-crossing lights + walkers, bumps, zones, speed tiers, palace no-fine zone, licence points |
| `scripts/route.gd` | (G2) GPS route finding (port of findRoute), next manoeuvre, roundabout exit numbers, places, addresses |
| `scripts/pilot.gd` | (G2) autopilot: drives a route legally (lanes, signals, STOP, lights, crossings, bumps, roundabouts); test mode F5 + the route tests |
| `scripts/signs.gd` | (G2) automatic sign placement + one atlas texture baked from the SVGs with the text drawn in real fonts |
| `scripts/mapview.gd` | (G2) full-screen map: drag, zoom, places, tap a street, "Go here" |
| `fonts/` | Noto Sans Arabic (OFL) |
| `scripts/main.gd` | the game loop (n equal steps per frame, ≤ 1/90 s), cameras, mirrors, aids, quality, tilt |

## Commands (from the repository root)
```
sh tools/godot-sync.sh                    # copy data/ + models/ + audio/ + textures/ into godot/ (not committed)
GODOT=/path/to/godot sh tools/godot-test.sh data net physics ignition world drive touch car rules routes g2 curves v075
python3 tools/engine-synth.py             # remake the engine loops (audio/eng-<id>-low/high.ogg)
GODOT=/path/to/godot sh tools/godot-play.sh day touch 844x390   # plays a few seconds, screenshots in /tmp/sdz-shots
GODOT=/path/to/godot sh tools/godot-shots.sh night medium       # world-only screenshots
```
`godot-sync.sh` needs `gltf-transform` (npm i @gltf-transform/cli@4): Godot can't read meshopt-compressed glTF, so the
hero models are decompressed on the way in.

## Android
`.github/workflows/godot-android.yml` runs on every push that touches the Godot side: tests first, then a release
export (arm64) signed with `native/debug.keystore`, uploaded to the GitHub release **godot-test**:
https://github.com/Hisanbr/saudi-drive/releases/download/godot-test/RukhsaGodot.apk
Package `com.hisan.rukhsa.godot`, name "Rukhsa (Godot test)" — it installs **next to** the current app.
The phone APK ships 1K textures only (2K and the HDR skies are excluded).
