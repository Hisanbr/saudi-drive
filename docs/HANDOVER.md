# Saudi Drive: Zero Fine — handover

Read this first in any new chat working on the game. Live site: https://hisanbr.github.io/saudi-drive/
(GitHub Pages, branch `main`, root). Owner plans to take the game far (open world based on **Jeddah**).

## What it is
A 3D (three.js r160) browser driving game to practise Saudi road signs and traffic rules. One mission:
drive the route, obey every rule, finish with SAR 0. Wrong actions pop a fine (SAR range, English + Arabic),
red flash + vibration. Installable as an app (manifest + service worker), works offline.

## Files (repository root is the source of truth)
| File | What it holds | Edit when |
|---|---|---|
| `js/level.js` | The map: pieces (road/curve/junction/roundabout) + events (signs, limits, zones, crossings, camel, truck, cones, finish). Format documented at the top. | changing the route or situations |
| `js/map-jeddah.js` | **Free-drive map** (stage 2 start): Jeddah-inspired Al-Rawdah district as nodes + roads (format documented at the top: light/stop/yield per node, avenue/city roads, one-way, zones, extra signs, spawn) | growing the Jeddah map |
| `js/rules.js` | `FINES` (SAR min/max, English, Arabic, sign), `SPEED_TABLE`, `MISTAKES` (no-fine errors) | changing amounts or wording |
| `js/signs.js` | 104 sign SVGs + names (generated from the signs guide) + `speedSvg()` | adding sign drawings |
| `js/net.js` | **Road network** (stage 1): nodes (junction / ring / end) + edges (roads), `levelToNet()` converter from level.js, turn paths, `buildRouteLine()` (mission route → driving line `R[]`), spatial index, `nodeAt()` / `nearestEdge()` | the map structure, junction/roundabout paths |
| `js/game.js` | Engine: world drawing (from the network), agents, physics, rules engine, HUD, touch layer, camera, auto-quality, test mode + autopilot | anything about behaviour |
| `css/game.css` | HUD, toasts, touch controls, menus | look of the interface |
| `index.html` | DOM for HUD/menus/controls | new buttons or panels |
| `sw.js` | Offline cache. **Bump `VERSION` on every release** or installed apps keep old files | every release |
| `js/three.module.min.js` | three.js 0.160.0 bundled locally (no CDN dependency) | never, unless upgrading three |

There is also a private Claude-artifact copy of the game (slug `79978eed-978c-498b-b84b-e0a34bb1ea5e`).
It uses the same js/css, but its `index.html` loads three.js from
`https://cdnjs.cloudflare.com/ajax/libs/three.js/0.160.0/three.module.min.js` and has no manifest / service-worker lines.
Keeping it in sync is optional; the website is the main version.

## Engine notes (game.js)
- Coordinates: 2D (x, y) ground plane, heading `a` (0 = north, + clockwise). `F(a)` forward, `RT(a)` right. Three.js uses (x, h, -y).
- **Modes**: Training route, Jeddah missions (`jm:N`, sdz-14), free drive. (sdz-10): menu buttons *Mission* and *Free drive · Jeddah*. Mode is saved in localStorage `sdz.mode`; switching reloads the page (`#free-go` / `#mission-go` auto-start). `#free` opens free drive (tests). In free drive: `mapToNet(JEDDAH)` builds the network, `freeRoute()` gives a dummy one-road route, no GPS route/checkpoints/autopilot/scripted traffic (only roundabout cars), wrong-way/no-entry/banned turns are fined but never reset you, accidents put the car back on the nearest road (`recover()`), the same fine at the same place can repeat after 45 s, signs are auto-placed from the map, light junctions run a 32 s cycle (N-S and E-W take turns, `cycleSt()`), pause menu has *End drive · see my fines*. Road type `avenue` = 2 lanes each way, raised planted median, pavements.
- **Two layers (since stage 1, 3 Dec 2026):**
  - `NET` = the road network (net.js). Edges hold centre-line points (~1 m) with per-point `lim`, `lz` (limit-zone key), `zone` bits (`ZB`), `oneway`, `rule`; nodes hold `ctl{edgeId: stop|light|none}` per approach and `bans[{from,to}]` (banned turns). Side roads are real edges now (dead ends with a wall).
  - `RT_` = the mission route on that network, turned into the driving line `R[]` (s, d). Used only for mission things: GPS, checkpoints, autopilot, scripted traffic, signs/events placement, finish.
