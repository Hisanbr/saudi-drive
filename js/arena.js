/* =====================================================================
   COURTYARD ARENA (M5) — practice inside the palace walls (Godot reads data/arena.json).
   Local palace coordinates: lx east of the front wall, ly north of the drive centre (the arena is lx 72..192, ly -42..-138.6,
   its gate at the north-west corner). Heading 0 = north, clockwise (south = 180).
   Kinds of exercise:
     lesson     pass / retry, a small reward on the first pass
     challenge  bronze / silver / gold by ACCURACY only (never speed); each colour pays once ("pay")
     situation  pass / retry on the arena's little street (a traffic light, a pedestrian, a car pulling out)
     test       the combined course: every step in order, one try = one run; needed before missions 8 and 15
   Layouts: each exercise has a few presets; a run picks one and adds a small random change ("jitter"), so practice varies.
   Medal rules: a tier is reached when every metric is at or under its number (off/gap/maxoff metres, ang degrees,
   moves = driving pieces, a change of direction starts a new piece).
   ===================================================================== */
window.ARENA = {
  board: { x0: 73, x1: 83, y0: -52, y1: -44 },            // stop here (inside the arena gate) for the practice menu
  pay: { lesson: 20, situation: 30, test: 100, bronze: 20, silver: 30, gold: 50 },
  groups: [
    { key: "lesson", title: "Lessons", text: "Basic car control. Passed once = done (you can always practise again)." },
    { key: "challenge", title: "Challenges", text: "Parking and tight spaces. Bronze, silver or gold by accuracy, never by speed." },
    { key: "situation", title: "Situations", text: "A little street with a traffic light, a pedestrian and a car pulling out." },
    { key: "test", title: "Courtyard test", text: "One combined course. Needed before missions 8 and 15." }
  ],
  list: [
    // ---------------------------------------------------------------- lessons
    { id: "start", kind: "lesson", n: 1, title: "Smooth start and stop",
      how: "Stop in the green START zone of lane 1 facing south. Move off gently, then stop with your front bumper inside the STOP zone (between the two white lines, by the STOP board).",
      lane: { x: 90 } },   // uses the mission-1 lesson lane (missions.js `lesson`)
    { id: "reverse", kind: "lesson", n: 2, title: "Reversing straight",
      how: "Drive into lane 2 from the north and stop in the yellow box at its south end (facing south). Select R and reverse straight back between the cones into the box at the north end. Look in the mirrors / reverse camera.",
      lane: { x: 102, hw: 1.8, yN: -63, yS: -91, box: 2.2 },
      presets: [{ hw: 1.8 }, { hw: 1.7 }, { hw: 1.65 }], jitter: { hw: 0.05 } },
    { id: "slalom", kind: "lesson", n: 3, title: "Slalom",
      how: "Drive to the gold arrow at the north end of the cone row (station 3) and head south at walking pace (10–15 km/h). Weave: pass the first cone on either side, then switch sides at every cone — follow the dotted gold line. Touch no cone, then drive straight out past the last one.",
      line: { x: 116, y0: -56, cones: 5 },
      presets: [{ gap: 15 }, { gap: 13.5 }, { gap: 12.5 }], jitter: { gap: 0.6 }, minSide: 1.15, maxSide: 5.5 },
    // ---------------------------------------------------------------- challenges
    { id: "narrow", kind: "challenge", n: 4, title: "Narrow passage",
      how: "Drive south through the cone corridor without touching a cone. Keep the car centred.",
      corr: { x: 132, y0: -54, y1: -80, step: 2.6 },
      presets: [{ w: 2.9, jog: 0 }, { w: 2.75, jog: 0.6 }, { w: 2.7, jog: -0.6 }], jitter: { w: 0.05 },
      tiers: { gold: { maxoff: 0.12 }, silver: { maxoff: 0.25 }, bronze: {} } },
    { id: "threept", kind: "challenge", n: 5, title: "Three-point turn",
      how: "Stop in the start box (heading east on the right side of the painted street). Turn the car round to face west without a wheel touching the kerb lines. Fewest moves wins.",
      street: { x0: 124, x1: 150, yN: -100 },
      presets: [{ w: 9.0 }, { w: 8.6 }, { w: 8.2 }], jitter: { w: 0.1 },
      tiers: { gold: { moves: 3 }, silver: { moves: 5 }, bronze: { moves: 7 } } },
    { id: "bay", kind: "challenge", n: 6, title: "Bay parking",
      how: "Park nose-in in the bay marked yellow (south row), straight and centred, then select P.",
      row: { x0: 90, w: 2.7, count: 10, yBack: -137.6, depth: 5.5 },
      presets: [{ from: 2, to: 4 }, { from: 5, to: 7 }, { from: 3, to: 8 }],
      tiers: { gold: { off: 0.2, ang: 3, moves: 2 }, silver: { off: 0.4, ang: 7, moves: 4 }, bronze: {} } },
    { id: "angled", kind: "challenge", n: 7, title: "Angled parking",
      how: "Drive east along the south aisle and park nose-in in the angled bay marked yellow, then select P.",
      row: { x0: 134, step: 3.82, count: 11, yC: -133.0, w: 2.7, depth: 5.5, heading: 135 },
      presets: [{ from: 1, to: 3 }, { from: 4, to: 6 }, { from: 6, to: 9 }],
      tiers: { gold: { off: 0.2, ang: 3, moves: 2 }, silver: { off: 0.4, ang: 7, moves: 4 }, bronze: {} } },
    { id: "parallel", kind: "challenge", n: 8, title: "Parallel parking",
      how: "Drive south past the gap between the two parked cars, stop, select R and reverse into the gap next to the kerb. Straighten up, then select P.",
      kerb: { x: 176, y0: -52, y1: -112, yC: -82 },
      presets: [{ gap: 6.6 }, { gap: 6.2 }, { gap: 5.9 }], jitter: { gap: 0.1 },
      tiers: { gold: { gap: 0.3, ang: 3, moves: 3 }, silver: { gap: 0.5, ang: 6, moves: 5 }, bronze: { gap: 0.9 } } },
    // ---------------------------------------------------------------- situations (one little street, heading south)
    { id: "light", kind: "situation", n: 9, title: "Traffic light",
      how: "Stop in the start box at the top of the little street. Drive south at about 20–30 km/h. The light changes as you come: stop before the line on amber / red, go on green." },
    { id: "zebra", kind: "situation", n: 10, title: "Pedestrian crossing",
      how: "Stop in the start box at the top of the little street and drive south. Someone is waiting at the zebra crossing: stop before it and let them cross." },
    { id: "pullout", kind: "situation", n: 11, title: "Car pulling out",
      how: "Stop in the start box at the top of the little street and drive south at about 25 km/h. Watch the parked car on the right: give it room, never touch it. An emergency stop is not a fault." },
    // ---------------------------------------------------------------- the combined test
    { id: "test", kind: "test", n: 12, title: "Courtyard test",
      how: "Four parts in one run: smooth start and stop (lane 1), slalom, narrow passage, bay parking. Each part must pass. Touch nothing.",
      steps: ["start", "slalom", "narrow", "bay"] }
  ],
  street: { x0: 156, x1: 163, y0: -48, y1: -112, startY: -54, endY: -114,
    light: { y: -66, amber: 3.0, red: 6.0 },
    zebra: { y: -84, hw: 1.5, walk: 1.3, from: 154.5, to: 164.5, wake: 28 },
    pullout: { x: 152.9, y: -100, wake: 24, speed: 4.0, gapOk: 1.5 } }
};
