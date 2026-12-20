/* =====================================================================
   CARS (garage)  —  each car has its own shape, handling and engine sound. Edit freely.
   ---------------------------------------------------------------------
   side:  outline seen from the side, [forward metres (+ = front), height], drawn round and extruded to 'width'
   glass: outline of the windows (dark), same coordinates
   wheels: [front axle, rear axle] in 3D-model z (front axle negative), wr = wheel radius
   seat:  driver's eye height (metres)          len: length (for collisions, signals)
   accel: strongest pull in m/s² (0–100 km/h ≈ 28 / accel seconds)    top: top speed km/h
   fade (#22): share of the pull an everyday car loses between 100 km/h and its top (0 = sports car; 0.4 = sedan: ~165 flat out)
   mass: kg (Jolt physics)
   brake: full braking in m/s²     steer: turning (1 = normal)     roll: body lean (1 = normal)
   model: Kenney Car Kit file in models/ (CC0) used for the 3D look; the outline above is the fallback if it can't load
   lo: lighter copy of the hero model for phones (v0.42, tools: gltf-transform simplify --ratio 0.25 --error 0.004 then meshopt)
   sound: base = engine pitch, rough = harshness 0..1, kpr = km/h per 1000 rpm in each gear (v0.39; tall top gears like real cars), idle + redline rpm, engine = Godot's own engine loops (audio/eng-<engine>-low/high.ogg, made by tools/engine-synth.py; none = the recorded V8),
          pops = crackles on lift-off 0..1, turbo = whistle + blow-off 0..1
          v0.95 real recordings (tools/sound-pack.py, sources in docs/CREDITS.md): loops = engine loops [{f: audio/<f>.wav, rpm}] crossfaded
          by rpm (replaces engine), start = starter + catch recording (audio/<start>.ogg), crank = seconds from the key to the catch,
          stop = shut-off recording (none = the engine runs down by itself), horn = held horn audio/<horn>.wav, hornLoop = where its loop starts (s)
   locked: (v0.85) a garage slot shown as a silhouette ("coming soon"), not drivable; silhouette = textures/ui/<name>.png
   hero.traffic: (v0.85) the light traffic version of the hero model (models/traffic/*.glb, made by tools/car-prep.mjs: no interior,
          simplified, recomputed normals); traffic cars are the garage's hero cars (js/tuning.js traffic.mix)
   hero:  a detailed 3D model (models/hero/*.glb, compressed) used for YOUR car: front = which way the model faces,
          wheels / tyre / paint / glass / lights = material-name patterns, lamps = [x, y] of head/tail lamps as a share of width/height
          headLamps / tailLamps / indLamps = (Godot version) material patterns of the model's own lamp glass, lit by the game
   ===================================================================== */
