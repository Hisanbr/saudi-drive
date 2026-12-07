/* =====================================================================
   MISSIONS (M4) — the campaign's missions and the courtyard lesson, as data (Godot reads data/missions.json).
   Each mission = legs driven in order. A leg goes to:
     "lesson"  the courtyard lesson lane (smooth start, stop on the line)
     "place"   a map place (id), GPS on unless gps:false; park:"kerb" = park in a marked bay at the kerb, then P
     "road"    a spot on a road {from, to, at} (node ids of the map, metres from `from`)
     "bay"     back home to bay 1 at the learner garage, P (ends the mission)
     "lot"     M6: the mall car park (park: "bay" = nose-in in the yellow bay, "parallel" = the gap at the planter kerb)
   pass: true = a drive-through checkpoint (no need to stop). checks = what the mission watches (see `watch` below).
   failMistakes = mistakes that fail the mission; traffic: true = needs Traffic on; needs: "arena_test" = courtyard test first.
   To pass: no fine on the whole mission + none of `failMistakes`; beltFirst = belt on before the car first moves.
   Rewards are paid once (the first pass). Replays are practice: only the best counts.
   ===================================================================== */
window.MISSIONS = {
  lesson: { lx: 90, boxY: -55.5, lineY: -96, laneHw: 3.6, smoothAcc: 2.8, hardDec: 6.0, lineOk: 0.75, minKmh: 11 },
  acts: [{ n: 1, title: "The Guest" }, { n: 2, title: "The Learner" }],
  /* M6: what a mission watches (its `checks`): box = no stopping inside a junction (going straight, light red for you);
     sig30 = turn signal on 30 m before every turn; gap2 = 2-second gap to the car ahead (share of following time);
     slowleft = the slow car holding up your lane (owner's lesson); peds = people crossing who must be let across;
     park = parking in the mall car park (inside the lines, few moves, no touch). */
  watch: {
    boxSecs: 2.5, sigM: 30,
    gapS: 2.0, gapShare: 0.9, gapMinSecs: 15, gapLook: 60, tailS: 1.0, tailSecs: 3.0, busy: 1.6,
    slow: { kmh: 35, ahead: 45, minLeft: 260, askSecs: 1.0, moveAfter: 1.5, giveUp: 40, endSecs: 80 },
    ped: { walk: 1.3, gap: 1.4, look: 4.0 },
    park: { maxMoves: 3, maxAng: 6, near: 14 }
  },
  /* M6: Al Basateen Mall's car park (mission 8) — on the place's road, right side of the driving direction.
     Local frame like the press: x = metres right of the kerb, y = metres ahead along the road from `at`. */
  mall: { place: "mall1", at: 110, lot: [4.5, 40, -45, 45], entry: -35,
          bays: { x0: 34.5, depth: 5.5, w: 2.7, n: 12, y0: -16.2, target: 7, parked: [0, 2, 3, 5, 6, 8, 10, 11] },
          par: { kerbX: 22, island: [22, 32, 20, 44], rearY: 26, frontY: 38.6 },
          building: [42, 72, -45, 45] },
  list: [
    { id: "m1", act: 1, n: 1, title: "The Invitation", reward: 100, beltFirst: true,
      skill: "Seat belt, engine start, P-R-N-D, moving off",
      brief: "Your first drive, inside the palace walls.\n\nBelt ON before the car moves. Hold the brake, START, select D. Drive to the courtyard arena (gate at the end of the garage apron), stop in the yellow start box, then: move off gently and stop with your front bumper on the white line. Then drive back and park in bay 1 (P).\n\nTo pass: belt before moving, a smooth start, a soft stop on the line.",
      legs: [{ to: "lesson" }, { to: "bay", gps: false }] },
    { id: "m2", act: 1, n: 2, title: "Beyond the Gate", reward: 120, failMistakes: ["nosigstop"],
      skill: "Leaving the palace, Palace Road, your first roundabout",
      brief: "Out through the Grand Gate: stop at the line and wait for it to open. Palace Road takes you to the Makkah Road roundabout.\n\nAt the roundabout: give way to cars already on it, signal RIGHT just before your exit, and leave onto Prince Mohammed bin Abdulaziz Street. Follow the GPS there and back to bay 1.\n\nTo pass: no fine (giving way, signals, speed).",
      legs: [{ to: "road", from: "o163", to_node: "o161", at: 260 }, { to: "bay" }] },
    { id: "m3", act: 1, n: 3, title: "A City of Signs", reward: 120, failMistakes: ["overlimit"],
      skill: "Speed limits, STOP, no entry, school zones",
      brief: "Into Al-Rawdah: the GPS takes you to a school on Hamad Al Haqil Street and back.\n\nWatch every sign: come to a FULL stop at every STOP sign, never enter a no-entry street, and keep under the speed limit (never more than 5 km/h over), slower in the school zone.\n\nTo pass: no fine and no 'over the limit' mistake.",
      legs: [{ to: "place", place: "school1" }, { to: "bay" }] },
    { id: "m4", act: 1, n: 4, title: "Errand to Al-Habib Press", reward: 150,
      skill: "Parking at the kerb, finding legal parking, no GPS home",
      brief: "Drive to Al-Habib Digital Printing Press on Mohammed Shalhoub Street and park at the kerb in one of the marked bays in front of the shop: within 0.5 m of the kerb, straight. Red-and-white kerbs mean no parking. Select P to collect the order.\n\nOn the way back the GPS stays off: find your own way to the palace and park in bay 1.\n\nTo pass: no fine on the whole errand.",
      legs: [{ to: "place", place: "alhabib", park: "kerb" }, { to: "bay", gps: false }] },
    // ---------------- Act II · The Learner (M6)
    { id: "m5", act: 2, n: 5, title: "Lights and Junctions", reward: 150, failMistakes: ["amber", "blockbox"], checks: ["box"],
      skill: "Traffic lights, amber, turning on green, a clear junction",
      brief: "Four traffic lights on the way to Ha'il Street, with a right turn, a left turn on green and two straight crossings.\n\nGreen: go, but turn left only when the oncoming lane is clear. Amber: stop if you safely can. Red: wait behind the line. Never drive into the junction unless your exit is clear: stopping in the middle blocks everyone.\n\nTo pass: no fine, no amber dash, never stopped inside a junction.",
      legs: [{ to: "road", from: "o14", to_node: "o45", at: 150, pass: true }, { to: "bay" }] },
    { id: "m6", act: 2, n: 6, title: "Lanes", reward: 150, failMistakes: ["wronglane", "solidlane", "latesignal", "tailgate"], checks: ["sig30", "slowleft"],
      slow: { from: "o139", to_node: "o115" },
      skill: "Choosing the lane early, signalling 30 m before, the slow car in the left lane",
      brief: "Multi-lane roads: Medina Road and the avenue to Al Kayyal Street.\n\nPick your lane BEFORE the solid lines start: right lane for a right turn, left lane for a left turn. Signal at least 30 m before every turn and every lane change.\n\nOn Medina Road a slow driver will hold up your lane. Stay 2–3 seconds behind him, flash your lights once (or signal left) and WAIT until he moves over. Then pass on the left. Never overtake on the right.\n\nTo pass: no fine, right lanes for turns, signals on time, no tailgating.",
      legs: [{ to: "road", from: "o140", to_node: "o97", at: 200, pass: true }, { to: "bay" }] },
    { id: "m7", act: 2, n: 7, title: "The Busy City", reward: 180, failMistakes: ["tailgate", "tap", "accident"], checks: ["gap2"], traffic: true,
      skill: "Traffic, keeping a 2-second gap, patience",
      brief: "Rush hour on Prince Mohammed bin Abdulaziz Street: to Dr. Maha Dahlan Clinics and back.\n\nKeep a 2-second gap to the car ahead: when it passes a lamp post, count \"one thousand one, one thousand two\" — you should reach the post only then. More traffic means more patience, not more speed.\n\nTo pass: no fine, no touch, a 2-second gap at least 90 % of the time you follow someone.\n\n(Traffic must be ON in Settings for this mission.)",
      legs: [{ to: "place", place: "hospital1" }, { to: "bay" }] },
    { id: "m8", act: 2, n: 8, title: "Precision", reward: 180, needs: "arena_test", checks: ["park"],
      skill: "Parking nose-in and parallel at the mall",
      brief: "Al Basateen Mall, west of Al-Rawdah. Turn into the car park at the first driveway.\n\n1. Park nose-in in the free bay marked with the yellow P (in the row in front of the mall), select P.\n2. Then park parallel in the gap between the two cars at the planter kerb, select P.\n\nTo pass: inside the lines every time, at most 3 moves for each (forward / reverse counts as a move), no touch. Then home — no GPS on the way back.",
      legs: [{ to: "lot", park: "bay" }, { to: "lot", park: "parallel" }, { to: "bay", gps: false }] },
    { id: "m9", act: 2, n: 9, title: "Pedestrians", reward: 150, checks: ["peds"],
      peds: [{ id: "shop", from: "o120", to_node: "o119", at: 80, n: 1, title: "Someone at the kerb", text: "A shopper is crossing the street. Stop and let him cross." },
             { id: "mosque", from: "o59", to_node: "o27", at: 150, n: 3, title: "Prayer time", text: "People are walking to the mosque. Slow down, stop, let them all cross." },
             { id: "family", from: "o120", to_node: "o27", at: 70, n: 2, title: "A father and child", text: "A father and his child cross the avenue. Wait until they are safely across." }],
      skill: "People crossing, mosques at prayer time, patience",
      brief: "To the mosque on Nahdat Alruqi at prayer time, and back.\n\nPeople cross where they are, not only at zebras: near shops, mosques and schools expect them. When someone is crossing or waiting to cross in front of you, slow down and STOP. Wait until they are fully across your side and clear of your path.\n\nTo pass: no fine — never drive past someone who is crossing in front of you.",
      legs: [{ to: "place", place: "mosque1" }, { to: "bay" }] }
  ]
};