- **Rules read the network, not the route** (`networkRules()` in game.js, tracker `NP`): lane side `NP.dl` (metres right of centre in *your* direction), speed limit/zones of the road you are on, wrong way (one-way edges, long time in the opposite half), U-turn = direction flip on the same road in a no-U-turn zone, stop line/lights per approach, give way on entering a node, signals judged at the exit from the actual turn angle, no-entry (oneway), banned turn (`bans`), wrong turn = mission only (`node.out`). Roundabout: island, kerbs between arms, clockwise = wrong way, right signal within the last 16 m before leaving.
- Known simplifications to fix in later stages: both directions of a road share the same limit/zones (copied from the route); signs, crossings, kids, camel, truck, cones and oncoming/cross traffic are still placed along the route; junction boxes are square (aligned with the route approach).
- Physics: fixed timestep 1/90 s (`STEP`), arcade tuning (accel 5.2, brake 17, coast drag 1.3, steering gain `STEER_GAIN`).
- Pedals are progressive (sdz-9, tuned sdz-11): `IN.gas`/`IN.brake` are 0..1 from the finger height on the pedal (bottom 5 %, full in the top 10 %, shown as a fill; keyboard ramps from 5 %). sdz-11: tall pedals side by side like a real car (brake left, gas right, ridged pads); keyboard W/S build up from 35 % to full in ~0.5 s. Physics scales acceleration/braking by the amount.
- Touch: one full-screen `#touchLayer` picks the nearest control with a generous margin; fingers can slide between hold buttons; taps (gear, signals) need a direct touch. Steering: on-screen wheel (default) or buttons. The wheel is turned incrementally (each finger move adds its angle, `WHEEL_LOCK` 110° = full lock), so you can keep turning round for sharp turns and it reacts at once when turning back (sdz-11). `STEER_GAIN` raised a little for tighter turns. Swipe on empty screen = look left/right. Layout editor (move/size/visibility) saved in localStorage `sdz.settings`.
- Cameras (sdz-17): chase, driver, **bonnet** (low camera behind the bonnet, cab hidden). Feel pack: `FEEL` (smoothed sideways/forward acceleration) → body roll/pitch (`PM.rotation.order = YXZ`), camera roll, FOV +0–9° with speed, vibration on hard braking; `engineAudio()` = Web Audio engine (saw + square through a low-pass, fake 6-gear rpm, louder with gas) + tyre squeal (band-passed noise when sideways acceleration > ~5.5 m/s²); setting Sound on/off (`SET.snd`). Result screen shows stars: 3 = no fines and no mistakes, 2 = no fines, 1 = finished.
- Rear-view mirror (sdz-18): driver/bonnet cameras, `renderMirror()` renders a backward camera into a 384×96 render target (every 2nd frame on phones) and draws it flipped into the `#mirror` box; setting `SET.mirror`. Traffic cars blink turn signals ~40 m before a turn, and honk (`honkAt`, hint banner once a minute) if you block them when they could go (e.g. green light).
- Lane discipline (sdz-19), roads with 2+ lanes each way at full width: lane index `NP.li` (0 = next to the centre/median, last = right lane); changing lane without that side's signal in the last 3 s = fine *No signal when changing lanes*; in the last 30 m before a junction = mistake `solidlane`; turning left not from lane 0 / right not from the right lane = mistake `wronglane`. Not judged while turning across the road or for 4 s after a U-turn / leaving a junction (settling in). GPS route (`buildNetRoute`) puts left turns in the inner lane (lane change done 40 m before the junction, back to the right lane after); autopilot signals its own lane changes.
- Driver camera (sdz-20): real cockpit built in `buildPlayer()` — sloping dashboard, instrument hood, centre console, thin A-pillars + header + roof lining, doors with sills, door mirrors, cabin floor, 3-spoke wheel in a tilted holder (turns with steering). The eye `SEAT` is car-local, so the view moves with the body lean; swipe turns the head.
- Map growth (sdz-21): big roads run out to **turnaround roundabouts** (ring nodes with one arm; routing and traffic may U-turn only there) instead of walls; Makkah Road = 2 km highway east with stepped limits 80→100→120 (zones with `limit`, z `limit`) and a minimum-speed stretch. **Out of bounds** (`checkBounds`): outside the map box, or > ~50 m from every road in Jeddah → put back silently (Training: last checkpoint; Jeddah: last breadcrumb `CRUMB`, taken every 2 s while driving properly). Traffic pool 26 PC / 17 phone.
- Street challenges (sdz-22), Jeddah map data per road: `crossings` (zebra + pedestrians who step out only when no vehicle is too close — `crossingClear`; fine if you pass while one is on the road; traffic and autopilot stop), `bumps` (mistake > 30 km/h; traffic slows), `works` ({at,len,dir}: cones close the right lane, limit 50, traffic uses the next lane, GPS line/autopilot change lane early with signal). Amber is only a mistake if you could have stopped (reaction 0.8 s + 5 m/s²; `amberAge`). Light cycle 34 s with 2 s all-red. Traffic: won't enter a box someone else is crossing (`boxBusy`), gives priority traffic ~5 s; waiting oncoming cars aren't obstacles. Autopilot holds its lane and keeps signalling when a car is alongside. 7 Jeddah missions (new: Makkah Road patience, School/hospital/mosque, Rush hour).
- Road widths (sdz-23): `LANE = 3.75` m in net.js; `TYPES` built by `TY(lanes, med)` (avenue median 3 m, avenue3 4 m, planted); pts carry `med`; lane maths use `lanesOfPt`, `LANE`, `med/2`. Pavements 3.5 m (4.5 m on avenues, `walkW`). U-turn openings 22 m long. `SDZ.place(e, s, 'right'|'inner'|metres, dir, kmh)`.
- Look + cars (sdz-24): textures drawn in code (asphalt grain, pavement tiles, red-white kerbs, sand, building facades with windows) via world-planar UVs in `MB`; sky dome; longer view (fog 340–700 m by quality); horizontal-FOV cameras (`vFov`); real-time sun shadows on high/medium quality following the player. **Garage** (`js/cars.js`, menu → Garage): sedan, hatchback, big SUV, pickup — outline-extruded models (`carGeo`), own handling (accel, top, brake, steer, roll) and engine sound (base pitch, roughness, gears, redline); colour choice; `SET.car`, `SET.color` (page reloads). Traffic uses all four models. **Physics**: engine pull fades towards top speed, air drag ∝ v², rolling resistance, engine braking when coasting, sand off-road drags hard, brakes 8–9.5 m/s², sideways grip limit ~0.85 g. On phones the speed box sits top-left so the car/road stay clear.
- Auto quality: 4 levels (pixel ratio + fog distance), measured every 2.5 s, like Baper Rasta.
- Test mode: open with `#test` or press backquote. Autopilot, no-fines, x4, jump to checkpoint.
- `window.SDZ` exposes state for headless tests: `start()`, `sim(seconds)`, `setAuto()`, `respawn(i)`, `place(edgeId, s, dl, dir, kmh)` (put the car on any road), `IN`, `AP.skip`, `P`, `RUN`, `RT`, `NET`, `NP`.