window.CARS = {
  cls: {
    name: "Mercedes CLS 63", note: "Your car. Twin-turbo V8 sports sedan: quick, sharp, sounds great — and fines still cost the same.", model: "sedan",
    hero: { file: "hero/cls63.glb", lo: "hero/cls63-lo.glb", front: "-z", wheels: "WHEELS|TIRES", tyre: "TIRES", paint: "^PAINT$", glass: "^GLASS$", lights: "^LIGHTS$",
      lamps: { front: [0.34, 0.52], rear: [0.37, 0.62] }, traffic: "traffic/cls63.glb", credit: "Mersedes CLS 63 by Nic / vecarz (sketchfab.com/heynic), CC BY-SA 4.0" },
    width: 1.88, len: 4.95, seat: 1.15, wr: 0.332, wheels: [-1.57, 1.3],
    side: [[2.4, 0.3], [2.45, 0.6], [2.3, 0.8], [1.1, 0.92], [0.35, 1.38], [-0.7, 1.41], [-1.5, 1.0], [-2.3, 0.95], [-2.45, 0.62], [-2.4, 0.3]],
    glass: [[1.06, 0.95], [0.36, 1.37], [-0.68, 1.4], [-1.46, 1.0], [-1.46, 0.95], [1.06, 0.94]],
    mass: 1900, accel: 5.0, top: 250, brake: 10.5, steer: 1.05, roll: 0.75,
    sound: { base: 0.92, rough: 0.35, kpr: [0, 8.5, 13.5, 20, 28, 37, 47, 58], idle: 700, redline: 6800, pops: 0.8, turbo: 1,
      start: "start-v8", crank: 0.7, horn: "horn-cls", hornLoop: 0.135 },
  },
  sedan: {
    name: "Family sedan", note: "Toyota Camry. Smooth and balanced: the everyday Saudi car.", model: "sedan",
    hero: { file: "hero/camry06.glb", front: "+z", cabin: false, cabinFrom: "cls", eye: [-0.02, 0.38], wheels: "^(tyre|rims)$", tyre: "^tyre$", paint: "^BODY_PAINT$", glass: "^glass_window$", lights: "^(light|glass_lamp_front)$",
      lamps: { front: [0.34, 0.48], rear: [0.36, 0.64] }, headLamps: "^(glass_lamp_front|light)$", tailLamps: "^(rear_lamp|light_red|glass_lamp_rear|glass_lamp_red)$", indLamps: "^(light_signal|light_signal_front)$", traffic: "traffic/camry06.glb", credit: "2006 Toyota Camry 2.4G Dignis Edition by tonielpro520 (sketchfab.com/tonielpro520), CC BY 4.0" },
    width: 1.82, len: 4.81, seat: 1.3, wr: 0.33, wheels: [-1.45, 1.32],
    side: [[2.25, 0.32], [2.3, 0.62], [2.18, 0.84], [1.12, 0.97], [0.38, 1.44], [-0.62, 1.47], [-1.38, 1.03], [-2.08, 0.99], [-2.24, 0.66], [-2.2, 0.32]],
    glass: [[1.08, 1.0], [0.36, 1.43], [-0.6, 1.46], [-1.34, 1.04], [-1.34, 0.99], [1.08, 0.99]],
    mass: 1450, accel: 3.2, top: 185, fade: 0.4, brake: 9.5, steer: 1.0, roll: 1.0,
    sound: { base: 1.0, rough: 0.3, kpr: [0, 8, 14.5, 21.5, 30, 40, 52], idle: 750, redline: 6200, engine: "i4",
      loops: [{ f: "cam-0", rpm: 749.2 }, { f: "cam-1", rpm: 1885.3 }, { f: "cam-2", rpm: 3062.5 }, { f: "cam-3", rpm: 4439.6 }, { f: "cam-4", rpm: 5802.6 }, { f: "cam-5", rpm: 6908.6 }],
      start: "start-cam", crank: 0.9, stop: "stop-cam", horn: "horn-cam", hornLoop: 0.07 },
  },
  hatch: {
    locked: true, silhouette: "silhouette-hatch",   // v0.85: Kenney model removed; a proper model comes after v1.0
    name: "Small hatchback", note: "Yaris-style. Light, nimble, easy to park; runs out of breath on the highway.", model: "hatchback-sports",
    width: 1.72, len: 4.0, seat: 1.25, wr: 0.32, wheels: [-1.28, 1.28],
    side: [[1.95, 0.32], [2.0, 0.6], [1.9, 0.82], [1.0, 0.95], [0.3, 1.45], [-1.3, 1.48], [-1.95, 1.2], [-2.0, 0.62], [-1.95, 0.32]],
    glass: [[0.95, 0.98], [0.32, 1.43], [-1.25, 1.46], [-1.86, 1.17], [-1.86, 0.98]],
    mass: 1100, accel: 2.8, top: 170, fade: 0.4, brake: 9.2, steer: 1.18, roll: 0.9,
    sound: { base: 1.3, rough: 0.45, kpr: [0, 7.5, 13, 19.5, 27, 35, 44], idle: 800, redline: 6800, pops: 0.2, turbo: 0, engine: "i4s" },
  },
  suv: {
    locked: true, silhouette: "silhouette-suv",     // v0.85: Kenney model removed; a proper model comes after v1.0
    name: "Big SUV", note: "Land Cruiser-style. Strong V8, sits high, leans in turns, long to stop and to park.", model: "suv",
    width: 1.98, len: 4.95, seat: 1.68, wr: 0.42, wheels: [-1.5, 1.45],
    side: [[2.4, 0.45], [2.45, 0.82], [2.35, 1.08], [1.3, 1.18], [0.65, 1.82], [-1.95, 1.87], [-2.4, 1.76], [-2.47, 0.82], [-2.42, 0.45]],
    glass: [[1.25, 1.21], [0.67, 1.8], [-1.9, 1.84], [-2.32, 1.72], [-2.32, 1.2]],
    mass: 2600, accel: 3.0, top: 195, fade: 0.4, brake: 8.4, steer: 0.86, roll: 1.55,
    sound: { base: 0.78, rough: 0.55, kpr: [0, 8, 14, 21, 29, 38, 50], idle: 700, redline: 5600, pops: 0.3, turbo: 0.2, engine: "v8t" },
  },
  pickup: {
    name: "Chevrolet Colorado ZR2", note: "Off-road pickup with a turbo diesel: slow to pull away, long and wide, a heavy foot on the brake.", model: "truck",
    hero: { file: "hero/colorado-zr2.glb", lo: "hero/colorado-zr2-lo.glb", front: "+z", seatEye: [-0.14, -0.06], wheels: "Tire|Rim|RimBadge", tyre: "Tire", paint: "CarPaint_Max1$", glass: "Glass_Window(Front|Surround)",
      lamps: { front: [0.36, 0.6], rear: [0.3, 0.74] }, headLamps: "LightGlassNormal_Clear", tailLamps: "LightGlassNormal_OuterRed", indLamps: "LightGlassNormal_Orange", traffic: "traffic/colorado-zr2.glb", credit: "Chevrolet Colorado ZR2 by Outlaw Games (sketchfab.com/Outlaw_Games), CC BY-NC 4.0" },
    width: 1.9, len: 5.4, seat: 1.62, wr: 0.377, wheels: [-1.74, 1.51],
    side: [[2.62, 0.46], [2.67, 0.86], [2.52, 1.08], [1.42, 1.16], [0.86, 1.8], [-0.52, 1.84], [-0.62, 1.16], [-2.66, 1.16], [-2.72, 0.86], [-2.66, 0.46]],
    glass: [[1.36, 1.19], [0.88, 1.77], [-0.47, 1.8], [-0.56, 1.19]],
    mass: 2100, accel: 2.4, top: 165, fade: 0.4, brake: 8.0, steer: 0.8, roll: 1.35,
    sound: { base: 0.62, rough: 0.75, kpr: [0, 9, 16, 24, 34, 46, 60], idle: 750, redline: 4300, pops: 0, turbo: 0.7, engine: "d4",
      loops: [{ f: "dsl-0", rpm: 623.9 }, { f: "dsl-1", rpm: 2511.6 }],
      start: "start-dsl", crank: 1.7, stop: "stop-dsl", horn: "horn-dsl", hornLoop: 0.135 },
  },
};
window.CAR_COLORS = [0xf7f7f7, 0xc9ced3, 0x22262b, 0xb8322f, 0x2f5fa8, 0xd8c3a0];
// extra traffic looks (Kenney models): key = which car above gives size/handling, keep = keep the model's own paint
window.TRAFFIC_LOOKS = [
  { key: "sedan", model: "taxi", keep: true },
  { key: "suv", model: "van" },
  { key: "suv", model: "suv-luxury" },
];
