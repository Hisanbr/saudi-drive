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
  },
  mamu: {
    // the Grand Mamu Gate: each press plays the next shout; after it, the gate opens with this chance (4th = always)
    chances: [0.2, 0.4, 0.4, 1],
  },
};