## Testing (do before every release)
`sh tools/run-tests.sh` — needs Chrome + `npm i puppeteer-core@22`. Expect:
- mission: `state: result`, no fines, no mistakes (autopilot drives legally end to end)
- violations: no-belt, STOP, signals, red light, speeding, banned left turn, no entry all fined; give way at STOP turning right: car from the right (far lane) = no fine, from the left = fine (`giveWayConflict()` checks only cars whose lane your path meets, by turn)
- touch: progressive gas (bottom ≈0.3, top ≈1), gas from outside its edge, slide gas→brake, steer, editor saves layout
- free drive: avenue clean at 60, speeding, crossing the median, one-way against flow, school zone, STOP run without reset
- network: side roads both ways clean, speeding on a side road, wrong side / opposite carriageway / one-way against flow = wrong way, U-turn ban
- saved_layout: moved buttons still respond (bug fixed 2 Dec 2026)
Headless Chrome uses software rendering: fine for logic, not for judging smoothness.

## Release
1. Edit files, run tests. 2. Bump `VERSION` in `sw.js`. 3. Commit + push to `main` (Pages redeploys in ~1 min).
4. Check `https://hisanbr.github.io/saudi-drive/sw.js` shows the new version. 5. Tell the owner to close and reopen the app.

## Owner's feedback so far (keep honouring)
- Responsive beats realistic: controls must react instantly; "be unrealistic to make it practical".
- Pop-ups must not block the road (compact toasts under the GPS).
- Wants Baper Rasta-level smoothness on a 6 GB Android phone; also plays on PC.
- Wants room for unlimited updates — keep data in separate files, keep test mode.
- Confirm before heavy work (usage limits). Replies in English when they write English.

