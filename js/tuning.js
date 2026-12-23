/* =====================================================================
   TUNING (v0.40) — numbers the engine reads, kept out of the code so they can be changed (and shared with Godot
   through data/tuning.json, written by tools/export-data.js).
   ===================================================================== */
window.TUNING = {
  pedal: {
    gasExp: 0.9,          // power = pedal ^ gasExp (≈ straight line, like drive-by-wire)
    creepKmh: 7,          // an automatic in D / R rolls at ~6–8 km/h with the brake released
    // part-throttle loss (pumping + friction while the foot is on the pedal): L(v) = holdMax · min(1, v / holdV) ^ holdExp
    // m/s² × (1 − throttle). Zero at standstill. Gives real-car hold points: 30/50/80/100/120 km/h ≈ 10/14/22/29/36 % pedal.
    holdMax: 0.6, holdV: 28, holdExp: 0.7,
  },
  highway: {
    // driver personalities on the freeway (shares add up to 1)
    polite: 0.15,         // move right on their own when there is room
    normal: 0.78,         // stay in their lane; move right when you flash or honk behind them (or after a long while)
    stubborn: 0.07,       // never move: stay patient, passing on the right is a fine
    normalDrift: [45, 90] // seconds before a 'normal' driver drifts right on their own
  },
  fines: {
    pulseSar: 1500,       // free drive: total fines (lowest amounts) above this make the screen edges pulse red (owner, Dec 2026)
    pulseOn: false,       // g5-b (owner note 4): red edge off until the economy (paying fines) arrives
    cleanKmSar: 50,       // v0.90: the saved open-world fines shrink by this much per clean km (no fine, no mistake)
    impoundSar: 5000,     // later (progression): the car is impounded above this
    // licence points per fine, by the fine's top amount (SAR): small <= 500, medium <= 2000, big above. Licence suspended at suspendAt.
    points: { small: 2, medium: 4, big: 8, suspendAt: 24 },
  },
  crossings: {
    // pedestrian crossings have their own lights (owner, Dec 2026): cars green, amber, then red while people walk across
    green: 26, amber: 3, walkSpeed: 1.3,   // seconds, seconds, metres per second (red lasts as long as crossing the road takes + 3 s)
  },
  view: {
    quickLook: 1.0,       // quick-look buttons turn the head this far (radians, ~57°): enough to see both sides of a crossing (owner, Dec 2026; web uses 1.4)
    // g5-b (owner note 3): chase camera distance = (base + car length · perLen) · the Chase distance setting
    chaseBase: 4.9, chasePerLen: 0.42, chaseH: 2.55,
    // g5-b (owner note 7): body lean was ~2–3× a real saloon's (≈ 0.25–0.4° per m/s² of side force). Radians per m/s².
    leanRoll: 0.0045, leanPitch: 0.003, leanMax: 0.04, camRoll: 0.0025,
    // g5-b: reverse camera picture (bottom centre while in R): field of view, height share of the screen
    rearCamFov: 78, rearCamH: 0.34,
    // g5-b (owner note 6): sand drag next to a town street (× the desert sand drag)
    sandTown: 0.35,
  },
  steer: {
    // v0.95 (owner, g5-b: "steering too quick even at low speed, micro adjustments hard"): the touch wheel turns
    // lockPhone degrees each way to full lock (was 270; real cars ~450–540), and a soft centre: what the wheels get =
    // v·(1 − centreSoft) + v³·centreSoft (small turns of the wheel give finer steering, full lock stays full lock)
    lockPhone: 450, lockPc: 540, centreSoft: 0.4,
    // g24 (owner: "steering should behave different at high speed, like a real car"). What real cars do and what the
    // game copies (CryEngine handling v0SteerMax/kvSteerMax, BeamNG / GDSim steering assists, Marco Monster tyre limit):
    //  1. tyres have a limit: side force grows with the wheel, up to `grip` (m/s², ~0.85 g on dry asphalt). Asking for
    //     more makes the FRONT slide (understeer / "ploughing"): the car turns LESS (down to 1 − plough) the more you
    //     crank past the limit, the tyres squeal and the slide scrubs speed off (`scrub` × the extra force)
    //  2. braking loads the front tyres (a little more turn), gas unloads them (a little less): brakeTurn / gasTurn
    //  3. at speed the car takes a moment to start turning (tyres build side force, the body rolls first):
    //     yaw lag = yawLag0 + yawLagV · speed (s) -> ~0.07 s in town, ~0.17 s at 120 km/h
    // #22 drift (owner: "add drift but not too much"): past the limit above driftKmh the rear steps out up to driftMax rad
    // (eases in at driftIn /s, back at driftOut /s; counter-steer catches it faster); driftScrub = speed lost sideways
    driftMax: 0.2, driftKmh: 40, driftIn: 2.5, driftOut: 2.0, driftScrub: 1.4,
    grip: 8.5, plough: 0.14, ploughSpan: 0.8, scrub: 0.35, brakeTurn: 0.06, gasTurn: 0.05, yawLag0: 0.03, yawLagV: 0.0042,
    // controller / keyboard wheel (not the touch wheel, which is your own hand): turn-in rate (lock per s) slows with
    // speed, the wheel comes back / counter-steers faster than it turns in (GDSim "speed assist"), self-centring grows
    // with speed. Shift (keyboard) = fine steering x fineK.
    // #23 stick / keys -> bend: full stick = the tightest circle in town, padLat x the tyre limit at speed (the last ~7 %
    // slides); padLin0 / padLin1 = straight part of the curve at 0 / 60+ km/h (rest is cubic; lower = finer middle)
    padRate: 2.6, padRateV: 0.035, padBack: 2.0, padBackV: 0.012, padLat: 1.2, padLin0: 0.4, padLin1: 0.2, fineK: 0.4,
  },
  carLook: {
    // v0.85 car look standard (owner, Dec 2026): "clean and solid", satin paint — NOT Forza/NFS gloss. One shared paint
    // shader (godot/shaders/car_*.gdshader): soft highlight + a subtle baked studio sheen, no mirror reflections.
    rough: 0.42,          // paint roughness (0 = mirror, 1 = chalk)
    metal: 0.12,          // paint metallic
    sheen: 0.3,           // strength of the baked studio reflection (sky above, ground below, a soft horizon line)
    env: { day: 1.0, sunset: 0.65, night: 0.12 },   // sheen by time of day
    sky: [0.78, 0.86, 0.96], ground: [0.32, 0.29, 0.26],
  },
  night: {
    // #21 night lighting (godot/shaders/nightlight.gdshaderinc): how strongly the street lamps' light map and your
    // headlights light the city (added as albedo x light; asphalt gets x2.3 more, the eye adapts to a dark road)
    street: 1.5, head: 2.1,
  },
  traffic: {
    // v0.85 traffic: the garage's hero cars drive around you (owner: "I'm not jealous")
    max: { pc: 24, phone: 16 },   // cars around you at "Normal" density (setting Traffic: Light ×0.5, Busy ×1.4)
    spawn: [120, 380], despawn: 480, spawnNear: 40,   // metres from you
    seen: [330, 75],      // v0.90 (owner note 14): ahead of you (within ±75°) and closer than 330 m cars never appear or vanish
    mix: [["sedan", 0.58], ["taxi", 0.08], ["pickup", 0.27], ["cls", 0.07]],   // taxi = white Camry with a roof sign (all 3 garage models drive in traffic)
    // g30 "Look" (owner: colourful traffic): the Saudi street palette, weighted like a real Jeddah street — mostly white,
    // then silver / grey / black, a few red, blue, sand, dark green and maroon (one pick per car, repeats = weight)
    colors: ["#f2f2f0", "#f2f2f0", "#f4f3ef", "#eeeeea", "#f2f2f0", "#f0f0ec", "#f2f2f0", "#f5f5f2",
             "#c4c9ce", "#bfc4c9", "#c9ccd0", "#b8bdc2", "#8f969d", "#9aa1a8", "#7d848b",
             "#1d2024", "#2a2e33", "#16181b", "#a3231f", "#24467e", "#cbb894", "#c2ad86", "#2f4a3a", "#6b1e22"],
    honkAfter: 3,         // seconds you block a car at a green before it honks
    boxLeave: 20,         // gridlock breaker: a car stuck this long inside a junction quietly leaves
  },
  mamu: {
    // the Grand Mamu Gate: each press plays the next shout; after it, the gate opens with this chance (4th = always)
    chances: [0.2, 0.4, 0.4, 1],
  },
};
