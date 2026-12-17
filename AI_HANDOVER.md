# AI_HANDOVER — Road to KSA: Rukhsa

For the AI developers on this project. **Claude** is the lead developer: architecture, integration and releases.
**ChatGPT** is the assistant developer: independent tasks, bug investigation, optimisation and testing, submitted as
pull requests. The owner (Hisan) gives final approval. Long history and owner decisions: `docs/HANDOVER.md` (top box).
Plan to v1.0: `docs/GODOT-PARITY.md`. Godot details: `godot/README.md`.

## 1. What the game is
It's a Saudi driving-practice game for training muscle memory on Saudi roads, signs and rules. It is not a racing or crime game.
It has an open-world Jeddah drive, fines in SAR with English and Arabic cards, a GPS, places and an autopilot (in test mode).
It's a private hobby project: it will never be sold, and only the owner and his nephews play it.

## 2. Architecture and tech stack
| Part | What | Status |
|---|---|---|
| `godot/` | **The game.** Godot 4.7.2 with the Compatibility (GLES3) renderer and GDScript. The Android APK is built by GitHub Actions. | active |
| `js/*.js` (data files) | The **source of truth for game data**: cars, rules and fines, signs, maps, places, tuning. | edit here |
| `data/*.json` | **Generated** by `node tools/build.js` (`tools/export-data.js`). Godot reads only these. | never edit by hand |
| `js/src/`, `index.html`, `sw.js` | The old web version (three.js). | **FROZEN: no changes** |
| `tools/osm-jeddah.py` | Builds `js/map-real.js` (the real Al-Rawdah map) from OpenStreetMap. Needs shapely. | Claude owns it |
| `tools/engine-synth.py` | Makes the engine loops in `audio/eng-*-low/high.ogg`. Needs numpy and ffmpeg. | stable |
| `.github/workflows/godot-android.yml` | Runs the tests, then builds and publishes `RukhsaGodot.apk` to the release `godot-test`. | Claude owns it |

Godot scripts (`godot/scripts/`):
- `net.gd`: the road network. Roads have curves (via points plus arc radius), junctions can be at any angle, and there's a spatial grid. Always use `Net.at/hd/at_dir/hd_dir`. H1: roads can have a height (`zp` -> `Net.z_at`); pass a height to `nearest_edge / node_at / on_carriage` wherever two levels can meet.
- `world.gd`: builds the 3D city.
- `rules.gd`: fines, mistakes and lights.
- `route.gd`: GPS and places.
- `pilot.gd`: the autopilot, used by the tests.
- `car_sim.gd`: physics.
- `drive.gd`: puts the car on the network.
- `player.gd`: the car model and its own bonnet.
- `engine_audio.gd`: car sounds.
- `controls.gd`: touch, keyboard and the layout editor.
- `ui.gd`: HUD, cards, dash and menus.
- `mapview.gd`: the full map.
- `signs.gd`: sign placement and the sign atlas.
- `atmos.gd`: sky and light.
- `main.gd`: the game loop, cameras and the speed test.

Coordinates are x = east and y = north, in metres. Heading 0 = north, turning clockwise. In 3D, `Vector3(x, h, -y)`.