## Roadmap
1. ~~**Foundation**~~ — DONE 3 Dec 2026 (sdz-8): network layer + rules on any road/direction; mission = route on it. Next step inside stage 2: author nodes/edges directly (a `js/map-*.js` file filling `addNode`/`addEdge`), per-direction limits/events on edges, generic junction box shapes for non-90° arms.
2. **Jeddah district** — STARTED 3 Dec 2026. sdz-10: ~1×1 km inner grid. sdz-12: ~2.1×2.1 km with an outer ring of big roads (King Abdulaziz Rd + Palestine St = `avenue3`, 3 lanes each way; Tahlia St, Quraish St = `avenue`), 7 light junctions, 2nd roundabout, U-turn openings in the median (zone `uopen`: median not drawn, crossing allowed; crossing the median elsewhere = fine "Crossed the median"), solid lane lines + lane arrows in the last 30 m before junctions on multi-lane roads, road meshes split in 300 m chunks (off-screen chunks skipped). Still to do: per-lane rules (turning from the wrong lane, crossing solid lane lines), service roads, missions on this map (stage 3), traffic (stage 4). Original plan: (~2×2 km, inspired, not exact): 3-lane avenues with median, lane arrows + solid lines before junctions, U-turn openings, 2-lane roundabouts with sculptures, traffic lights, service roads.
3. **Missions + free drive** — STARTED 3 Dec 2026 (sdz-14): menu *Missions* lists the Training route (old level.js mission, unchanged, checkpoints) + Jeddah missions from `JEDDAH.missions` ({name, level, brief, from, to}; places = road by its two end node ids + metres). `findRoute()` (Dijkstra over road+direction, no U-turns at nodes, one-way + bans respected, small turn penalties) + `buildNetRoute()` (driving line, junction/roundabout pass wrappers via `Object.create(node)` with s0/stopS/turn/control/inE, roundabout exit numbers counted anticlockwise, finish box). Leave the route → `checkReroute()` builds a new one (no checkpoint, no fine). Autopilot handles cycling lights (stops on red, on amber if it can) and roundabout entry per arm (`thN`). Mode `jm:N`. Test: tools/jeddah_missions.js (all missions SAR 0 + re-route). Next: more missions, mission scoring/stars, destination picker in free drive.
4. **Network traffic** — DONE (first version) 3 Dec 2026 (sdz-16), Jeddah maps only (Training route keeps its scripted traffic). Section "NETWORK TRAFFIC" in game.js: pool `TF` (20 PC / 14 phone) kept 120–480 m around the player; each car drives edge → node path (`junctionPath`/`ringPath` with lane offsets) → edge, picks turns at random (no U-turns, one-way/bans respected), uses 1–3 lanes (right turns from the right lane, left from the inner), IDM-style following (`tfGap`: cone ahead, includes the player), stops for red/amber, full stop at STOP, gives way at give-way lines/roundabouts (`tfPrioConflict`), waits for oncoming before turning left (`tfOncoming`), lets the player go first when the player has priority. Player rules: give-way fine at STOP/give-way only if a car with priority is < 2 s away AND its path meets yours (path test); roundabout entry checks network cars too. Autopilot follows traffic and gives way the same way. Tests: tools/traffic.js (3 min, nothing stuck), Jeddah missions with traffic still SAR 0. Not yet: lane changes on straights, indicators on AI cars, AI-AI collision avoidance in boxes beyond the rules.
5. **Grow**: Corniche, Madinah Road / King Abdulaziz Road, Al-Balad old town, highway toward Makkah (Muslims-only/non-Muslims signs), more districts.
Small "feel" fixes (controls, camera, HUD) carry over; fixes tied to the current route do not — batch them.

