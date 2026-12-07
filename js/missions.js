/* =====================================================================
   MISSIONS (M4) — the campaign's missions and the courtyard lesson, as data (Godot reads data/missions.json).
   Each mission = legs driven in order. A leg goes to:
     "lesson"  the courtyard lesson lane (smooth start, stop on the line)
     "place"   a map place (id), GPS on unless gps:false; park:"kerb" = park in a marked bay at the kerb, then P
     "road"    a spot on a road {from, to, at} (node ids of the map, metres from `from`)
     "bay"     back home to bay 1 at the learner garage, P (ends the mission)
   To pass: no fine on the whole mission + none of `failMistakes`; beltFirst = belt on before the car first moves.
   Rewards are paid once (the first pass). Replays are practice: only the best counts.
   ===================================================================== */
window.MISSIONS = {
  lesson: { lx: 90, boxY: -55.5, lineY: -96, laneHw: 3.6, smoothAcc: 2.8, hardDec: 6.0, lineOk: 0.75, minKmh: 11 },
  acts: [{ n: 1, title: "The Guest" }],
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
      legs: [{ to: "place", place: "alhabib", park: "kerb" }, { to: "bay", gps: false }] }
  ]
};