## 3. Current status (4 Dec 2026)
- v0.50, v0.60 and v0.70 have passed the owner's phone checks.
- **v0.75 (build g3-c)** is built and still waiting for the owner's phone check. It covers single-language cards, dash styles, each car's own bonnet and engine sound, the wheel and pedal art, and the speed-test diagnosis phases.
- **v0.80 Real Jeddah is done (build g3-e).** Real Al-Rawdah is the default map; all 184 tests pass, including `real` in CI. Waiting for the owner's phone check together with v0.85.
- **v0.85 Traffic + car look is done (build g4-a).** Traffic on every road and the freeway, crashes, give way / roundabout / high beam / freeway rules, satin car paint, garage = 3 hero cars + 2 locked silhouettes. All 217 tests pass (incl. CI). Waiting for the owner's phone check (v0.75 + v0.80 + v0.85).
- **5 Dec 2026: g5-b on main** (v0.90 + owner's phone notes: GT speed readout, reverse camera, start button, practice loop without fines/traffic, kerbs one-way, sound pack). See `docs/HANDOVER.md` top box.
- **6 Dec 2026: g6-a (v0.95 slim) on main** — road-crossing fix + `mapcheck` test, steering 450°, GPS 2 lines, palace at the city edge, menu art. See `docs/HANDOVER.md` top box.
- **6 Dec 2026 14:40 (owner):** game = **Minhajur Rukhsah**; **v1.0 = the complete game** incl. all original-game plans of the
  planning doc (https://claude.ai/artifact/YXr2aXc1kBUSPZEWCdMnJk); extended game is far away and must be kept apart.
  Next chat: owner picks the extended game's name → rewrite the doc (original only, extended in one last section) → open
  questions A–H → M1 on his go. g6-a phone check still pending (road spots, steering 450°, traffic blink, start near town, menu).

- **7 Dec 2026: g10-a "Look & finish" (content patch over base 10)** — speed (control patches, sky dome, quality floor),
  palace gate with dignity + Palace Road, roundabout geometry rebuild, tap-to-hide mirrors, sedan driver's eye, HUD skin.
  See `docs/HANDOVER.md` top box. Next: M3 on the owner's go.
- **7 Dec 2026: M7 (g13-a)** — learner record screens (tabs), Fine Relief Office (own room, half back per fine, offence
  kept), key holding (3 fines in 20 min -> gate shut from inside until a courtyard lesson), learner garage key board (keys
  per act, colour), menu Garage row removed. New: `scripts/garage_view.gd`. See `docs/HANDOVER.md`.
- **7 Dec 2026: M6 Act II (g12-a)** — missions 5–9 (lights, lanes + the slow car, busy city 2-second gap, mall parking,
  pedestrians). New: `scripts/mission_watch.gd`, `scripts/mall.gd`. See `docs/HANDOVER.md`.
- **7 Dec 2026: M5 courtyard arena (g11-c)** — 12 exercises (lessons, medal challenges, situations, combined test),
  practice menu at the board inside the arena gate. `js/arena.js`, `scripts/arena.gd`, `scripts/arena_view.gd`. See `docs/HANDOVER.md`.
- **7 Dec 2026: M4 mission system + Act I (g11-b)** — missions as data (`js/missions.js`), reception mission list, robot
  receptionist, missions 1–4 each autopilot SAR 0. See `docs/HANDOVER.md`.
- **7 Dec 2026: M3 first playable slice (g11-a, content patch over base 10)** — walking, guest room + reception, key,
  courtyard lesson 1, mission 4 Errand to Al-Habib Press (press moved to Mohammed Shalhoub St), g10-a notes. New scripts:
  `story.gd`, `walker.gd`, `walkpad.gd`, `rooms.gd`, `story_ui.gd`, `press.gd`, `shaders/sand.gdshader`. See `docs/HANDOVER.md`.
- **6 Dec 2026 night: M1 (g7-a, base 10)** — Firebase accounts (password per phone), learner record sync, admin page, releases
  repo. `godot/scripts/cloud.gd`, `firebase/`, `admin/`. See `docs/HANDOVER.md` top box.

- **14 Dec 2026: H1 "Real Expressway" (g16-a, content patch over base 11)** — heights in the engine (bridges, ramps),
  one-way carriageways + ramps, the Jeddah–Makkah Expressway with 3 interchanges (U-turn under the bridge), overhead exit
  signs, speed cameras, traffic exits, mission 13 rewritten. Test `h1`. See `docs/HANDOVER.md` top box (also the airport
  plan). Next: M9 on the owner's go (then M10, M11 = v1.0; scope frozen).

- **17 Dec 2026: g27-a "Graphics" (chat #16, content patch over base 11)** — ground faces were Godot back faces (no sun,
  no shadows on roads / sand): fixed in MB / PB builders; re-tuned asphalt, sand, lawn, kerbs, warm fill light; building
  parapets + weathering; roundabout centre pieces (dallah / lantern / palms); "Expressway (practice)". Test `g27`.

- **14 Dec 2026: M9 (g17-a, content patch over base 11)** — theory test (`js/theory.js`), Act IV (missions 15–16),
  independent practice, licence application + the owner's review on the admin page (Firestore rules changed: the owner
  pastes them). Test `m9`. See `docs/HANDOVER.md` top box. Next: M10 (graduation fund) on the owner's go, then M11 = v1.0.

- **14 Dec 2026: M10 (g18-a, content patch over base 11)** — graduation fund (score parts, formula, merit bonus from the
  admin page, frozen at graduation) + its screens (Fund tab, apply / graduation cards), fixed walking stick with steady
  jogging. Test `m10`. See `docs/HANDOVER.md` top box. Next: M11 (= v1.0) on the owner's go.

- **14 Dec 2026: M11 (g19-a, content patch over base 11)** — mentor lines as text (no voice clips: owner), logo in the
  menu. Next: the owner's v1.0 phone check, then relabel v1.0.

## 4. Design decisions and restrictions (do not change without the owner)
- **Scope freeze (owner, 14 Dec 2026):** nothing new until Minhajur Rukhsah v1.0 is finished. Only M11 and bug
  fixes (M9, M10 done). Every new idea goes to the extended game, Minhajur Rihlah (incl. the airport plan in `docs/HANDOVER.md`).
- **Numbers live in data, never in GDScript.** Add tuning to `js/tuning.js` and run `node tools/build.js`.
- Being responsive matters more than being realistic. Pop-ups never cover the road. The HUD style is fixed: solid slate skin panels (textures/hud, g10), cyan accent, an 8 px grid and 12 px corners.
- No artificial speed limiter: keeping to the limit is the player's job. No fines inside the palace grounds.
- Fines show no SAR amount on the card. Card language is a setting, English by default.
- The web version is frozen, and the shared js data files may change only for Godot.
- Every feature gets a headless test in `godot/tests/run.gd`. Every autopilot route must end at SAR 0.
- Asset licences: CC0 preferred. OSM data is ODbL, and its credit must stay visible on the map.
- The owner's usage is limited. Each step is done whole, small bugs ride along with the next planned step, and there are no extra sessions for small fixes.
- Build labels are `gN-x` until the owner passes a step, then it becomes a version number. Bump `BUILD` in `main.gd` and `version/code` + `version/name` in `godot/export_presets.cfg`.

## 5. Known bugs and incomplete features
- **FPS:** the owner's phone runs at about 34–38 fps whatever the scene. It looks like a fixed per-frame cost, since vsync is not the cause. The new speed-test phases in v0.75 should pinpoint it; this is for v0.90.
- **Loading:** the city takes about 10 s to build (target under 5 s). The real map is about 2× bigger, so building may take longer.
- **Real map:**
  - One "went through on amber" mistake on a short street between two lights (Prince Mohammed Al Faisal St).
  - Dead-end streets can only be reached in one direction (the GPS falls back to arriving from the other side).
  - Some northern blocks are empty because unnamed lanes were left out.
  - Al-Rawdah has no real one-way streets in OSM, so the map has none (one-way practice comes with other districts).
  - Generator positions (`at`) are node-to-node metres; the game's road length starts after the junction set-back.
- **Loading on the real map:** about 1.26× the old district (expect ~13 s on the owner's phone until the v0.90 cache).
- The chase camera shakes (on hold). Traffic horns are synthesized until the owner attaches the 4 recorded ones. Missions, jobs, the palace interior and progression come after v1.0.

## 6. Pending tasks (Claude keeps these)
- Any change to `net.gd`, `route.gd`, `pilot.gd`, `rules.gd`, `world.gd` road geometry, `main.gd`, `tools/osm-jeddah.py`, the CI workflow, or a release.

## 7. Tasks suitable for ChatGPT (one PR each)
1. **Load-time profiling:** time each stage of `world.build_stage` and the sign atlas on both maps (headless). Report the numbers and propose caching (for example a baked world or atlas). Report first, code second.
2. **Speed-test analysis:** when the owner sends v0.75 speed-test lines, read them and write up what costs the frame time (a report in `docs/`).
3. **Test coverage:** add headless tests for untested UI parts: dash styles at several screen sizes, toast priority, the layout editor saving and loading, settings round-trip.
4. **Real-map data review:** check `data/map-real.json` and `tools/osm/ar-names.json` (Claude's Arabic transliterations of English-only street names) for odd places and wrong Arabic. Report as an issue list, with no map edits.
5. **Engine-sound tuning:** improve the loops in `tools/engine-synth.py` (same file names, same 930 / 4,830 rpm points).
6. **Code tidy-up** in files nobody is working on, with no behaviour change and all tests passing.
7. **Bug investigation:** reproduce a reported bug in a headless test, find the cause and propose a fix.

## 8. Rules for working together
- **Branches:** ChatGPT works only on `chatgpt/<short-task-name>` branches. **Never push to `main`.** Open a PR into `main` with: what changed and why, the test command and its full `RESULT:` line, and screenshots for anything visual.
- **Merging:** only after Claude's review **and** the owner's approval.
- **File ownership:** at any time, the files of an open task belong to whoever is working on it. Claude lists its active files in the top box of `docs/HANDOVER.md`. ChatGPT names the files it will touch at the top of its PR (or in a draft PR opened first). Never edit the other's active files.
- **Never hand-edit** `data/*.json`, `js/map-real.js` or `js/game.js`. These are generated.
- **Keep PRs small:** one topic, ideally under about 400 changed lines. Big refactors need the owner's approval first.
- **Do not change** gameplay rules, fine amounts, the HUD look or controls feel unless a task says so.

## 9. Testing and integration
```
npm i @gltf-transform/cli@4                       # once
node tools/build.js                               # after any js/*.js data change
GLTF=node_modules/.bin/gltf-transform sh tools/godot-sync.sh
GODOT=/path/to/Godot_v4.7.2 sh tools/godot-test.sh data net physics ignition world drive touch car rules routes g2 curves v075 real carlook traffic trafficrules trafficdrive v090 v095sound g5b mapcheck v095 g6b m1 m2 g8 g9 g10 m3 m4 m5 m6 m7 m8 h1 m9
GODOT=... sh tools/godot-play.sh day touch 1200x540 phone v075   # screenshots in /tmp/sdz-shots (needs xvfb)
```
- Every PR has all tests passing. A new feature or bug fix comes with a new test.
- Headless runs check logic, not smoothness: FPS numbers come only from the owner's phone (Pause → Drive → Speed test).
- CI (`godot-android.yml`) runs the tests again on `main` and publishes the APK, so a red CI blocks the release.

## 10. Art from ChatGPT (2D only)
- **Good for:** seamless textures (asphalt, pavement, walls, shop fronts: square, 1024 or 2048 px, PNG, tileable), icons and UI art
  (app icon, menu background, place icons: PNG with a transparent background), concept art (palace, Al-Habib Press, Jeddah
  buildings, car liveries) that Claude uses as reference.
- **Not for:** 3D models. Cars and buildings come from CC0 models (Kenney, Quaternius, Poly Haven), adapted by Claude, or
  are built in code from the concept art.
- **Hand-over:** a PR adding files to `art/incoming/` (or the owner's Drive game folder). Name each file by what it is
  (`wall-texture-sand-1024.png`) and add one line per file in `art/incoming/README.md` saying what it is for.
  Claude moves accepted art into the game folders.
- **Owner's ChatGPT rules:** all game art in ONE named chat, ONE prompt per image, and a full new prompt instead of
  image edits.