## Agreed plan after stage 4 ("the cart", updated 3 Dec 2026)
Purpose stays: **muscle memory for Saudi roads**. No racing, no crime/GTA, no money, no chores.
DONE sdz-17..19: 1) **bonnet camera** + **feel pack** (engine sound made in code, body lean / nose-dip, camera sway, tyre squeal, view widens with speed, vibration on hard brake) + **stars** on the result screen; 2) **rear-view mirror** (on/off) + **traffic that reacts** (AI turn signals, honk if you block a green light); 3) **lane discipline** (signal before lane changes, no crossing solid lane lines before junctions, turn from the correct lane; GPS line + autopilot use the right lanes).
Next: night mode; taxi + delivery modes (chained stops, passenger-comfort score); parking-lot mode; calm police (follow / pull-over, never a chase); fuel stations as decoration only.
Later (cart): short goal missions ("3 km without hard braking" etc.).
Big updates (around the native version): **garage of cars with character** (no money) and the **Jeddah airport** close to the real roads — garage before or after the airport.
No detailed dashboard. Native app: Claude decides how/when; keep data (maps, missions, rules, signs, cars) in separate files and the engine free of browser-only tricks.

## Starting a new chat (transfer)
Say: *"Continue Saudi Drive"* (or use the saudi-drive-release skill). The new chat should:
1. Attach + clone `Hisanbr/saudi-drive` (push access), read this file first.
2. Install the test tools: `npm i puppeteer-core@22` in a scratch folder, then from the repo root `NODE_PATH=<that>/node_modules sh tools/run-tests.sh` — everything must pass before and after changes (Training route + Jeddah missions SAR 0, violations, network, free drive, traffic, touch, wheel/horn).
3. Release = bump `VERSION` in `sw.js`, commit, push to `main`, check the live `sw.js`, tell the owner to close and reopen the app.
State at transfer (3 Dec 2026): version **sdz-20**. Next item: **night mode**, then taxi + delivery, parking lot, calm police, fuel stations (decoration only). See "Agreed plan" above. Owner: replies in English when they write English; confirm before heavy work; muscle-memory trainer, no racing/crime/money/chores.

