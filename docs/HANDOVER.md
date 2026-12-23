# Road to KSA: Rukhsa (formerly Saudi Drive) — handover

> ## ROAD TO v1.0 (owner approved 4 Dec 2026, **standing approval** for all steps: push to main, Android builds, doc updates, OSM file + Drive sounds when needed)
> New chat: say **"Continue Rukhsa"** → read this box and AI_HANDOVER.md, then **do NOT start working**: give the owner a short status + the plan for the next step and **wait** — the owner discusses first and then says when to start (owner rule, 4 Dec 2026).
> **(chat #09, g21-d) HUD: the full-width bottom bar + notch are gone (`place_strip` hides them); the default "gt" speed readout is a floating capsule (gear chip, big speed + km/h, limit sign, rev line, signal arrows outside, warning lamps above); signal / hazard keys use the dark key skin. LISTS: `UI._touch_scroll_node` (tree node_added) gives every ScrollContainer a finger dead zone and PASS on its buttons; at scroll start each button's pressed handlers are wrapped so a release that ends a scroll does nothing (`UI.scroll_busy`). Check: godot-play.sh ... scroll (4 PASS).**
> **(chat #09, g21-c) A pad counts only after real use (`Controls.active_dev`, set in main._input): phones list built-in devices as joypads and g21-a/b hid their touch buttons. Phones never hide touch buttons.**
> **(chat #09, g21-b) OWNER: the browser game is OPEN FOR ALL: `gate_on()` returns false on web (no invitation / Phone ID). Cloud requests set `accept_gzip = false` on web (double unzip broke every request).**
> **(chat #10, g21-e) OWNER: "why does free drive fine me? the voot voot vibration is annoying — it's supposed to be free drive."
> Free drive (menu row, `main._start`) now sets `rules.roam = true` (story sets it false): `fine()` / `mistake()` return early
> = no cards, no fine sound, no buzz; `clean_tick` off (no benefits). Crashes still stop you (wall/traffic buzz stays). This is
> the owner's 6 Dec Free Roam rule ("no fines / mistake cards, crashes still stop") that M4 never wired. The admin "Fines off"
> switch still covers the Story. Test in t_rules. Graphics: the planned pass stays AFTER the polish rounds (scope freeze, v1.0
> only on the owner's word) — no date set.**
> **OWNER (#15): the BROWSER GAME is updated ONLY when he says so. CI exports it only if the commit message has `[web]`;
> otherwise the releases site keeps its current play/ folder. Phone patch + Windows zip still go out on every push.**
> **VERSION HISTORY (owner, #22): docs/VERSIONS.md — EVERY release adds one plain-words line at the top of its table.**
> **CHAT SERIAL: last used #23. The next chat is #24 — put "Rukhsah #24" at the top of its first reply.**
> **(chat #23) build v1.0-rc7 (content patch; browser NOT updated).** Owner: "however sensitive i try to be the car turns too
> fast, i can't do micro manoeuvring" + "my Asus ExpertBook screams and heats up".
> 1. STICK / KEYS -> BEND: `main.pad_kcap / pad_curve / pad_steer` replace `speed_lock` + soft centre for pad, keys and the
>    phone's steer buttons (touch wheel + tilt untouched). Cause: the car reached its tightest circle at 15 % of the wheel at
>    5 km/h, 50 % at 15 km/h, and the tyre limit at ~51 % at 50 km/h, so most of the stick did nothing. Full stick = circle in
>    town, padLat x tyre limit at speed. Tuning js/tuning.js steer.padLat / padLin0 / padLin1. `CarSim.shown` = what the
>    front wheels show. Old pad settings reset once (`steerv` 2).
> 2. HEAT: pace "auto" (default, `auto_cap`: 120 Hz -> 60, 144 -> 72), menus / pause / map 30 fps on PC (`_idle_pace`),
>    `weak_gpu()` = built-in graphics start and stay at Medium in auto quality, rear mirror every 2nd frame there. Not
>    measured on a real GPU here: ask for his Speed test line.
> 3. RIHLAH idea (owner, #23; NOT for Rukhsah): a real map area with ramps, expressway, real hills, roadside coffee trucks;
>    likes slowroads.io (scenery, driving) and "World Driving" (concept only).
> **(chat #22) build v1.0-rc6 (content patch; browser NOT updated). Owner's notes, all done:**
> 1. Palace Road NAME STONE looked like the Kaaba (black block + gold band) -> `Palace._marker`: sandstone plinth + step,
>    a polished RUBY slab (palace.gdshader style 0.52: glossy deep red, soft veins, faint glow) in a gold frame, two
>    sandstone end posts with gold caps; gold name on the ruby face.
> 2. DRIFT (mild): `CarSim.drift` = nose angle past the travel direction. Past the tyre limit above 40 km/h the rear
>    steps out up to 0.2 rad (gas / brake add, counter-steer catches it, grip brings it back, speed scrubs). Position
>    moves along F(a - drift). Tuning js/tuning.js steer.drift*. Squeal follows it. Autopilot: never.
> 3. TOP SPEED: everyday cars fade above 100 km/h (cars.js `fade` 0.4 for sedan / hatch / suv / pickup): 0-100 same as
>    before, sedan 0-160 ~30 s, flat out ~165. Sports cars (CLS) unchanged. Test in t_physics.
> 4. ARENA CLARITY: stations are plain white; ONLY the running exercise gets gold marks (ArenaView.rebuild); the green
>    START / red STOP zones of lane 1 show only during mission 1's lesson or arena lesson 1 (`main.lesson_zones`).
>    `Arena.guide()` = the ONE spot to go to now -> the gold arrow (walking beacon, x2.2) floats over it while driving
>    (`main._drive_guides`); objectives say how far. Slalom: dotted gold weave line + live hint "cone 3 of 5 — keep it
>    on your LEFT". Exercises can start ANYWHERE: "Practice" shortcut inside the walls, the held-key card has "Start the
>    lesson now" (`main._begin_practice`). Card text boxes grow to the whole text after layout (no hidden half).
> 5. MISSION BOX: tapping the objective line opens it (`StoryUI.obj_pressed` -> `main._mission_box`): running exercise
>    (how + Stop), mission list / held-key card, or the running mission's full task.
> 6. DOORS: walking spots reach 1.6x their radius (>= 2.8 m) and only need you roughly facing them (`Walker.spot_ahead`).
> 7. GATE: opens / closes in 2.6 s (was 4.5); while moving only the two LEAVES are solid (turned with the swing,
>    `Palace._gate_solids`), so the middle is free as soon as it is open enough. Tests in t_m2.
> **FOR THE SOUND STEP (owner #22): "loud hissing at high speed" — fix it there (wind / tyre noise layer at speed).**
> Owner #22: chase-view stutter is FIXED since rc5 (nothing more needed from him).
> **OPEN (end of chat #21): chase "stutter" — owner: "like something plucks the car and puts it back 0.5 inch behind".**
> Drive logic checked frame by frame on 3 routes with jittery frame times: zero jumps — so it is frame PACING (uneven
> frames on screen), not physics. Asked the owner: phone or laptop (laptop zip has no patches = still old), FPS shown,
> and whether Frame pacing "Steady 30" removes it. Planned fix if pacing: steady frame pacing + smoothing the shown
> car/camera between frames. Speed FOV widening + tilt in turns are owner FEATURES (never remove).
> **(chat #21) g33 "Realism 1" + locked chase camera -> build v1.0-rc4 (CACHE_V 9: every saved city rebuilt once).**
> Owner: "graphics gotta move towards more realism, this 2D colour cartoon style is not working" — graphics FIRST, then
> the Sound step (agreed plan: sound sliders, YouTube mini player via a web-view add-on = new APK, real engine / cabin /
> ambience sounds, Windows self-update with a Windows patch pck). Done in g33: AgX tone curve + calmer grade on every
> device (phones too); a hazier sky; palms rebuilt (`World._palm_mesh`: bark-textured trunk `shaders/bark.gdshader` +
> V-folded frond cards `shaders/frond.gdshader`, textures made by tools-free script in textures/veg — frond.png alpha,
> bark.jpg; synced by godot-sync.sh); olive lawn + bare earth, sun-faded grimy kerbs, dusty markings (paint.gdshader);
> lighter, dustier asphalt with long weathered streaks. CHASE CAMERA (owner: "buffers, zooms in and out, does not
> lock"): the spring lag on its position is gone (it was v/11 m: 2.5 m at 100 km/h), no road shake in chase, heading
> eases at 14/s. rc5: OWNER — the speed widening (FOV) and the tilt in turns ARE FEATURES: restored, never remove them; thin round solids (< 0.9 m: poles, palms) no longer pull the camera in.
> NEXT in Realism (not done yet): road / kerb / pavement photo textures (Poly Haven / ambientCG CC0, the workspace can
> download them), building depth (window recesses, balconies), sky with real sun glare, road reflections at night.
> **(chat #21) g32 "Night" (owner's go) -> build v1.0-rc3 (content patch; browser NOT updated).** Test group g32 (in CI);
> play check `godot-play.sh night x 1280x720 nightlook` (chase + driver's eye, beam off / low / high, street, air).
> 1. NIGHT LIGHT = `shaders/nightlight.gdshaderinc`, included by asphalt / sand / paint / building / palace / car_paint /
>    car_body and the new `shaders/std_night.gdshader` (pavement, vegetation, brass, lamp poles: `World._std_night`
>    replaces those StandardMaterials). Light is added as EMISSION = albedo x light (real lights would redraw the scene).
>    Globals (made at run time by `G.night_globals()` — a patch can't add project settings): nl_on, nl_map, nl_rect,
>    nl_car, nl_right, nl_gain. STREET LAMPS: `World.night_map()` splats every lamp head (shade_src.l) as a soft pool
>    (stretched along its road) into a 1 m/px top-down R8 map with Image.blend_rect (screen blend = 1 - exp(-sum)),
>    made the first time night is on. HEADLIGHTS: a low-beam projector in maths (cut-off line flat on the oncoming side,
>    kick-up on the kerb side; high beam no cut-off, 2x reach), set every frame by `main._night_globals`. The old painted
>    beam + lamp pools are off. Lamp heads get a halo (`shaders/halo.gdshader`, 500 m cells). Traffic cars paint their
>    beams on the road (one MultiMesh, `TrafficView._make_beams`). Night ambient 0.55 -> 0.42. Signs glow faintly at
>    night (readable). Gains: js/tuning.js `night` {street, head}.
> 2. OWNER NOTES: "Get out" shows anywhere inside the palace walls when stopped (`main._in_grounds`, zone_a - 2 m);
>    a road goal never lies past a U-turn opening (`Story.uturn_safe`: m2's goal moved from 260 m to 211 m, 22 m before
>    the opening at 233 m); shoulder / kerb fines more forgiving (`Rules.SH_OVER` 1.1 m, was 0.55; `SH_SECS` 1.2 s, was
>    0.7; only while moving; the flared asphalt where an arm meets a roundabout counts as road).
> **FINISH PLAN (agreed with the owner in #18): the game is finished in 2 GOES. A new chat "Continue Rukhsah — go 1" /
> "— go 2" = START WORKING AT ONCE (the go is given), whole step, no plan-and-wait. Browser game: NOT updated (owner,
> 17 Dec) — no [web] in commits. CC0 textures: the workspace CAN download from Poly Haven (dl.polyhaven.org) and
> ambientCG (checked #18). Owner's ChatGPT art is UPLOADED to his Google Drive game folder
> https://drive.google.com/drive/folders/1EbFEMCOfK4nEHWYsmlP6lCAtL9Ojdsb9 (read it with the Google Drive connector):
> (1) About-screen header banner 21:9, left 40 % fading to jet black; (2) 4x2 sheet of Jeddah shop fronts, straight-on,
> icon-only signs; (3) 2x2 sheet of Jeddah apartment wall sections, 3 floors each, straight-on.**
> **(chat #20) GO 2 = g31 "Finish" DONE -> build label v1.0-rc (content patch over base 11; browser game NOT updated —
> no [web]). The owner opened the chat with "Continue Rukhsah: Go 1" although go 1 was already done — taken as the next
> go (go 2). v1.0 only on the owner's word. Test group g31 (in CI); play check `godot-play.sh day touch 844x390 g31`
> (and `day x 1280x720 g31`): menu, About, settings, HUD, pause, palace garage.**
> 1. DESIGN SYSTEM `scripts/ds.gd` (class DS): one font family (Barlow Semi Condensed SemiBold / ExtraBold, installed as
>    the game's default font by `DS.install()` — `ThemeDB.fallback_font` + default theme; the 3D world keeps the engine
>    font = `DS.orig_font`, main.fonts.base), type scale T_CAP 11 · SMALL 13 · BODY 15 · LEAD 18 · TITLE 22 · HERO 30,
>    spacing 4/8/16/24, MIN_TAP 44 px, colours = meaning (GOLD action/selection/focus, GREEN go/OK, AMBER mistake,
>    RED fine). CUT corners everywhere: `DS.box` = StyleBoxFlat with corner_detail 1 (a 45° chamfer); `UI.kbox`, `_sbox`,
>    `hud_panel`, `_glass`, `_panel_style`, `focus_ring` all go through it, so every older screen changed with them.
>    Skins regenerated by `tools/ds-skin.py` (cairo): card_* / panel / btn / btn_on = jet + gradient edge + accent tick
>    on the top-left cut; `ds_gold*` = the gold gradient primary (kit_btn "primary" uses it). Every menu button gets
>    press feedback + a soft code-made tick sound (`DS.feedback`, hooked in UI._touch_scroll_node; not the driving
>    Controls). LINE HEIGHT FIX: Godot sizes a line by the TALLEST font of the fallback chain; stock Noto Sans Arabic
>    (1.37+0.74 em) made every Latin line ~1.8x tall (the old line_spacing -2/-3/-5 hacks). The UI font chain uses
>    `fonts/NotoSansArabic-UI-*.woff2` (same glyphs, ascent 1.0 / descent 0.25 em, `tools/ui-fonts.py`); line_spacing
>    hacks set to ~0 (the disclaimer keeps -5 only in Arabic, which still uses the stock cut).
> 2. MENU restyled (carbon black, gold primary "BEGIN · STORY", jet rows with steel edges, Settings / About cut chips).
>    HUD restyled, layout + contents unchanged: the GT speed plate is a cut jet plate with a fading gold top edge (red edge
>    when over the limit), gear chip in a cut box, SEGMENTED rev bar (white, amber the last fifth before red, red past
>    it); PC gauge = jet dial, gold rim, segmented rev arc. Pedals / wheel untouched (owner likes them).
> 3. ABOUT (`UI.show_about`, `UI.ABOUT`): owner's header art (`textures/ui/about-hero.jpg`, from his Drive "About Screen")
>    with the name on its dark side; What this is · How to play · Credits · Version; "Read the disclaimer" inside;
>    Close = nav back. Menu ABOUT and Settings "About this game" open it (was the disclaimer).
> 4. PALACE GARAGE IN FREE DRIVE: `Story.free_car(set)` — Free drive uses `G.SET.freeCar` if its key is earned, else the
>    Story's car `G.SET.storyCar` (set by the key board's `_take_car`; Story start uses storyCar). Stopped in the marked
>    bay (story.in_bay) in Free drive -> quick button "Palace garage" -> card: earned cars to take (rebuilt in place,
>    colour kept), others "× locked — finish Act N to earn it". Pause > Drive > "Palace garage · switch car" drives you
>    there (`_free_garage_go`). Tests in g31 (earn -> switch -> restart picks it, Story keeps its car).
> 5. SPLITTER ISLANDS are solid now (g30-b open item): two turned boxes + a round nose per raised splitter, in
>    road_solids (saved with the city), "low" (bridges skip them). CACHE_V 7 (every saved city rebuilt once).
> 5b. (v1.0-rc2, owner's phone check) BUG: `World._walls()` draws EVERY box solid as a beige 3 m wall unless it has
>    "draw": false — the new splitter solids showed as cubes at every roundabout mouth. Fixed ("draw": false, CACHE_V 8,
>    tested in g31). Owner's next notes: headlights look like a cheap torch; street lamps light nothing ("in Saudi street
>    lights beautifully illuminate everything") — proposed as the next step, waits for his go.
> 6. OPTIMIZATION 2: MSAA 2x instead of 4x on PC High. NOT done (on purpose): a simple hero exterior in the inside views
>    — the hero model's cockpit lives in the same meshes (and the side mirrors show the car's flanks), so swapping it for
>    the "lo" model risks the owner's cockpit; the PC "Car detail: light" setting already does that by hand. Loading
>    was already staged + cached + baked; no safe win found without device numbers.
> 7. BUG SWEEP: full suite (every mission by autopilot, theory + licence tests, Act III) green. Still open, told the
>    owner: no 4th garage car, so Act III earns no key (needs a new car model — Minhajur Rihlah / post-v1.0).
> **(chat #19) GO 1 = g30-a "Look" DONE (content patch over base 11; browser game NOT updated — no [web]). Test group g30 (in CI).**
> 1. PAINTED SHADOWS (`World.paint_shade(elev, az, night, fog)`, called by `main._apply_time`): building footprints +
>    heights, palms and lamps are saved with the city (`shade_src`, in LOGIC_KEYS; CACHE_V 6) and projected along the
>    sun (convex hull of footprint + footprint moved by h / tan(elev), sunset capped at 70 m) into flat sheets at
>    y 0.17 (`shaders/shade.gdshader`: unshaded multiply, STENCIL so two overlapping shadows are one shade, fades with
>    the fog). Contact shade: a 1.6 m band out from every wall (`shade_ao.gdshader`, day + night). 500 m cells (~120
>    pieces, ~0.3 s to paint here). Buildings / palms / lamps no longer cast LIVE shadows; PC live shadow distance
>    capped at 70 m (cars, palace, near pieces only). g30-b FIX (owner: "orange tint in the courtyard when the car
>    starts"): the shade used a MULTIPLY blend with a x4 'boost' for glow (Compatibility keeps HDR at 1/4 in the buffer
>    on llvmpipe) — on the owner's real GPU that brightened the ground x4 once auto quality went to PC High = yellow-
>    orange near walls. Now plain ALPHA blending (dark shade, alpha 0.44): same result with or without glow on every
>    chip. NEVER use blend_mul in this project. Colour-grading LUT dropped too (contrast + saturation only).
>    Probe `tests/shadeprobe.tscn` (-- e/g/m/s/t/f/a flags).
> 2. TEXTURES: Poly Haven CC0 Asphalt 04 / Concrete Pavers / Dense Sand replace ambientCG (colour maps scaled to the old
>    mean brightness so the road / sand shaders keep their tuning). OWNER ART on buildings (`textures/city/shops.jpg`
>    4x2 shop fronts, 3.4 m bays on the ground floor, 1 in 8 a closed shutter, lit at night; `walls.jpg` 2x2 wall
>    sections, 3 floors = 9.9 m, one per block colour — quantised first, raw COLOR noise made the hash speckle).
>    `building.gdshader` use_tex (off on "low" textures = the old drawn facades).
> 3. TRAFFIC COLOURS: Saudi palette in tuning.traffic.colors (24 entries, 8 white). The model mix is UNCHANGED on
>    purpose: changing it changes which cars spawn and broke a trafficdrive autopilot run (crash at Khaled Ali).
>    All 3 garage models already drive in traffic.
> 4. COLOUR GRADING (`Atmos.GRADE`, `_grade()`): per-channel curve + contrast / saturation for day / sunset / night on
>    desktop + browser; phones skip it (extra full-screen pass).
> 5. MOCKUPS for go 2: Claude artifact "Minhajur Rukhsah — menu & HUD styles" (A Jet & Gold, B Carbon & Saudi green,
>    C Desert daylight). GO 2 builds the owner's pick.
> 6. **OWNER'S PICK (#19, 17 Dec): "A+B — go with design principles and UI bibles, surely it will decide better than
>    me."** = Claude decides the blend in go 2, by established UI rules (one type scale, 8-pt spacing, contrast
>    WCAG AA+, 44–48 px touch targets, one accent per meaning, consistent states: normal / focus / pressed /
>    disabled). Starting direction: A's identity (jet-black SOLID panels, gold gradient edge, Arabic title in gold,
>    one gold primary action) + B's structure (sharp cut corners, high-contrast motorsport HUD, segmented speed /
>    rev bar where it reads faster); Saudi green only for "go / OK / clean driving" states, red only for fines /
>    danger. Keep the current HUD layout + contents and the pedal / wheel design (owner likes them) — restyle only.
>    Next chat: "Continue Rukhsah — go 2" = #20, start at once (go given).
> 7. **g30-b (#19, owner's phone/laptop notes)**: (i) orange tint in the courtyard after the car starts = the shade's
>    multiply ×4 'boost' on a real GPU at PC High → alpha blend now, LUT grading dropped (see 1). (ii) COLLISION AUDIT
>    (owner: "I hit things before I reach them, especially roundabouts — 2 feet from the curve"): `godot-play.sh day x
>    1000x1000 solids` draws every solid + the ring island / wall lines in red over top-down shots (palace, arena,
>    garage, mall, press, 2 rings). Found: the ring ISLAND stopped the car's centre at Ri + 0.95 = the outer edge of
>    the flat paver apron (looks like road) → now the raised red-white kerb (Ri − APRON) against the car's real outline
>    (`circle_vs_box`), apron mountable; DESERT rings had a wall out in open sand → none (sand like any road out of
>    town); CITY rings stopped you 0.3 m past the pavement → 1.2 m, same as a city street (`_ring_wall_dist`);
>    Al-Habib PRESS building had no solid (drivable through) → box added. Palace / arena / mall solids match the
>    drawing exactly. Test group g30b: 28k ring spots + 57k mouth spots with the whole car on asphalt = 0 hits,
>    island kerb free / hit, desert ring no wall, press solid. Still open (not a false hit, the opposite): raised
>    SPLITTER islands at ring arms have no physics (you can drive over them).
> **GO 1 = g30 "Look":** (a) painted-in light: building / palm / lamp sun shadows projected onto the ground at city build
> (per time of day) + soft corner / wall-base darkening (vertex AO) -> phones get shadows at ~no cost; PC live shadows
> only near the cars (shorter distance); (b) new CC0 textures (asphalt, pavement, plaster, sand) + owner's shop-front and
> wall sheets on buildings, phone-sized; (c) colourful traffic: Saudi palette (mostly white / silver / black / grey, some
> red, blue, sand, dark green) per car + hero garage cars mixed into traffic; (d) colour grading per day / sunset / night;
> (e) END: 2–3 picture mockups of the new menu + HUD style for the owner to pick (Go 2 builds the pick).
> **GO 2 = g31 "Finish" -> v1.0-rc:** (a) one design system for ALL screens (one font family, fixed sizes, jet black
> panels + gradient outlines, contrast, spacing, tap animation + sound; controller / keyboard everywhere); (b) HUD final
> pass in the picked style; (c) About screen rewritten (purpose, how to play, credits, version) with the header art;
> (d) PALACE GARAGE IN FREE DRIVE (owner #18): stop in the marked palace garage bay -> card with every car whose story
> key is earned (others = locked silhouettes + "unlocked by mission X"), pick -> it waits in the bay, colour kept,
> remembered as the Free drive car; pause-menu "Palace garage" shortcut; Story keeps the reception's car; autopilot test
> (earn key -> switch -> restart -> right car); (e) optimization 2: MSAA 2x on PC High, simple hero exterior in the
> inside views, faster load, speed check; (f) full bug sweep: autopilot plays every mission, theory test + licence
> flow, every EN / AR text, old open items (e.g. no key after Act III); (g) label v1.0-rc (v1.0 only on the owner's word).
> **(chat #18) g29-a "Speed feel + smoothness" DONE (content patch over base 11; browser game NOT updated — no [web]).
> OWNER (#18): "the car does not feel fast in the driver's eye — a still cardboard dashboard"; then "no crazy shaking,
> real cars can be quiet stable" / "shaking is not the problem, the way you execute it is"; "scan other flaws, maximum
> optimization". Test group g29 (in CI); play check `godot-play.sh day x 1280x720 g29` (driver's eye 0 / 100 km/h /
> hard brake). Probes `tests/frame18.tscn` (frame time with world groups removed), `tests/nodes18.tscn` (node census).**
> 1. SPEED FEEL (`scripts/head_feel.gd`, `main.head`): inside the car the head rides a damped spring (2.2 Hz, ζ 0.75,
>    eased target): back on the gas, forward on the brake, outward + tilted in turns, eyes ~6° into the turn; a soft
>    1–2 mm float tied to distance (no buzz — owner); speed widens the view up to +11° (driver) / +8° (cockpit) from
>    20 km/h, full at ~140. Settings > View > "Speed feel (inside the car)": Normal / Strong / Off (= old still camera,
>    G.SET.speedFeel). Chase view unchanged (#17 fixes). Wind + road rumble rise in pitch with speed (engine_audio).
> 2. SHADER WARM-UP (`main._warm_shaders`, end of `_load`): every (material, surface format, MultiMesh?, shadow?) of
>    the scene drawn once, tiny, in front of the camera behind the loading screen, 3 frames, then freed (~265 variants
>    on the real map). Godot compiles on first draw: before, the palace / mall / a traffic model / far palms froze a
>    frame when first seen. Skipped headless and in the bake run. `load_parts.warm`.
> 3. AUTO QUALITY SEE-SAW: a drop that gained ≥ 3 fps sets `q_ceil` — never climbed back above it this session (before:
>    59 fps for 5 s climbed to High, fell under 50, dropped again = 4K shadow map + MSAA rebuilt every ~10 s = a hitch).
> 4. UI `_push`: the same card (kind + texts) already on screen is not shown again (Free drive card was seen twice).
> FINDINGS (llvmpipe, laptop settings, city street): roads / ground / buildings / mall = ~half the frame (pixel fill:
> per-pixel sun + 2 shadow splits + MSAA 4x on PC High); palms + lamps + pools ~6 %, signs ~4 %; GDScript per frame
> ~2 ms (main ~1 ms, _visuals 0.5, _step 0.3, traffic 0.13). Ground meshes already cast no shadow. Hero car = 41–64
> draws, 120–140k triangles on PC (merged per material already; the "lo" model on phones). Next speed ideas: MSAA 2x
> instead of 4x on PC High, shadow distance 144 m -> ~100 m, a mesh LOD for the hero exterior in the inside views.
> **(chat #17) g28-a "Logic & feel" DONE (owner's 10 notes from 17 Dec phone play; content patch over base 11; browser
> game NOT updated — no [web], owner rule #15). Test group g28 (in CI).**
> 1. COLLISIONS (`drive._solids`): every solid is an exact TURNED box (x, y, a, w across, d along) or a circle, tested
>    against the car's own length / width (`Drive.box_vs_box` SAT, `circle_vs_box`). Before: palace boxes were tested
>    against the car's upright bounding box (up to +2.3 m at 45°) = "the railing is a continent away and still blocks
>    me"; dead-end walls were a point test with 2.2 m spare. Mall / arena parked-car boxes now carry their heading `a`
>    (mall boxes were upright on the slanted real street). Optional solid key `h` = height (camera).
> 2. HIT PHYSICS (`drive._hit(what, n, pen)`): pushed out along the contact normal by the overlap, the speed INTO the
>    obstacle stops (sliding along keeps 35 %), no bounce back, no 0.3 s rewind. Kerbs / crash barrier / roundabout
>    island give their normal; corner kerbs use the slope of `corner_depth` (0.3 m finite difference). Only a hit
>    without a normal still rewinds. Creeping (< 2 km/h) = no accident card. `drive.hit_log` lists hits (tests).
> 3. CAMERA (`main._camera`): shake = one damped wave (~0.4 s, a few cm: `_shk_a/_shk_t`) instead of random jumps every
>    frame; speed FOV smaller (max +6°, from 30 km/h, slow follow) — a hard stop pulled 11° in = the "hiccup";
>    chase camera never goes into / behind a wall: `_cam_room` ray vs tall solids (`_solid_h`: hedges, railings,
>    parked cars, bollards, planter, fountain are low), pulled in + up + looking down at the car, eases back out.
> 4. GPS U-TURNS (`route.gd`): a median opening (zone "uopen") is a legal way back: pseudo node {kind "uopen", u}
>    between (e, d) and (e, −d), penalty 20 m. `Route.span(i)` = where an item starts / ends (opening or road end);
>    `remaining`, `index_of(e, dir, s)`, `next_step` (kind "U") and `pilot.build` (half circle, signals) use it.
> 5. OBJECTIVE LINE (`story_ui.set_objective`): full for 7 s, then folds to one short line (`short_of`); tap = full again.
>    `story.objective()`: "go" to the press / "home" show only WHERE to go until you are close (press 120 m / palace
>    walls), then the parking detail. GPS card on a no-GPS leg says "No GPS on this part — read the map".
> 6. BRIEFING + REPORT CARDS (`story_ui.show_report`): centred wide card, everything visible (no scroll): task or
>    ✓/✗/→ checklist left, tiles (reward, GPS / where, fines, mistakes, time) + Mamu's quote right; type shrinks a
>    frame after layout if taller than the screen. Data: `story.brief_info`, `story.last_res`. The objective and the
>    mini-map "–" hide under it.
> 7. g28-b: the owner's own camera values (his 17 Dec panel screenshots) are the defaults: `main.SEAT_DEF_V` (chase:
>    height −72 cm shown = h −0.12, further +102 = f 0.17, look +6°, FOV 102; cockpit: −16 / +35 / +7° / 84) and
>    `SEAT_DEF_CAR.sedan` for the driver's eye (−6 / −30 / +14 / +4° / 66 — cabins differ, so per car). Reset = these.
> **(chat #16) g27-a "Graphics" DONE (owner: "Continue Rukhsah — go graphics"; content patch over base 11; new Windows zip;
> browser game NOT updated — no [web], owner rule #15).**
> 1. ROOT CAUSE of the "cheap Vice City" look: every face built by `World.MB` and `Palace.PB` was wound counter-clockwise
>    seen from its normal = a Godot BACK face. With cull_disabled the back face is drawn with its normal turned round, so
>    per-pixel light saw roads / pavement / sand / medians facing DOWN: NO sun on the ground at all (only sky light) and
>    no shadows on it (palms, buildings, cars cast nothing visible). Vertex-lit materials (buildings, palace, phones)
>    hid it partly. FIX: `MB.front_faces()` turns every triangle round in `MB.build`; `PB.tri3` writes a, d, b.
>    Probe `tests/shtest.tscn` (box over PlaneMesh / MB quad / MB walls). Test t_g27: 100k city faces, 0 wrong.
>    Press + garage key board + palace gate lamps (cull_back materials) now show their outside faces (was the inside).
> 2. RE-TUNE for real sun: asphalt lift ×2.6 -> ×1.65 warm (+ softer, fewer repair patches, fine grain close by);
>    sand less grey + warmer + darker (ripples / grit only near); medians + islands = lawn shader in paint.gdshader
>    (World.GREEN detected: deep green, dry spots, blades near); kerb red sun-faded (KERB_R detected); day ambient 0.56
>    with 30 % warm ground bounce (`ambient_light_sky_contribution` 0.7, sunset warm too, night unchanged).
> 3. BUILDINGS: paler Jeddah palette (10 tones), light grey roof slab, 1 m PARAPET in a trim colour (r == b -> the shader
>    draws no windows on it), shader weathering (plaster mottling, dark streak below each sill).
> 4. ROUNDABOUTS (`World._ring_features`, node "RingFeatures", 2 merged meshes per 250 m cell, cast shadows): every ring
>    gets a hedge ring + 1 of 3 pieces picked from its position: brass DALLAH (coffee pot: lathe + spout / handle tubes,
>    `mats.brass`), white LANTERN tower with a gold cap, or a palm grove; monuments get 3 palms at 5.3 m. Helpers
>    `MB.quad3` (any 3D quad, orients itself by its normals), `_lathe`, `_tube` (frame carried along: no twist).
> 5. Road renamed "Expressway (practice)" / "الطريق السريع (تدريب)" (map-real.js + osm-jeddah.py + 2 mission texts).
> 6. CACHE_V 5 (every saved city rebuilds once). Screens: `godot-play.sh day x 1280x720 gfx` (+ `touch 844x390 gfx phone`,
>    `sunset`, `night`; `shprobe` = test box in the city): views ring-low/high/dallah, street, buildings, shadow-top,
>    city-air, sand, sand-side, chase.
> NOT done (ideas for a later look step): 4-split shadows on PC High, balconies / building variety in shape, sand blown
> onto road edges, hero car draw merge (43 draws).
> **(chat #15) g26-a "Speed 2" DONE (owner's GO from 17 Dec; content patch over base 11; new Windows zip + browser game).
> Pure speed: no change to look, feel or rules (one hidden bug fixed, see 4). Measured here (xvfb/llvmpipe, laptop
> settings, shipped city; probe `tests/loadt.tscn`): LOAD 6.0–7.0 s -> 3.6–4.0 s (w0 1.9 s -> 0.4 s, w3 1.5 s -> 0.5 s).
> Draws at the prof street 234 -> 219 (3D part 123 -> 108). Phones: same gains on every start from their saved city.**
> 1. JUNCTION RESULTS SAVED: `World.logic_snapshot()` (LOGIC_KEYS: corners, sides, ring_wall, counters, road_solids,
>    pillars, desert) goes into the saved / shipped city as meta "logic"; `cache_try` / `baked_try` read it into
>    `_logic`; stage 0 then skips draw_junction / draw_ring (they only threw the drawing away). Old file without it =
>    worked out as before. t_g26 checks saved == worked out (real map, through a real .scn round trip).
> 2. MALL PARKED CARS: one PlayerCar built, the other 9 are `duplicate()` copies (shared meshes, own paint). (~0.9 s)
> 3. DESERT (dunes + scrub) is built in stage 2 and saved with the city (was rebuilt every start in stage 3).
> 4. FIX (hidden since H1): bridge-pillar walls come from draw_road, which a saved-city start skips — so after the first
>    start you could drive through the expressway pillars. Now they travel in the snapshot (`road_solids`).
> 5. MB INDEXED: a quad = 4 corners + 6 indices (was 6 corners): a third fewer vertices built / uploaded / shaded, same
>    triangles. NOTE: the shipped city file did NOT halve (zstd already squeezed the repeats; 18.4 -> 20.0 MB with the
>    index buffer + saved desert); real welding (SurfaceTool.index) only gains 8 % more — not worth ~1 s per build.
>    Tests that read `_B.walk.cells` now use the index array (cells[k][4]).
> 6. BIGGER CELLS where nothing has a view range: asphalt + pavement 500 m (`World.BIG_CELL`, was 250), sand ground 2 km
>    (was one mesh per 500 m square = 630 meshes). Paint keeps 250 m (its 420 m view range is measured per cell).
> 7. CACHE_V 4 (every saved city is built once more after this patch: one slow first start on phones).
> Probes added: `tests/loadt.tscn` (load parts), `tests/draws.tscn` (draws per world group), `tests/cpu.tscn` (CPU per
> part, headless). FINDINGS for later: traffic logic is cheap (0.2 ms, ~5 of 24 cars active) — "far traffic less often"
> would save nothing, skipped; the player's hero car is the biggest single draw item (CLS 43 draws, ~120k triangles on
> PC: 21 body materials + 4 wheels x 5) — merging same-look surfaces would need a custom shader (look risk), left for
> the graphics step; first frame after the city appears ~0.5 s = shader compiles (Compatibility renderer).
> **NEXT: the graphics step (roundabouts, sand, building textures, lighting) — waits for the owner's GO (16 Dec rule).
> Also still open from #13: rename the in-game road to "Expressway (practice)" (rides along with the next step).**
> **(chat #14) g25-a "Speed" DONE (owner said GO; content patch over base 11 — a big one this time (~35 MB: every texture
> re-imported); new Windows zip + browser game).** Measured here (xvfb/llvmpipe, laptop settings, city street, chase):
> LOAD 14.1 s -> 4.8 s (first start on the laptop, EVERY start in the browser); TRIANGLES per frame 487k -> 182k; draws
> 290 -> 245; Windows pck 78 -> 68 MB (browser pck ~68 MB: +18 MB shipped city, worth it: no city build per visit).
> 1. SHIPPED CITY: `tests/bake.tscn` (CI step before the exports, xvfb) writes `godot/baked/city-<map>-<tex>-<lite>.scn`
>    + `baked/signs-<hash>.res` (gitignored). `main._load`: user cache first, else `World.baked_try(variant, dk)` (meta
>    "dk" = `main.baked_dk()`: CACHE_V + map/rules/tuning/assets/signs data); `Signs.bake` loads `res://baked/signs-*`
>    by content hash. Android preset EXCLUDES baked/* (phones keep their own saved city; a shipped one = +18 MB per patch).
> 2. CAR SHADOWS: `PlayerCar._shadow_proxy()` — no model mesh casts a shadow; one two-box `ShadowShape`
>    (SHADOWS_ONLY, `PlayerCar.box_shape`) does (hero model was drawn 3x: screen + 2 cascades = ~60 % of the frame).
>    Traffic + mall parked cars too (they are PlayerCars).
> 3. LOD: palms / lamps near + far MultiMesh pairs per 60 m cell (`World.LOD_CELL`, PALM_NEAR 100, LAMP_NEAR 80; far palm
>    ~30 tris, far lamp ~30, no shadow). Palace keeps its own (no LOD: its draw budget test). CACHE_V 3.
>    Traffic: full model to 130 m (`TrafficView.FAR_AT`), then one two-box shape in the car's paint to 720 m.
>    Mall parked cars to 150 m (was 260).
> 4. TEXTURES: project `[importer_defaults]` texture = VRAM compressed + mipmaps (3D world textures and the car model
>    textures; before: lossless, NO mipmaps = slow + shimmering far away); `tools/godot-sync.sh` writes `.import` params:
>    HUD / UI pictures lossless (sharp), normal maps normal-map mode. Windows no longer ships the 2k ground textures
>    (1k + mipmaps; 3.5 m tiles = ~290 px per metre).
> 5. FRAME PACING: Settings > Frame pacing + "Steady 60" (`cap60`) and "Steady 30 (battery)" (`cap30`).
> Tests: CI list + g24 + new t_g25 (LOD pairs, car shadow shape, caps, variant): 731/732 before the palace fix, then all
> touched groups pass; play g24 (24 PASS). Probe `tests/tris.tscn` (triangles per world group). NOT done (next): far
> traffic logic updated less often, building merge per area, faster junction logic (w0 ~2 s), indexed road meshes
> (would halve the shipped city). Headless = no real GPU: real fps only from the owner's phone / laptop speed test.
> **(chat #13) g24-a "Controller + keyboard + light" DONE (content patch over base 11; new Windows zip). OWNER (#13):
> "perfect keyboard, perfect controller"; no spare P on R3 ("use it for something better"); the gear key switches through
> ALL gears; reverse must not hide the gear name; steering must behave differently at high speed like a real car
> ("research and learn from other game physics").** What was done:
> 1. STEERING PHYSICS (`car_sim.gd`, numbers in `js/tuning.js` steer.*): research = CryEngine handling (v0SteerMax /
>    kvSteerMax / steerSpeed / steerRelaxation), BeamNG + GDSim steering assists (slower turn-in, quicker countersteer),
>    Marco Monster tyre limit. Town speeds unchanged (test). New: tyre limit `grip` 8.5 m/s² (+ brakeTurn / − gasTurn);
>    past it = understeer: `slide` 0..1, LESS turn the more you crank (`plough`), speed scrubs (`scrub`), fronts squeal
>    (engine_audio); yaw builds up (yawLag0 + yawLagV·v: ~0.07 s town, ~0.17 s at 120). `sim.yaw_rate` is now a state.
> 2. CONTROLLER / KEYBOARD WHEEL (`main.steer_wheel`, `speed_lock`): stick / keys / phone steer buttons move a wheel at
>    "Wheel speed" (slower at speed), come back / counter-steer faster ("Return to centre", stronger at speed); "Speed
>    steering" = less lock at speed (full to 30 km/h, 40 % from 120). Shift + A/D = fine steering (×0.4). Touch wheel +
>    tilt untouched. Settings > "Controller & keys": Steering preset (Gentle / Normal / Sharp / Custom, `UI.STEER_PRESETS`
>    fills the rows; a hand change = Custom), Sensitivity (padSens), Wheel speed `wspd` (99 = Instant), Return `kret`,
>    Speed steering `sspd`, tips `tips`; button map + keyboard map (`Controls.KEY_LIST`).
> 3. KEYS (`Controls.KEYS` held / `KEY_TAPS`; all old keys kept): Space = brake too, R = next gear, Tab = tips, M = map
>    open/close, V = seat panel from the road (`seat_from_play`: Done -> road), 7 8 9 = mirrors, / held = look back.
>    Two keys for one thing let go only when both are up (`_key_down(k, but)`).
> 4. PAD: △ tap = next gear, △ held 0.6 s = P (`_tri`, `PAD_PARK_T`); R3 held = look back (`lookB`); Share = tips
>    (touchpad = camera). Gear cycle `main.gear_next()`: P → R → N → D → P, while rolling P / R are skipped.
> 5. MENUS: focus ring (`UI.focus_ring`, kit buttons, tab rail, menu rows; white on gold buttons). `main._nav_*`:
>    ui_accept += ✕, ui_cancel += ○, ui_* += WASD; every screen gets a first focus once a key / pad is used (`nav_on`;
>    a mouse / finger turns it off), meta `nav_first` / `nav_back`, group `nav_modal` (ask, option choices: ○ = cancel);
>    ○ / Esc / Backspace = back; L1 / R1 = settings tab; map: right stick pans, R1 / L1 zoom, ○ close. While driving /
>    walking nothing holds focus (`_nav_free_state`). ScrollContainers follow focus.
> 6. GEAR IN R: the dash no longer hides in R; the reverse camera moves above the readout when they would overlap.
> 7. TIPS: `G.SET.tips` (Tab / Share): compact card right side above the gauge (`ui._tips_update`, pad or keys list),
>    contextual hints (engine, seat belt "L3 / B", gear) also follow it.
> 8. LIGHT (PC High only, phones unchanged): AgX tone mapping + exposure 1.12, saturation 1.04 / contrast 1.1, sun
>    shadows 2 cascades + lower bias, sky fill ×1.12, buildings lit per pixel (`world.set_pc_light`). Compatibility
>    renderer: no SSAO / contact shadows possible.
> Tests: `t_g24` (physics + map), play `g24` (24 PASS laptop, phone reverse), pad play test updated (△ steps).
> **(done in #15, see above) NEXT = chat #15: g26 "Speed 2" — owner already said GO (17 Dec: "just do speed 2 if it does not harm anything").
> Start at once, no plan-and-wait. Must not change look, feel or behaviour (pure optimization; all tests stay green).
> Scope: far traffic updated less often + smoother traffic turns; merge buildings per area (fewer draws); faster
> w0 junction/road logic (~2 s); indexed road meshes (halves the shipped city 18 MB); anything else the probe
> (`tests/tris.tscn`, prof) shows. Measure before/after like g25. Graphics step comes after.**
> **OWNER (#13, end): the REAL Jeddah–Makkah road (exits, ramps, elevated expressway, U-turn under the bridge, real
> driver behaviour) goes to MINHAJUR RIHLAH (first intercity highway there), NOT Rukhsah.** In Rukhsah: next polish
> round renames the in-game road to a generic "Expressway (practice)" so it no longer claims to be the real one.
> Owner also: the game is still laggy and loads slowly on phone AND laptop -> a big optimization step (g25 "Speed")
> is wanted; asked whether more graphics updates come. Plan given in #13, waits for his GO:
> **g25 "Speed" plan (as told to the owner):** LOADING 1. bake the city into the game files at build time (today it is
> built at start: every time on web, first run on phone / laptop) 2. menu shows at once, world loads behind it 3. shrink
> the download (Windows ~190 MB, web similar): harder model / texture / audio compression, drop unused files, aim ~half.
> SMOOTHNESS 4. merge buildings / palms / lamps / signs per area (~300 draws -> under 100) 5. visibility ranges for far
> detail + simpler far traffic cars 6. far traffic updated less often + fix the jerky traffic turns 7. frame cap option
> 30 / 60 for steady pacing. PROOF: before / after numbers (profiler + in-game speed test). Asked the owner for the speed
> test line from phone + laptop (optional; if none, measure here and start). AFTER g25: graphics = roundabouts, sand,
> building textures; laptop-only optional Forward+ renderer with the current look as fallback (untestable here). Owner notes after g23-b:
> steering on PC / controller is hard -> flexible but simple; how is P done on a pad? -> clear; use all buttons, keep the
> current map (only add, never scramble); ONE button shows / hides all controller tips; seat belt set up; controller must
> work in every menu ("pick up the controller and never touch the keyboard till the session ends"); indicators + hazard
> are perfect; graphics look "cheap Vice City" -> lighting / shadows.
> Pad map g24 (kept: R2 gas, L2 brake, R1/L1 ramped gas/brake, L-stick steer, R-stick look, D◀▶ signals, D▼ hazard,
> D▲ lights, ✕ engine, □ horn hold, ○ flash hold, Options pause, touchpad camera, L3 belt):
>  - △ tap = D/R as now; △ HOLD 0.6 s = P (Park). R3 = P stays as a spare. On-screen gear hint names the button.
>  - Share/View = show / hide ALL controller tips (button labels beside HUD items + gear / belt hints); touchpad = camera.
>  - Belt: L3; when the engine is on and unbuckled, a side hint "L3 — seat belt"; walking: ✕ = action as now.
>  - Menus: D-pad / L-stick move a gold focus ring, ✕ select, ○ back, Options close; every screen gets a first focus
>    (main menu, pause/settings tabs + rows, seat panel, dialogs, maps, garage, reception, theory test).
> Steering (Settings > Controller "Steering", one preset row + 3 rows, keyboard too): Preset Gentle / Normal / Sharp;
> Sensitivity (exists); Wheel speed (how fast the wheel follows the stick / keys: slow - instant); Return to centre
> (gentle - quick); Speed steering on/off (less lock at highway speed). Dead zone stays.
> Light (PC High first, phone keeps cost): tone mapping AgX/filmic + exposure, sky-based ambient instead of flat grey,
> SSAO + contact shadows on PC, sun shadow cascades tuned (no blobby / missing shadows), softer saturation, light haze,
> road / ground roughness so asphalt is not plastic. Check with laptop screenshots before / after.
> **(chat #12) g23-a "Driver's seat" (content patch over base 11; new Windows zip). Owner notes after g22-a + his #12 asks:**
> 1. TRAFFIC LAG: `traffic_view.gd` steers each car's body like a real car — the rear axle is dragged behind the centre
>    (tractrix, wheelbase 0.62 x len), heading = rear -> centre (clamped ±0.7 rad from the logic heading; a jump snaps).
>    The old eased heading lagged the path (cars slid sideways). Probe `tests/tlag.tscn`: yaw kinks 4.86 % -> 0.47 %.
> 2. DRIVER'S EYE SHAKE: body lean only in the chase view (`car.lean = mode == "chase"`: the cabin swung round the eye),
>    road buzz inside 0.0006, camera roll inside x0.25, crash shake inside x0.15. Probe `tests/eyelag.tscn`: wobble
>    0.044 -> 0.018 °/frame, up-down 3.3 -> 0.5 mm/frame, cabin lean 0.029 -> 0.001.
> 3. FOGGY WINDSCREEN: `PlayerCar.set_inside(on)` — from the driver's seat the model's glass mats (`glass_mats`) are
>    nearly clear (alpha 0.06, no specular); outside they stay the chat #11 dark tint. Donor cabins follow.
> 4. DRIVER'S SEAT (owner: "VERY customizable"): Settings > View > "Adjust driver's seat (live)" (not from the menu, not
>    while walking) -> state "seat": driver's-eye view + `ui.seat_open` panel at the right (grid: height, back/forward,
>    left/right, look down/up, field of view; Reset / Done; pad: D-pad + ✕, ○ / Options = Done). Saved per car in
>    `G.SET.seats[car_id]` {h, f, x (m), tilt (°), fov (°)}; `main.seat_off()` (SEAT_DEF/STEP/MIN/MAX). The cockpit
>    view uses the same offsets (fov relative to 92).
> 5. MERGED `fix/windows-start-layout` (4a2133b, reviewed: mouse-emulated touch, device -1, no longer counts as a touch
>    screen on Windows; a real finger brings the touch buttons back).
> 6. LAPTOP PAUSE BUTTON: `ui.pause_btn` (❚❚, 40 px, top-right, PC layout only; the cockpit turn card moves left of it)
>    -> action "pause-btn".
> 7. SETTINGS > CONTROLLER tab ("pad"): Steering sensitivity `padSens` (0.6–1.4; < 1 = power curve, finer near the
>    middle; > 1 = multiplier) and Stick dead zone `padDz` (5–28 %, default 14) -> `Controls.pad_sens() / pad_dz()`;
>    connection line; button map built from `Controls.PAD_TAPS / PAD_HOLDS` (+ `UI.PAD_NAMES / PAD_DOES`).
>    `UI.OPT_DEF` = defaults for options with no saved value.
> 8. WINDOWS "NEW VERSION": the updater reads the same manifest on Windows; a newer `build` -> `new_win` -> asked in the
>    menu / pause only: "Download" opens the zip link (`Updater.WIN_ZIP`). No self-update.
> Tests: CI list 732/732; play check `godot-play.sh day x 1280x720 g23 nobench` (9 PASS) + phone `touch 844x390 hud`.
> g23-b (owner: "seat adjustment and angle setting everywhere"): the panel ("Seat & camera angle") now works for every
> view — Chase / Cockpit / Driver's eye switch at its top; values per car per view (`main._seat_key`: driver = car id,
> others "car|view"; `SEAT_FOV` default fov per view). Chase: height x6, closer/further x6 (min 2.5 m), left/right x5,
> look angle, fov. Opened from a "Seat & angle" button beside Save on EVERY settings tab while driving
> (`ui.seat_rail_btn`), and from View. Compact panel on short screens (`root.size.y < 680 * kk`).
> **OWNER NOTES after g22-a (16 Dec, for #12):** (1) traffic movement looks laggy; (2) driver's-eye view is messed up —
> very shaky, and the windscreen looks foggy (the darker g22-a glass tint seen from inside: the cabin glass needs its own
> clear material); (3) the driver's eye must be VERY customizable: seat height, seat position (fore/aft, left/right),
> everything. Owner asked if the laptop version auto-updates: NO (new version = download the new zip) — worth adding an
> in-game "new version available" notice for Windows.
> **(chat #11) g22-a "PRESTIGE" — done, one push (content patch over base 11 for phones; new Windows download).**
> OWNER picked **round gauge, bottom right** for PC (setting `hudpc` "gauge", default; "centre" = speed bar bottom centre).
> 1. **HUD (ui.gd "prestige HUD kit")**: `hud_panel()` = soft charcoal panel + shadow, no coloured frames; HUD font
>    Barlow Semi Condensed (`fonts/BarlowSC-*.woff2`, OFL, `UI.hud_font(heavy)`); colour only with meaning (HUD_ACC
>    green route/good, HUD_AMBER mistake, HUD_RED fine/over limit). `ui.pc` (set by main = no on-screen buttons) switches
>    layout: PC = turn card top-centre (top-right in cockpit), map 150–220 px bottom-left, speed gauge bottom-right
>    (`_dash_gauge`: 0–240 dial, road limit = red notch, P R N D row, rev arc, limit sign + lamp column left of it),
>    contextual pad/keyboard hints bottom-centre only while the engine is off / standing in P (`_hints_update`,
>    PlayStation glyphs). PHONE = same parts, old places (capsule speed bar bottom-centre with the limit inside).
>    Limit sign left the GPS card (lives in the speed cluster). Toasts: charcoal + coloured left bar. Mini-map: N on the rim.
>    Check: `godot-play.sh day x 1280x720 hud nobench` (4 PASS) and `... touch 844x390 hud`.
> 2. **Windows download**: preset "Windows Desktop" (one .exe, pck embedded, ~187 MB, zipped by CI as
>    `MinhajurRukhsah-Windows.zip` in the releases repo's "app" release). Starts full screen (`window/size/mode.windows=3`),
>    F11 / Alt+Enter toggles. Like the browser: OPEN FOR ALL (`gate_on` false on windows) and no updater (new version =
>    new download). **Renderer stays gl_compatibility** (Forward+ could not be tested here: no Vulkan in the container;
>    Compatibility is the tested path and runs on Intel graphics, ANGLE fallback auto). Never run on a real Windows PC
>    yet: the friend's laptop is the first real test.
> 3. **PC High** = quality "high" on a desktop (not phones, not web; `main.pc_fx_ok`): MSAA 4x, bloom (glow softlight),
>    4096 shadow atlas + softer + 1.6x further shadows, 1.3x view distance, slight contrast/saturation. Auto quality drops
>    to medium (= no extras) under 50 fps. No SSAO (Compatibility has none).
> 4. **Graphics** (all levels unless said): warmer Jeddah day light; sun glow quad + 12 soft clouds on the sky dome
>    (atmos `_sky_extras`, 2 draws); asphalt = `shaders/asphalt.gdshader` (world UV, 2 scales, lifted to grey, repair
>    patches; phones LITE = 1 scale + vertex light via `World._lite_shader`); road paint = `shaders/paint.gdshader` (worn
>    white/yellow markings, roundabout apron PAVER colour → brick pavers fading with distance); sand: wind streaks;
>    buildings: sky-reflecting glass, curtains, split AC units, ground darkening; palms rebuilt (curved ringed trunk,
>    saw-tooth fronds in 3 tiers, dry lower fronds, dates; phones fewer pieces); car contact shadow (superellipse, darker,
>    bigger) + darker tinted glass. City cache rebuilds once (world.gd changed).
> Tests: full CI list 732/732 after updating 2 old HUD assertions (limit sign place, skin panels). Headless = no real GPU:
> smoothness on the laptop/phones is untested — owner's phone check + friend's laptop.
> **(chat #09) g21-a "Browser + game controller" (owner tests on a laptop with a PS4-style pad, P4GAMES CUH-ZCT2E):**
> 1. BROWSER GAME: export preset "Web" (no threads = plain GitHub Pages, desktop texture formats, PWA). CI exports it,
>    `tools/godot-web-post.sh` patches Godot's service worker so ALL files (wasm + pck, ~80 MB) are kept on the FIRST
>    visit (Godot's own worker only kept them on the second), then publishes to the releases repo's Pages:
>    **https://hisanbr.github.io/minhajur-rukhsah-releases/play/**. The releases repo's `main` is ONE orphan commit,
>    force-pushed each release (no 80 MB per version in its history). Web: no in-app updater (new export = new cache
>    name = one fresh download), no saved city (`cache_key` "" on web; signs still cached), no loading.flag (deleting a
>    file mid IndexedDB sync aborts the sync; "Failed to save IDB file system: undefined" = Emscripten ErrnoError).
> 2. CONTROLLER (`controls.gd` PAD_*, `step_pad`, `pad_button`; `main._pad_button`, `_pad_watch`): R2 / L2 analog gas /
>    brake, R1 / L1 build up (5 % -> full in PAD_RAMP 1.1 s), left stick steers (sets wheel_v, soft centre), right
>    stick looks (0.85 x LOOK_MAX, eyes front on release). ✕ engine, △ D (from P/N/R) / R (from D) = tap "padGear",
>    □ horn, ○ flash, D-pad ◀ ▶ signals, ▲ lights, ▼ hazard, L3 belt, R3 P, Share / touchpad camera, Options pause.
>    On foot: left stick walks, right stick looks, ✕ = the action. On-screen buttons hide while a pad is connected
>    (back on the first touch). Joypads keep working when the window is unfocused. `Controls.test_dev` fakes a pad.
> Checks: `godot-play.sh day touch 1280x720 pad` (17 PASS) and a Playwright run of the web build with a fake standard
> gamepad (engine, D, 80 km/h, steer, look; second visit offline from the cache) — see /home/claude/webtest in chat #09.
> **(chat #08) g20-b "No hanging anywhere" (owner sent a photo of "Before you drive" stuck; the photo's footer said
> "Test build g6-b" = an OLD APK from the saudi-drive repo releases, which builds the city behind the disclaimer and
> freezes; current builds load first). Fixed in the current game too:**
> 1. DISCLAIMER: on a sideways phone (844x390 and smaller) the 8 lines were taller than the screen, so the tick +
>    Continue were OFF SCREEN = stuck for ever. The lines now scroll in their own box; the tick row is always visible.
> 2. FRAME CLAMP: main `_process` moves the world by at most `MAX_DT` 0.1 s per frame (not the speed test). A long
>    frame (phone wakes up, a city piece loads) used to make the next frame do all the missed seconds (traffic in 0.05 s
>    pieces, car steps) = a lock-up spiral.
> 3. NO ENDLESS LOADING: `user://loading.flag` written at load start, removed when done; if it is still there at the next
>    start the saved city / sign atlas (user://cache) is thrown away (`clear_cache`, `fresh_start`). Watchdog: loading
>    > `LOAD_WARN` 75 s shows "Loading is taking too long" with Start again fresh (clears cache, back to boot.tscn) /
>    Keep waiting.
> 4. CARDS: StoryUI `_place_card` shrinks the text box when a card is taller than the screen, so the last button
>    (Close) never hangs off the bottom on short screens.
> Screens + checks: `godot-play.sh day touch 844x390 antihang` (also 720x320): 9 PASS lines (buttons on screen EN/AR,
> tick unlocks Continue, disclaimer gone, load box, 5 frames of 4 s = one step each).
> Old releases in Hisanbr/saudi-drive (`godot-test` Dec 4, `app` Dec 3) still offer stale APKs — the owner was asked to
> let Claude mark them OLD (auto mode blocked editing them).
> **OWNER, 15 Dec 2026 (start of #07): "we keep polishing and polishing, finding new bugs and inconsistencies; then we
> pull the curtain on Rukhsah and move to Rihlah. Lots of noobish design on the menus — lacks contrast and clarity."**
> So every chat from now = a POLISH ROUND (no new features): fix what he reports, then the roughest remaining spots.
> **(chat #07) g20-a "Menus + theory pictures" (content patch over base 11):**
> 1. UI KIT (ui.gd, statics used by StoryUI too): `kit_btn(b, role, k, fs)` roles primary (gold, ONE per screen) /
>    secondary (solid jet, visible edge) / quiet (text: Close, Back, Stop, Later, Cancel… = `UI.QUIET_WORDS`) / choice
>    (answers) / good / bad / danger; `kbox`, `kit_panel` (solid jet + accent edge + shadow), `kit_title` (bold + rule),
>    `bold_font()`, colours K_JET/K_SURF/K_LINE/K_TEXT/K_MUTED/K_GOOD/K_BAD. Theme buttons = solid kit too; Label /
>    Button line_spacing tightened (the fallback font looked double-spaced).
> 2. SETTINGS rebuilt: solid screen (it was see-through: menu + disclaimer showed through), tab RAIL on the left
>    (`tabs_row` is a VBox now; selected = gold bar), page title (`tab_title`), gold Save top right ("Saved ✓" when
>    nothing is pending), every option = a full-width row button (name left, value gold right, "● changed" + gold edge),
>    section headings (`_sect`), action buttons in 2-wide rows ("Clear my saved fines" = danger). Choices popup + ask()
>    = kit panels, ask() has a dim layer and a gold yes.
> 3. MAIN MENU: the 3 rows are solid jet tiles (white name, gold value, ›) instead of hairlines + tiny gold captions;
>    SETTINGS / ABOUT solid pills; footer and slogan brighter. Disclaimer, access screen, drive summary = kit look.
> 4. CARDS (StoryUI.show_card): kit title, white 13.5 body, the text box only as tall as its text (estimate; settles
>    once more a frame later in `_place_card`), button roles automatic: two in a row = quiet left + gold action right;
>    a list = first action gold, Close last; grids = all secondary. `show_answer()` = practice feedback with YOUR ANSWER
>    (red box) / RIGHT ANSWER (green box) + why. `show_quiz(title, q, pic, answers, pick, quit, opts)`: progress bar from
>    "n / N" in the title, bold question, solid answer buttons; `pic` = Texture2D (sign) or a Control (SitPic, shown big
>    with the answers beside it); opts `skip` (Callable) and `clock` (msec start, a running ⏱, not enforced).
> 5. SITUATION PICTURES: `scripts/sit_pic.gd` (class SitPic, 20 scenes drawn in code, 300x216 design space, clipped):
>    rbt_enter, rbt_exit, cross_unmarked, t_give, left_oncoming, overtake_solid/dashed, lane_arrows, box_junction,
>    school_bus, ambulance, park_spots, xway_merge, xway_exit, rail, uturn_bridge, zebra_stopped, stop_line, follow_gap,
>    turn_ped. js/theory.js: 23 `sp_*` questions with `pic` (11 in "Most asked"); `Story._rule_q` keeps `pic`;
>    main `_quiz_pic(q, small)`. Bank = 293 rule questions.
> 6. EXAM LIKE THE REAL ONE (Theory centre button): `THEORY.exam` {n 35, signs 14, need 22, pics 6} (one prep site's
>    numbers, unverified -> PRACTICE, never counts for the licence); `Story.exam_set / exam_grade` (marks topics +
>    mistakes, log in S.theory.exam); main `_exam_start/_exam_q/_exam_done`: Skip = to the end of the queue, clock shown.
> Test `c07` (18, in CI). Screens: `godot-play.sh day touch 844x390 phone c07` (settings, choices, ask, every picture).
> **NEXT (#08): the owner plays g20-a; polish what he reports. Still open from older notes if he reports nothing:
> roundabouts finish, traffic-turn lag, sand look, HUD polish, mission list / record book in the kit look
> (show_missions + show_book still use the older styles inside), walking/onboarding speed.**
> **OWNER, 15 Dec 2026 (end of #06): "no more usage saving — I barely get time to write the go."** So in #07 and after:
> on "Continue Rukhsah" START WORKING AT ONCE (no plan-and-wait, no approval questions; the standing approval covers
> pushes, Android builds, docs, downloads). Do big, complete steps; report at the end. Still: never break what works,
> CI must pass, scope freeze for brand-new game features (they go to Minhajur Rihlah), v1.0 label ONLY when the owner
> says he is satisfied.
> **#07 WORK LIST (DONE in #07 except point 3's older items — see the g20-a block above):**
> 1. Theory test SITUATION PICTURES (the real test shows sign pictures + some scenes): 15–20 top-down scene drawings
>    drawn in code (junction / roundabout who-goes-first, T-junction, overtaking lines, lane arrows, box junction,
>    school bus, emergency vehicle, parking spots, expressway merge/exit, railway crossing, U-turn under the bridge),
>    each with 1–3 questions, shown like the sign pictures (`q.sign` -> a new `q.pic` key, StoryUI quiz image).
> 2. Theory polish: a 35-question "Exam like the real one" mode option (one prep site: 35 questions, 22 to pass —
>    unverified, so call it practice), skip button, a timer shown but not enforced.
> 3. Then go through anything the owner reports from playing g19-e; otherwise pick the roughest parts of the campaign
>    from earlier notes (roundabouts finish, traffic turns lag, sand look, HUD polish, walking/onboarding speed) and fix.
> Other languages for the theory test: ON HOLD (owner).
> **SCOPE FREEZE (owner, 14 Dec 2026): nothing new — every new idea goes on the Minhajur Rihlah list (planning doc, last
> section) — say so in one line and do not build it.**
> **(chat #06, later) M11 DONE = build g19-a (content patch over base 11). Owner: "no testing, just push; no voice clip
> bullshit, no time."** So: mentor = TEXT only, for good (no clips planned): `js/missions.js` `mentor` (36 lines from the
> mentor doc, codes = old clip names), Story.mentor(code) / mentor_once(code) (S.said). Where: first reception visit
> (a01–a03 on top of the desk intro), every briefing (mNN + a06 once), every mission result (f01/f02/f03/f04), first fine
> ever (f05 side card), key held / back (f06 / f07), crash (f08 side card, ≤ 1 per 5 min), relief office first visit
> (r01), relief done (r02), theory card (l01), application sent (l02), approved / more practice news (l03 / l04),
> graduation card (l05). Menu: the logo (icon.png) beside the name. No local test run (owner); CI ran the full suite.
> **(chat #06, last) g19-b = THEORY CENTRE (owner: "option to do the theory test right away for drivers who already
> drive in Saudi; really improve the theory test, better than the Dallah app" — he lifted the freeze for this).**
> "Theory" shortcut button (walking with the key, and in the car at a standstill) -> main `_theory_centre()`: real test
> any time (a pass counts for the licence; m15 is chosen only if it is open), practise a topic (9: signs + 8 rule cats,
> 10 questions, instant "Right ✓ / Not quite" card with the answer + why), "My mistakes" (S.theory.miss: wrong answers,
> a right answer removes it), per-topic % (S.theory.cat). Story.theory_set / _sign_q / _rule_q / theory_mark /
> theory_cats / theory_centre_text; theory_grade marks every exam answer too. Bank 42 -> 89 rule questions
> (js/theory.js "the bigger bank"). StoryUI.show_card: > 8 buttons = small text box. Screens: `godot-play.sh ... theory`.
> **g19-c (owner: "no 1.0 until I'm satisfied"; "as many questions as the Dallah prep apps"; "you get more freedom —
> no customised style, just a finished product I can give to someone whose real test is in 5 days"):** bank 89 -> 221
> rule questions + 3 new categories (marks = road markings, hazard = hazards/situations, law = documents/crashes/law;
> 11 rule cats + signs ≈ 290 questions). Main menu row "THEORY TEST · Practise · real test" -> action "theory" ->
> the Theory centre over the menu (sui moved on top; _start / _story_start move it back under). show_card: > 10
> buttons = 3 columns, wider card. Topic buttons use short names (main SHORT_T).
> **g19-d (owner: "real stuff from the exam bank, what comes often in the real test"):** the real bank is not public,
> so: topics of the real computer test from prep sites (lifeinsaudiarabia.net topic list, open-exam-prep domain list)
> rewritten in our words — +43 questions (sign shapes/colours, kit, triangle, rail crossings, school bus, first aid,
> dashboard lights, points, insurance, licence class…) = 264 rule questions; THEORY.common = 97 most-asked ids;
> topic "★ Most asked" (8 signs + 12 common, 20 questions with explanations). Not used: their fine/points tables
> (old, they disagree with js/rules.js) and speed-limit numbers (unclear).
> **g19-e (owner: "pictures like the real test? dive deeper for common questions"; other languages ON HOLD):** prep
> sites (drivingtestksa.com 100-sign test list, scribd computer-questions notes) show the real test is ~40% sign
> pictures. js/signs.js end: +14 drawn signs the real test asks (railway crossing with/without gates, 150/100/50 m
> rail posts, drawbridge, road ends at water, low shoulder, no trailers / hand carts / tractors, axle weight, no
> parking odd / even days). signSkip no longer drops the size-limit/speed signs (they show when the atlas has them;
> signs with SVG text still need the atlas — _quiz_pool). +6 questions (tunnel, crosswind, insurance, speed,
> parts, tyre date) = 270. No situation diagrams yet (junction pictures) — offered as the next step.
> **v1.0 only when the owner says he is satisfied. NEXT = he plays g19-c on the phone; when he says it's good, relabel BUILD "v1.0" (+ version/name),
> push, done. Small fixes from his notes ride along with that relabel.**
> **(chat #06) M10 DONE = build g18-a (content patch over base 11). The owner said "go" in his first message (no discussion).**
> 1. Walking stick (his g17-b phone note): walkpad.gd = FIXED base bottom-left (`base()`), a thumb anywhere in the left
>    zone steers from it, no follow; knob clamped to the ring; gold ring + knob + "JOG" under the ring while jogging (main
>    sets `pad.set_jog(walker.jogging)`). walker.gd: jog after the stick is past JOG_ON 0.85 for 0.25 s (a dip between
>    0.6 and 0.85 only pauses the count), stays on until the stick drops under JOG_OFF 0.6, 0.3 s ramp, full RUN speed in
>    the stick's direction while jogging. No sprint button (not needed).
> 2. Graduation fund (`js/missions.js` `fund`, planning-doc formula): Story.fund_parts() (recent 40 / exams 25 / all-time
>    15 / missions + medals 10 / responsibility 10, each 0–100), fund_score(), fund_for(score, net fines, merit) (max
>    30,000 · base 0.2 · round 100 · floor 6,000 · merit ≤ 5,000), fund_now() (live estimate; after the graduation the
>    frozen `S.fund`), fund_tip(). graduate() freezes it (S.fund incl. parts + at). The application `sum` now also has
>    `score` + `fund` (16 keys; rules allow 20 — NO Firestore rules change). Admin page: shows score + fund, a "merit
>    bonus" box on approval -> licence.merit (game copies it in licence_from_server).
> 3. Screens: record tab "Fund" (amount, score parts, the sum, "where you can win the most"); overview Money shows the
>    fund; apply card shows "your fund today"; graduation card = `_fund_card()` (fund, score, the sum, merit) + "Full
>    record" (opens the Fund tab); the approved licence card has "My fund".
> Test `m10` 19 (walk jitter/jog/pad + the doc's 3 example learners: scores 65/80/91 vs plan 65/80/92). m7 record-tab
> test now expects 7 tabs. Screens: `godot-play.sh day touch 844x390 phone m10` (delete user://career.json first —
> play shots load the saved career). Not built (planning doc "gentle spending": café / wish list) — not in any M step;
> ask the owner in #07 whether it waits for Rihlah (default: yes, scope freeze).
> **Owner state of mind (14 Dec): "forgot most of the project, I just want a finished product I can spend time on" —
> keep chats short and decisive, finish M10 -> M11 -> v1.0, no new features (scope freeze).**
> **(chat #05, later) g17-b "Less friction" (owner: "forgot most of it, I just want a finished product; walk faster, less
> friction on non-driving stuff"):** walking 6.5 m/s, jog 11 (walker.gd); door fades 0.18 s; Story mode starts IN your
> car once you have the key (guest room only the first time); shortcut buttons (StoryUI.set_quick, main._quick_update):
> walking = "Reception desk" (fade straight into the reception + its mission list) / "My car"; in the car at a standstill
> with no mission running = "Missions" (the reception's mission list in the car; picking one shows its briefing at once)
> / "Get out" (in bay 1 only). The briefing has a "Missions" button too. Coming home no longer throws you out of the car:
> after the result card the next briefing comes. A traffic mission switches Traffic on (Normal) by itself on Start.
> Story.in_car (objective says "tap Missions"). Screens: `godot-play.sh day touch 844x390 phone quick`.
> **(chat #05) M9 DONE = build g17-a (content patch over base 11): theory test + Act IV + licence application + owner's review.**
> **✋ Owner, before testing the licence: paste `firebase/firestore.rules` into the Firebase console (Firestore Database →
> Rules → Publish) — the player may now write `players/{uid}.licence` (state "applied" only). Then approve a test licence
> on the admin page (planning-doc check for M9).**
> **M9 / g17-a, what was built (test `m9` 51; rules test +11 = 55):**
> 1. `js/theory.js` -> `data/theory.json` (G loads "theory"): 42 rule questions in 8 categories (right of way, lanes, speed,
>    lights, safety, parking, expressways, fines; incl. the owner's slow-car-in-the-left-lane lesson), a[0] = the right
>    answer (shuffled in the game), `why` for every one. Sign questions are made from `signs.json` names (families w_ p_ r_
>    m_ i_ t_, minus `signSkip`): the picture + 4 names of the same family. A test = 8 signs + 12 rules (one of every
>    category first), pass 17/20. main `_quiz_pool()`: only signs the game can draw (in the atlas, or drawings without text).
> 2. Act IV · The Graduate in `js/missions.js`: m15 "The Examination" (needs ["arena_test", "practice"], `theory: true`:
>    the theory test at the reception desk first; then the driving test: school1 -> hospital1 -> cafe2 -> Makkah Road -> home,
>    traffic, maxMistakes 2, failMistakes accident/tap/nosigstop/cutin/blockbox, check sig30; autopilot SAR 0 in the test).
>    m16 "The Graduation" (`kind: "licence"`, no drive). `needs` may now be a list (Story._needs / lock_why()).
> 3. Practice (`missions.practice`: 50 km, ≤ 2 fines in the last 50 km): Story._track counts metres outside missions and
>    the palace grounds (`S.prac.m`); fines remember `pk` (practice metres then). "More practice" = `S.prac.from` = now.
> 4. Story: theory_new / theory_grade (S.theory {pass, best, tries, log}), licence_steps, can_apply, licence_summary (sent
>    with the application), licence_applied, licence_from_server (effects once per `dec_at`: practice -> from; retest ->
>    theory + m15 not passed; approved -> news), graduate() (m16 passed), desk_due() (gold arrow to the reception desk),
>    record tab "Licence". main: `_theory_start/_theory_q/_theory_done`, `_licence_card` (apply with the name field,
>    waiting + "Check now", graduation with the licence card). StoryUI: show_quiz, licence_view, name_field.
> 5. Server: cloud.apply_licence (PATCH players/{uid}.licence), signal licence_changed from check_in. Rules: `applying()`
>    — only {state "applied", name ≤ 40, at, sum (≤ 20 keys), dec_at?}, only when there is no licence yet or the last
>    decision was practice / retest / declined. Admin page: application box per player (record numbers), note,
>    Approve (next number MR-SA-000001…) / More practice / Retest / Decline (needs a reason); applicants listed first.
> 6. Fix riding along: World._walls skipped round solids (H1 bridge pillars have no w/d: the loop crashed at the first
>    pillar, so later walls were not drawn).
> Screens: `godot-play.sh day touch 844x390 phone m9`. Not tested here: the admin page end to end (its Firebase SDK comes
> from gstatic, not reachable from the build machine) — the script was syntax-checked; the owner's ✋ check covers it.
> **Open (tell the owner):** the graduation fund is M10 (the graduation card says so); practice km before M9 were not
> counted (the counter starts with this build).
> **(chat #04) H1 "Real Expressway" DONE = build g16-a (content patch over base 11).
> The owner drove Jeddah -> Makkah for real and said the game's road looked nothing like it ("the exits, ramps, the
> expressway, driver behaviour; you take an exit, go down, U-turn and come back up on the same elevated road"). H1 was
> put BEFORE M9 (owner: "your call on everything, go"). Next = M9 (theory test + Act IV + licence application + owner's
> review) on his go, then M10, M11 -> v1.0. Then the airport (plan below).**
> **H1 / g16-a, what was built (test `h1` 18 + m8's new m13; all old ones):**
> 1. Heights in the engine. Road def `zp` [[metres from its from-node, height]...] -> edge `zs` per point (smoothstep
>    between points), `Net.z_at / slope_at / level_ok`. Every level-sensitive lookup takes a height: `nearest_edge(x, y,
>    maxd, h)`, `node_at(x, y, h)`, `on_carriage(p, skip, margin, h)` (junctions / roundabouts are ALWAYS on the ground;
>    h = NAN = old behaviour). Drive keeps `hz` (your height) + `pitch` (nose up/down, picture only); the car, chase /
>    cockpit / menu cameras, traffic cars (`TCar.z`, view pitch), signs (`z`) all follow it. Traffic `gap_ahead` /
>    `prio_conflict`, your crashes (`_traffic_hits`), pillars (`solids` with `low`) and corner kerbs ignore other levels.
> 2. New road types: `carriage` (ONE carriageway, one-way, 4 lanes, centred on the centre line via med = −lanes·LANE, so
>    lane_off/hw/off keep their formulas) and `ramp` (1 lane). `Net.fwy(t)` = freeway or carriage (freeway rules + freeway
>    traffic behaviour), `Net.xway(e)` = carriage/ramp. Crash barriers both sides (`Drive._kerbs`: "You hit the crash
>    barrier"), open where another road on the same level overlaps (fork). Shoulder = > 0.9 m past an edge line (rules).
> 3. Forks: node def `fork: true` = a diverge/merge with 3 m set-backs (no junction box). Ramps meet the carriageway in its
>    RIGHT lane (road `aoff` / `boff` = lateral offset of the road's start / end). `Net.pick_xway`: in an overlap you are on
>    the road you are deepest inside (not the nearest centre line) — Drive.locate + Rules.net_track. `Net.turn_k(t, to)`:
>    a road with def `ramp: "exit"` is a right turn even at a small angle (signal right; GPS "Take the exit" + def `exit`
>    name, main `_gps`). Merges: the ramp arm has ctl "none" (give way). Traffic: plans its exit 460 m early on a
>    carriageway, moves right in time (stubborn drivers late, ~170 m, a lane a second), misses the exit if still not right
>    30 m before (`plan(c, true)`); a mission car with `vmax` never exits; exit-ramp speed 70.
> 4. Map (`tools/osm-jeddah.py` `xway()`): Makkah Road (o163 -> Highway roundabout) unchanged; the made-up 12 km Desert
>    Highway is replaced by the **Jeddah–Makkah Expressway**: two carriageways (axis ±11.5 m, 3 m median, 120 km/h, 100 near
>    the city), 3 interchanges at +3.0 / +6.5 / +9.5 km (`x{k}_ds/ms/dn/mn` forks, `x{k}_ring` under the bridge): the
>    carriageway climbs to an 8 m bridge (4–6 %), the exit ramp leaves before it and runs down to the roundabout UNDER the
>    bridge, entry ramps climb back = the U-turn. Exit 1 Rest area (street south), Exit 2 Camel market road (north), Exit 3
>    U-turn only; streets end in turnaround roundabouts (a dead end made the autopilot drive off the road). End of the map:
>    "Expressway turnaround" ring at +12 km. Map lists `gantries` (18 overhead exit signs: 1 km, 500 m, at the exit) +
>    `cameras` (8 Saher speed cameras). Places `xway`, `exit1`, `exit2`.
> 5. Drawing (world.gd): `_draw_xway` (asphalt, lane lines, white right / yellow left edge, concrete barriers via
>    `_clear_runs`), `_bridge` (retaining walls where low, deck edges + underside + pillars every 30 m where high, never on
>    a road below), `MB.quad_h / wall_h` (per-corner heights), `ribbon_e` follows `zs` (`_ribbon_z`). `_xway_furniture`:
>    gantries (steel frame, green plates, Label3D EN/AR) + cameras. Map view draws the expressway on top.
> 6. Mission 13 is now "The Expressway": Exit 3, round under the bridge, back to Exit 2, home (overtake truck kept:
>    tuning minS 300 / minLeft 1200 — carriageway pieces are 2–2.5 km).
> Screens: `godot-play.sh day touch 844x390 phone h1`.
> **Fines policy unchanged:** the game judges everywhere (in real life fines come from Saher cameras, fixed and mobile);
> the cameras are the real road's furniture.
> **Open (tell the owner):** the limit is a steady 120 (the real road's), the old 140 / no-limit stretches are gone; the
> real alignment's curves and hills are not copied (the layout of exits / bridges / ramps is); mobile Saher cars not added.
>
> **PLAN — Jeddah airport (owner asked 14 Dec 2026 "plan the airport terminals soon"). Not built. MOVED TO MINHAJUR RIHLAH
> (scope freeze above) — kept here so the plan isn't lost. Step A1, ~1.5 days, uses H1's heights:**
> - Where: King Abdulaziz International (KAIA) lies ~15 km north of Al-Rawdah. In the game: a new expressway branch north
>   from the Highway roundabout area ("Airport Road", H1 tech, 2 interchanges), ~6 km, ending at the airport. North of
>   the Highway roundabout is already kept free for future roads.
> - What: Terminal 1 (the big new terminal: one long curved-roof building), its two-level forecourt — DEPARTURES on an
>   elevated road (drop-off only) and ARRIVALS below (pick-up) — short-term car park, taxi lane, a control tower and a
>   runway with parked planes as scenery (simple low-poly, drawn only near). The North Terminal / Hajj Terminal tents can
>   follow later as scenery only.
> - Rules to teach: no waiting at the departures kerb (stop, unload, go — over ~2 min = fine), no stopping in the taxi /
>   bus lane, airport speed limits (40/60), follow the overhead signs (Departures / Arrivals / Parking), pay-and-leave car
>   park (gate barrier).
> - Missions / jobs: "Drop a guest at Departures", "Pick a guest up at Arrivals (park, wait, meet)" — fits the after-1.0
>   job idea (hitchhikers / guests from the palace).
> - Cost on the phone: one building + 2 forecourt levels, a few cars; only built when you are on Airport Road. Real-name
>   check (terminal names, layout) is done by web search at the start of A1.

> **NEXT CHAT START HERE (8 Dec 2026, chat #03): FIRST HOUR DONE = build g15-a = NEW APP (version code 11, base 11 —
> the boot splash can only change in an APK; content patches from now on are made over base 11). The owner's Acts I–II
> phone notes became this step. Next = M9 (theory test + Act IV + licence application + owner's review) on his go.**
> **First Hour / g15-a, what was built:**
> 1. Walking: speed 1.9 -> 4.2 m/s, jog 7.5 after 0.5 s at the stick's edge (walker.gd). A gold arrow (main `_beacon`,
>    layers 1+2 so rooms show it too) bobs over where to go next (`_walk_target`: room door / reception desk / reception /
>    your car), and outdoors a north-up mini-map top right (StoryUI.PalaceMap: palace solids, roads, labels, gold target
>    dot or an edge arrow + metres) with "▸ target" under it.
> 2. Rooms (rooms.gd): the owner's ChatGPT textures (textures/rooms: marble floor, plaster walls, walnut, carpet) via a
>    triplanar shader, one material per texture (`_tb()` builders, `_finish(nd, B, T)`); every door = walnut frame +
>    two open leaves + the sunny outside seen through + a lit green EXIT · خروج sign; guest room rearranged (bed on the west
>    wall, desk under the window, wardrobe, armchair, carpet, gold floor arrows) and you wake up facing the door.
> 3. Reception: story.desk() also gives intro / items / keys_new; StoryUI.show_missions = receptionist line + tappable
>    mission cards by act (✓ done, ▶ next, 🔒 locked + why); StoryUI.key_popup "Key acquired" (gold key icon) for the
>    first key and every new car key (main `_reception_desk`).
> 4. Garage: your car and the garage cars stand NOSE OUT (bay_pose a = PI) — D first; car labels show only within 7 m.
> 5. Mission 1 (missions.js `lesson`): green START zone = the whole lane (zoneN -50.5 .. zoneS -63), STOP zone ±2 m
>    (two white lines, red band, red STOP board), smoothAcc 4.0, minKmh 8, hard braking = a tip only (arena lesson 1 same).
>    Only ONE yellow box left in the arena (the practice board's).
> 6. Palace forecourt: the guest-parking stall lines (they read as a zebra) are short ticks now.
> 7. Look: tools/hud-skin.py — all HUD/card blacks are jet (16,17,19 -> 0), outlines are gradients; new card_* textures
>    (cyan/gold/red/amber/green) used by every toast (UI._style_for), story card and objective (StoryUI._box -> UI.card_box).
> 8. Start: project.godot boot splash = icon.png on the logo's own green (0.012, 0.165, 0.098), clear colour the same,
>    adaptive icon background green (icon-bg.png); Intro (intro.gd) takes over with the same logo: grows a little, a gold
>    shine sweeps, the name + slogan fade in, then it fades into the menu once loaded (≥ 2.2 s, tap skips; never in tests
>    or the screenshot harness). Android 12+'s own first flash (light grey + the icon) is the OS's — it needs a Gradle build
>    to recolour; not done.
> Screens: `godot-play.sh day touch 844x390 phone first`.
> **(chat #03) M8 DONE = build g14-a (content patch over base 10) = Act III,
> missions 10–14. Next was M9.**
> **M8 / g14-a, what was built (test `m8` 43 + all old ones):**
> 1. Data `js/missions.js`: act 3 "Trusted Driver", missions m10–m14, `watch` numbers merge / overtake / brake / pullout /
>    lights, record roads `highway` + habit group `lights` (lightsoff, highbeam), distance habit + `cutin`. Mission fields
>    new: `time` (mission start) and leg `time` (Night Drive: sunset, then night at leg 2), `events` {brake: leg, pullout:
>    leg}, `quiet` (no hint cards), `maxMistakes`, leg `label` (GPS card name for road legs). New mistake `cutin` (rules.js).
> 2. `mission_watch.gd` checks: merge (EVERY lane change on highway/freeway judged by the gap behind in the new lane:
>    behind < max(8 m, its speed × 2 s) = mistake cutin; m10 set piece on Makkah Road: slow truck right lane + 2 faster cars
>    coming up in the left lane, only on type "highway" and not when the mission also has overtake), overtake (Desert
>    Highway: slow truck kr 0 at 80; passed on the left + back to the right lane; it leaves out of sight on the way home),
>    brake (lead car put 110 m ahead at 40, brakes with v0 0 when you are within max(24 m, v × 1.8 s); fail = touch),
>    pullout (parked car at the kerb of a TOWN street (city type has the 2.4 m parking strip), `parked` = stays put,
>    pulls out when you reach it in 2.2 s), lights (dusk: lights on > 10 km/h within 4 s, mistake at dusk from the watch,
>    at night from the rules; high-beam seconds on dark highways = result line).
> 3. Mission cars: `Traffic.TCar.vmax` (own steady speed, the limit no longer speeds them up) + `parked`.
> 4. Story: `set_time` callable (main: `time_override` + `_apply_time`), `time_to(t)`, restored by `watch.stop()` (every
>    end path); `_say()` = every card (quiet missions drop hints); "Arrived ✓ … Next: <place>"; no-GPS place legs name
>    the place in the objective and clear the old route; `maxMistakes` result line.
> 5. Map (osm-jeddah.py → map-real.js): road works on Ash Shibsey westbound 480–600 m (cones close the right lane,
>    limit 50). Regenerating reproduces map-real.js byte-for-byte (needs `pip install shapely`).
> 6. Fixes riding along: GPS may go all the way round ANY roundabout (penalty 40) — Makkah Road -> Highway roundabout ->
>    back used to be routed via the 12 km Desert turnaround; traffic cars with nothing ahead no longer see a phantom
>    stop 99 m ahead (all traffic was capped at ~70 km/h, also on the Desert Highway); a wide road (Desert Highway) meeting
>    a ring: its mouth corner counts as road (no "shoulder" while waiting to enter); car lights visible from sunset;
>    the map's GPS button is blocked on EVERY no-GPS leg (was an old "m4_back" phase); autopilot: road works lane
>    (signals), the right-lane return after a left turn signals after the junction's own "off" and stays inner on a
>    short straight-through road.
> 7. Missions: m10 Makkah Road to the Highway roundabout and back; m11 Rawdah Park (works on Ash Shibsey, brake event)
>    -> Kayyal Mosque via Alramli Street (pull-out) -> home; m12 Coffee Bean at dusk -> dark Makkah Road -> home;
>    m13 Desert turnaround (12 km) and back; m14 Kayyal Mosque, Edmark, Albaik, home — no GPS, no hints, ≤ 2 mistakes.
> Screens: `godot-play.sh day touch 844x390 phone act3` (works, truck, dusk, night high beam, reception Act III).
> **Open (tell the owner):** no key earned after Act III (only 3 garage cars exist); U-turn openings (GPS/autopilot) still
> not planned — m13 turns at the Desert turnaround; the long Desert Highway mission takes ~20 min.
> **(chat #02) NEXT CHAT START HERE (7 Dec 2026 evening, chat #02): M7 DONE = build g13-a (content patch over base 10). The owner said
> "go" with his Acts I–II phone notes still to come ("notes are delayed") — those notes ride along with M8. Next = M8 (Act
> III, missions 10–14, night drive) on the owner's go.**
> **M7 / g13-a, what was built (test `m7` 49 + all old ones):**
> 1. Data `js/missions.js`: `record` (road groups, lastN 10, habit `checks` = good-job keys vs fine/mistake keys), `relief`
>    (back 0.5, courtyard exercise per fine key, officer's rule text per fine), `hold` (3 fines in 20 min -> lesson "light"),
>    `keys` (sedan from the start, Colorado after Act I, CLS after Act II).
> 2. `story.gd` M7 block: `live` (main sets it: only story driving is recorded). Rules `fined` -> `S.fines` [{n, key, en,
>    sar (min), at, where, m, rel}] — "the palace paid it"; never deleted. `S.stat` {m by road group, secs, drives, crashes,
>    hits (kerb/wall), hard (smoothed decel > 6 m/s²), chk {habit: [good, bad]}, mist {key: n}}, `S.drives` last 10
>    (`drive_done` from main `_drive_end`). New Rules signal `habit(key)` (every good job, not rate-limited).
>    Key holding: `S.hold` {at, why}; fines before the last lesson never count again (`S.hold_from` = fine count). While
>    held: no briefing / no mission start, reception desk explains, `Palace.held` -> the Grand Gate does NOT open from the
>    inside line (coming home still opens), `Palace.refused` -> side card "The gate stays shut". Cleared by passing the
>    courtyard exercise `hold.lesson` (Arena.result, Story `arena` setter connects `_arena_done`).
>    Relief: `office_list/pick/accept` -> `S.relief` {n, ex}; the arena board menu offers `board_lesson()` FIRST (key
>    lesson, else relief lesson); passing that exercise -> fine.rel = half (rounded), record entry "relief-<key>".
>    Keys: `earned(car)`, `car_ok` (story start switches a not-earned car to the learner car), `fresh_keys` (announced once,
>    at a mission pass and at the reception desk).
> 3. Record screens: `StoryUI.show_book(title, pages, sel)` = wide card with tabs (Overview · Fines · Habits · Missions ·
>    Courtyard), RichTextLabel BBCode tables (`story.record_book()`), opened at the study desk. Habits show % only from 5
>    judged events up; otherwise counts / slips per 100 km (the rules count good habits, not every opportunity).
> 4. Fine Relief Office = its own small room `rooms.gd _office()` (door in the reception's east wall, officer robot with a
>    gold sash behind a desk with the request form, rules board). Room dicts may have `back` + `back_at` (exit into another
>    room). Spots: `officer` (Talk) / `out` (Hall).
> 5. Learner garage: `scripts/garage_view.gd` (GarageView): the other garage cars parked in bays 2, 3 (hero lo models +
>    a small billboard sign "Key earned ✓" / "Key after Act …", solids `garage: true`), KEY BOARD on the garage front at
>    local (46, −28): walk there -> card with Take-the-car buttons (earned keys) + colour swatches (`StoryUI.swatches`,
>    `show_card(..., extra)`). The menu's Garage row is GONE (owner's plan: car choice lives in the learner garage).
> 6. Small fixes riding along: walking objective no longer shows through an open card; cards with 3–4 buttons get a shorter
>    text area (Close never pushed off the screen).
> Screens: `godot-play.sh day touch 844x390 phone m7` (record tabs, office, office list, fine card, garage, key board, took the
> pickup, held gate). Note: the play harness keeps user://career.json between runs (fines pile up in repeated runs).
> **Open (tell the owner):** Free drive (menu row) uses whatever car the garage set; the graduation fund itself is M10 (the
> record already shows "still counting against your fund").
> **(chat #01) NEXT CHAT START HERE (7 Dec 2026, chat #01): M6 DONE = build g12-a (content patch over base 10) = Act II, missions 5–9.
> The plan's owner check ✋ "Acts I–II" is NOW (M3 + M4 + M5 + M6 on the phone). Next = M7 (Fine Relief Office, key holding,
> record screens, car choice in the learner garage) on the owner's go; fixes from his phone notes ride along with M7.**
> **M6 / g12-a, what was built (tests `m6` 49 + all old ones, 536 in CI):**
> 1. Data `js/missions.js`: acts I + II, `watch` numbers, `mall` layout, missions m5–m9. New leg options: `pass: true`
>    (drive-through checkpoint, no stop), `to: "lot"` (mall car park, `park: "bay" | "parallel"`); mission `checks`,
>    `traffic: true` (m7 refuses to start with Traffic off), `slow` (m6), `peds` (m9). New mistakes `blockbox`, `latesignal`.
> 2. `scripts/mission_watch.gd` (MissionWatch, pure logic, `story.watch`): box (stopped in a light junction going straight,
>    no signal, 2.5 s), sig30 (turn signal on ≥ 30 m before each junction turn), gap2 (2-second gap share while following,
>    own lookahead 60 m; 4 s grace after a cut-in, 5 s after pulling away; < 15 s of following = "little traffic", not
>    judged), rush hour (pool × 1.6 and `traffic.prefer` = your route out: new cars appear BEYOND view on it, a bit slower),
>    slowleft (a slow pickup put 45 m ahead in YOUR lane on Medina Road, 35 km/h; flash/horn or left signal 1 s behind him
>    -> he moves right 1.5 s later; gives up after 40 s; passing him on the right = fine `rightpass`; tailgating him =
>    `tailgate`), peds (3 crossing places: shop o120–o119, mosque o59–o27 (3 people), family o120–o27; they step out from
>    YOUR kerb when you are a calm stopping distance away; passing someone on the road within 4 m / touching = fine
>    `pedestrian`). `d.mission_peds` = walkers on the road: traffic cars and the autopilot stop for them.
> 3. `scripts/mall.gd` (Mall, world stage 0 from place mall1, meshes stage 3): Al Basateen Mall car park on edge 27 (west,
>    avenue3), open ground (no fines / kerb walls) via `world.in_open_ground -> mall.in_lot`, 12 nose-in bays (yellow P =
>    bay 7), parallel gap at the planter kerb, 10 parked sedans (PlayerCar, 260 m view range), mall block + sign EN/AR.
>    Solids are "pal" boxes with `draw: false` (world._walls must skip them). Story phase `lot_park`: moves counted within
>    14 m (≤ 3), angle ≤ 6°, inside lines, P to judge; a failed try = "Try again" (drive out, park again); touching anything
>    in the car park fails the mission.
> 4. Story: reception + learner record grouped by act ("Act II · The Learner"), result card adds the watch lines.
>    Main: `_mpeds_update` draws the walkers (pooled capsules). Pilot: `gap_s` (tests use 2.2–2.3 s, drops back when
>    closer), stops for `d.mission_peds`.
> 5. `js/arena.js` light/zebra/pullout y were edited after the last data build (data/arena.json kept the old -66/-84/-100,
>    which the tests and the shipped game use) — source set back to the shipped values.
> **Left out of M6 (tell the owner):** U-turn openings in the "Lanes" mission — the GPS/autopilot never plan a U-turn at a
> median opening; needs Route + Pilot + GPS card work (fits M8 Act III or later). Known test-only limit: the autopilot can't
> always read a packed Makkah Road roundabout in rush hour (m7 test drives home without traffic).

> **NEXT CHAT START HERE (7 Dec 2026, ~16:00): M5 DONE = build g11-c (content patch over base 10). The owner's phone check of
> M3 + M4 (+ M5) is due this evening ("phone check not done, will do in the evening"). Next = M6 (Act II, missions 5–9) —
> the plan's owner check ✋ "Acts I–II" comes after M6. ALWAYS BIG STEPS; fixes from his phone notes ride along with M6.**
> **M5 / g11-c — the courtyard arena (practice, optional):** data `js/arena.js` → `data/arena.json` (export-data.js,
> G.load_all "arena"); logic `scripts/arena.gd` (class Arena, pure, story save `S.arena = {id: {pass, medal, tries, paid}}`,
> money → `S.savings`); drawing `scripts/arena_view.gd` (ArenaView: one static paint mesh, one layout mesh rebuilt on
> `changed`, ground labels, board, traffic light, pedestrian, 3 parked sedans). Open the menu by STOPPING in the yellow box
> just inside the arena gate (local lx 73–83, ly −52…−44; also while a mission briefing was left open) → card: Lessons /
> Challenges / Situations / Courtyard test → list (StoryUI cards with > 4 buttons now use 2 columns). 12 exercises:
> lessons 1 Smooth start (mission-1 lane) · 2 Reversing straight (lane lx 102) · 3 Slalom (lx 116, 5 cones);
> challenges (bronze/silver/gold by ACCURACY only, each colour pays once: 20/30/50) 4 Narrow passage (lx 132, max offset)
> · 5 Three-point turn (painted street lx 124–150, moves, wheels off the kerb lines) · 6 Bay parking (south row) ·
> 7 Angled parking (45°) · 8 Parallel parking (kerb lx 176, two parked cars = solids); situations on the little street
> (lx 156–163, heading south) 9 Traffic light (turns amber as you come, red until you waited) · 10 Pedestrian at a zebra ·
> 11 Car pulling out; 12 Courtyard test = start + slalom + narrow + bay in one run (SAR 100); missions with
> `needs: "arena_test"` (add to missions 8 and 15 in M6/M8) stay locked until it is passed. Layout presets + small random
> change per run (`roll`). Old rough arena markings removed from palace.gd. Fixes riding along: the M3 lesson-lane paint
> (start box, stop line) was invisible (back-face culled) — cull off; story/arena follow a new Drive after a car change.
> Tests `m5` (40, in CI); screenshots `godot-play.sh day touch 844x390 arena`.

> **NEXT CHAT START HERE (7 Dec 2026, ~11:30): M4 DONE = build g11-b (content patch over base 10). The owner said "go on
> without my go" (busy) — M3 + M4 both await his phone check together. Next = M5 (courtyard arena: layouts, lessons,
> medals, test) — the plan's next owner check is after M6 (Acts I–II).**
> **M4 / g11-b:** missions are DATA now — `js/missions.js` → `data/missions.json` (export-data.js, G.load_all "missions"):
> `lesson` numbers + `list` of missions {id, act, n, title, reward, skill, brief, beltFirst?, failMistakes?, legs}. A leg
> goes to `lesson` (arena lane), `place` (map place id; `park: "kerb"` = press bays), `road` {from, to_node, at} or `bay`
> (home, ends the mission); `gps: false` = no GPS on that leg. Pass = no fine + none of failMistakes (+ belt before moving
> for beltFirst — inside the palace there are no fines, the mission checks it). Act I: m1 The Invitation (belt, lesson
> lane, back to bay; SAR 100) · m2 Beyond the Gate (gate, Palace Road, Makkah Road roundabout → Prince Mohammed bin
> Abdulaziz St, fail on `nosigstop`; 120) · m3 A City of Signs (school1 on Hamad Al Haqil St, fail on `overlimit`; 120) ·
> m4 Errand to Al-Habib Press (150). Missions open in order; passed ones can be replayed (no money). `story.gd` rewritten:
> save v2 {key, sel, m: {id: {pass, tries, paid, best}}, savings, log} (M3 saves migrate: lesson pass = m1 pass).
> Reception desk = mission list (one button per open mission → "starts when you sit in your car") + a simple ROBOT
> receptionist behind the counter (owner: "a simple robot for now"). Seated = briefing card (Later / Start). Coming home
> mid-mission stops it (no result, no penalty). Test `m4` (autopilot palace → target → palace SAR 0 for m2–m4: 82 + 171 s,
> 290 + 294 s, 370 + 334 s), CI list + `m4`.

> **NEXT CHAT START HERE (7 Dec 2026, later): M3 DONE = build g11-a (content patch over base 10). Owner's phone check
> "✋ Is it fun?" is next (plan: check after M3). Then M4 (mission system + Act I) on the owner's go — ALWAYS BIG STEPS.**
> **M3 / g11-a, what was built (tests `m3` 26 + all old ones):**
> 1. Main menu: gold button = **BEGIN / CONTINUE · STORY** (`story` action); a **FREE DRIVE · Jeddah ›** row keeps the old drive.
> 2. **Walking** (`walker.gd`): first person, no body, eye 1.65 m over a flat floor (can't fall through), slides along palace
>    solids (boxes / circles) + the parked car (turned box), kept inside Zone A or the room. Touch: floating stick on the left
>    45 %, drag right to look, round ACTION button shows what it does, pause button (`walkpad.gd`); PC: WASD, mouse, E/Space.
> 3. **Rooms** (`rooms.gd`, ~700 tris each, render LAYER 2 + camera cull_mask 2 inside, city hidden): guest room in the
>    guest house (bed, study desk = learner record, windows) and the reception hall (desk = keys + briefings, key board,
>    Fine Relief Office door "opens later"). Doors = fade (`story_ui.gd fade_through`).
> 4. **Story** (`story.gd`, pure logic, career `story`): wake → reception desk gives the KEY → car in **bay 1** (garage
>    apron, nose north) → tap "Get in" at the driver's door → **Lesson 1** in the arena (start box lx 90 / ly −55.5 facing
>    south, cone lane ±3.6 m, stop line ly −96): smooth start (≤ 2.8 m/s²), no hard stop (> 6 m/s²), ≥ 11 km/h, bumper
>    within 0.75 m of the line → **Mission 4 "Errand to Al-Habib Press"** (briefing card → GPS to the press → park in a
>    marked bay ≤ 0.5 m from the kerb, straight, P → 4 s "printing" → GPS OFF (map destinations refused) → back to bay 1 in P
>    → result card; pass = no fine; SAR 150 savings once). Parking in bay 1 in P (after leaving it) = key back, you walk again.
>    Results go to the learner record as drives with mode `lesson1-pass`, `m4-pass` / `m4-retry` (no new Firestore fields).
> 5. **Al-Habib Press** (`press.gd`, world stage 0 + 3): moved to **Mohammed Shalhoub St** (city street off Prince Saud Al
>    Faisal, `tools/osm-jeddah.py`), 2-floor shop, orange band, black sign "AL-HABIB", rooftop sign EN/AR, 4 marked parallel
>    bays (26 m) + blue P sign, red-and-white kerb on the rest of the block. `parking_check()` = gap / angle / legal / red.
>    Autopilot `kerb_park` (metres right over the last 30 m) parks it at the kerb: palace → press 365 s, back 318 s, SAR 0.
> 6. Owner's g10-a notes: zebra on Palace Drive removed; Palace Road name stone = black granite + gold letters; gate: wide
>    stop bars, "STOP · قف" painted, "Stop here · the gate will open" signs, pylon lamps (amber blink → green → amber
>    closing, `Palace.lamp_state`), "Gate opening…" card with bar (top centre, also in free drive); traffic turns smooth
>    (view eases the heading, `traffic_view.gd`); sand = `shaders/sand.gdshader` (two scales + patches + ripples, paler) +
>    dunes and scrub east of x 1960 (`world._desert`, stage 3, multimesh per 600 m cell).
> 7. Objective line: walking = top left, driving = top centre. Story cards sit at the LEFT side (`StoryUI.show_card`).
> **Open for M4+:** briefings for missions 1–3, retries from the desk, medals (M5), receptionist art, mentor avatar.

> **(before) NEXT CHAT START HERE (7 Dec 2026): g10-a phone-checked. Next = M3 (first playable story slice) — the owner says "go" in
> the new chat (discuss briefly first, then build it whole). ALWAYS BIG STEPS: no small fix packs, fixes ride along.**
> **Fold into M3 (owner's g10-a notes, 7 Dec):** (1) remove the zebra crossing near the palace (pal_gate junction);
> (2) Palace Road name stone = BLACK GRANITE with gold letters (now sandstone); (3) gate clearer: wide stop bar + "STOP · قف"
> painted on the road, a small sign "Stop here — the gate will open", pillar lamps blink amber once you stop then green as
> the leaves swing, side card "Gate opening…" with a progress bar; (4) traffic cars turn laggy/steppy (far cars updated less
> often?) — make turns smooth (flashing is fixed); (5) the SAND looks ugly (Palace Road / desert ground): better sand
> surface (texture, small dunes, scrub). HUD: "needs a lot of work" — LEAVE AS IS until the LAST step before v1.0, then
> high-quality mockups first (owner undecided on the direction).
> g10-a Speed test (phone 2400x1080): City 49 · Play 46 · City min-res 47 (pixels not the limit) · 3D only 56 · 2D only 60
> · No fog/sky 57 · Cockpit+mirrors 43 · City+traffic 45 (traffic 3.0 ms) · Highway 49 · CPU 10.5 ms · city load 31.6 s.
> **g10-a, what was done (408 tests pass; new `g10`, updated `m2` / `g8` / `g9` / `v090` / `m1`):**
> 1. Speed: controls picture shown in PATCHES (`controls.gd patch_boxes()`, AtlasTexture regions of `_vp`, ~25 % of the
>    screen instead of a full-screen quad; the layout editor still shows it whole). Sky = vertex-coloured DOME drawn after the
>    city (`atmos.gd`, transparent pass, `disable_fog`, BG_COLOR; the Sky resource stays for fill light / reflections, worked
>    out once). Auto quality: a drop that gains < 3 fps is undone and becomes the floor (`main.gd q_floor`) — no more 450p
>    for nothing. Fog unchanged (same look).
> 2. Palace gate: opens ONLY when you stop at a stop line (outside lx −6 driving in, inside lx +12 driving out), soft
>    two-note chime (made in code), leaves HINGED at the pylons swing in over 4.5 s, monogram split across the two leaves
>    (one mesh per leaf, both faces), closes behind you at 16 m. Gold name (Arabic + English, one Label3D) on the lintel's
>    outside face; stone marker with the name where Palace Road leaves the Makkah Road roundabout (`palace.gd _marker`).
>    Signboard monograms (lintel + inner gate) removed. Autopilot stops at the line (`pilot_cap`).
> 3. Palace Road: no fines (`rules.no_fine_zone`), palm rows outside both pavements, palms in the median, lamps both sides
>    (own multimeshes PalaceRoad*). The owner's "slab + red kerb across the road" was the SW arm's pavement drawn over the
>    ring MOUTH (ring → road end was nobody's carriageway): `Net.on_carriage` now counts every mouth. (A re-route of Palace
>    Road to leave SSE was tried and dropped: with traffic it made a crash at the east arm's entry.) Inside the gate:
>    sandstone pavers + granite border/bands (drive, turning circle); world.gd draws Palace Drive asphalt only up to the gate.
> 4. Roundabouts rebuilt (`world.gd draw_ring`): kerb FILLETS tangent to road edge + ring (≤ 14 m, never past half-way to the
>    next arm), mouth asphalt = exactly the area they bound, one outer kerb + pavement line arm → fillet → ring → next arm,
>    raised splitter noses on median arms / painted splitters on others, give-way line following the ring, green island +
>    paver truck apron (Ri−2.2…Ri). Overlapping mouths of two wide arms on a small ring are one shared mouth
>    (`ring_merged`). The car's kerb wall = that outline grown 4 m (`world.ring_wall`, drive.gd `_in_ring_wall`).
> 5. Mirrors: tap a mirror = hidden (arrow at its spot, no outline), tap the arrow = back; `SET.mirHide` per mirror; hidden =
>    its SubViewport not rendered.
> 6. Driver's eye: Family sedan sits in the Mercedes cabin (cars.js hero `cabinFrom: "cls"`, PlayerCar.cabin, seat on seat);
>    its cockpit eye moved back (hero `eye`) so the bonnet shows; pickup driver's eye lowered (hero `seatEye`). CLS checked OK.
> 7. HUD skin (art only, layout/contents unchanged): `tools/hud-skin.py` → textures/hud/*.png (9-slice): solid slate panels,
>    steel edge, cyan accent (status, GPS, icon buttons, solid toasts), slim bottom strip (50 units) with a raised notch for
>    the GT speedo (solid gauge disc, cyan rev arc), signal + hazard keys as metal keys in the strip (lit = coloured edge).
>    Cockpit camera looks ~1.5° lower so the bonnet stays above the strip.
> **g9-a phone speed test (Real Jeddah):** City 50 (45 ms) · Play 43 (40) · City min 42 · 3D only 53 · 2D only 60 · No fog/sky
> 59 (25) · Cockpit+mirrors 41 · City+traffic 40 (52; traffic 3.2 ms) · Highway 45 · CPU 10.8 ms · menu 2.6 s · city 33.6 s
> (one-off rebuild: g9 changed the cache key). HUD now ~1 ms. Still costly: controls picture is FULL-SCREEN (~3 ms fill) and
> sky/fog (~3 ms). Owner's phone shows "minimum 450p" while still ~40 fps → pixels are not the limit.
> **g10 scope (all agreed with the owner 6 Dec 22:13–22:43):**
> 1. **Speed:** show the controls picture only in patches where controls are (AtlasTexture regions of `_vp` per control
>    group, not one full-screen quad); cheaper sky (e.g. BG colour/gradient, no sky shader pass) + fog — same look; check the
>    dynamic resolution climbs back when fps allows.
> 2. **Palace gate with dignity:** no auto-open on approach. Stop line in front of the Grand Gate; the owner's MONOGRAM goes
>    ON THE GATE LEAVES, split in half (each leaf carries half, it parts as the gate swings); leaves swing open in **4.5 s**
>    with a soft chime, close behind you. Palace name **قصر حسان المامو · QASR HISAN AL-MAMU** in gold letters on the gate
>    lintel + on a stone marker at the Palace Road turn-off. Remove the signboard-style monogram from the inner gate.
> 3. **Palace Road** (Makkah Road roundabout → gate): NO fines (add to `rules.no_fine_zone`), ceremonial decoration: palm rows
>    both sides, lamps, planted median, stone entrance marker. Stays dark asphalt. **Inside the gate:** warm sandstone pavers
>    with a darker granite border (Palace Drive, forecourt) — not black asphalt.
> 4. **Roundabouts — rebuild the geometry, not colours** (owner: "properly connected, drawn with intention; they look out of
>    place, don't connect correctly, ugly"): approaches meet the ring cleanly, kerbs flow into road edges (no gaps/overlaps/
>    slabs), raised central island + truck apron, splitter islands at entries. Also the broken junction at the Palace Road
>    turn-off (owner photo 22:13: a pavement slab and red kerb line across the road). Check every ring from above
>    (`godot-play.sh day nobench WxH spots …`) + keep `mapcheck` at 0.
> 5. **Mirrors on screen like Dr. Driving:** tap a mirror (rear / left / right separately) = hidden; a small ARROW marks the
>    spot (NO outline); tap the arrow = back. Hidden mirror = its SubViewport not rendered. Saved per mirror.
> 6. **Driver's eye:** g8 broke the Family sedan (shows nothing). Give the sedan the Mercedes (CLS) interior/cockpit; then
>    screenshot the driver's eye of EVERY car (`godot-play.sh … drivercam car=<key>`) and fix any that is wrong.
> 7. **HUD skin (art style only — LAYOUT AND CONTENTS STAY EXACTLY AS NOW; owner: "the HUD is perfect"; do NOT take ideas
>    from the ChatGPT mock-ups, they only showed the style):** solid, high-contrast panels with real backgrounds (no
>    see-through half-black boxes), crisp edges, **cyan accent, NO glow / no live effects** (pre-made textures, 9-slice).
>    NEW: a **slim solid dark strip across the bottom** with a **raised centre notch for the speedometer** (arc gauge, gear,
>    number); indicator + hazard keys sit in the strip as **solid metal keys matching the pedals** (lit edge/arrow when on).
>    Bonnet must stay visible above the strip. Wheel and pedals unchanged (owner likes them).
> **Open for the owner:** make saudi-drive PRIVATE (g8+ arrived from the releases repo); mentor lines recording (any time).

> **(before) NEXT CHAT START HERE (6 Dec 2026 ~22:00): g9-a = speed + owner notes (content patch over base 10). Next = M3 first
> playable slice on the owner's go (discuss first). Owner should send a fresh Speed test line from Real Jeddah after g9-a.**
> Owner's "old update rolled back" (6 Dec 20:37) was NOT a rollback: his Map setting had switched to the old Practice district
> (old palace spot, old sign/kerb problems). g9 moves everyone back to Real Jeddah once (`mapv` 2) and takes Map out of
> Settings. **Owner decision: the old map stays, frozen (no fixes, no features) — "the bone for the dog": it returns in M4 as
> an "Old Town" choice inside Free Roam.**
> g8-c phone speed test (Real Jeddah): City 44 (34 ms) · Play 39 (47) · City min 40 (53) · 3D only 56 · 2D only 60 · No fog/sky
> 50 · Cockpit+mirrors 39 (45) · City+traffic 39 (59) · Highway 42 · CPU 12.7 ms · city build 29 s (w0 19.7 s). → 3D alone
> 56 fps, the HUD + controls cost ~8 ms. **g9-a fixes:** (1) controls painted into a cached picture (SubViewport, premultiplied
> blend) only when something visible changes — ~170 draw calls → 2; the wheel is its own picture turned by rotation (steering
> never repaints; `ctlDirect` setting = old direct drawing); (2) mini-map roads drawn ONCE in 300 m cells (world metres) and
> only moved/turned every frame, near cells visible, route redrawn on change (was: every road redrawn 10×/s = the stutter);
> clip shader in canvas space; (3) the full-screen parking-warning layer `prox` hidden unless lit; (4) mirrors staggered
> (rear even frames, sides alternate odd frames: never 2 in one frame); (5) GT readout redraw rpm/100; (6) city cache key =
> md5 of world/net/signs scripts + data files (no build number) → updates that don't touch the city keep the cache (fast
> start). Owner notes: disclaimer pops up AFTER loading, centred by a CenterContainer (was placed a frame late = off-centre);
> Settings: tap = list of choices, marked gold "changed", SAVE (n) button, reload options (map/tex/carDetail) ask "Save and
> reload?", Back with unsaved changes asks Save/Discard; `ask()` box centred at its real height; full map: place labels
> placed without overlap (stars first; street names only where free). Tests `g9` (20), CI 383/383. Diagnosis harness:
> `godot --headless res://tests/prof.tscn` (frame / mini / drive.step timings; headless caps at 144 fps).
> First city build is still ~9 s on PC (roads 3.5 s, junctions 2.8 s in GDScript) — only after updates that change the city.
> **(before) NEXT CHAT START HERE (6 Dec 2026 ~20:15): M2 DONE = build g8-c (g8-a + loading note + owner's patience lines in the disclaimer, DISC_V 2; content patch over base 10, first patch from the
> releases repo).** Next = **M3 first playable slice** on the owner's go (discuss first). Remind the owner: once g8-a has
> arrived on his phone, make saudi-drive PRIVATE; record the 40 mentor lines any time.
> **g8-a / M2 Zone A rough build** — `scripts/palace.gd` (class Palace, made by world.gd stage 0 from map `reserved`
> kind "palace"; meshes in stage 3, not in the city cache) + `scripts/palace.gdshader` (style in vertex alpha: 1 stone,
> 0.8 arched windows, 0.6 gold, 0.4 water, 0.2 bronze lattice gate, 0.1 door). Owner agreed layout = FORECOURT (not the
> doc's scattered positions): palm avenue + lamps along Palace Drive, Grand Gate (lx 0, 14 m, pylons with gold domes,
> lintel with the owner's monogram textures/palace/monogram.png both faces, sliding bronze leaves: open within 40 m,
> close past 55 m, `Palace.update_gate` from Drive.step); north: reception (25–55, 14–32, portico + small gold dome),
> guest parking (10 bays, 76–106), guest house (72–112, 22–38), garden (120–190, 16–130: hedge, cross paths, pavilion,
> people's gap at lx 155 with a bollard); south: learner garage (22–58, −14..−28, 6 bay doors face SOUTH to the apron),
> service lane (62–70) → apron (20–84, −28..−42) → arena gate (lx 72–82), courtyard arena 120 × 97 m (72–192,
> −42..−139, railing, hedge + palm line at −38 hides it), viewing terrace (120–160, −28..−35, pergola); plaza + turning
> circle (r 14, fountain r 5) at lx 178; inner wall lx 200 (6 m, closed bronze gate, monogram); behind it cheap
> scenery: main block, gold dome (r 17), two towers. Local coords: lx east of the front wall, ly north of the drive
> centre; `Palace.areas` has world rects for M3/M5/M7. Solids: world.solids with "pal": true (box vs car box, round ones
> have "r"), gate solid "off" while open; drive.gd `_solids()` now runs everywhere (open ground too). Budget: ~4.2k tris
> + 120 palms, 9 meshes + 12 multimeshes. Tests `m2` (20). Screens: `godot-play.sh day touch 844x390 palace`.
> **Owner notes fixed in g8-a/b (tests `g8`):** (4) slow start (city built once per update, cached after) → note under DRIVE while building; (1) main-menu SETTINGS opened under the menu → `pause.move_to_front()`;
> (2) Family sedan (Camry) driver's eye looked through body panels (model has no cabin) → cars.js hero `cabin: false`:
> driver's eye shows only the bonnet, wheels hidden; (3) limit drops: grace after a lower limit starts = 2.5 s + braking
> at 2 m/s² while you slow (speeding up = no grace). Screens: `drivercam car=sedan`, `menuset`.
> **Owner wish for lessons (6 Dec 20:07):** "slow car holding up the left lane: stay behind, keep the gap, one short
> flash / left indicator, never overtake on the right" → a lesson in an Act II multi-lane mission (+ mentor tip) AND a
> theory-test question (M6 / M9). Added to the planning doc.
> **(before) NEXT CHAT START HERE (6 Dec 2026 19:35):** M1 + g7-b DONE and live (g7-b = first content patch from the releases repo).
> Next step = **M2 Zone A rough build** on the owner's go (discuss first). Open items for the owner: make saudi-drive PRIVATE
> once g7-b has arrived on his phone (remind him); record the 40 mentor lines (doc linked below, any time).
> **Owner decision (6 Dec 19:33) — FREE ROAM mode, built in M4 (with missions 1–4):** a main-menu mode "Free Roam" = the open
> city, NO fines / mistake cards (crashes still stop), NO benefits at all (no money, medals, record or licence credit; drives
> show on the admin page only as km/time marked "Free Roam"). Locked until **Act I (missions 1–4) is passed** (~1 h; owner:
> "can't force them to wait too much, gotta keep them connected"); menu shows it from the first start with "Unlocks after
> Act I · N missions left"; in Free Roam the map marks where the next mission starts (gentle invitation). The admin
> "Fines off" switch (g7-b) stays as the owner's override and also unlocks Free Roam early for that player.
> Add this to the planning doc (claude.ai/artifact/YXr2aXc1kBUSPZEWCdMnJk) roadmap row M4 when M4 is planned.
> **g7-b (content patch over base 10, 6 Dec evening): "Fines off" per player** — owner's request (a nephew doesn't know the rules
> yet and got bored). Admin page button Fines off / Fines on → `players/{uid}.relaxed`; the phone reads it at each check-in
> (start, menu, resume) → `rules.relaxed`: no fines, no mistakes; drives still recorded (mode "relaxed"). No rules change needed.
> **STATUS 6 Dec 2026 19:20 — M1 DONE + phone-checked by the owner (rules published, Pages on, admin page used, password
> unlocked, drive recorded, "no new bug yet"). NEXT: M2 (Zone A rough build) on the owner's go. Its push is the first content
> patch from the releases repo → once it arrives on the phone, the owner makes saudi-drive PRIVATE.**
> **STATUS 6 Dec 2026 (night) — M1 "Access + admin" built (build g7-a, base 10 = one new APK).**
> - Game: `scripts/cloud.gd` (Firebase REST, no plugin): anonymous sign-in, Phone ID (6 chars) → owner's password per phone
>   (`invites/{sha256}`) → `players/{uid}`; password screen `ui.show_access` (gate only in the phone app: `main.gate_on()`);
>   every drive → diary `user://journal.json` → `players/{uid}/drives/{id}` (create-only = double upload counts once; caps
>   in rules); owner's switch-off checked at each online start; old saved fines cleared once ("A fresh start").
> - Rules `firebase/firestore.rules` (owner email in `admin()`; the OWNER pastes them in the console — Claude has no key),
>   tests: `firebase/test/rules.test.mjs` (45), `admin.test.mjs` (page end to end, Chrome), Godot `cloud` (emulator,
>   local only) + `m1` (CI). See `firebase/README.md`. 336 Godot tests.
> - Admin page `admin/index.html` → CI copies it to the releases repo → https://hisanbr.github.io/minhajur-rukhsah-releases/admin/
>   (owner: Pages on that repo + `hisanbr.github.io` in Firebase authorized domains). Passwords, waiting phones, players
>   with record (drives, km, h, fines, mistakes, crashes, last drives), switch off/on, delete.
> - CI publishes the APK (`app` release: MinhajurRukhsah.apk) and content patches/manifest to **Hisanbr/minhajur-rukhsah-releases**
>   with secret RELEASES_TOKEN; updater URL changed there; a bridge manifest in this repo's `content` release tells old apps
>   to install the new APK. **Make this repo private only after the new APK is installed and a patch arrived from the new repo.**
> - Mentor lines (40, EN, file names): https://claude.ai/artifact/Jn8NZvwJj5fpqXP7RN3fny
> **(earlier) STATUS 6 Dec 2026 (evening) — M1 "Access + admin" (≈1.5 steps). Owner gave the go.**
> Planning doc (claude.ai/artifact/YXr2aXc1kBUSPZEWCdMnJk) is current: B–H answered, decisions, roadmap. Phone check of
> g6-b not done yet and NOT needed before M1 (fix whatever it finds in a later step).
> Owner decisions (6 Dec evening):
> - Server YES (owner wants supervision, accepts a little hassle): **Google Firebase, free Spark plan** — Firestore +
>   Firebase Auth (Anonymous for players, Google sign-in for the owner's admin page). Spark = NO Cloud Functions, so all
>   checks live in Firestore security rules (write them carefully; tests for them). Owner makes the project himself
>   (instructions given in chat 6 Dec) and brings to the new chat: the web `firebaseConfig` (apiKey, authDomain, projectId,
>   storageBucket, messagingSenderId, appId) — not secret, goes in the app; protection = rules.
> - Access: password per phone. Game shows a short phone ID on first start → owner enters ID + name in the admin page →
>   page makes a password valid only for that phone (invites/{hash} doc, claimed once by that phone's uid). Entered once.
>   Admin page (owner only, Google sign-in, owner uid hard-wired in rules): make passwords, see each player's record/money,
>   approve licences, switch a player off. Build it as a private Claude artifact page or a page in the downloads repo.
> - Records + money sync to Firestore (offline journal on the phone, uploads when online; caps in rules).
> - Repo: source becomes PRIVATE; a new PUBLIC repo **Hisanbr/minhajur-rukhsah-releases** (owner creates it, empty) holds
>   only the APK + content patches + manifest.json. Workflow publishes there with secret **RELEASES_TOKEN** (owner makes a
>   fine-grained PAT: only that repo, Contents read+write, and adds it as an Actions secret in saudi-drive). The app's
>   updater URL changes to the new repo → this needs the one new APK (owner approved). Flip saudi-drive to private ONLY
>   after the new APK is installed and a patch has arrived from the new repo. Web version (GitHub Pages) goes offline —
>   approved; owner plans to revive a much lighter web version later (in the doc's "Later").
> - Mentor voice: English first (Arabic later); text only until clips exist. Write the ~40 English lines as a doc with
>   file names (one file per line). Mentor avatar of the owner: ChatGPT art (prompt given in chat).
> - Fund SAR 30,000 max / 6,000 min. Rukhsah gets gentle spending (garage wish list, palace café, start ~SAR 300 short).
>   Fine Relief easier: one 2-min lesson = half of that fine back, no limit on fines, each fine relieved once.
> - Google Play later: closed test for the nephews after v1.0 ($25 once; 12 testers × 14 days for a new personal
>   account). Selling needs the non-commercial art/sounds replaced first.
> **STATUS 6 Dec 2026 (afternoon) — g6-b is on main (content patch over base 9). (g6-b notes)**
> - Extended game name chosen by the owner: **Minhajur Rihlah** (منهاج الرحلة). Planning doc rewritten: every section =
>   Minhajur Rukhsah only; extended-game items in one last section "Later: Minhajur Rihlah". Open questions A–H still to answer.
> - Owner agreed: car choice moves to the palace learner garage (v1.0; menu Garage row goes then), colour to the painting
>   area (after v1.0; until then a simple colour picker stays). Steering (450°) is fine; more steering options after 1.0.
> - g6-b = owner's g6-a notes: (1) flashing traffic: instance uniforms dropped entirely (phone GL driver lost / mixed them —
>   wheels + bodies used 5 slots per car); each traffic car has its own body + lamp ShaderMaterial (CarFX.car_body/car_lamp),
>   set only on change. (2) first-start disclaimer EN/AR (ui.gd DISC, DISC_V; tick to continue; About in menu + options).
>   (3) crashes: both cars stop dead (no bounce/slide/spin), traffic car waits with hazards while you are within ~6 m, drives
>   on 2 s after you back out. (4) pavements: every roundabout has an outer kerb (+ pavement band where a town street meets
>   it, Ro+0.25..Ro+3.7, matches the Ro+4 wall); junction sides without a rounded corner (T straight side, skew, tight corner)
>   get straight kerb + pavement (world.gd _side_pts/_side_walk, outline-matched, never inside the junction asphalt) with
>   kerb physics (corner_depth `sides`). (5) creep 7 km/h kept (owner read it as mph). (6) new shift-by-wire selector
>   (controls.gd gear_cells/_draw_shifter: round P button + R·N·D track with sliding knob). Plus the new professional menu
>   (Arabic name in gold, MINHAJUR RUKHSAH, slogan, gold DRIVE button, Garage / Time rows, Settings + About corner, slide-in,
>   button press give, fade to play) and one theme for all screens; options can open from the menu (state "menu-opts").
>   Screenshot modes: `godot-play.sh day nobench 640x640 nocache nodes rings|junctions` (aerial audit), `... disclaimer`.
>   323 tests (+g6b). Phone check wanted: traffic flashing gone? menu/disclaimer look; new selector; crash feel.
> **STATUS 6 Dec 2026 14:40 — (earlier) (owner's new direction, overrides the "slim v1.0" plan below):**
> - The game is now **Minhajur Rukhsah** (منهاج الرخصة; slogan "The licence is the beginning, the road is a story.").
> - **v1.0 = the complete Minhajur Rukhsah**: everything in the planning doc that belongs to the original game (Zone A,
>   walking, reception, learner garage + keys, courtyard arena, 16 missions, learner record, Fine Relief Office, licence
>   application + owner review, graduation fund, server/accounts) ships IN v1.0, with as much accuracy and grace as possible.
>   Anything new after that = after 1.0. So the "slim v1.0 then MINHAJ" order is gone: steps M1–M11 of the doc are the road
>   to v1.0 (g6-a was its first step). Build labels stay gN-x until v1.0.
> - The **extended game is far away** (not happening any time soon). The owner found the planning doc confusing because it
>   mixed extended-game plans into current ones. First task of the next chat: (1) owner picks the extended game's name
>   (Claude suggested names on 6 Dec — ask which one he chose); (2) rewrite the planning doc so every section is about
>   Minhajur Rukhsah only, plain words, and all extended-game items sit in ONE short final section "Later: <name>"
>   (transfer token, jobs, buying cars, impound, Zones B/C, multiplayer, other cities); rename "MINHAJ" in the doc to the
>   right names; then answer the open questions A–H with the owner; then start M1 on his go.
> - The owner does not know game development: explain each point in plain words, one idea per line.
> **(before that) g6-a (v0.95, slim) is on main = content patch over base 9 (no APK download).**
> ✋ Owner phone check of g6-a: (1) the 7 road spots from his photos (Al Angham / Abdullah Ibn Galawi / Thabet / Nahdat Al Umma /
> Nahdat Al Khalij / Rawdat Al Khalij / Ali Al Harithi crossings, Al Nahdah Alhadeethah, Sari Rd, Prince Sultan turnaround);
> (2) steering 450° + soft centre (too slow now? Steering lock option has 270/360/450/540); (3) palace road start near town;
> (4) GPS 2-line card; (5) traffic still blinking? (6) new menu art. Then v1.0 = full test run + owner plays + says go.
> **MINHAJ (owner, chat 5–6 Dec 2026): new product direction — handover file from ChatGPT (owner's latest thoughts, wins over
> older plans where better).** Decisions in this chat: v1.0 first (slim: no menu redesign beyond a tidy, no garage redesign, no
> palace buildings — MINHAJ replaces them), then MINHAJ. Agreed so far: campaign 4–5 h (~16 missions, 4 acts 4/5/5/2) not 8–12 h;
> fines at real SAR amounts are a lesson: the palace pays them at once, the total comes off the graduation fund (down to its
> floor), Fine Relief Office (NOT "forgiveness": owner finds it too godly/arrogant) wins part back via corrective lessons, the
> record keeps every offence; original game: no impound — too many fines in a short window = reception holds the city key
> until a short courtyard lesson is passed (impound with fees = extended game); improvement is NOT a scored weight (its 15 %
> goes to recent behaviour = 40 %), the admin adds a merit bonus by hand; online allowed (offline play + sync; small server
> holds money + record; licence, fund, transfer online only; also gives nephews-only accounts); B/C glimpses = cheap walls,
> gate, tree line, rooftop silhouettes, backdrop cards; walking = first-person, no body, interiors = small separate rooms
> loaded at the door; missions are the core (old "Training" = courtyard practice); cars: keys earned by skill in the original,
> bought in the extended game; taxi / delivery / hitchhikers → extended game. **MINHAJ planning document written 6 Dec
> (Claude Doc, owner to review): https://claude.ai/artifact/YXr2aXc1kBUSPZEWCdMnJk** — decision list (8 open: A–H), what
> carries over, architecture (shared core, 2 apps, free-tier server, one-time transfer token), Zone A masterplan (front 200 m
> of the 585 × 280 plot), 16-mission matrix + courtyard arena, records / Fine Relief Office / licence / fund with a real-SAR
> price book and 3 simulated learners, roadmap M0–M11 (~13–14 steps, vertical slice = M3). No MINHAJ code before v1.0 passes.
> **g6-a (v0.95 slim) DONE 6 Dec:** (A) roads from the owner's photos — `tools/osm-jeddah.py` Graph.node_crossings(): 7 street
> crossings had no junction (merged/joined pieces) → each one's pavement + kerb lay across the other's lanes (= invisible walls,
> "pavement in the road", "GPS says go but a kerb blocks"); now every crossing is a junction. No bend within 55 m of a roundabout
> (a turnaround's 25 m set-back left the bend at the road start: pavement folded onto the lanes). world.gd: pavements / kerbs /
> corner + ring-mouth pavements are only drawn where clear of every road's lanes (`Net.on_carriage`), drive.gd: a kerb never stops
> you on another road's lanes (same test). New test `mapcheck`: no pavement triangle on any lane + every lane driven both ways
> (straight on through each junction) hits no kerb/wall — both 0 now (were 45 / 6 spots). (B) traffic paint set every frame
> (owner: whole car blinks + changes colour = dropped instance uniform). (C) steering: phone wheel 450° to full lock (was 270°),
> soft centre v·0.6 + v³·0.4 (tuning `steer.*`), option list 270/360/450/540. (D) GPS card: top line "120 m · Turn right",
> second line = street (hidden when unnamed). (E) palace moved to the city's edge: Palace Road leaves the Makkah Road roundabout
> (east end of Tahlia) south, gate 320 m down, plot 585 × 280 reserved east of it (Zone A first, MINHAJ); practice ground stays at
> the Highway roundabout with its own access road; start 150 m from town. (F) menu: approved art (textures/ui/menu-bg.jpg) with
> the column on its dark side, gold-edged main button, OSM credit; "–" no longer shows on the menu; app icon = approved icon
> (needs the next APK; adaptive foreground icon-fg.png). Graphics pass left for content packs after v1.0 (owner: clean, solid look
> now). 304 tests (+mapcheck, v095). Screenshot mode `godot-play.sh day nobench WxH spots x y x y …` = aerial views of map spots.
> **(earlier) STATUS 5 Dec 2026 23:15: g5-b phone-checked ("feels good to drive", likes the no-download update).
> Owner has NEW IDEAS + MAJOR PLANS to tell in the new chat — listen and discuss first, start only on their go.**
> g5-b speed test: City 44 (slowest 30 ms) · Play 40 (45) · City min 40 (51) · 3D only 55 · 2D only 59 · No fog/sky 50 · Cockpit+mirrors
> 39 (49) · City+traffic 39 (38; traffic 2.3 ms; was 33) · Highway 38 (43) · CPU 11.3 ms · 2400x1080 vsync.
> g5-b notes still open (fold into the next planned step, no session just for these): (1) SOME traffic cars still flash — ask what
> it looks like (whole car blinking / colour change / shimmering patches far away); next suspects: instance-uniform reset when the
> view hides/shows (set paint every frame), visibility_range fade, cull_back on car_body. (2) GPS card looks sloppy: turn + street
> name crammed on one line with empty space above → proper 2-line layout (big turn + distance on top, street name under) — belongs
> to the v0.95 HUD redesign. (3) Qasr al-Hisan too far from the city (took a while to reach; it will be a major part of the game) →
> move it closer (tools/osm-jeddah.py palace block + Palace Road), keep it future-proof for the intercity roads. (4) map vs gameplay:
> GPS route says go but a pavement/kerb blocks (photo never arrived — ask for it again); some roads still don't connect right.
> Roundabouts: ours are all Ro 17 m (34 m across, net.gd RING) — real Jeddah city roundabouts are bigger (~40–80 m, big ones 100 m+);
> owner: change only if it is not a major effort (per-ring size from OSM = medium effort: geometry + corners + traffic paths).
> (5) steering too quick even at low speed, micro adjustments hard (reverse camera fine): touch wheel reaches full lock at 270°
> (controls.gd) — real cars ~450–540° each way; plan: more turns to lock + a softer centre curve, maybe speed-scaled. (6) no other bugs.
> **(earlier) STATUS 5 Dec 2026 20:45: g5-b is on main (sound pack branch merged in).**
> g5-b = owner's 12 g5-a phone notes + follow-ups (chat 5 Dec 19:44–20:15), plus the v095-sound pack (real recordings, never heard on the
> phone yet — ask about them in the check). (1) spawn on Palace Road FACING the roundabout/city (`SPAWN dir -1`); practice loop + access
> roads `practice: true` → no fines/mistakes (rules.no_fine_zone), no traffic (traffic.gd `closed` = private + practice + roads that only lead there, i.e. Palace Road: traffic got stuck at the
> gate junction). Pilot: wider look-ahead cone near junctions (a car turning in close ahead). t_traffic measures the pool in town
> (Al Kayyal St); with-traffic autopilot routes allow 1100 s. (2) traffic one colour
> (tuning traffic.colors = white only) + camera near planes raised (chase 0.3→0.8, cockpit 0.05→0.2: far depth precision; the
> "flashing" traffic was most likely z-fighting of the double-sided traffic models on the phone's depth buffer — if it still flashes,
> next suspects: instance-uniform reset on visibility change, then cull_back on car_body). (3) **GT speed readout** (`SET.dash` "gt",
> default, everyone moved once via `dashv`): small disc, big number (red over the limit), thin rev ring, gear letter, lamps on the
> wings — shown in EVERY view (chase too); old Round/Twin/Bar stay as cockpit options; bonnet fully visible. Chase distance setting
> `SET.chase` (0.7/0.85/1.0/1.15, default 0.85). No camera swing in reverse; **reverse camera** (main `_setup_rearcam`/`_rearcam_update`,
> ui `set_rearcam`): SubViewport on the boot lid, mirrored picture with red/yellow/green guide lines + "R · km/h" in the readout's
> place while in R, every 2nd frame on phones. (4) red edge off (`fines.pulseOn false`) until the economy; Pause → Drive "Clear my
> saved fines" (ask first). (5) End drive ends the drive (car stopped, engine off, Drive again / Main menu) and the summary shows
> this drive + "unpaid fines from earlier drives" + total. (6) kerbs stop you only on the way OUT (drive._kerbs / _corner_kerb remember
> the last side distance; a new nearest road with you > 1.5 m out = you were already out) + town-edge sand drags 0.35× (`view.sandTown`;
> desert sand at part throttle stopped the car = felt like a wall). (7) body lean ~½ (`view.leanRoll/leanPitch/leanMax/camRoll`).
> (10) ENGINE START/STOP round push button left of P R N D (needs the brake, as before). (11) solid GPS card + solid slim fines strip
> (fines + mistakes only, ONE figure = lowest amount, "36,250" style); speed-limit sign moved into the GPS card (turn arrow only while
> routing); mini-map "–" button → compass (tap it = map back; View → Mini-map). (12) swipe look stays where you leave it (±3.1 rad),
> re-centres when you touch the wheel/steer buttons or press a pedal. Mirrors checked: fine. Test `g5b` (17 checks); screenshots
> g5b-* (godot-play.sh … g5b). Later (owner agreed): mirror/camera realism pass with parking practice + tests (real mirror
> positions/FOV per car, adjustable mirrors, guide lines that bend with the steering). v0.95 redesign canvas still waiting for OK.
> **(earlier) STATUS 5 Dec 2026 16:44.** g5-a (v0.90) is on the phone-check list (owner on the move). Owner approved this
> split (an exception to "no parts"): **while he hasn't checked yet, do only work that doesn't depend on the check, on a BRANCH
> `v095-sound` (NOT main: a push to main makes a content patch and the in-game updater would offer it mid-test).** In the new chat:
> give a short status, wait for "go", then do (A) **sound pack**: real CC0 recordings per car — engine start, idle, low/high rev
> loops, shut-off — plus indicator tick, belt / gear / door clicks, the 4 horns (licences listed in the v0.85 notes; owner attaches
> any file only reachable behind a login, in ONE list); wire them per car (cars.js sound), tests; (B) **note 20 redesign PLAN only**
> (HUD, buttons, cards, dash: layout spec + mock-up pictures for the owner to approve; lighter to draw). After the owner's phone
> check (his notes + speed test line): fix what he reports, speed work from the line, build the redesign, then merge `v095-sound`
> into main as one update.
> **DONE 5 Dec 17:25 on branch `v095-sound` (not merged): (A) sound pack + (B) redesign plan.** (A) tools/sound-pack.py
> downloads Freesound HQ previews (no login, cdn.freesound.org works from the session) and cuts: per-car engine loops
> (pitch-flattened, whole engine cycles, seamless; Camry 6 loops 749–6909 rpm from a Toyota idle + a 4-cyl dyno pull; Colorado
> 2 loops 624 + 2512 rpm diesel), start recordings (crank time = cars.js sound.crank: CLS 0.7, Camry 0.9, Colorado 1.7 s), shut-off
> (Camry, Colorado; CLS runs down), held horns with looping sustain (CLS = S63 AMG horn, Camry = Skoda horn, Colorado = '36 Chevy
> truck horn, CC BY), traffic horns, recorded tick/tock, stalk, belt on/off, gear, door, key. engine_audio.gd: sound.loops crossfade,
> start/stop, horn fade on release; main.gd: gear / belt / stalk / door sounds. Test t_v095sound (30 checks), all 275 pass.
> tools/sound-preview.py renders an mp3 to listen to. Colorado has no recorded high-rpm loop (2512 rpm loop pitched up to 4300):
> if it sounds thin up high, add a 3rd loop. (B) Design canvas "Rukhsa v0.95 screen redesign"
> (claude.ai/artifact/WTfNh43CgEh4ownRDxhpn6): cockpit, chase, cards, spec — waiting for the owner's OK.
> **Owner rule (4 Dec 2026, 21:36): never sit idle waiting for an approval.** Before starting a step, list and request every
> outside access it needs (web pages to check, Drive files, downloads) in one go at the start; if something still blocks, park it
> and carry on with the parts that don't depend on it, then come back. The owner is often busy and can't watch the session.
> **Owner rule (4 Dec 2026): do NOT split steps into parts.** Each "Continue Rukhsa" = do the WHOLE next step in one go (the owner
> watches his own usage windows and decides when to start). Push + log here when the step is done. Owner checks on the phone only at ✋.
> | Step | Content | Status |
> |---|---|---|
> | **v0.70 Roads + Cockpit** | **part 1** curved road engine (bends, junctions at any angle) · **part 2** cockpit + HUD redesign (spec below), fixes #1 sign cards (en/ar) + #6 one speeding fine per street, **fps switch** in the speed test (vsync on/off, 60 cap) | **PASSED = v0.70** (g3-a roads, g3-b cockpit/HUD + fixes; owner's phone check 4 Dec: layout + camera/belt icons good) |
> | **v0.75 Your car + cards** (owner, 4 Dec, after the g3-b phone check: layout + camera/belt icons good) | (1) **fine/mistake/sign cards in ONE language** — setting Card language English (default) / Arabic (View tab), clean fixed layout: sign icon + title on one line, **no SAR amount on the card** (the fines block already shows the total); **sign cards (e.g. "Motorway begins") = a small pill** (small icon + one short line), not a big board with small text. (2) **flexible cockpit dash** — Dash style setting: Round (now) / Twin gauges / Digital bar / Hidden, + size and position in the layout editor ("no single setup will make me happy"). (6) **speed test finds the 34 fps wall**: owner's g3-b line = City 34 · vsync off 60 34 · adaptive 34 · lowest 34 · roads only 35 · highway 35 · CPU 12.2 ms · GPU not reported · 60 Hz · menu 2.6 s · city 10.6 s → vsync is NOT the cause and the scene size doesn't matter; ~17 ms per frame is spent outside the measured CPU work (likely GPU fixed cost). Add phases "3D off (HUD only)", "HUD off (3D only)", "3D at 50 % scale" and "no shadows/fog/sky" so one line pinpoints it for v0.90. (3) **each car its own bonnet** in cockpit view (from its own model: shape + paint), not the shared generic one. (4) **each car its own engine sound** (CLS V8 stays; Camry 4-cyl, Colorado diesel, Kenney cars by type; CC0 recordings — search GitHub first, ask the owner for one download only if needed). (5) **new pedal + steering-wheel art** (leather rim, stitching, spokes + hub; metal/rubber pedal pads with ridges) — touch zones and feel unchanged. One go, no parts. | **DONE g3-c** (phone check with g4-a, 5 Dec) |
> | **v0.80 Real Jeddah** | real district from OpenStreetMap (Al-Rawdah) + Makkah Road + desert highway link; dual carriageways merged into avenues, Saudi defaults; places incl. Al-Habib Press + palace plot 280 × 585 m; autopilot every route SAR 0; Real Jeddah = default map | **DONE g3-e** (4 Dec, 184/184 tests; phone check together with v0.85) |
> | **v0.85 Traffic** | traffic on the real map (lanes, lights, STOP, give way, roundabouts, crossings, bumps, works, signals, honks, gridlock breakers, lane changes to pass a parked car / for turns), freeway behaviour (overtake left, keep right, polite/normal/stubborn), crashes P11, rules R3 giveway + ringway, R12 high beam, R13 rightpass/tailgate/keepright; car look fix (satin paint shader, per-pixel cars, normals rebuilt); garage 3 hero cars + 2 locked silhouettes; traffic = the hero cars | **DONE g4-a** (4 Dec) — ✋ phone check (v0.75 + v0.80 + v0.85) |
> | **v0.90 Engine** | phone speed (pixels: 3D at half scale = 60 fps on g4-a), loading < 5 s (city + sign cache), auto-updater (content patches), fines saved, owner notes 12–19 (g4-a phone check), palace + practice ground moved to the Highway roundabout | **DONE g5-a** (5 Dec, 245 tests) — ✋ phone check + speed test line |
> | **v0.95 Look + Sound** | **owner note 20: whole screen redesign (cleaner, pro HUD/controls, lighter to draw)**; real engine sounds per car (start, idle, revs, shut-off), indicator tick, belt/gear/door clicks, real horns (CC0, Claude finds them; owner downloads once only if needed); graphics pass (lighting, paint, traffic cars, city depth/haze, night), main menu (calm dark green, big clean buttons, slow drive-by behind), garage (lit reflective floor, car list + swatches, instant switch), pause menu in the HUD style, app name/icon, credits | — |
> | **v1.0 Rukhsa** | full test run, owner plays + says go, Godot app replaces the old app | — |
> **Owner direction (4 Dec 2026) — main menu + guardrails.** v0.95 main menu = 4 buttons on the dark side of the new menu art: **Career** (continue/new; the open world: jobs, money, palace, licence all live inside it) · **Training** (missions + practice drives, no money/consequences, practice licence test + theory questions) · **Settings** · **Credits**. Garage + colour choice leave the menu (→ palace garage, v1.1). Real licence test = a driving school building inside Career (one Jeddah school, route varied each time; other cities' schools come with the intercity highways). Until economy (v1.4) Career = today's free drive.
**Guardrails (Claude enforces, owner asked):** (1) purpose test — every feature must train Saudi driving habits or give driving a reason; no GTA-style sandbox, no crime, no chores. (2) phone budget — steady 30+ fps (aim 60) on the owner's phone, APK ≤ ~100 MB, load < 5 s; a feature that breaks the budget waits or gets cut down. (3) v1.0 first — new ideas go to the IDEAS list below, not into the current step.
**IDEAS parking list (not scheduled; Claude sorts them into versions after v1.0):** car wash + paint shop + persistent dirt (palace garage) · several licence-test sites/cities · rear estate: camels, horses, shooting range · ranch by the highway (if the city plot is too small) · nephews' lobby/multiplayer · hero cars · airport.
After v1.0 (owner picks order): v1.1 Home (palace, Grand Mamu Gate, garage building, Diwan, forgiveness box; **owner 4 Dec: car wash + paint shop inside the palace garage** — car colour choice then moves there and the garage likely leaves the main menu; **persistent dirt/wear** on cars that the wash removes. NOT before v1.0) · v1.2 Jobs (food, taxi, hitchhikers) · v1.3 Missions (job board, open-world missions, practice ground) · v1.4 Progression (rating, money, buying cars, impound, Mamu's accounts) · v1.5 Licence test + points · v1.6 Family only (nephews-only + private repo) · v1.7 Together (multiplayer). Later: hero interiors, press/palace art, more hero cars, parking lot, desert 4x4, airport, intercity highways.
>
> **v0.80 DONE (4 Dec 2026, build g3-e): Real Jeddah is the default map.** Generator `tools/osm-jeddah.py` (shapely; OSM extract
> cached in tools/osm/rawdah.json.gz, `--fetch` re-downloads) → js/map-real.js → data/map-real.json: Al-Rawdah between Prince Sultan
> Rd, Sari Rd, King Fahd Rd and Tahlia; dual carriageways merged (now also residential ones: Qasem Zaynal, Yanbu, Al-Mutairi, Al Maahad
> as Senaei — they were left as loose one-way pieces), roundabouts → ring nodes, Saudi defaults, Makkah Road + Desert Highway,
> practice loop. **One-ways (ChatGPT review #1):** OSM has almost no real one-way streets in Al-Rawdah — the "1 of 236" was a
> carriageway leftover; leftovers (`leftover` flag) become two-way, never-paired one-ways stay, a long one-way dead end becomes
> two-way instead of being dropped → the map now has 0 one-way streets (honest result; one-way practice comes with other districts).
> **Arabic names:** OSM name:ar → same street's other pieces → `tools/osm/ar-names.json` (Claude's transliterations of
> English-only names; ChatGPT's CSV (task 7) may replace them; key = English OSM name) → Arabic-only names are their own Arabic
> name; typos fixed in `fix_ar` (شارح → شارع, الجاسد → الجاسر). Only the 19 unnamed lanes have no name. **Places:** mixed
> English+Arabic names split, Arabic-only brands named (`brands_en`: Pizza Hut), offices never listed as a mall (IKEA office →
> Al Basateen Mall), a place must be ≤ 60 m from its street, every place has `ar` (table or kind fallback), route.gd keeps a
> place 15 m clear of zebras/bumps (game coordinates: generator `at` values are node-to-node metres, the game's road length
> starts after the junction set-back — keep that in mind for any generator position). **Palace plot:** the full 280 × 585 m
> estate (axis-aligned `map.reserved`, depth away from the street); it fits inside Al-Rawdah in the empty north-west block on
> Al Kayyal Street (x −1527, y 1180); Palace Drive 175 m; the spawn is outside its gate. **Godot:** default `SET.map = "real"`,
> old saves move once (`mapv`), Map option lists Real Jeddah first; route.gd compares edges by reference (`is_same` — a deep
> `==` on two networks' edges recursed endlessly and printed GBs of errors); pilot fixes: a left turn followed by another left
> turn kept the inner lane (it jumped to the right lane and ran onto the shoulder of Prince Sultan Rd), bends are taken at
> √(3.5·r) (Hamad Al Jaser's 124° bend at 65 km/h crossed the median), a zebra just past the route end is seen. CI runs `real`.
> **Measured (this PC, software GL):** city build district 6.5 s vs real 8.2 s (≈ 1.26× → expect ~13 s on the owner's phone
> until the v0.90 world cache); real map 242 roads / 163 nodes / 75.8 km, 886 signs; all 15 places reached SAR 0, 1 amber
> mistake (Prince Mohammed Al Faisal St, short street between two lights — allowed, a mistake has no fine).
**ChatGPT art (branch `chatgpt/art-pack`, art/incoming/, NOT in the game):** app icon + menu bg (v0.95, good), palace + Al-Habib concept art (references), architecture/ JSON+PDF palace plan (v1.1, read its README for open issues), revised flat wall-sand + shopfronts 1024×512 (seamless, v0.95; soften wall streaks), gate monogram "M" gold + flat (v1.1, replaces national emblem). Old paving not seamless — Claude makes it seamless by script at v0.95. ChatGPT tasks 7–12 pending (Arabic street CSV, CC0 horn sounds links, loading tips, licence question bank, jobs text, credits). Owner relays ChatGPT zips; Claude commits them to the branch.
**Pace:** repo is 2 days old (created 2 Dec); estimate v1.0 ≈ 2–3 working days, up to v1.7 ≈ 6–8 working days (limited by owner's usage).
**v0.85 plan additions (owner, chat 4 Dec 19:05):** (1) **car look first** — hero cars look dented/"crashed": phones light per
> vertex (shine smeared over big triangles), paint metallic 0.55 / roughness 0.22 mirrors a blurry sky (blotches), compressed
> normals may crease → car-paint shader with a baked studio reflection (matcap-style) + clear coat + fresnel rim, cars lit per
> pixel (city stays per vertex), smooth normals rebuilt after compression, soft contact shadow under each car. (2) **garage
> clean-up** — keep CLS 63, Camry, Colorado ZR2; Kenney hatch + SUV become locked "Coming soon" silhouette slots (old saves on
> them → CLS); art: `art/incoming/silhouette-suv-1024.png` (branch chatgpt/art-pack), hatch silhouette may follow. (3) **traffic
> = the hero cars** (owner: "I'm not jealous"): Camry most common (6–8 paints + white taxi), Colorado second, CLS rare (~1 in 15);
> Camry needs a far/lo version; all Kenney models removed from the app. More cars (SUV, van, bus, truck) after v1.0 into the
> silhouette slots; truck keep-right behaviour coded now, truck model later. Mid-poly standard: traffic near 15–25k tris + far
> 3–5k, one material + 1K texture, no interior; own car 50–100k with cockpit.
**Graphics standard (owner, 4 Dec 19:08):** "clean and solid", one step above Dr. Driving — NOT Forza/NFS gloss. Satin paint (soft
> highlight + subtle baked studio sheen, no clear coat, no mirror reflections), bright readable brake/indicator lights, shadow
> under cars. All look numbers in data (js/tuning.js → shared paint shader), new effects only in Graphics "High", later graphics
> upgrades ship as content packs via the v0.90 updater (no new APK needed).
**v0.85 DONE (4 Dec 2026, build g4-a): traffic + car look.** ✋ **Owner's phone check now** (v0.75 + v0.80 + v0.85 together).
> CAR LOOK: tools/car-prep.mjs (gltf-transform API + meshoptimizer; `node_modules` link to the gltf-transform install) rebuilt the
> hero models' normals (they were 8-bit: the shine smeared into patches = "dented/crashed" look) — recomputed angle-weighted,
> kept the authored normal where they differ > 30° (hard edges), re-compressed with 12-bit normals; same tool makes the traffic
> versions in models/traffic/ (no interior, simplified ~17–20k triangles). Paint = godot/shaders/car_paint.gdshader (satin:
> roughness/metal/sheen/env from js/tuning.js carLook, baked studio sheen in car_sheen.gdshaderinc, no mirror reflections), car
> parts lit per pixel on phones too (no lite_mat). Traffic cars: PlayerCar(traffic=true) merges a template into 3 draws (body with
> vertex colours + paint mask → car_body.gdshader, lamps → car_lamp.gdshader, glass) + 4 wheel draws; each car = a copy sharing
> meshes; colour + lamps are instance uniforms (instance_index 0 = paint, 1 = lamps in BOTH shaders — without explicit indices
> they collided). CarFX (godot/scripts/carfx.gd) holds the shared materials + time of day. GARAGE: hatch + suv `locked` with
> `silhouette` (textures/ui/silhouette-*.png, from ChatGPT); the menu cycles them as "Locked · …" with the silhouette, Drive
> disabled; old saves on them → CLS. Kenney glbs no longer synced into godot/ (web files untouched).
> TRAFFIC: godot/scripts/traffic.gd (logic, headless-testable) + traffic_view.gd (drawing). Port of web 05-traffic: pool around you
> (tuning.traffic: max pc 24 / phone 16, setting Traffic off/light/normal/busy ×0/0.5/1/1.4), spawn 120–380 m (never < 70 m before a
> junction), gone > 480 m; mix sedan 58 % / taxi 8 % (white Camry + roof sign) / pickup 27 % / CLS 7 %; lanes counted from the
> RIGHT (kr, web convention) — lane_off() converts; IDM following (you included, wider cone up close); holds for red/amber (commits
> on amber when too close, go_amber), STOP full stop then priority, give-way/ring priority, left turn waits for oncoming, busy box —
> late reasons only if it can stop calmly (≤ 4.5 m/s²); gets into the right lane for turns; passes a parked car after 4 s; crossing
> lights + walkers; bumps; works lanes; ring cars carry on after 6 s held; box gridlock → leaves after 20 s; freeway _highway()
> (overtake left, keep right by personality, flashes you, moves over when you flash/honk unless stubborn). Light groups now follow
> each junction's own axes (rules.cycle_phase; grid junctions unchanged). Crashes: Drive._traffic_hits (3 circles per car, push +
> bounce + spin, tap < 10 km/h / accident). Rules: _giveway (STOP/none entry, paths meet), ringway, high beam (18 m lateral), freeway
> rightpass / tailgate / keepright. Autopilot respects traffic (Pilot._traffic_cap: ~1.2 s gap, gives way, waits for oncoming
> before left turns, never into a busy box, lets a car beside it go first when its line moves across a lane). Autopilot fixes found
> by the new tests: light / STOP events measured on the road itself (only for that very approach — a route can pass a junction
> twice), kept until the car is at that junction, firm stop curve 3.2 m/s² (was 4.5: braked too late, rolled over the line) +
> braking feed-forward. Traffic gets into the turn lane early (checks your real lateral position), waits for a gap if still in the
> wrong lane < 10 m before the junction. Speed test: + "City + traffic" phase (also prints
> traffic ms per frame). Horns: synthesized for now (EngineAudio honk_car / honk_long / honk_truck); recorded ones load
> automatically if audio/horn-car.*, horn-car2.*, horn-truck.* exist — licence-checked in the owner's Drive sounds folder: CC0
> 371853 iamgiorgio "j1 car horn", CC0 66586 zerolagtime "car horn 2x", CC0 871628 innov8_music "Skoda Fabia horn", CC BY 4.0
> 198837 bone666138 "36 chevy truck horn" (credit needed). Drive download via the connector returns base64 into the chat (too
> costly) → owner attaches them once.
> Tests: carlook, traffic (3 min: pool, no red, no overlaps, nothing stuck, roundabouts ≤ 1.5 laps), trafficrules (tap/accident,
> high beam, tailgate, rightpass, keepright, giveway, ringway), trafficdrive (autopilot through traffic to 4 places, SAR 0, no crash).
> Measured (this PC, software GL): traffic logic 0.8 ms/frame (24 cars); city build 10.5 s incl. the 3 traffic templates (+~2 s:
> GDScript mesh merging — cache it in v0.90).
**v0.90 DONE (5 Dec 2026, build g5-a, APK version code 9 = update base 9).** ✋ **Owner's phone check now** + one speed test line.
> SPEED (owner's g4-a line: City 39 · HUD off 47 · 3D at 50 % 60 · no fog/sky 45 → the wall is drawing pixels): red pulse = 3 thin
> edge strips (was a full-screen shader layer, ~4 ms) · sky = own gradient shader (ProceduralSky curves, no sun loops), radiance
> once per change · building shader hash without sin() · quality level "minimum" (450p, auto only drops there if "lowest" < 50 fps).
> Speed test phases now: City · Play view (controls drawn — the old phases measured WITHOUT controls!) · City minimum · 3D only ·
> 2D only · No fog/sky · Cockpit + mirrors · City + traffic · Highway; the line ends with the load stages (net, w0–w3, car, traffic,
> signs, map in s). If Play view is still < 55: next levers = lighter controls/HUD drawing (v0.95 redesign), traffic car shader per
> vertex on phones, mirrors every 3rd/6th frame.
> LOADING: World caches its meshes (stages 1–2: roads, signs, buildings, palms, lamps) in user://cache/world-<key>.scn (PackedScene,
> compressed, ~17 MB) and the sign atlas in user://cache/signs-*.res; key = build (incl. content update) + map + textures + lite +
> World.CACHE_V + map hash (main.cache_key; tests never cache; arg "nocache"). On a hit stage 0 skips draw_road (pure meshing),
> MB.off skips other quads, stage 1 only makes the sign material, stage 2 restores the nodes (materials re-linked by resource_name
> "w:<key>" / "s:plate" / "s:back", rng state + stats from meta). PC (llvmpipe): city 8.1 s → 3.3 s.
> UPDATER: boot.tscn (main scene) → scripts/boot.gd loads user://update/patch.pck (only if its base = res://version.json base) then
> main.tscn. scripts/updater.gd: manifest https://github.com/Hisanbr/saudi-drive/releases/download/content/manifest.json
> {base, build, patch, size, md5, apk}; same base + newer build → background download → "Update ready" asked only in menu / pause
> ("Close the game now" / "Later"; installs at next start); other base → "New app version" (opens the release page). Settings →
> Drive: Updates (auto/off) + Check for updates. CI (godot-android.yml) writes godot/version.json {build, base = godot/update-base.txt},
> then after the APK: if release "content" has base-<B>.pck → `--export-patch --patches base-<B>.pck` → patch-<build>.pck, else it
> uploads the full base-<B>.pck (first run). **Bump godot/update-base.txt (= APK version/code) only when a new APK is needed**
> (engine/plugin/export change); otherwise pushes reach the phone as patches. Internet permission on. Public repo needed (if the repo
> goes private, the manifest must move to another host).
> FINES SAVED: rules.carry (user://career.json debtMin/debtMax via G.career()); clear_run banks the drive's fines in free drive;
> clean_tick: −50 SAR per clean km (tuning fines.cleanKmSar), reset by any fine/mistake; saved on fine, pause, app pause/close.
> NOTES 12–19: (12) hero lamps: outer part of every head/tail lamp is its own material (head_o_l … tail_o_r) and blinks amber (rear
> always; front unless the model has amber glass) — no floating boxes; lamp boxes only from the car ends. (13) the pickup's spare
> wheel was counted as a road wheel → rear pivots at y 0.72 (spun round an edge point); wheel parts above 1 m / near the middle stay
> on the body. (14) traffic never spawns or vanishes ahead within 330 m / ±75° (Traffic.in_view; tuning traffic.seen), dead-end and
> gridlock leavers wait until out of view, despawn ahead only past 760 m, body drawn to 720 m. (15) ring entries built from each
> road's own end + width, flared along the circle (flare limited by the neighbour arm), give-way only across the entry half,
> pavements only where every arm is a town street. Also: a far corner fillet (o143) spilled into o116's right lane (invisible kerb,
> autopilot fined): fillets are clipped against the nearest road (world.corners_clipped). (16) cockpit: no body lean under the
> camera (car.lean), smoothed dip, road buzz 0.0012. (17) cockpit eye per car from its own bonnet (car.bonnet_eye: centred,
> windscreen base + 0.3 m back, bonnet top + 0.3); dash on its own canvas layer 3 under the controls (quick look buttons stay on top).
> (18) no idle fading (only Transparency); ignition = "key" button in the top-right group; P R N D = "gears" strip right under the
> top-left panel (controls.gears_top from the HUD; toasts/fps below it); old "shifter" layout entries are ignored. (19 + palace)
> map generator: Palace Road (avenue, "bare" = no town scenery) south from the Highway roundabout to pal_gate; Palace Drive east into
> the palace plot (585 × 280, x 3902–4488, y −342…−62); Practice access west to the practice loop (now 5 nodes, pr2 = access
> junction); spawn on Palace Road facing the gate. North of the roundabout stays free for the future Madinah/Tabuk/Qassim highway.
> Tests: t_v090 (lamps, wheels, fines kept, traffic pops, palace/practice, updater). Real-map autopilot routes allow 1100 s now.
**NEXT: v0.95 Look + Sound** (after the owner's phone check).
>
> **v0.75 DONE (4 Dec 2026, build g3-c): your car + cards.** (1) Cards in ONE language: setting **Card language** (View tab, `SET.cardLang`
> en default / ar). Fines, mistakes, good moves all carry Arabic: js/rules.js MISTAKES got `ar` + `tipAr`; rules.gd custom fine texts
> pass `"ar"` next to `"en"` (test checks every one has it); `good(key, en, ar)`, signal `gooded(text, ar)`. `ui.card(kind, title, sub,
> tex, secs, rtl)` = [icon] title on one line + small tip line, **no SAR on the card**; Arabic = RTL, icon on the right. Sign cards =
> `ui.pill(title, tex)` (22 px icon + one short line, as wide as its text). End-drive summary uses the card language too.
> (2) Dash: setting **Cockpit dash** (`SET.dash`: round / twin / bar / hidden) — `_dash_round / _dash_twin / _dash_bar` share `_gauge()` and
> `_dash_lamps()`; hidden = speed goes back into the status block. Size `SET.dashSize` (0.6–1.6, editor buttons Dash − / +), position
> = `layout["dash"]` dragged in the layout editor (controls.gd adds a "dash" box only while editing; it is never a touch control).
> `UI.dash_rect(span, W, H, k, style, pos)`. (3) **Own bonnet**: hero cars = every body triangle in front of the windscreen's lowest point
> (found from the forward-facing glass), same materials (paint follows colour changes); Kenney cars (hatch, SUV: very low-poly, their own
> triangles hardly show) = a smooth crowned bonnet measured from the model (width, nose, windscreen end, heights, slope ≤ 18 cm) in its paint.
> player.gd now builds models with `_rel()` (local transforms) instead of global_transform, so headless tests measure real sizes.
> (4) **Own engine sounds**: `tools/engine-synth.py` (numpy + ffmpeg) makes seamless loops at exactly 930 / 4,830 rpm from a firing-pulse
> model per engine (`ENGINES`: i4 Camry, i4s hatch, v8t SUV, d4 Colorado diesel with clatter) → audio/eng-<id>-low/high.ogg; cars.js
> `sound.engine` picks them (played at base pitch 1.0); CLS keeps the recorded V8. Made in code = no licence questions; a real CC0
> recording can replace any loop later (same file names, same rpm). Fix: one "Engine" bus for the whole game (each car change used to
> add a bus + a cabin filter). (5) Wheel art (leather rim, inner shade, stitching that turns, tan top marker, tapered brushed spokes, hub
> + horn pad) and pedal art (metal plate, rubber ridges, pressure glow); touch code untouched. (6) Speed test (now 70 s) adds
> "3D off (HUD only)", "HUD off (3D only)", "3D at 50 % scale", "No shadows/fog/sky" (`_bench_mode`). 153 tests (new `v075`, also in CI).
> Screenshots: 1200×540 + 844×390, cockpit day/night, 4 dash styles, Arabic card, 5 bonnets, editor. Headless audio can't be heard here —
> the owner's ears are the check for (4).
>
> **Cockpit + HUD spec (v0.70 part 2, owner: "crowded, noob dev style"; the web cockpit was better but is not the target — beat Dr. Driving's cleanliness):**
> your own bonnet fills the lower view; the dash = a slim curved strip at the bottom centre (~18 % of the screen height); cluster = one round
> speedo with the digital speed inside, gear letter, thin rev arc; warning lamps (signals, beam, belt, hazard) only when on. Top row:
> left = limit sign + fines total in one small block, centre = smaller rear mirror with the side mirrors attached, right = GPS turn arrow +
> distance with the mini-map under it. Toasts: one column at the left edge, max 2, never over the road, slide away. Controls ~35 % opacity
> when not touched, full when touched, one icon style, round corners. FPS box hidden unless Show FPS / test mode. Red pulse = thin edge
> band, never over the dash. One style everywhere (font, sizes, radius, dark glass panels, spacing grid); chase view gets the same top row
> + toasts. Check: screenshots 2400×1080 + a narrow screen, cockpit + chase, nothing overlapping; owner: clearly better than web v0.42.
>
> **v0.70 rest DONE (4 Dec 2026, build g3-b): cockpit + HUD redesign + fixes.** ui.gd HUD rewritten to the spec: one style (dark glass
> `_glass()`, 12 px corners, 8 px grid `M`/`GAP`); top-left `status` block = [speed, chase only] [limit sign] [fines + mistakes];
> cockpit top-centre = smaller rear mirror with the side mirrors attached (`place_mirrors` keeps clear of status + GPS); top-right =
> compact GPS (`set_gps(kind, distance, what · street)`) + mini-map under it (the disc is the Map button, "MAP" tab; a canvas shader cuts
> everything to the disc — roads/route used to run across the whole screen); toasts = one left column, slide in/out (`_push`/`_leave`),
> max 2 when there is room above the wheel group (`ctl.left_top()`), priority `RANK` (a sign card never pushes out a fine). Dash =
> slim curved strip `UI.dash_rect()` (18 % of the height, between the control groups): one round speedo (thin speed arc, digital speed,
> gear letter, thin rev arc), lamps on the wings only while on. Red pulse = 16–20 px band top + sides (pixel shader, never over the dash).
> Controls: rest at 35 % (`IDLE_A`, scaled by Fainter/Stronger), full while touched; lit signals / hazard / belt warning always clear;
> one icon style (rounded squares, vector icons; top-right = 2×2 grid pause · camera (C/D/E) · belt · lights); `scale_k` = min(height,
> width) so 4:3 / tablet screens no longer overlap. Cockpit camera unchanged (the bonnet now shows above the slimmer dash).
> Fix #1: sign cards = `.en` title + `.ar` line. Fix #6: speeding key = street name + limit (`RUN.spd`), cleared when you drop to the
> limit (test "speeding over 3 pieces … = 1 fine"). FPS switch: setting Graphics → Frame pacing (`SET.pace` vsync / free60 = vsync off
> + 60 cap / adaptive, `apply_pace()`); the speed test now has "City vsync off 60" and "City adaptive" phases + screen Hz + pace in its line.
> Screenshots checked at 2400×1080 and 1024×768, cockpit + chase + night. 125 tests.
> **Phone check (✋) for the owner:** cockpit + chase look, toasts, mini-map tap, controls fade, and one speed test line (shows whether
> vsync off / adaptive beats 38 fps — that decides #2 in v0.90).
>
> **v0.70 part 1 DONE (4 Dec 2026, build g3-a): curved road engine.** Map format: a road may have `via: [[x, y], ...]` + `r` (bend radius,
> default 60 m): every via corner becomes an arc (roads = straights + arcs). net.gd keeps each edge's centre line (`pts`, ~1 m) + headings
> (`hds`) + drawing stations (`knots`, every 2° of turn or 25 m) + `bb`; **use `Net.at(e, s, off)`, `Net.hd(e, s)`, `Net.at_dir/hd_dir`
> — never `e.a` / lerp(x0, x1)** (e.a = heading at the start, e.a1 at the end). Junctions at any angle: per-arm set-back
> `n.trim` = max((hw + R) / tan(gap / 2)) over its neighbours (min hw + 3); pure 90° junctions keep the web's square box B (`n.axis`),
> others get `n.poly` (hull of the arm mouths) for node_at. Kerb fillets at any angle (world.gd draw_junction), ribbons/kerbs along curves
> (`ribbon_e`, `kerb_e`), buildings on diagonal/curved streets are turned to face the road (`_obox`, facade shader uses the along-wall
> coordinate), map + mini-map draw polylines. Test map `godot/tests/curve-map.json` (bends, Y junction with lights, angled roundabout,
> curved avenue, angled straight road); test `curves` (12 checks incl. 4 autopilot routes with 0 fines); screenshots
> `sh tools/godot-shots.sh curves`. Jeddah grid unchanged (all 112 old tests pass, same buildings/corners). 124 tests.
> Note for v0.80: OSM maps have many edges → add a spatial grid to `nearest_edge` (it loops all edges; curved ones check their bb first).

> **NEXT (owner approved, 3 Dec 2026 night): start the Godot move.** Live web version = sdz-42 (v0.42), ~30 fps on the owner's phone (was 10–15 in v0.40) — web tuning stops here.
> Step 1 = **Godot parity spec** — DONE: `docs/GODOT-PARITY.md` (every web feature with its numbers, the web test that proves it, the Godot check, and which step G1–G4 delivers it; parity gate at the end). Godot must read data/*.json, never copy numbers into code.
> **G1 STARTED (4 Dec 2026, owner: "yes to all")** — Godot 4.7.2 project in `godot/` (read `godot/README.md`). Build g1-a: network (= web, tested), world, car physics (= web Classic to 0.01 s, tested), ignition, hero cars, touch/keyboard controls + editor, chase/cockpit/driver cameras, mirrors, aids, sound, day/sunset/night, quality, pause tabs; 69 headless tests. APK via `.github/workflows/godot-android.yml` → release **godot-test** (package com.hisan.rukhsa.godot, installs next to the current app). Waiting on: owner's FPS numbers from the phone (city + highway) — that decides G1 → v0.50.
> Owner rules for the Godot move: **no half-baked steps**; ask for ALL approvals in one list before starting heavy work; build labels gN-a/b/c until a step passes, then v0.50 (G1), v0.60 (G2), v0.70 (G3), v0.80 (G4), v1.0 = parity gate + owner's go. Each step needs the owner's "go". Then G2 rules/HUD/GPS, G3 traffic/missions/jobs, G4 palace/gate/garage/settings/tests, v1.0 graphics; then licence test + points. Owner's new sounds (27 files, CC0 mostly — check each) are in the Drive folder's "sounds" subfolder (id 1UV0cRmm0RMRju0SogazPAROQyNi46NcG).
> **g1-b (4 Dec 2026)**: owner's new FPS gate = **must: steady 30+ fps on Medium, slowest frame < 50 ms; aim: 60** (not 55). Phone speed: lighting per vertex on phones (`G.lite()`), no SpotLight (headlights = painted beam on the road; a spotlight made the Compatibility renderer draw everything near the car twice), quality by picture height (1080/900/720/540p), phones start at 720p without shadows; **one-tap Speed test** (pause → Drive): 4 timed phases (city · city lowest · roads only · highway) + CPU/GPU ms + load time → one copyable line. Fixes: cockpit dash sits between the controls (controls fade in cockpit), lamps = the model's own lamp glass (cars.js `headLamps/tailLamps/indLamps`, Godot only), rounded smaller mirrors, darker asphalt, quick look 1.0 rad (`TUNING.view.quickLook`). Look: numbered gauges + icons + bonnet in cockpit, vector icons on buttons, palms on city streets, shop signboards, window frames, 3 facade styles, roof tanks, haze. Web sdz-43: pickup tail-lamp patches moved onto its lamps (were sticking out). 82 Godot tests.
> **g2-a ON THE OWNER'S PHONE (4 Dec 2026)** — speed test: City 38 fps (slowest 27 ms) · City lowest 38 · Roads only 39 · Highway 39 · CPU 11.8 ms · GPU 0.0 ms (not reported) · 2400x1080 · menu 2.1 s · city 10.1 s. Rules, fines, Arabic cards, STOP sign, signs, lights, crossings work. **Fix list for G3 (small bugs ride along, no own session):**
> 1. Sign cards show raw JSON (`{"en": ..., "ar": ..., "tr": ...}`): signs.json `names[key]` is a dictionary → use `.en` as the title and `.ar` as the Arabic line (main.gd `_sign_cards`).
> 2. FPS unchanged by the controls redraw fix → that lead was WRONG. Same ~38–40 fps whatever is drawn (even roads only / lowest) and CPU only 11.8 ms → suspect frame pacing / the display refresh (90/120 Hz phone with vsync), or GPU time this phone doesn't report. Investigate in v0.80: try `display/window/vsync/vsync_mode` off / adaptive, `application/run/max_fps` 60, Android frame pacing, and time a frame with a nearly empty scene.
> 3. City load 10.1 s (menu 2.1 s) → target < 5 s in v0.80: time each stage on the phone (show it in the speed test), cache the built world, bake signs once and save the atlas.
> 4. Cockpit HUD: the speed-limit sign hides behind the left side mirror, the FPS text covers "km/h", fines box + limit sign + mirrors collide on wide screens → lay out the top row for cockpit view.
> 5. Red pulse covers most of the cockpit view (the dashboard area too): keep it "uncomfortable" but edges only (thinner band), and never over the dashboard.
> 6. Speeding fines repeat per road piece on the same street (each edge has its own limit zone) → one speeding fine per street + limit until you drop under it.
> **PLAN CHANGE (owner, 4 Dec 2026): shorter road to v1.0** — see docs/GODOT-PARITY.md "SHORTER ROAD TO v1.0": G3 = traffic only (v0.70), then v0.80 release prep (updater, 60 fps, loading, graphics pass), then v1.0. Palace/gate/garage, missions, jobs, hitchhikers, practice ground, curved roads, progression come as small updates after v1.0.
> **G2 build g2-a (4 Dec 2026)**: rules engine (godot/scripts/rules.gd = web 07-rules without traffic: belt, STOP + good chime, red/amber with "could you stop", speed tiers A/B + over-limit chime, signals at junction exits + roundabout exits, lane-change signal, solid lines, wrong lane, wrong way, no entry, banned turn, U-turn ban, median crossing, pavement, bumps, cones, no-horn / no-stopping / minimum speed, lights at night), owner N6 (no fines inside the palace grounds incl. Palace Drive), N7 (every zebra has its own light: cars green 26 s, amber 3 s, red while walkers cross; walker figures; red = fine), N9 pulse above 1,500 SAR, N14 highway on the map, licence points per fine (tuning.json `fines.points`), sign atlas (390 signs, SVG + text baked with Noto Sans Arabic), traffic-light poles, GPS (route.gd), autopilot (pilot.gd: F5 in test mode), full map + Go here, sign cards, End drive screen, menu first + city built behind it, controls/dashboard redraw only on change (the ~25 ms lead). `keepright` duplicate fixed in rules.js (city one = `keepright2`). Give-way / roundabout-entry / high-beam / highway rules need traffic → G3. 112 Godot tests incl. 5 autopilot routes with 0 fines. Drive "sounds" folder = horns + traffic ambience (Freesound, licences vary) → for G3.
> **G1 PASSED = v0.50 (4 Dec 2026)**, owner's phone speed test with g1-b: City 38 fps (slowest 28 ms) · City lowest 38 · Roads only 39 · Highway 40 · CPU 11.8 ms · GPU 0.0 ms (not reported by this phone) · 2400x1080 · load 7.1 s. Gate (steady 30+, slowest < 50 ms) met. Owner: "felt different in a good way". Note for v1.0 (aim 60): fps is the same in every phase (even roads only / lowest), so the limit is a fixed per-frame cost, not the scenery — suspects: full-resolution 2D layer (controls redrawn every frame), display refresh pacing; load 7.1 s → target < 5 s. The APK label changes to v0.50 with the G2 build (no separate build).
> **Owner rule (4 Dec 2026): the web version is FROZEN — no web fixes or releases at all** (owner is happy with it and not playing it; all usage goes to the Godot app). Shared data files (js/rules.js, cars.js, tuning.js, map) may still change for Godot; the web just picks them up whenever, with no web testing or release work.
> **Owner rule (4 Dec 2026): never add sessions for small bugs.** Small bugs and one-off problems are collected and fixed inside the next planned step (G2, G3, G4, v1.0). Only a blocker (crash, can't drive, FPS gate failed) gets its own fix right away.
> Physics reference: the web game's in-game physics (exact 1/90 s clock) — `tools/jolt.js` counts its clock in 1/60 s steps (0.1 s per 7 steps), so its t100 column reads ~15 % low; Godot follows the Classic model, which hits the agreed hold points exactly (web Jolt runs up to ~15 % faster at part throttle). Web bug found: `js/rules.js` MISTAKES lists `keepright` twice, so the highway tip is overwritten by the "left is for oncoming traffic" one — fix both in G2.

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
| `js/src/NN-*.js` | **Engine source** (Update 0): 00-core, 01-world, 02-models, 03-player, 04-agents, 05-traffic, 06-lights, 07-rules, 08-hud, 09-audio-feel, 10-input, 11-physics, **11b-physics-jolt**, 12-mycar, 13-aids, 14-camera, 15-daynight, **15b-assets**, 16-loop, 17-testmode, 18-boot. They share one scope (joined in name order). | anything about behaviour — edit here |
| `js/game.js` | **GENERATED** by `node tools/build.js` from js/src (run-tests.sh builds first). Never edit by hand. | never (rebuild) |
| `js/assets.js` | Asset manifest: HDR skies per time of day, PBR texture sets per world material (tile size, tint, source) | adding skies/textures |
| `js/tuning.js` | `TUNING` (v0.40): pedal (gas curve, creep, hold-point loss), highway personalities shares, Mamu gate chances | feel / balance numbers |
| `data/*.json` | **Generated** (v0.40) by `tools/export-data.js` (run by build.js): cars, rules, signs, map, places, training route, assets, tuning as plain JSON for Godot. Edit the js files, never these. | never (rebuild) |
| `js/places-jeddah.js` | `PLACES`: fixed named destinations (mosque, school, hospital, mall, food, fuel, park, offices, market, café, Makkah Road, Home) = road (node ids) + metres | map / destination update |
| `js/vendor/jolt/` | JoltPhysics.js 1.1.2 WASM build (MIT) — loaded at boot unless Physics = Classic | upgrading Jolt |
| `skies/`, `textures/` | 1K HDR skies (Poly Haven, CC0); textures/<name>/{1k,2k}/{color,normal,roughness}.jpg (ambientCG, CC0) | art passes |
| `css/game.css` | HUD, toasts, touch controls, menus | look of the interface |
| `index.html` | DOM for HUD/menus/controls | new buttons or panels |
| `sw.js` | Offline cache. **Bump `VERSION` on every release** or installed apps keep old files | every release |
| `js/three.module.min.js` | three.js 0.160.0 bundled locally (no CDN dependency) | never, unless upgrading three |

There is also a private Claude-artifact copy of the game (slug `79978eed-978c-498b-b84b-e0a34bb1ea5e`).
It uses the same js/css, but its `index.html` loads three.js from
`https://cdnjs.cloudflare.com/ajax/libs/three.js/0.160.0/three.module.min.js` and has no manifest / service-worker lines.
Keeping it in sync is optional; the website is the main version.

## Engine notes (js/src → game.js)
- **Update 0 (sdz-32, 3 Dec 2026)**: (1) engine split into `js/src/` parts joined by `tools/build.js` (one shared scope, so nothing changed at runtime; real ES-module boundaries can be cut later part by part). (2) **Jolt physics** default (`SET.phys` "jolt" | "classic", pause → Physics, reloads): `initJolt()` before boot; flat ground box (friction 1); car = box body + 4 `WheelSettingsWV` (AWD, 2 differentials, anti-roll bars, suspension per car `roll`), mass in cars.js. `joltStep()` in physics(): steering → Jolt steer angle from `previewK()` (same KMAX turning circle), then assists: yaw pulled to the steering curvature (rate 12/s), side slip removed (5–10/s), a **shadow speed** `JPH.vS` running the Classic pull/brake model pulls Jolt's speed towards the garage numbers under gas/brake (rate 10/s; wheel spin corrected too). Teleports detected by comparing P with `JPH.last`. Result: same 0–100 / braking as Classic per car (tools/jolt.js), all rule tests unchanged; Jolt adds suspension, pitch/roll, gearbox (`SDZ.jolt()` = gear, rpm, height, pitch, roll). Next uses: kerbs/ramps/parking bumps and solid cars as Jolt bodies. (3) **Assets** (`15b-assets.js`): `loadAssets()` 0.4 s after boot: HDR sky → PMREM → `scene.environment` + car paint reflections; ground materials swapped to MeshStandard with color/normal/roughness (`swapMat`). Setting Textures: low (code-drawn, no download) / medium 1K (phones default) / high 2K (PC default). (4) **Time of day** day → sunset → night (`SET.time`, `cycleTime()`, `TLOOK`, sun offset `SUNOFF`; `SET.night` still true only at night for the rules). (5) sw.js: big files (vendor, models, audio, skies, textures) in cache `sdz-assets-1`, cache-first, **kept across VERSION bumps** — rename a big file if you change it.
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
`sh tools/run-tests.sh` — needs Chrome + `npm i puppeteer-core@22`. It runs `node tools/build.js` first. Expect:
- jolt: `jolt:true` for all 4 cars, t100 / stop100 within ~5 % of the Classic rows
- assets: medium → 1k, high → 2k, low → code; sky day/sunset/night; all 12 places on a road
- mission: `state: result`, no fines, no mistakes (autopilot drives legally end to end)
- violations: no-belt, STOP, signals, red light, speeding, banned left turn, no entry all fined; give way at STOP turning right: car from the right (far lane) = no fine, from the left = fine (`giveWayConflict()` checks only cars whose lane your path meets, by turn)
- touch: progressive gas (bottom ≈0.3, top ≈1), gas from outside its edge, slide gas→brake, steer, editor saves layout
- free drive: avenue clean at 60, speeding, crossing the median, one-way against flow, school zone, STOP run without reset
- network: side roads both ways clean, speeding on a side road, wrong side / opposite carriageway / one-way against flow = wrong way, U-turn ban
- saved_layout: moved buttons still respond (bug fixed 2 Dec 2026)
- palace (tools/palace.js, v0.40): closed gate stops you, MAMU button at the gate, shouts escalate (test forces 0/0/0/1), gate closes behind you, garage door, palace wall, desert sand without reset + chip, personalities (normal moves 1 lane on flash, stubborn stays), quick look, pause tabs, garage reload stays in the garage, hold point (sedan ≈ 8/14/23/26/39 % in Jolt)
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
State at transfer (3 Dec 2026): version **sdz-20** (old note; see STATE AFTER UPDATE 0 for the current state). Next item: **night mode**, then taxi + delivery, parking lot, calm police, fuel stations (decoration only). See "Agreed plan" above. Owner: replies in English when they write English; confirm before heavy work; muscle-memory trainer, no racing/crime/money/chores.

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
- 3 Dec 2026, sdz-32: **Update 0 foundation** — js/src parts + tools/build.js, Jolt physics (default; Classic in settings), assets system (Textures low/med/high, HDR sky light + reflections, PBR asphalt/pavement/sand), sunset time, places-jeddah.js, sw.js asset cache. New tests: tools/jolt.js, tools/assets.js.
- 3 Dec 2026, sdz-33 (**v0.33**): all pop-ups (fines, mistakes, hints = `HUD.banner`, sign cards = `HUD.signCard`) are compact toasts in ONE left side column under the speed/fines row (max 1 on screens < 430 px high, else 2; hints never push out fines); #banner/#signCard hidden; on phones speed box top-left with the compact fines box beside it. Steering wheel bigger (min(200px,44vh)), **real ratio**: `WHEEL_DEG()` = `SET.wlock` 540 (default, 1.5 turns) / 360 / 220 (pause → Steering ratio), linear (no dead zone). Horn/flash keep their finger until lift (was: sliding moved the finger to the flash button = horn cut out). Pause menu shows the version (from the sw cache name sdz-NN -> v0.NN).
- 3 Dec 2026, sdz-34 (**v0.34**): **your car**. Garage car `cls` = Mercedes CLS 63 (default car), `pickup` = Chevrolet Colorado ZR2: detailed models in models/hero/*.glb (Sketchfab; compressed with gltf-transform: dedup, prune, resize 1024, webp, meshopt; `js/meshopt_decoder.module.js`). cars.js `hero: {file, front, wheels, tyre, paint, glass, lights, lamps, credit}`. `heroMesh()` (02-models): scales to `len`, turns the front to -z, finds the 4 wheels (tyre material gives centre + radius, other wheel parts join the nearest tyre) on pivot groups (spin + steer), merges the rest per material (dequantised attributes, `BGU.mergeGeometries`), recolours paint, see-through glass, additive head/tail lamp patches; only the player's car uses it (traffic stays Kenney). Indicators on the detailed car show only while blinking. Licences read from each GLB's asset.extras (CLS: CC BY-SA 4.0; Colorado: CC BY-NC 4.0 — fine, game is never sold). Driver view still uses the generic cockpit (the models' own interiors are a later step). **Side mirrors**: door-mirror glass planes in the cockpit show live render targets (`SIDEMIR`, driver view only; phones refresh each every 4th frame; setting Side mirrors). **Sound v2** (`09-audio-feel`, `SG`): two CC0 V8 recordings (idle loop ~930 rpm, high loop ~4830 rpm; audio/eng-low-v1.ogg, eng-high-v1.ogg) crossfaded + pitched by rpm, load (gas) opens a filter and raises volume, overrun muffled, gear change = 0.13 s cut, rev limiter when flat out and stuck, crackles on lift-off (`sound.pops`), turbo whistle + blow-off (`sound.turbo`), wind ∝ v², road rumble (×3 on sand), bump/kerb thumps (`soundBump`), cabin low-pass in driver/bonnet view; the cluster's rev counter uses the same rpm. Autopilot: keeps more room for longer cars + a forward safety check that predicts cars turning across its path (rush-hour crash fixed). Test: tools/hero.js.
- 3 Dec 2026, sdz-35 (**v0.35 "Feel"**): **smoothness** — the loop now runs `n = ceil(frameDt / STEP)` equal physics steps per frame (each <= 1/90 s) so every frame shows the true state (no aliasing judder); chase camera follows a smoothed heading `CAMA`; FPS counter `#fpsBox` (fps, slowest frame ms, graphics level; setting Show FPS). Owner's gate: < 55 fps on Medium or still not smooth -> move to Godot right after this. **Real crashes** (07-rules `crash()`): car/truck contact = push out along the contact normal, bounce (restitution 0.25), sideways slide `P.push` and spin `P.spin` (applied in physics() for both physics modes), the traffic car stops with hazards (`crashT`) and honks once; impact < 10 km/h = mistake `tap`, else accident mistake; no teleport. Walls/kerbs: back to `SAFE` (position 0.25 s ago) with a small bounce, no reset. Only far off-road / out of bounds still resets. Test: tools/crash.js.
- 3 Dec 2026, sdz-36 (**v0.36 "City"**, `js/src/16b-city.js`, pure free drive only = `CITY_ON`): free drive **starts at the palace** (Palace Drive, new dead-end road off Al-Mohammadiyah St at y=370 with a STOP, end node n660_370 = garage). **Addresses** `addrOf(t)` = "No. N, Street" (N from distance along the street, odd/even by side). **NAV**: `navGo(spot, label, kind, onArrive)` builds a GPS route with the existing `setRoute` (TARGET) in free drive, green marker, arrival = stopped within 12 m on that road; `navClear()` restores the free-drive route. **Full-screen map** (`#mapPanel`, 🗺 Map chip under the mini-map): roads, street names, place icons (stars = Al-Habib Press + palace, listed first), tap a place or any street -> "Go here"; jobs panel. **Landmarks** (`LANDMARKS`, `reserveLandmarks()` keeps ordinary buildings out via `isReserved` in buildScenery): Al-Habib Press on Sari St (shop + lit black sign with the owner's logo `textures/alhabib-logo.png`, cut from the owner's design and recoloured orange/black + English name + phone, pylon sign) and the palace grounds (walls, gate pillars, lawn, columned hall with golden dome, fountain, GARAGE building at the end of the drive). Stop at the garage door -> Garage opens (`openGarageHome`). **Jobs**: food delivery (nearest restaurant: Al-Khalidiyah Restaurants or Quraish Shawarma -> random address 450–1600 m, time limit = route / 30 km/h + 45 s, food condition from rough driving; stars 3/2/1; next order auto) and hitchhikers (every 60–120 s on urban roads, waving at the kerb ahead; stop within 8 m, right signal or hazards in the last 8 s else mistake `nosigstop`; ride to a random address). Job chip `#jobChip` under the GPS. Test: tools/city.js. Known: after the map change the taxi/delivery *autopilot* test runs pick up 2 give-way fines in an Al-Andalus jam (autopilot edge case, not a rule change) — fix when the autopilot is rewritten in Godot.
- 3 Dec 2026, sdz-37 (**v0.37 "Highway"**): **Desert Highway** (map-jeddah.js, after the Makkah Road chain — placing it earlier gave 'R before initialization'): freeway type `freeway: TY(4, 8, 3.2)` in net.js (4 lanes each way, median, DEF_LIM 120), n3460_-800 → n15460_-800 (12 km) + 'Desert turnaround' ring = the way back to the city; U-turn opening at 5980. Limits step one at a time: 100 → 120 → 140 → **none (999)** → 140 → 120 → 100 (`speedSvg` 999 = end-of-limit sign; sign card text). Min-speed zone, camel/dunes/Makkah signs. **Highway traffic** (05-traffic `tfHighway`): float lane `kf`, overtakes on the left, keeps right, flashes slow drivers, signals lane changes (`lcSig`); spawn biased to your edge; vans slow + keep right; traffic lim capped 150. **Highway rules** (07-rules `highwayRules`): overtaking on the right = fine `rightpass`; dawdling in a left lane with the right free = mistake `keepright`; < 1 s gap for 3 s = mistake `tailgate`. **Cockpit view** replaces Bonnet (same key `bonnet`, Dr.-Driving-style dashboard overlay `#cockpit`), more sense of speed (FOV +0.26·v up to +11°, road vibration, lower closer chase camera), gentler gas (`gas^1.6`), **over-limit chime** (setting). **Jolt drift fix**: the heading now follows the steering model exactly (`JPH.aRef` integrates the steering yaw target `wt`, body rotation set to it each step); before, the tyres made the car creep sideways at speed with the wheel straight (felt hard to control). **Family sedan = Toyota Camry hero** (models/hero/camry06.glb, CC BY 4.0, credit in CREDITS.md); its 4 wheels were one mesh, so `tools/hero-split.js` splits wheel materials into 4 corners + turns length to z before the usual gltf-transform compression — reuse it for any merged-wheel model. Hooks: `SDZ.SET`. Tests: tools/highway.js (in run-tests.sh); taxi/delivery autopilot now ends with no fines again.
- 3 Dec 2026, sdz-38 (**v0.38 "Controls"**): **pedals stay under the finger** (10-input: a gas/brake touch never switches pedal when sliding; up/down still = pressure; only ◀ ▶ slide between each other); **brake beats gas** (11-physics, not for the autopilot); **gas curve** `GAS_CURVE` (bottom 20 % = 0–8 % power, creep ~7 km/h; then even to full) and part-throttle engine drag now grows with speed (`(1-g)*0.5*min(1,v/10)`, both models) so a light foot pulls away. **Steering**: rim-only turning (moves within 22 % of the centre ignored), phones default 270° lock (`SET.wlock`: 180/270/360/540), wheel picture = finger with no lag, the car follows with an eased + rate-limited `P.steer` (slower at speed), natural unwind on release (`SET.ret` slow/normal/quick, speed-linked), wheel side swap (`SET.side`, body.lefty), **tilt steering** (`SET.ctl` 'tilt', `TILT`, devicemotion, zeroed on Resume, `SET.tiltInv`). Calmer cockpit camera (smoothed heading `CAMB`, little lean). **Cockpit side mirrors** (`CMIR` in 16-loop, #smL/#smR beside the rear mirror, setting Side mirrors). Phones: camera button = Chase ↔ Cockpit (`camList`), driver's eye in settings ('best on PC / tablet'). **Flash** fixed (IN.flash was never cleared), shows in daylight, a traffic car in a left lane ahead moves right when flashed. **Gearbox** (09-audio-feel): shift point by throttle (≈2,200 rpm gentle → near redline flat out), kickdown, converter slip in 1st — no more screaming at 16 km/h. **Good-job chime** `good(key, text)` (07-rules): full stop at STOP, signal before a turn / lane change / roundabout exit, back to the right lane on the freeway, slowing for a lower limit, practice brake box; green ✓ toast + soft 2-note chime, each kind ≤ once per 50 s, count on the result screen, setting. **Vibration** levels off/light (default: only fines, crashes, kerbs, softer)/strong; no vibration on touches. **Practice ground** (`16c-practice.js`, mode 'practice', menu first item): lot PRACT_LOT x 2030–2530, y −1330…−1030 south of Makkah Road + unconnected 'Practice loop' road; 5 m grid, straight with 50 m boards + braking box, cone slalom (cones fall), 10/15/20 m circles, figure-8, 2 parking bays, fading trail, top panel (wheel °, turn radius, speed, gas/brake bars, ↺ Start); no traffic, RUN.god (no fines); the lot counts as open asphalt (no sand drag, no off-road reset, no road rules). Tests: tools/practice.js (in run-tests.sh); touch/wheel_horn/hero expectations updated. Known: taxi/delivery autopilot sometimes gets one give-way fine (traffic timing).
- 3 Dec 2026, sdz-39 (**v0.39**): **gas pedal** `GAS_CURVE = x^0.9` (≈ straight line), no part-throttle drag (engine braking only off the gas), **creep** in D/R with the brake released (~6–7 km/h, `CREEP_V`, not for the autopilot) — sedan after 10 s: 15 %→15, 30 %→39, 50 %→60, 100 %→103 km/h. **Gearbox + rev counter** `gearboxStep()` (09-audio-feel, every physics step; needle, sound and shifts share it): cars.js `sound.kpr` = km/h per 1000 rpm per gear + `idle` (Camry ≈ 2,000 rpm at 100 km/h in 6th; diesel redline 4,300), shift point by throttle (1,700 rpm gentle → 92 % redline flat out), kickdown, converter slip in 1st, free revs in P/N, 0 rpm with the engine off. **Ignition + P R N D**: every run starts engine off in P (`P.engine`, `P.park`, `P.sel`, `P.gear` 1/0/-1); the gear button shows 🔑 (pulsing) while off — hold brake + tap = start (starter sound, `P.cranking`, `SG.startT`); with the engine on it opens the selector `#gearSel` (🔑 OFF, P, R, N, D); leaving P needs the brake; P/R only when stopped; switch off only in P; keys I/Enter = key, 1–4 = P R N D, R = D↔R. P locks the wheels. Autopilot starts the car itself; test hook `SDZ.start()` = ready to drive, `SDZ.startCold()` = real start. **Garage**: list on the left, your car turns slowly on the right (`garageCam`), picking a car/colour reloads straight back into the garage, **Test drive** → practice ground. **Mission list** grouped (Jeddah missions with level + best stars `sdz.best`, Jobs, Training incl. Practice ground). Practice trail fades into the asphalt, setting 'Practice trail'. Cockpit black line (border of #cockpit) removed. Tests: tools/ignition.js. Taxi/delivery autopilot passed with no fines this time.
- 3 Dec 2026, sdz-40 (**v0.40**): all OWNER NOTES 2 web items. (1) **Hold point**: `HOLD_LOSS(v,g)` part-throttle loss 0.6·min(1,v/28)^0.7·(1−g) m/s², only while the player's foot is on the gas (`P.gPed`; not creep, not autopilot), Classic + Jolt shadow (which now also uses the real `resist`, so sand drags in Jolt too). Sedan holds 30/50/80/100/120 at ≈10/14/22/29/36 % (CLS less: stronger car). Numbers in js/tuning.js. (2) **Highway personalities** (05-traffic `pickPers`, own random stream `persRnd`): polite 15 % keep right on their own, normal 78 % move one lane right only after you flash/honk (`TF.askT`, 2 s window) or after 45–90 s (`driftT`), stubborn 7 % never (toast: stay patient, passing on the right = fine). `tfPut(..., pers)`; tfPut now sets `kf` (cars no longer slide in from lane 0). (3) **Qasr Hisan al-Mamu** (16b-city): grounds = whole block x 500–780, y 195–780 (`PAL`); Palace Drive now enters from **Hira St** at n640_160 (STOP) to the porch n640_335 (`private: true` = no traffic / jobs / random addresses; `nowall` = no dead-end wall); Hira got node 640_160 (bump moved to 70 m); Al-Mohammadiyah is one road 160→480 again. Inside: forecourt + fountain, **Diwan** lawn with tent/carpet/cushions + sign (free drive spawns there facing the gate), palace with dome/towers/porch, garage on the east wing (stop at its door (747.5, 343) → Garage), big reserved ground behind (sign). Grounds = **open ground** (`openIn` = practice lot or palace: no road rules, no sand drag, no out-of-bounds); walls/buildings/fountain/tent are solids (`PSOL`, `palaceStep` checks 8 car points each step, back to the last free position; wall = accident mistake). (4) **Grand Mamu Gate** (`GATE`): sliding leaves, arch with “قصر حسان المامو · QASR HISAN AL-MAMU · Uncle Hisan's Palace” outside, “Ma'a as-salama” inside; closed gate stops you (no mistake); `#mamuBtn` (📢 MAMU!) shows when stopped < 16 m from it; each press plays the owner's recording audio/mamu-N.ogg (from Drive, trimmed, mono) then opens with chance `TUNING.mamu.chances` [0.2, 0.4, 0.4, 1]; 4 s to open, welcome / goodbye toast, closes 1.5 s after you are through (> 9 m) or > 60 m away; tries reset > 30 m away. (5) **Off-road** (07-rules `OFFR`): rural/highway roads no longer reset you — sand drag + chip `#offChip` “Return to the road”; no min-speed mistake while off; only city kerbs/walls and the map box stop you. (6) **Garage bug**: the reload flag is now opened at the END of boot (`BOOT_GARAGE`). (7) **Quick-look buttons** `#lkL`/`#lkR` (hold, IN.lookL/R, keys , and .; LOOK.target ±1.4; `LOOK.lastL/lastR` = time of the last look, for the licence test), setting “Quick-look buttons”. (8) **Pause menu tabs**: Drive · Controls · View · Sound & feel · Graphics (`pauseTab`, `SET.ptab`), Resume always on top, 2 columns. (9) **Shared data**: js/tuning.js + data/*.json export. Hooks: SDZ.GATE, PAL, mamuPress, OFFR, LOOK, openIn, palaceIn, TUN, openGarage. Known: taxi autopilot may still get one give-way fine (traffic timing, as before).
- 3 Dec 2026, sdz-41 (**v0.41**): **new name** Road to KSA: Rukhsa · Hisan Enterprises (title, manifest, loading screen, native appName "Rukhsa", README); **main screen** very dark forest green #0b2216, quiet title + letter-spaced byline, compact on short phones. **Gate**: 📢 MAMU only outside AND facing the gate (forward·(gate−car) > 0.75); from inside a **honk** within 30 m opens it. **Controls**: gear button + popup selector replaced by a thin **shifter** `#shifter` (🔑/OFF, P, R, N, D cells; one CTL tap control, `shifterTap(e)` picks the cell under the finger; same rules) beside the wheel; **quick-look** buttons now above the brake pedal (`.pdcol`); look stays turned while held (both hold buttons keep their finger until lift). Old #gearSel DOM is unused. tools/palace.js updated (honk exit, facing check, drive in + close).
- 3 Dec 2026, sdz-42 (**v0.42 "Speed"**, owner saw 10–15 fps on the phone in v0.40): triangles per frame cut ~70 % (measured headless at Lowest: city 780k → 229k, highway 863k → 75k). (1) Palms, lamp posts/heads/light pools, dunes, roof tanks and AC boxes were each ONE instanced mesh for the whole map (always drawn); now `chunked()` in buildScenery makes one instanced mesh per 250 m cell with its own bounds, so off-screen cells and cells past the fog (camera.far) are skipped. `WORLD.pools` is now a setter over the cell meshes. (2) Phones load a lighter hero model (`hero.lo` in cars.js: cls63-lo.glb 36k tris instead of 109k, colorado-zr2-lo.glb 41k instead of 77k; Camry already 35k) — setting Graphics → "Your car detail" light/full (`SET.carDetail`, reloads). Made with `gltf-transform simplify --ratio 0.25 --error 0.004` then `gltf-transform meshopt`. (3) Palace pieces merged per material (`mergeStatic`). Hooks: SDZ.renderer, SDZ.scene (for draw-call / triangle checks: renderer.info.render). Draw calls in the city are still ~290 (roads/buildings) — next candidate if the phone is still slow; real fix = Godot.
- **Version names (owner, 3 Dec)**: testing builds are v0.NN = sw.js VERSION sdz-NN; v1.0 when ready for real. No fancy names.
- **Owner's plan order (3 Dec)**: 1) ~~your car + sound~~ (v0.34; next for the car: the models' own interiors in the driver view); 2) map: full-screen map, tap a place -> GPS route, better mini-map, **Al-Habib Press** (owner's business: distinct shop on a busy avenue, big lit English + Bengali sign, gold star on the map, top of the list; ask for the logo) and the owner's **palace** (walled compound, gate, fountain, palms, garage building = drive in to open the Garage, parking for nephews' cars; grows over time; replaces "Home"); 3) cleaner traffic cars (before city art: owner finds them blocky); 4) city art; then phone FPS, steering fine-tune, parking lot.
- Always: edit js/src (not game.js), run `sh tools/run-tests.sh`, bump `sw.js` VERSION, push, update this log.


## Android app (native wrapper, 3 Dec 2026)
- `native/` = Capacitor 7 wrapper. The app loads the LIVE site (https://hisanbr.github.io/saudi-drive/), so every normal game release reaches the app automatically; a bundled copy (`native/www`, made at build time) is the offline fallback (`errorPath`).
- `native/MainActivity.java`: immersive full screen, screen stays on, audio without extra tap. Landscape + VIBRATE patched into the manifest by `native/build.sh`.
- `.github/workflows/android.yml` builds on changes to `native/**` (or by hand: Actions → Android APK → Run workflow) and uploads `SaudiDrive.apk` to the GitHub release tagged `app`: https://github.com/Hisanbr/saudi-drive/releases/download/app/SaudiDrive.apk
- Signed with the committed `native/debug.keystore` (password `android`) so each new APK installs over the old one. Personal sideload only — for the Play Store make a private key kept in repo secrets.
- Next native steps: Kenney Car Kit models (owner attached kenney_car-kit.zip on 3 Dec — GLB models, CC0), then graphics passes towards Dr. Driving.
- 3 Dec 2026, sdz-28: **Kenney Car Kit models** (CC0, `models/*.glb` + `models/Textures/colormap.png`, loader `js/GLTFLoader.js` r160). `cars.js`: `model:` per garage car (sedan→sedan, hatch→hatchback-sports, suv→suv, pickup→truck); `TRAFFIC_LOOKS` adds taxi/van/suv-luxury to traffic (every 4th car). `loadModels()` runs before `boot()`; `kenneyMesh()` scales the model to the car's `len`, turns it to face -z, repaints the paint palette cell (`paintTex`, most-used saturated cell of the body) per colour; wheels spin and front wheels steer on the player car. If a model fails to load the old outline car is used. More models in the kit (police, ambulance, delivery, firetruck, garbage-truck, cones, debris) — copy from the owner's zip when needed (police.glb is already in models/ for calm police).
- 3 Dec 2026, sdz-29: **city look** in `buildScenery()` (own random stream `ss`, so scenery changes never shift traffic randomness): buildings drawn by floors (3.3 m) and bays — facade textures per (floors, bays, shop) group (`facTex`), shop fronts with coloured signboards on avenues, Hijazi wooden window screens, AC units, roof cornice + water tanks + AC boxes, separate roof material; lit-window night maps per group (`WORLD.bldMats`). **Mosques** (`WORLD.mosques`: hall with arches, dome, minaret) on side roads; **fuel stations** (`WORLD.stations`, scenery only) on avenues; **date palms** (segmented trunk + drooping frond crown, instanced). Sign fix: a sign within 4.5 m of a differently-facing sign is stepped back along its own approach (signs were hiding each other). Traffic: gridlock breakers — network car stuck 20 s inside a junction box leaves (pool respawns), roundabout circulators held 6 s carry on for 4 s, circulators no longer wait for a player stopped at the entry line; autopilot: amber only if it will clear before red, lane-hold-beside-a-car only on straight road (it drove onto the pavement while turning).
- 3 Dec 2026, sdz-30: **streets + driving aids**. net.js `TY(lanes, med, edge)`: `edge` = kerbside strip beyond the last lane (city 2.4 m → 12.3 m kerb to kerb, avenues 0.6 m); `edgeOf(p)`, `lanesOfPt` now by road type. Junction box `B = hw + cornerR(hw)` (9 m, 12 m on big roads) with **rounded kerb corners** (arc tangent to both kerb lines, pavement + kerb drawn round it; `WORLD.corners` paths with `c`, `R`, `W`). Rules: `cornerKerb()` (pavement fine / wall on the corner pavement); beside a road the pavement is judged up to the junction (`nearCorner` only at the very end of a road). Dashed lane-edge line on city streets. **Turning circle**: `KMAX` (sedan 4.6 m radius, scaled by car `steer`) — before, the car could pivot almost on the spot at walking pace. **Driving aids** (`AIDS`, `initAids`, `updateAids`, setting `SET.aids`, pause → "Driving aids"): wheel-path lines from the bumper you drive towards (forward/reverse, `previewK()`), drawn over the car below ~30 km/h; parking-style sensor (`kerbDist` + `carDist` from the 4 car corners): lines amber < 0.8 m / red < 0.35 m, red screen edge (`#prox`), beeps faster when closer. Owner attached Kenney City Kit Roads / Commercial / Suburban (CC0) for the art pass — not yet used (unzipped only in the sandbox; ask again in a new chat).

## AGREED UPDATE PLAN (owner, 3 Dec 2026) — one go-ahead per update, no back-and-forth, tests once at the end, ≤3 screenshots, 5-line report
1. **Your car first** (owner: "my own car's experience top notch before city graphics or other cars"): player car exterior (glossy paint + reflections, real glass, glowing head/brake/indicator lights, rims, mirrors, plates), richer cockpit per car (live speed/rev gauges, indicator lamps, better wheel), steering feel (response curve, speed-sensitive steering, return-to-centre, dead zone), indicator tick sound. Owner then sends a screen recording for fine-tuning.
2. City art: Kenney City Kit Roads/Commercial/Suburban (owner attached the zips 3 Dec; re-attach in a new chat) — kit buildings, villas with walls, street props.
3. Traffic cars + lighting (same material upgrade for AI cars, tone/colour, soft shadows).
4. Phone speed: FPS counter in test mode, owner reports, tune.
Then: parking-lot mode, calm police.
- **AGREED PLAN (owner, 3 Dec, later)**: Phase 1 web = settle gameplay: v0.35 Feel (done) · v0.36 City (done; map + destination picker/GPS route, street addresses = number from distance along a street, odd/even sides, random spots — buildings stay reused; Al-Habib Press placeholder with the owner's logo (Bengali 'আল হাবীব' lettering, orange/black; cut from the owner's design if no PNG) + palace placeholder with garage; free-drive jobs: food delivery from restaurants to addresses, hitchhikers who must be picked up legally; stars not money) · v0.38 Controls (done: pedals, steering, tilt, cockpit mirrors, gearbox, good-job chime, vibration, practice ground) · next v0.39 engine recordings per car type (4-cyl, V6, diesel; V8 stays on the CLS) · v0.40 Licence (driving test) · v0.37 Highway (done; data-driven corridor system; Jeddah→desert ~12 km, 4 lanes each way + shoulder, limits 100/120/140/none changing one step at a time with warning signs, never sudden drops; exit loop + end interchange back to the city; ramps step 100→80→70; highway traffic with AI lane changes/overtaking/trucks right/tailgaters/merging; rules: no overtaking on the right, keep right, 2-second gap, minimum speed). Phase 2: move to Godot (4–6 updates to parity; web stays live). Phase 3 Godot polish: hero interiors, majestic palace, Al-Habib Press, city art, lighting, parking lot. Phase 4: intercity highways (same corridor system, shortened 15–40 km) to Makkah (checkpoint + Muslims-only signs), Madinah, Al-Qassim, Riyadh, Tabuk, each entering a city district. No art/polish on the web any more. Chase-camera work is on hold (owner).
- 3 Dec 2026, sdz-31: **your car**. Lights `P.beam` 0 off / 1 low / 2 high (💡 chip or L cycles), **Flash** button 🔦 (hold, `IN.flash`, key F) = high beam while held, **hazard** ⚠ (`P.haz`, key G; both indicators blink; not a turn signal for the rules). `applyLights()` sets spotlight reach/angle per beam + headlamp glow sprites (`HGLOW`, chase view only). New mistake `highbeam` (rules.js): high beam (not a flash) at night with an oncoming car < 150 m for 3 s; test in tools/free.js using new hook `SDZ.tfPut(edgeId, s, dir, lane)`. Indicator relay tick sound (`tick()`). `MYCAR` section: glossy paint (MeshStandard + small PMREM sky reflection map `makeEnv()`), a modelled **bonnet** (crowned panel, crease, cowl, wipers) shown in driver/bonnet views where the low-poly shell + headlamp boxes + indicator cubes are hidden, **instrument cluster** canvas (speedometer, rev counter from `engineRpm()`, digital speed, gear, indicator/beam/hazard/belt/parking-sensor lamps) redrawn 15×/s in driver view; steering wheel lowered so the cluster shows above it. **Steering**: wheel dead zone + soft centre (`shape()`), buttons build up while held (tap = small correction, `STB`), quicker return to centre at speed.
- NEXT (owner, 3 Dec): map with fixed named places (mall, hospital, mosque, school, airport road…), pick a destination + route planning; find more high-quality free (CC0) resources. Then city art with the Kenney City Kits.

## NEW NAME (owner, 3 Dec 2026) — DONE in v0.41
Title: **Road to KSA: Rukhsa** (Rukhsa = licence). Credit line: **By Hisan Enterprises** (Hisan with seen, not swad). Change: <title>, manifest name/short_name, menu heading, Android app label (native/), README. Keep the URL/repo name (installed app keeps working).
Main screen look (owner): very dark forest green background, the title as the main heading, "Hisan Enterprises" small underneath, humble and quiet (no flashy effects).
Also planned (Godot, with the licence test): Saudi-style **licence points** — each fine adds points, 24 points = licence suspended (retake the test); without a licence only private ground (palace, practice ground) is legal; public roads = heavy fine + sent home; missions, jobs, highway locked until you pass.

## OWNER NOTES 3 (3 Dec night, playing v0.40) — DONE in v0.41
1. Leaving the palace: the gate opens with just a **honk** (no MAMU shout needed from inside).
2. Entering: the 📢 MAMU button shows only when the car **faces the gate** (stopped outside, nose towards it).
3. Controls: gear button + brake pedal on the same side = awkward. Make the **gear shifter simpler and thinner and move it to the steering side**; move the **quick-look buttons to the pedal side, above the pedals**. Quick look must stay turned **until the button is released** (check it never snaps back early while held).
(more notes may follow; also apply NEW NAME + main screen look in the same release)

## OWNER NOTES 2 (3 Dec evening) — collected, owner lets Claude decide web-now vs Godot; do the small web items together, then Godot
**Web, next small update (v0.40): — ALL DONE in v0.40 (see work log)**
- Gas pedal hold point at real-car levels (pedal to hold 30/50/80/100/120 km/h ≈ 10/14/22/29/36 %): part-throttle loss that grows with speed, L(v) = 0.6·min(1, v/28)^0.7 m/s² × (1 − g), zero at standstill (creep and pull-away unchanged), both physics models + Jolt shadow.
- Highway driver personalities (owner's nephew): polite ~15 % move right on their own; normal ~78 % move only when you flash or honk; stubborn ~7 % never move (lesson: stay patient, passing on the right = fine).
- Palace name: **Qasr Hisan al-Mamu** (Arabic sign قصر حسان المامو; English "QASR HISAN AL-MAMU — Uncle Hisan's Palace"; Mamu = uncle, owner's family nickname). The lawn in front = **Diwan**, future meeting point; free drive starts there.
- **Mamu gate**: real closed gate at the palace entrance; a "Mamu" button pops up only when your car stands at the gate (slow, close); press → chime, gate slides open, welcome sign, closes behind you; works from inside too. Later (multiplayer): a guest pressing Mamu pings the host ("X is at the gate").
- Behind the scenes: game data (cars, rules, signs, map, missions, tuning) into shared JSON files for Godot.
- Off-road (owner): no more "You drove off the road" accident / reset when you leave a rural road or highway into the sand — the car slows in the sand (drag stays), a small chip says "Return to the road"; only city kerbs/walls and the map edge still stop you. (Web v0.40.)
- **Garage bug (v0.39)**: tapping a car (or colour) reloads but you land on the main menu — cause: boot() is async and sets state "menu" at its end (18-boot.js line ~35) AFTER the `sdz.garage` sessionStorage check opened the garage. Fix: open the garage at the end of boot (after `#loading` hides). Owner wants: tapping a car only makes it the default and you STAY in the garage; you choose yourself → Back to menu or Test drive.
- **Quick-look buttons** (owner): two buttons near the wheel, like the signal buttons (👀◀ / ▶👀): hold = turn your head left/right (LOOK.target ±~1.4 rad), release = back. For STOP signs ("look both ways before pulling off"). Licence test later can check you looked both ways at STOP.
- **The Grand Mamu Gate** (owner's name for it — not just "Mamu gate"): grand entrance gate of Qasr Hisan al-Mamu.
- **Mamu button look** (owner): shouting/mic icon on it — "📢 MAMU!" (megaphone); pressing it plays a shout "Mamu!" before the gate opens. Best: a real voice clip recorded by the owner/nephews (own recording, no licence issue); fallback a short synth call.
- **Mamu shouts — owner's own recordings** (Drive folder: "Mamu Button attempt 1–4.wav", 48 kHz stereo, 2.4 / 3.0 / 3.8 / 4.2 s; ids 11tvawgQwXPptZoYx45BxrBbG5cmu3ZMc, 1YNCz78D9fl8RFgi9-VIaubA_4GVQYlAy, 1GWjcfFGyMBF0Fof5nC6gcRZSm8sZFbFW, 1mINedioXFkjFBLMvS2Bhf_oQyybR9x0R). Convert to small mono .ogg (audio/mamu-1..4.ogg). Escalation per press: shout 1 → gate opens 20 %; else the next press plays shout 2 → opens 40 %; shout 3 → opens 40 %; shout 4 → gate opens at once (owner changed 2 and 3 from 70 % to 40 % — more fun). The gate opens after the shout finishes; the button shows which attempt is next; counter resets once the gate opened or you drive away.
- **Bigger palace grounds** (owner): big enough for everything planned — in FRONT of the palace the Diwan lawn / meeting point (gate → forecourt → Diwan → palace); BEHIND the palace a very large open space reserved for future stuff (garage, own test/parking course, 4x4 start, multiplayer games…). Check the block east of Al-Mohammadiyah St (palace now X 545–780, Y 230–525) and grow it (e.g. to the next big roads) without breaking the city roads/missions.
- **Pause / settings menu reorganised** (owner: one long list, tiring to scroll): group into tabs or sections — e.g. Drive (resume, restart, back to road, end drive), Controls (steering control, lock, sensitivity, return, side, tilt, edit controls), View (camera, mirrors, aids, cards), Sound & feel (sound, chimes, vibration), Graphics (quality, textures, time of day, FPS), Physics. Most-used on top, no long scrolling.
- Later (Godot): a **desert off-road area** with dunes and a **4x4** car (new garage car) to drive there freely.
**Web, after that:** v0.41 Licence (parking parallel/perpendicular/reverse between cones, hill start, start/secure routine: key, P, belt; pass/fail).
**Godot (decided there, not on the web):** cockpit/bonnet look (bonnet cam using the real car model — skipped on web on purpose), interiors, graphics, lighting, performance (owner's phone 32–35 fps on lowest), per-car engine recordings can be prepared any time (files reusable).
- Godot v1.0: parity + better graphics + 60 fps + **auto-updater**: content pack (.pck) checked at start, downloads in the background, "Update ready: Restart now / Later" (never mid-drive); new APK only for engine changes ("New app version" prompt with download link); Settings → "Check for updates"; multiplayer rooms require the same version.
- Godot v1.1 "Together": private room codes (no public lobby, no chat — nephews are kids), meet on the Diwan lawn at Qasr Hisan al-Mamu, each player's car shared ~10–15×/s (position, lights, indicators, horn), traffic and fines stay per-player at first; needs a small relay service usable by web and Godot.
- Owner's nephew is reviewing the game; first version kept at /old/first/ for comparison.

## OWNER NOTES (3 Dec, after v0.38) — items 1–4 DONE in v0.39
- **v0.39 (small)**: gas pedal fix — creep in D (~6–8 km/h with no gas, like a real automatic's biting point), pedal ≈ linear power, no part-throttle drag (engine braking only when fully off the gas); sedan test showed the bottom ~35 % of the pedal did nothing. Remove the black line (top border of #cockpit). Steering: owner happy with 540° 'real car' for now.
- **Organize the messy menu** (mission list / settings), and tidy up the **practice ground** and the **trail**.
- FPS 35 on 'lowest' on the owner's phone (< 55 agreed limit) → suggested: after v0.39 start the Godot move; Licence test becomes the first big Godot feature (owner to decide).
- Engine recordings per car type (4-cyl / V6-5cyl / diesel) can wait — reusable in Godot. First version kept at /old/first/ for comparison (owner's nephew is reviewing).

## TRANSFER NOTE (3 Dec 2026, end of chat) — read this first in the new chat
State: live version **sdz-31**; Android app = Capacitor shell loading the live site (auto-updates; APK link https://github.com/Hisanbr/saudi-drive/releases/download/app/SaudiDrive.apk).
Owner decisions since the plan above:
- **Discussion-only by default**: build only after an explicit "go" for a named update. Usage is tight (Pro plan) — work efficiently, but do NOT ask the owner to track or report usage (owner dropped that).
- **Art direction**: leave low-poly; aim for clean mid/high-poly ("not GTA-perfect, not slop"). **Download budget 100 MB** (stream + cache; Low/Med/High texture settings; LODs for traffic/buildings).
- **Calm police dropped.** Chase-camera work on hold.
- **Priority order now**: 1) **hero car in high quality** (30–60k tris, 2K textures, modelled interior, recorded engine loops, HDRI reflections; keep sdz-31 lights/dashboard/steering features on the new model); 2) **map**: fixed named places + destination picker + route planning (optional later: real Jeddah from OpenStreetMap, ODbL credit line); 3) city art (Kenney City Kits Roads/Commercial/Suburban — owner must re-attach the zips; + Poly Haven/ambientCG 2K textures); 4) traffic cars + lighting; 5) phone FPS tuning; 6) steering fine-tune from owner's screen recording; 7) parking-lot mode. Later: a **home base** (neighbourhood, house, garage for the owner and his nephews).
- **Waiting on the owner**: 2–3 Sketchfab car links (check licence: CC0 or CC-BY with in-game credit; tris; interior) before downloading; Poly Haven HDRIs at 2K HDR: kloofendal_43d_clear (day), venice_sunset (sunset), one night sky.
Resource list given to the owner: Poly Haven (HDRIs/textures, CC0), ambientCG (CC0), Sketchfab downloadable (check each licence), CGTrader "Low-Poly Car No.1", Cosmo Low Poly Cars, rg-poly "Cars – Low Poly Massive" (CC0), Quaternius Downtown City MegaKit + Buildings Pack, Retro Modular House Pack (CC0), muted.io Performance Cars engine sounds (CC0). Avoid Poliigon (mostly paid). No assets ripped from other games (owner offered the Dr. Driving APK — declined, copyright).
- **Assets** (3 Dec 2026): owner's Google Drive folder "all in one, not sorted": https://drive.google.com/drive/folders/1EbFEMCOfK4nEHWYsmlP6lCAtL9Ojdsb9 — use the Google Drive connector to list/download (zips as uploaded; models mostly .glb). Sort into the repo yourself (models/, textures/, skies/, audio/); don't ask the owner to organise. If a file is too big for the connector, ask the owner to attach just that file. Check every licence before using a model.

## STATE AFTER UPDATE 0 (sdz-32, 3 Dec 2026) — read this first
- Update 0 (foundation) is DONE and live: modules (js/src), Jolt physics (default), assets + quality setting, HDR sky light, PBR ground textures, sunset, places file. Details in "Engine notes".
- Owner decision 3 Dec: **the game will never be sold** (personal hobby). Non-commercial (CC-BY-NC) assets are therefore OK with a credit line; "personal use only" assets are still not OK while the repo + site are public.
- **NEXT = Update 1, hero car** (owner's list): high-quality player car + keep sdz-31 lights/cluster/steering features, **working left + right door mirrors** (rendered like the rear-view mirror, on/off setting, lower refresh on phones), HDRI reflections already in place.
- Hero-car candidates in the owner's Drive folder: Mercedes CLS 63 (vecarz, 6.5 MB glb — vecarz publishes on Sketchfab as CC-BY, not yet confirmed for this car), Chevrolet Colorado ZR2 (7.9–9.3 MB), Pontiac GTO 1965, "dirty car", Porsche 911 (21 MB, too heavy), Ford F-150 Raptor (42 MB zip), lowpoly_cars_free (traffic). **Licences**: the Drive folder is link-shared — download straight from the shell: `curl -L "https://drive.usercontent.google.com/download?id=<FILE_ID>&export=download&confirm=t"` (file ids from the Drive connector's search). Sketchfab GLBs carry author/licence/source in asset.extras.
- The 2K sky HDRs in Drive are not needed (1K is used: reflections are blurred anyway); 4K EXRs can be deleted.

## ENGINE DECISION + UPDATE 0 (owner approved, 3 Dec 2026) — this is the owner's long-term hobby project: build for the future
- **Stay on three.js/web now; no Godot rewrite.** Build a solid foundation here. Godot only if a real limit appears (phone FPS at Medium after the art upgrades, or the home base needing interiors/editor tools). Keep everything portable: assets as .glb, all game data (roads, places, signs, limits, fines, missions, car specs) in plain data files, logic in clean modules → a later port is a translation, not a restart.
- **UPDATE 0 = FOUNDATION (heavy; do before the hero car)**:
  1. Split js/game.js (~2.5k lines) into modules: car/physics, world/scenery, traffic, rules, camera, UI/HUD, map/places, audio, aids. Keep `window.SDZ` hooks + all tests passing.
  2. **Physics: Jolt** via JoltPhysics.js (MIT, WASM; `WheeledVehicleController`: suspension, tyre grip, weight transfer, gears, differential). Bundle the WASM locally (offline app). Car character from real numbers per garage car. Rule: responsive beats realistic — tune so the car reacts instantly; keep the current turning circle feel (KMAX) as a target. Autopilot + every rule test must still finish with zero fines. Biggest risk of Update 0. (Rapier ray-cast vehicle = lighter fallback.)
  3. Asset system: background loading + cache (service worker), quality setting Low/Medium/High (1K/2K textures, shadow size, draw distance), LODs for traffic/buildings. Budget 100 MB total.
  4. Real materials: HDRI sky lighting + reflections (owner's Poly Haven skies: kloofendal_43d_clear day, venice_sunset, a night one), PBR road/kerb/pavement/wall textures from the owner's Drive folder.
  5. Places data file (named destinations) ready for the map update.
- Then: 1 hero car (high quality) → 2 map/places/destination picker → 3 city art → 4 traffic + lighting → 5 phone FPS → 6 steering fine-tune → 7 parking lot.
