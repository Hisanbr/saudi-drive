# Road to KSA: Rukhsa — Godot parity spec

Written 3 Dec 2026 against the live web version **sdz-42 (v0.42)**. This is the list of everything the web game does.
The Godot version is "at parity" when every box below is ticked **and its check passes in Godot**.
The web game stays live until then.

**How to use it**
- Each item has an ID (C1, R4 …), the behaviour plus its numbers, and **Verify**: the web test that proves it today
  (`tools/*.js`, run by `sh tools/run-tests.sh`) and what the Godot check must show.
- **Step**: G1 / G2 / G3 / G4 = the Godot update that delivers it (each step needs the owner's "go").
- Numbers come from the data files. Godot must **read `data/*.json`** (made by `tools/export-data.js`) and must not copy
  numbers into code. If Godot needs a value that only exists in `js/src`, move it into `js/tuning.js` (→ `data/tuning.json`) first.
- Units in data: metres, km/h, SAR; x = east, y = north; heading 0 = north, clockwise. Three.js maps that to (x, h, −y).
  Godot: use (x, h, −y) too, so positions in the tests match.
- Godot test hooks: give Godot the same small hook set as `window.SDZ` (start, startCold, sim(seconds), place(edge, s, lane, dir, kmh),
  setAuto, tfPut, input IN, state P/NP/RUN) through a headless test mode (`--headless -- --test=<name>`) that prints the same
  lines as the web tests. Then the web test list below can be ported one file at a time.

---

## 0. Foundations (G1)
| ID | Behaviour | Verify |
|---|---|---|
| F1 | Fixed physics step **1/90 s**; each frame runs `ceil(frameDt / step)` equal steps (no judder). | Godot: `physics_ticks_per_second = 90`; FPS box shows steady frame time. |
| F2 | Data loaded from `data/*.json`: cars, rules, signs (104 SVGs), map-jeddah, places, training-route, assets, tuning. | Godot test prints counts: 5 cars, 17 fines, 16 mistakes (rules.js lists `keepright` twice — fix in G2), 104 signs, 7 missions, 14 places. **G1: passes.** |
| F3 | Road network built from the map: nodes (junction / ring / end), edges with ~1 m centre-line points carrying `lim`, `lz`, `zone` bits, `oneway`, `rule`, `med`; node `ctl` per approach (stop / light / none), `bans`. Lane width 3.75 m; road types from `TY(lanes, med, edge)` (city kerb-to-kerb 12.3 m, avenue median 3 m, avenue3 4 m, freeway 4 lanes + 8 m median + 3.2 m shoulder). | Godot `tests/run.gd net` against `data/net-check.json` (web mapToNet): every edge length, points, width, one-way, limit and zone, every junction size and approach control. **G1: passes.** |
| F4 | Junction box `B = hw + cornerR(hw)` (9 m, 12 m on big roads) with **rounded kerb corners**; roundabouts with island and kerbs between arms; U-turn openings 22 m long; turnaround roundabouts at map ends. | Screenshot compare at 3 places: a light junction, a roundabout, a U-turn opening. |
| F5 | Meshes chunked per ~250–300 m cell so off-screen / past-fog cells are not drawn. | Godot: draw calls and triangles shown in the FPS box; city < web numbers (web Lowest: 229k tris city, 75k highway, ~290 draw calls). |
| F6 | **Android APK via GitHub Actions** (replaces the Capacitor wrapper only when Godot reaches parity); landscape, immersive, screen stays on, vibration permission; same debug keystore so it installs over. | Action builds the APK; owner installs it. **Check fps on the owner's phone in G1** (target 60, gate ≥ 55 on Medium). |
| F7 | Auto quality: 4 levels (render scale + view distance), measured every 2.5 s; manual Quality / Textures (low / medium 1K / high 2K) / "Your car detail" light/full (phones light). | tools/assets.js (medium→1k, high→2k, low→code). Godot: switching changes the loaded set; FPS box shows level. |
| F8 | Version shown in the pause menu (v0.NN); test mode via `#test` / backquote: autopilot, no fines, ×4 speed, jump to checkpoint, FPS. | Manual. |

## 1. Your car — physics and feel (G1)
Per-car numbers are in `data/cars.json` (`accel`, `top`, `brake`, `steer`, `roll`, `mass`, `len`, `width`, `wr`, `wheels`, `seat`, `sound`).

| ID | Behaviour | Verify |
|---|---|---|
| P1 | **Engine pull** `accel·g·max(0, 1 − (v / (1.12·top))^2.2)`; resistance `0.16 + 0.00034·v²` (+ sand `2.2 + 0.006·v²`); coasting drag `resist + 0.75`; braking `brake·b + resist`; reverse max 5 m/s. No speed limiter: top speed comes from the forces. | Godot `tests/run.gd physics`: 0–100, 100–0 and km/h after 10 s at 15/30/50/100 % per car = web Classic measured with an exact 1/90 s clock (cls 5.92 s / 2.59 s, sedan 10.07 / 2.86, hatch 11.93 / 2.94, suv 10.71 / 3.21, pickup 14.36 / 3.37). **G1: passes to 0.01 s.** (tools/jolt.js's own clock reads ~15 % low.) |
| P2 | **Gas curve** power = pedal^0.9 (≤ 2 % = nothing). **Creep** in D/R with brake released → ~7 km/h (`creepKmh`). | tools/ignition.js (creep ≈ 6 km/h), tools/practice.js (gas curve). Sedan after 10 s: 15 %→15, 30 %→39, 50 %→60, 100 %→103 km/h. |
| P3 | **Hold point** loss `0.6·min(1, v/28)^0.7·(1 − g)` m/s², only with the player's foot on the gas (not creep/autopilot). Sedan holds 30/50/80/100/120 km/h at ≈ 10/14/22/29/36 % (Jolt measured 8/14/23/26/39 %). | tools/palace.js (hold point line). |
| P4 | **Brake beats gas** (brake > 8 % cancels gas; not for the autopilot). P locks the wheels. | tools/practice.js, tools/hero.js (`limiterWithBrake false`). |
| P5 | **Steering**: curvature = `steer · STEER_GAIN(v) · car.steer / v`, `STEER_GAIN(v) = 2.3·clamp(v/1.5,0,1)/(1 + 0.065·v)`, capped at `KMAX = car.steer / 4.6` (sedan min radius 4.6 m). The car follows the wheel eased (`1 − e^(−9·dt)`) and rate-limited (`3.4 / (1 + 0.035·v)` per s). | tools/wheel_horn.js, practice ground panel (wheel °, radius). Godot: radius at full lock 4.6 m ±0.2 for the sedan. |
| P6 | **Wheel return** on release: `WHL.v *= e^(−(1.6 + 0.2·v)·ret·dt)`; setting Wheel return slow/normal/quick. | Manual + practice panel. |
| P7 | **Steer buttons** build up while held: `min(1, 0.35 + t·(3.2 if v<6 m/s else 1.6))` (tap = small correction). | tools/touch.js (steer). |
| P8 | Physics body (Jolt on web → Godot VehicleBody3D or Jolt module): suspension, pitch/roll by car `roll`, but **heading follows the steering model exactly** and side slip is removed (no creeping sideways with the wheel straight). Same accel/brake as P1. | tools/jolt.js. Godot: drive straight 1 km at 120 with the wheel centred → lateral drift < 0.5 m. |
| P9 | **Gearbox + rpm**: `sound.kpr` = km/h per 1000 rpm per gear, idle, redline; shift point by throttle (1,700 rpm gentle → 92 % redline flat out), kickdown, converter slip in 1st, free revs in P/N, 0 rpm with the engine off. Camry ≈ 2,000 rpm at 100 in 6th. | tools/ignition.js (rpm ~1,900 at 100), tools/hero.js (rpm climbs, drops at shifts). |
| P10 | **Ignition + P R N D**: every run starts engine off in P; hold brake + key = start (starter sound); leaving P needs the brake; P/R only when stopped; switch off only in P. Autopilot starts the car itself. | tools/ignition.js. |
| P11 | **Crashes** (no teleport): push out along the contact normal, bounce (restitution 0.25), sideways slide + spin; the traffic car stops with hazards and honks once; impact < 10 km/h = mistake `tap`, else `accident`. Walls/kerbs: back to the position 0.25 s ago with a small bounce. Only far off-road / out of the map box resets. | tools/crash.js. |
| P12 | **Off-road** on rural/highway roads: no reset, sand drag + chip "Return to the road"; no min-speed mistake while off. City kerbs/walls still stop you. Out of bounds (> ~50 m from every road or outside the map box) → back to the last breadcrumb (every 2 s while driving properly). | tools/palace.js (desert sand), tools/free.js. |
| P13 | **Open ground** (practice lot, palace grounds): no road rules, no sand drag, no out-of-bounds. | tools/practice.js, tools/palace.js. |
| P14 | **Feel**: smoothed sideways/forward acceleration → body roll/pitch, camera roll, FOV +0.26·v up to +11°, road vibration; tyre squeal when sideways > ~5.5 m/s². | Manual (owner). |

## 2. Controls (G1)
| ID | Behaviour | Verify |
|---|---|---|
| K1 | **Touch layer**: one full-screen layer picks the nearest control with a generous margin; hold buttons keep their finger until lift; taps (gear, signals) need a direct touch. | tools/touch.js, tools/saved_layout.js. |
| K2 | **Pedals** tall, side by side (brake left, gas right); pressure from finger height (bottom 5 % → full in the top 10 %), shown as a fill; a pedal touch never switches pedal when sliding. Keyboard W/S (and arrows) ramp from 5 % to full in ~0.8 s. | tools/touch.js (progressive gas bottom ≈0.3, top ≈1; gas from outside its edge). |
| K3 | **Steering wheel** (default): big (min(200 px, 44 vh)), rim-only turning (inner 22 % ignored), incremental angle, linear, lock `SET.wlock` 180/270/360/540 (phones 270, PC 540); picture follows the finger with no lag; side swap (left-handed). Also: buttons ◀ ▶ (slide between them), **tilt** (device motion, zeroed on Resume, invert option). | tools/wheel_horn.js, tools/touch.js. |
| K4 | **Shifter** (thin, beside the wheel): 🔑/OFF, P, R, N, D cells; the cell under the finger is chosen; rules of P10. Keys I/Enter = key, 1–4 = P R N D, R = D↔R. | tools/ignition.js. |
| K5 | **Signals** ◀ ▶ (Q/Z, E/X), **hazard** ⚠ (G; not a turn signal for the rules), **belt** (B), **lights** 💡 off/low/high (L), **flash** 🔦 hold = high beam (F), **horn** hold = sounds as long as held (H), **camera** (C), **reset to road** (K), **pause** (Esc/P). | tools/wheel_horn.js (horn), tools/free.js (high beam). |
| K6 | **Quick-look** buttons above the brake pedal (hold, keys , and .): head turns ±1.4 rad and stays while held; time of last look kept per side (for the licence test). Swipe on empty screen = look around. | tools/palace.js (quick look). |
| K7 | **Layout editor**: move / resize / show-hide every control, button size + transparency; saved and restored. | tools/touch.js (editor saves), tools/saved_layout.js (moved buttons respond). |
| K8 | Vibration levels off / light (default: fines, crashes, kerbs only) / strong; never on button touches. | Manual on phone. |

## 3. Cameras and view (G1)
| ID | Behaviour | Verify |
|---|---|---|
| V1 | **Chase** camera (low, close; follows a smoothed heading). Phones: camera button = Chase ↔ Cockpit. | Manual. (Chase shake fix is on hold — owner; do it properly in Godot.) |
| V2 | **Cockpit** view: Dr.-Driving-style dashboard overlay, calmer smoothed heading, little lean. | Screenshot. |
| V3 | **Driver** view (PC/tablet; "driver's eye" in settings): modelled cockpit (dash, hood, console, pillars, doors, 3-spoke wheel that turns), **instrument cluster** (speedo, rev counter from P9, digital speed, gear, indicator/beam/hazard/belt/sensor lamps) at 15 Hz. Godot step: use the hero models' own interiors (Phase 3). | Screenshot. |
| V4 | **Mirrors**: rear-view (backward camera, flipped), side mirrors (door glass in driver view, boxes beside the rear mirror in cockpit view); phones refresh every 2nd/4th frame; settings Mirror / Side mirrors. | Screenshot with a car behind. |
| V5 | **Driving aids** (setting): wheel-path lines (forward/reverse, from `previewK`) below ~30 km/h; parking sensor from the 4 car corners: amber < 0.8 m, red < 0.35 m, red screen edge, beeps faster when closer. | Manual at the practice bays. |
| V6 | **Time of day** day / sunset / night (HDR sky per time, sun position); night = lit windows, street lamps + light pools, headlight spotlight per beam, headlamp glow; `night` flag drives the rules. | tools/assets.js (sky day/sunset/night). |
| V7 | Look: HDR sky light + car paint reflections, PBR asphalt/pavement/sand, textures low (code-drawn) / 1K / 2K; fog 340–700 m by quality; sun shadows on medium/high. Godot v1.0 goes beyond this (Phase 3). | Screenshot compare. |

## 4. Hero cars and garage (G1 car, G4 garage)
| ID | Behaviour | Verify |
|---|---|---|
| H1 | Garage cars: **cls** Mercedes CLS 63 (default), **sedan** Toyota Camry, **hatch** small hatchback, **suv** big SUV, **pickup** Chevrolet Colorado ZR2 — each with its own handling + sound from cars.json; 6 colours (`CAR_COLORS`). | tools/hero.js (hero on for cls/pickup/sedan). |
| H2 | Hero models `models/hero/*.glb` (+ `-lo` for phones): wheels on pivots (spin + steer), paint recoloured, see-through glass, head/tail/brake/indicator lamps glow (indicators show only while blinking). Others use Kenney models. Credits from cars.json `credit` shown in the credits screen. | Screenshot per car. Credits list = docs/CREDITS.md. |
| H3 | **Garage screen**: list left, car turns slowly right; picking a car/colour makes it the default and you **stay in the garage**; Back to menu or **Test drive** → practice ground. Also opens when you stop at the palace garage door. | tools/palace.js (garage reload stays in the garage), tools/city.js (garage at home). |

## 5. Rules, fines, mistakes (G2)
All amounts/wording from `data/rules.json` (FINES with SAR min–max + English + Arabic + sign; SPEED_TABLE A (≤ 120) / B (140); MISTAKES with tip).
A fine = toast + red flash + vibration (+ fine total); a mistake = toast, no SAR, counts against a perfect run.
**Rules read the road network, not the route.**

| ID | Rule (fine key / mistake key) | Verify (web test) |
|---|---|---|
| R1 | Seat belt not on when moving (`seatbelt`) | violations.js |
| R2 | STOP: full stop at the line (`stop`); good-job chime for a full stop | violations.js, free.js (STOP run without reset) |
| R3 | Give way at STOP/give-way: fine only if a car with priority is < 2 s away **and** its path meets yours, by turn (`giveway`); roundabout entry (`ringway`) | violations.js (car from right far lane = no fine, from left = fine) |
| R4 | Red light (`redlight`); amber = mistake only if you could have stopped (0.8 s reaction + 5 m/s²) (`amber`); light cycle 34 s with 2 s all-red | violations.js |
| R5 | Speeding by table A/B with per-road limits (`speed`); over-limit mistake + optional chime (`overlimit`); min speed (`minspeed`) | violations.js, free.js, highway.js |
| R6 | Turn signals: judged at the exit from the actual turn angle; roundabout = right signal in the last 16 m before leaving (`signal`) | violations.js |
| R7 | Lane changes on 2+ lane roads need that side's signal in the last 3 s (`signal`); solid lines in the last 30 m before a junction (`solidlane`); turn from the wrong lane (`wronglane`); settling-in time 4 s after U-turn/junction | free.js, network.js |
| R8 | Wrong way: one-way against flow, opposite carriageway, clockwise in a roundabout (`wrongway`); no entry (`noentry`); banned turn (`noturn`); U-turn ban (`uturn`); crossing the median outside openings (`overtake`) | network.js, violations.js, free.js |
| R9 | Pavement / shoulder / corner kerb (`shoulder`) | free.js |
| R10 | Pedestrian on a zebra (`pedestrian`); speed bump > 30 km/h (`bump`); cones at road works (`cone`) | free.js, jeddah_missions.js |
| R11 | Zones: no horn (`horn`), no stopping (`nostop`), school zone limit | free.js (school zone) |
| R12 | Night: lights off > 4 s (`lightsoff`); high beam with an oncoming car < 150 m for 3 s (`highbeam`) | free.js |
| R13 | Highway: overtaking on the right (`rightpass`); dawdling left with the right free (`keepright`); < 1 s gap for 3 s (`tailgate`) | highway.js |
| R14 | Mission only: wrong turn off the GPS route (`wrongturn`, then re-route, no fine) | jeddah_missions.js (re-route) |
| R15 | Free drive: no resets for rule breaks; the same fine at the same place repeats only after 45 s; accidents put you back on the nearest road | free.js |
| R16 | **Good-job chimes** (setting): full stop at STOP, signal before a turn / lane change / roundabout exit, back to the right lane on the freeway, slowing for a lower limit, practice brake box; each kind ≤ once per 50 s; count on the result screen | practice.js |

## 6. HUD and GPS (G2)
| ID | Behaviour | Verify |
|---|---|---|
| U1 | Speed box + limit + fine total (phones: top-left, compact fines beside it). | Screenshot 844×390. |
| U2 | **All pop-ups in ONE side column** under the speed/fines row: fines, mistakes, hints, sign cards (with sign picture + English + Arabic). Max 1 on screens < 430 px high, else 2; hints never push out fines. **Never over the road.** | Screenshot with 3 toasts queued. |
| U3 | **GPS**: route line on the road, turn arrow at the top, mini-map; re-route when you leave the route. Left turns placed in the inner lane 40 m before the junction. | jeddah_missions.js. |
| U4 | **Full-screen map** (🗺 under the mini-map): roads, street names, place icons (stars = Al-Habib Press + palace first), tap a place or a street → "Go here"; jobs panel. | city.js (GPS to a place). |
| U5 | **Addresses** "No. N, Street" (N from distance along the street, odd/even by side); arrival = stopped within 12 m on that road. | city.js. |
| U6 | FPS box (fps, slowest frame ms, level; setting Show FPS). | Manual. |
| U7 | Result screen: fines list, mistakes, good-job count, **stars** (3 = no fines + no mistakes, 2 = no fines, 1 = finished); best stars kept per mission. | mission.js (`state: result`). |

## 7. Traffic (G3)
| ID | Behaviour | Verify |
|---|---|---|
| T1 | Pool kept 120–480 m around the player (v0.85: 24 PC / 16 phone, setting Traffic); the garage's hero cars (Camry, taxi, Colorado, CLS — Kenney removed). Each car: edge → node path → edge, random legal turns (one-way/bans), right turns from the right lane, left from the inner, IDM-style following (cone ahead, includes you). | traffic.js (3 min, nothing stuck). |
| T2 | Obeys lights (stops for red/amber), full stop at STOP, gives way (path test), waits for oncoming before turning left, won't enter a busy box, lets you go when you have priority; turn signals ~40 m before a turn; honks once if you block a green. | traffic.js, violations.js. |
| T3 | Stops for pedestrians, slows for bumps, uses the next lane at road works. | free.js. |
| T4 | Gridlock breakers: stuck 20 s in a box → leaves (respawn); roundabout circulators held 6 s carry on. | traffic.js. |
| T5 | **Highway traffic**: float lane, overtakes on the left, keeps right, flashes slow drivers, signals lane changes; vans slow + keep right; capped 150 km/h. **Personalities**: polite 15 % (move right on their own), normal 78 % (move right after your flash/honk within 2 s, or after 45–90 s), stubborn 7 % (never; hint: stay patient). Own random stream. | highway.js, palace.js (personalities). |
| T6 | After a crash the AI car stops with hazards and honks once (P11). | crash.js. |

## 8. Modes, missions, jobs (G3)
| ID | Behaviour | Verify |
|---|---|---|
| M1 | Menu: **Practice ground** (first), Missions list grouped (Jeddah missions with level + best stars; Jobs; Training incl. Practice ground), **Free drive · Jeddah**, Garage, time of day. Main screen: very dark forest green #0b2216, title "Road to KSA: Rukhsa", "By Hisan Enterprises" small. | Screenshot. |
| M2 | **Training route** (`training-route.json`, checkpoints, scripted signs/events: zones, crossings, camel, truck, cones, finish). | mission.js: autopilot ends `state: result`, fines [], mistakes []. |
| M3 | **7 Jeddah missions**: Hira Street to the restaurant (Easy), School run on Al-Andalus (Easy), Roundabout and lights to Quraish Street (Medium), Big roads: Palestine and Tahlia (Hard), Patience on Makkah Road (Medium), School, hospital and mosque (Medium), Rush hour across town (Hard). Route by Dijkstra (no U-turns at nodes, one-way + bans, small turn penalties). | jeddah_missions.js: each SAR 0, no mistakes + re-route. |
| M4 | **Taxi shift** (3 random passengers) and **Delivery run** (4 parcels + back to depot): moving green marker, waiting passenger, comfort score (hard braking > 4, accel > 2.9, sideways > 4.2 m/s²), stars from fines + comfort; seeded random under autopilot. | jeddah_missions.js job runs (progress + no fines). Known web flaw: autopilot sometimes gets 1 give-way fine — fix with the new autopilot. |
| M5 | **Free drive** starts on the Diwan lawn at the palace, facing the gate. Light junctions run the cycle; signs auto-placed from the map. "End drive · see my fines" in pause. | city.js (palace start), free.js. |
| M6 | **Food delivery** job: nearest restaurant (Al-Khalidiyah Restaurants / Quraish Shawarma) → random address 450–1600 m; time = route / 30 km/h + 45 s; food condition from rough driving; stars 3/2/1; next order auto. | city.js. |
| M7 | **Hitchhikers** every 60–120 s on urban roads, waving at the kerb ahead; stop within 8 m with right signal or hazards in the last 8 s, else mistake `nosigstop`; ride to a random address. | city.js. |
| M8 | **Desert Highway**: 12 km freeway east (4 lanes each way + shoulder), limits step one at a time 100 → 120 → 140 → none → 140 → 120 → 100 with warning signs (never sudden drops), min-speed zone, camel/dunes/Makkah signs, U-turn opening, Desert turnaround back to the city. Also Makkah Road 80→100→120. | highway.js. |
| M9 | **Practice ground**: lot south of Makkah Road, 5 m grid, straight with 50 m boards + braking box, cone slalom (cones fall), 10/15/20 m circles, figure-8, 2 parking bays, fading trail (setting), top panel (wheel °, turn radius, speed, gas/brake bars, ↺ Start); no traffic, no fines. | practice.js. |
| M10 | **Autopilot** (test mode): drives every mission legally to SAR 0, signals its own lane changes, holds lane when a car is alongside (straights only), forward safety check for cars turning across. Godot: rewrite cleanly; it is the main test driver. | mission.js, jeddah_missions.js, highway.js. |

## 9. Places, palace, Grand Mamu Gate (G4)
| ID | Behaviour | Verify |
|---|---|---|
| L1 | **14 places** from places-jeddah.json, each on a road (Al-Habib Digital Printing Press, Qasr Hisan al-Mamu, Al-Rawdah Mosque, Al-Andalus School, Al-Rawdah Hospital, Tahlia Mall, Al-Khalidiyah Restaurants, Quraish Shawarma, Sari Street Fuel Station, Hira Park, Palestine Street Offices, Quraish Market, Roundabout Café, Makkah Road (east)). | assets.js ("all places on a road"). |
| L2 | **Al-Habib Press** on Sari St: shop, lit black sign with the owner's logo (`textures/alhabib-logo.png`, orange/black) + English name + phone, pylon sign; gold star on the map. | city.js (landmarks). |
| L3 | **Qasr Hisan al-Mamu** grounds x 500–780, y 195–780: Palace Drive from Hira St (STOP at n640_160) to the porch (private: no traffic/jobs/addresses); forecourt + fountain, **Diwan** lawn (tent, carpet, cushions, sign), palace with dome/towers/porch, garage on the east wing (stop at its door → Garage), big reserved ground behind. Walls/buildings/fountain/tent are solid (wall = accident mistake). | palace.js (palace wall), city.js. |
| L4 | **Grand Mamu Gate**: sliding leaves; arch text "قصر حسان المامو · QASR HISAN AL-MAMU · Uncle Hisan's Palace" outside, "Ma'a as-salama" inside; closed gate stops you (no mistake). **📢 MAMU!** shows only when stopped < 16 m **outside and facing** the gate (forward·(gate − car) > 0.75); each press plays `audio/mamu-N.ogg` then opens with chance [0.2, 0.4, 0.4, 1] (`tuning.mamu`); 4 s to open; welcome/goodbye toast; closes 1.5 s after you pass (> 9 m) or > 60 m away; tries reset > 30 m away. From inside: a **honk** within 30 m opens it. | palace.js (gate stops you, MAMU at the gate, escalation with forced 0/0/0/1, closes behind, honk exit, facing check). |
| L5 | City scenery: buildings by floors/bays with shop fronts, Hijazi window screens, AC units, roof tanks; mosques on side roads; fuel stations (scenery only) on avenues; date palms; street lamps. Own random stream so scenery never changes traffic. | Screenshot (Phase 3 replaces the art anyway). |

## 10. Sound (G1 engine, G4 rest)
| ID | Behaviour | Verify |
|---|---|---|
| S1 | Engine: two recorded loops (idle ~930 rpm, high ~4830 rpm) crossfaded + pitched by rpm (P9); load opens a filter + raises volume; overrun muffled; 0.13 s cut at gear change; rev limiter; crackles on lift-off (`pops`), turbo whistle + blow-off (`turbo`); per-car character from `sound`. | hero.js (rpm, boost). Ear check by the owner. |
| S2 | Starter, indicator tick, horn (as long as held), tyre squeal, impact, bump/kerb thumps, wind ∝ v², road rumble (×3 on sand), cabin low-pass in driver/cockpit view. | Manual. |
| S3 | Chimes: fine, good-job (soft 2-note), over-limit (setting), parking-sensor beeps, Mamu shouts. | Manual. |
| S4 | **New**: the owner's 27 sounds in Drive "sounds" folder (id 1UV0cRmm0RMRju0SogazPAROQyNi46NcG) — check each licence before use; per-car engine recordings planned. | CREDITS.md updated. |

## 11. Settings, saving, app (G4)
| ID | Behaviour | Verify |
|---|---|---|
| X1 | **Pause menu tabs**: Drive · Controls · View · Sound & feel · Graphics; Resume always on top; 2 columns; remembers the last tab. | palace.js (pause tabs). |
| X2 | Settings to carry over (web `SET` keys): car, color, ctl (wheel/buttons/tilt), wlock, steer (sensitivity), ret, side, tiltInv, layout + btnSize + btnAlpha, cam, look (driver's eye), mirror, sidemir, aids, cards (sign cards), trail, snd, chime, good, vib, quality, tex, carDetail, time, fps, phys (drop in Godot: one physics). | Godot settings file has every key; change → restart → kept. |
| X3 | Saved per device: settings, mode, best stars per mission. Import the web save once (optional, small JSON paste/QR) — owner's choice. | Manual. |
| X4 | Works offline; credits screen (from cars.json + CREDITS.md). | Airplane-mode start on the phone. |
| X5 | **Godot v1.0 extra (not parity)**: auto-updater (content .pck checked at start, background download, "Update ready: Restart now / Later", never mid-drive; new APK only for engine changes; Settings → Check for updates). | — |

## 12. Not in parity (later, already agreed)
Licence test + Saudi licence points (24 points = suspended; without a licence only private ground is legal; missions/jobs/highway locked) ·
multiplayer "Together" (room codes, Diwan meeting point) · desert off-road area + 4x4 · hero interiors · majestic palace, Al-Habib Press art ·
city art (Kenney City Kits) · parking-lot mode · intercity highways (Makkah, Madinah, Al-Qassim, Riyadh, Tabuk) · Jeddah airport.
Dropped: calm police, fuel-pump chores, racing/crime/money.

## G2 build g2-a (4 Dec 2026)
Done + tested headless: R1, R2, R4–R12, R15, R16 (R3 give way, R13 highway rules, R14 wrong turn need traffic / missions → G3), U1–U7 (U7 as the End drive screen), N6, N7, N9 (pulse), N14, licence points. Checked by screenshots: signs (atlas with Arabic text), lights, GPS bar, mini-map, full map, fine cards (Arabic right-to-left), cockpit with pulse.

## G1 PASSED = v0.50 (4 Dec 2026, g1-b on the owner's phone: 38–40 fps, slowest 28 ms, load 7.1 s)

## G1 status (4 Dec 2026, build g1-a)
Done + tested headless: F1–F5, F7, P1–P10, P12–P14, K1–K7, H1–H2. Done, checked by screenshots: V1–V7, S1–S2. Waiting: F6 (APK on the owner's phone + FPS), K8 (vibration on the phone). P11 car crashes come with traffic in G3 (walls/kerbs/island already stop you).

## Owner's look comparison (4 Dec 2026, phone screenshots g1-a vs web v0.42) — fix list
FPS on the owner's phone: web chase 17, web cockpit 28; Godot g1-a chase 17, cockpit 20 (both at "lowest"). Target stays 55.
**g1-b:** measure CPU vs GPU time on the phone and fix · cockpit dashboard must not cover the shifter / horn (web fades the
controls in cockpit) · lamp markers sticking out at the back (same bug on the web pickup) · mirrors smaller, rounded frames ·
darker asphalt like the web.
**Before v1.0 (never plainer than the web):** cockpit = full-width dash with numbered speedo (0–200) + rev counter (1–8),
arrow / beam / warning icons, and the car's own bonnet in view · icons on the buttons (horn, flash torch, eyes for quick
look, hazard triangle) instead of words · palms on city streets too · shop signboards (green/red/blue with marks), darker
window frames, more facade variety, distant buildings fading into the haze · keep: real interior in driver view.
**Note:** layouts saved in the web app don't carry over to the Godot app (separate storage) — re-place controls once in the editor.

## Owner notes 4 (4 Dec 2026, from playing web v0.42) — all go into the Godot steps (web is frozen)
| # | Note | Where | Check |
|---|---|---|---|
| N4 | Some roundabout cars keep circling and never leave | G3 traffic | test: no AI car does more than 1.5 laps; every circulator exits |
| N5 | Food / passenger comfort a bit more generous (not killing the fun): hard braking > 5 (was 4), accel > 3.5 (2.9), sideways > 5 (4.2) m/s² — numbers into tuning.json | G3 jobs | jobs test: normal city driving keeps 3 stars |
| N6 | No fines anywhere inside the palace walls (incl. Palace Drive up to the gate) | G2 rules | test: every rule broken inside PAL = no fine |
| N7 | Pedestrian crossings get their own lights (push-button style, like real life): sometimes walkers' turn (cars red), sometimes cars' turn; red = stop before the zebra | G2 rules + G3 pedestrians | test: car red -> stop line fine if crossed; walkers cross only on their green |
| N8 | Quick look turns less: just enough to see both sides of a crossing (1.4 rad -> ~1.0 rad, in tuning.json) | g1-b | touch test angle |
| N9 | **Forgiveness box** inside the palace grounds (not at the gate, not too deep): stand in it, press "Ask for forgiveness" (owner's audio) -> each press -500 SAR. In free drive, fines over **1,500 SAR** make the screen uncomfortable (red pulse at the edges) until you reduce them | G2 (pulse) + G4 (box) | test: 1,600 SAR -> pulse on; 2 presses in the box -> 600, pulse off |
| N10 | Only the owner's nephews may play | v1.0 | see decision below |
| N11 | **Progression** instead of sandbox: driver rating levels Learner · New Driver · Intermediate · Fine Driver · Expert (tough, not permanent, can drop), each level unlocks a car, then you buy it with money; only the first car is free; too many fines -> car impounded until the fine is paid; a bad rating locks cars until improved (missions, jobs, or N km with zero fines); more hero cars | v1.0 core (design first) | design doc + tests per rule |
| N12 | Garage: pick cars freely, no reload (Godot already switches without reload) | G4 | test: 5 car switches, no reload |
| N13 | Faster, lighter loading | g1-b measures load time; v1.0 target < 5 s to the menu | load time shown in the benchmark |
| N14 | The Desert Highway is missing from the map | G2 map | test: every road incl. the highway drawn on the full map |
Owner decision change: money now exists (cars cost money). Earlier rule "no money" is replaced by N11.

**Owner decisions (4 Dec 2026, answers):**
- Order: finish the Godot build to the original parity target first; the new features (N9 forgiveness box + pulse, N11 progression) come before or after v1.0 release, owner's choice then. **Bugs: fix them whenever you see them** (no separate approval needed).
- N10 security: later (the public GitHub repo will be made private / unpublished later anyway).
- N11 economy: jobs and missions pay money; amounts keep changing until the economy is solid and fair: not sandbox, not extremely hard, never frustrating. Repeated bad driving lowers the driver rating.
- Fines vs impound: the forgiveness box reduces traffic fines; an impounded car always needs the impound fee paid. No money: borrow from "Mamu's palace accounts" or earn with a basic car (details later).
- Limits for now: uncomfortable screen pulse from **1,500 SAR**; car impounded at **5,000 SAR** of fines (in tuning.json, easy to change).

## ROAD TO v1.0 — UPDATED (owner, 4 Dec 2026, later): see the box at the top of docs/HANDOVER.md
v0.70 Roads + Cockpit (curved roads, HUD redesign) → v0.80 Real Jeddah (OpenStreetMap) → v0.85 Traffic → v0.90 Engine (60 fps, loading,
updater) → v0.95 Look (graphics, menu, garage) → v1.0. Curved roads / real Jeddah moved BEFORE v1.0; traffic is built once, on the real map.
The section below is the earlier version of the plan (kept for its traffic details).

## SHORTER ROAD TO v1.0 (owner, 4 Dec 2026): "drop what can come with easier updates later, push for the final version first"
**v1.0 = the Jeddah free-drive trainer**: rules + fines (G2), traffic, highway, GPS + map, your cars, controls, settings, auto-updater.
It replaces the current app. The parity gate now covers only these parts; the web app keeps a few extras until the small updates below.
- **G3 → v0.70 "Traffic"**: traffic cars on every road (lanes, lights, STOP, give way, roundabouts, signals, honk), highway traffic with
  lane changes, overtaking, trucks and the polite / normal / stubborn drivers, real crashes (P11), the rules that need traffic (R3 give way,
  roundabout entry, R12 high beam, R13 highway rules), N4 (no car circling a roundabout for ever), horns from the owner's Drive sounds
  (licences checked). Traffic drives on the same lane-path system as the autopilot, so curved roads later change only the road shapes.
- **v0.80 "Release"**: auto-updater (content pack + "Restart now / Later", Settings → Check for updates), the 60 fps work, loading < 5 s,
  a graphics pass (lighting, car paint, city), settings complete + saved, offline check, the app name / icon, replaces the old app.
- **v1.0**: owner plays it and says go.
**After v1.0, small updates (each its own size, owner picks the order):** palace + Grand Mamu Gate + garage building · forgiveness box
(N9) · food delivery + taxi jobs · hitchhikers as random open-world pick-ups · missions inside the open world (a job board at the palace,
rewards = driver experience) · practice ground · curved roads / odd-angle junctions (engine) then real Jeddah (OpenStreetMap) and new maps ·
progression (driver rating, money, impound — N11) · licence test + points · multiplayer "Together".

## Parity gate (before the APK switches to Godot)
1. Every item above ticked, its Godot check passing.
2. Training route + 7 Jeddah missions on autopilot: SAR 0, no mistakes. Every R-row violation fined exactly once.
3. jolt-style table: 0–100 and 100–0 per car within ±5 % of the web numbers.
4. Owner's phone (gate changed by the owner, 4 Dec 2026): a **steady 30+ fps** on Medium in the city and on the highway, slowest frame < 50 ms; aim 60 (v0.90).
5. Owner plays it and says "go".