## WORK LOG (to resume after a usage break)
- 3 Dec 2026, sdz-21: longer map, turnaround roundabouts, out-of-bounds reset, more traffic.
- 3 Dec 2026, sdz-22: crossings, bumps, road works, 3 new harder missions, fairer amber, safer traffic/autopilot.
- 3 Dec 2026, sdz-23: wider roads (3.75 m lanes, planted medians, wider pavements); fixed indicator memory + lane state surviving a restart.
- 3 Dec 2026, sdz-27: **Taxi shift** (3 random passengers) and **Delivery run** (4 parcels + back to depot) in Missions (modes `taxi` / `delivery`, `JOBK`, `JOB`, `jobArrive`, `jobNew`, moving green marker + waiting passenger, comfort score from hard braking > 4, acceleration > 2.9, sideways > 4.2 m/s², stars from fines + comfort). Jobs use `jobRnd` (seeded 12345 under autopilot for repeatable tests). Known: autopilot sometimes still bumps traffic at big light junctions on random job routes (test only requires progress + no fines) — improve AI/autopilot junction safety. Fix: coming back on the same road after a turnaround no longer counts as crossing the median.
- 3 Dec 2026, sdz-26: night mode (menu ☀️/🌙 button or pause → Time; `SET.night`, `applyTime()`): dark sky dome, lit windows (facade emissiveMap), street lamps along city streets/avenues with light pools, headlights = SpotLight on the player car (💡 Lights chip / L key, `P.lights`, `applyLights()`); driving at night without lights > 4 s = mistake `lightsoff`.
- 3 Dec 2026, sdz-25: recorded engine/skid/impact sounds (CC0, Kenney Starter Kit Racing, cloned from GitHub — public GitHub repos can be cloned from this sandbox; kenney.nl itself is not reachable, so asset zips from there must be attached by the owner). `audio/*.mp3`, `SND`, `loadSounds`, engine sample pitch follows rpm, synth adds per-car character. docs/CREDITS.md.
- 3 Dec 2026, sdz-24: look upgrade (textures, sky, shadows, longer view, wider-feeling cameras), garage with 4 cars, real physics.
- NEXT after sdz-27: parking-lot mode; calm police; fuel stations (decoration); Kenney Car Kit models if the owner attaches kenney_car-kit.zip (CC0; kenney.nl not reachable from the sandbox); more cockpit detail per car; autopilot/traffic safety at big light junctions; performance tuning on phones (owner accepted slowness first).
- Earlier NEXT (owner: 'go wild', Dr. Driving-level look ASAP, accept some slowness first then optimise; may use free/CC0 web assets legally): (1) more car detail (mirrors, door lines), better cockpit per car; (2) graphics closer to Dr. Driving (brighter colours, building variety + windows, palm/tree look, sky gradient, simple shadows under objects, kerb paint); (3) better physics feel; (4) better sounds; then night mode, taxi/delivery, parking lot, calm police, fuel stations (decoration).
- Always: run `sh tools/run-tests.sh`, bump `sw.js` VERSION, push, update this log.


## Android app (native wrapper, 3 Dec 2026)
- `native/` = Capacitor 7 wrapper. The app loads the LIVE site (https://hisanbr.github.io/saudi-drive/), so every normal game release reaches the app automatically; a bundled copy (`native/www`, made at build time) is the offline fallback (`errorPath`).
- `native/MainActivity.java`: immersive full screen, screen stays on, audio without extra tap. Landscape + VIBRATE patched into the manifest by `native/build.sh`.
- `.github/workflows/android.yml` builds on changes to `native/**` (or by hand: Actions → Android APK → Run workflow) and uploads `SaudiDrive.apk` to the GitHub release tagged `app`: https://github.com/Hisanbr/saudi-drive/releases/download/app/SaudiDrive.apk
- Signed with the committed `native/debug.keystore` (password `android`) so each new APK installs over the old one. Personal sideload only — for the Play Store make a private key kept in repo secrets.
- Next native steps: Kenney Car Kit models (owner attached kenney_car-kit.zip on 3 Dec — GLB models, CC0), then graphics passes towards Dr. Driving.
- 3 Dec 2026, sdz-28: **Kenney Car Kit models** (CC0, `models/*.glb` + `models/Textures/colormap.png`, loader `js/GLTFLoader.js` r160). `cars.js`: `model:` per garage car (sedan→sedan, hatch→hatchback-sports, suv→suv, pickup→truck); `TRAFFIC_LOOKS` adds taxi/van/suv-luxury to traffic (every 4th car). `loadModels()` runs before `boot()`; `kenneyMesh()` scales the model to the car's `len`, turns it to face -z, repaints the paint palette cell (`paintTex`, most-used saturated cell of the body) per colour; wheels spin and front wheels steer on the player car. If a model fails to load the old outline car is used. More models in the kit (police, ambulance, delivery, firetruck, garbage-truck, cones, debris) — copy from the owner's zip when needed (police.glb is already in models/ for calm police).
