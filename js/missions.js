/* =====================================================================
   MISSIONS (M4) — the campaign's missions and the courtyard lesson, as data (Godot reads data/missions.json).
   Each mission = legs driven in order. A leg goes to:
     "lesson"  the courtyard lesson lane (smooth start, stop on the line)
     "place"   a map place (id), GPS on unless gps:false; park:"kerb" = park in a marked bay at the kerb, then P
     "road"    a spot on a road {from, to, at} (node ids of the map, metres from `from`); label = the GPS card's name
     "bay"     back home to bay 1 at the learner garage, P (ends the mission)
     "lot"     M6: the mall car park (park: "bay" = nose-in in the yellow bay, "parallel" = the gap at the planter kerb)
   pass: true = a drive-through checkpoint (no need to stop). checks = what the mission watches (see `watch` below).
   failMistakes = mistakes that fail the mission; traffic: true = needs Traffic on; needs: "arena_test" = courtyard test first.
   To pass: no fine on the whole mission + none of `failMistakes`; beltFirst = belt on before the car first moves.
   Rewards are paid once (the first pass). Replays are practice: only the best counts.
   ===================================================================== */
window.MISSIONS = {
  // First Hour (owner: "absurd, impossible"): a big green START zone (zoneN..zoneS, the whole lane width) instead of a
  // tight box, a 4 m STOP zone (line ± lineOk) with a board beside it, hard braking only a tip, any speed from 8 km/h
  lesson: { lx: 90, boxY: -55.5, zoneN: -50.5, zoneS: -63, lineY: -96, laneHw: 3.6, smoothAcc: 4.0, hardDec: 6.0, lineOk: 2.0, minKmh: 8 },
  acts: [{ n: 1, title: "The Guest" }, { n: 2, title: "The Learner" }, { n: 3, title: "Trusted Driver" }, { n: 4, title: "The Graduate" }],
  /* M6: what a mission watches (its `checks`): box = no stopping inside a junction (going straight, light red for you);
     sig30 = turn signal on 30 m before every turn; gap2 = 2-second gap to the car ahead (share of following time);
     slowleft = the slow car holding up your lane (owner's lesson); peds = people crossing who must be let across;
     park = parking in the mall car park (inside the lines, few moves, no touch). */
  watch: {
    boxSecs: 2.5, sigM: 30,
    gapS: 2.0, gapShare: 0.9, gapMinSecs: 15, gapLook: 60, tailS: 1.0, tailSecs: 3.0, busy: 1.6,
    slow: { kmh: 35, ahead: 45, minLeft: 260, askSecs: 1.0, moveAfter: 1.5, giveUp: 40, endSecs: 80 },
    ped: { walk: 1.3, gap: 1.4, look: 4.0 },
    park: { maxMoves: 3, maxAng: 6, near: 14 },
    /* M8 (Act III):
       merge    every lane change on Makkah Road / the Desert Highway is judged: the car behind in the new lane must be
                ≥ gapS seconds away (its speed × gapS, at least minGap m) -> else mistake "cutin". On the way out a slow
                truck waits in the right lane (`truck`) with faster cars coming up in the left lane (`stream`: [metres
                behind you, km/h]) — overtake it only through a real gap.
       overtake the expressway (H1: the practice expressway): a slow truck in the right lane; pass it on the LEFT, then
                back to the right lane
                within backSecs (the rules fine passing on the right and "keep right" dawdling).
       brake    a car ahead brakes hard to a stop (leg `leg`): put `ahead` m in front of you at `kmh`; it brakes when you
                are within max(trig m, your speed × trigS s); stands `wait` s, then drives on. Hitting it = accident.
       pullout  a parked car pulls out from the kerb of a town street (the parking strip) in front of you: parked `ahead` m in front; it pulls out
                when you will reach it in `trigS` s (at least trig m). Hitting it = accident.
       lights   from dusk on: headlights on whenever you drive faster than kmh (secs s grace) -> mistake "lightsoff";
                high beam counted on dark roads (the rules give "highbeam" for dazzling oncoming cars). */
    merge: { gapS: 2.0, minGap: 8, truck: { kmh: 70, ahead: 110, minS: 300, minLeft: 900 }, stream: [[60, 100], [140, 100]] },
    overtake: { kmh: 80, ahead: 170, minS: 300, minLeft: 1200, backSecs: 30 },
    brake: { after: 40, kmh: 40, ahead: 110, trig: 24, trigS: 1.8, wait: 3.0, minLeft: 220 },
    pullout: { ahead: 60, trig: 24, trigS: 2.2, kerb: -0.5, v0: 0.55, minLeft: 110 },
    lights: { kmh: 10, secs: 4.0 }
  },
  /* M6: Al Basateen Mall's car park (mission 8) — on the place's road, right side of the driving direction.
     Local frame like the press: x = metres right of the kerb, y = metres ahead along the road from `at`. */
  mall: { place: "mall1", at: 110, lot: [4.5, 40, -45, 45], entry: -35,
          bays: { x0: 34.5, depth: 5.5, w: 2.7, n: 12, y0: -16.2, target: 7, parked: [0, 2, 3, 5, 6, 8, 10, 11] },
          par: { kerbX: 22, island: [22, 32, 20, 44], rearY: 26, frontY: 38.6 },
          building: [42, 72, -45, 45] },
  /* M7: the learner record, the Fine Relief Office, key holding and the learner garage.
     record: road types for "km by road" (net edge type -> group); lastN = drives shown.
     relief: a fine of the story is paid by the palace at once (it comes off the graduation fund, M10); at the Fine
       Relief Office you pick one fine -> the officer explains the rule -> a short courtyard exercise (`lesson` by fine key,
       else `default`). Passed = `back` (half) of that fine won back. Each fine once; the offence stays in the record.
     hold: `fines` fines within `minutes` (story driving) -> reception keeps the CITY key (the Grand Gate does not open
       from inside, no missions) until the courtyard exercise `lesson` is passed. Courtyard practice stays open.
     keys: the learner garage. `car` = the car's key; `after` = what earns it ("" = yours from the start, "act1" / "act2" =
       every mission of that act passed). Your car stands in bay 1; the others stand in bays 2, 3, … to look at. */
  record: { roads: { city: "City streets", avenue: "Avenues", avenue3: "Avenues", freeway: "Highways", highway: "Highways", rural: "Highways" }, lastN: 10,
            /* habits: good = the game's good-job keys, bad = fine + mistake keys of the same habit */
            checks: [
              { id: "speed", title: "Speed", good: ["slowdown"], bad: ["speed", "overlimit", "bump", "minspeed"] },
              { id: "signals", title: "Signals", good: ["turnsig", "ringsig", "lanesig"], bad: ["signal", "latesignal", "nosigstop"] },
              { id: "stops", title: "Stops, lights, giving way", good: ["stop"], bad: ["stop", "redlight", "amber", "giveway", "ringway", "blockbox", "pedestrian"] },
              { id: "lanes", title: "Lanes", good: ["keepright"], bad: ["wronglane", "solidlane", "keepright", "keepright2", "rightpass", "wrongway", "overtake", "shoulder", "noentry", "noturn", "uturn"] },
              { id: "distance", title: "Keeping distance", good: [], bad: ["tailgate", "tap", "accident", "cutin"] },
              { id: "lights", title: "Lights", good: [], bad: ["lightsoff", "highbeam"] } ] },
  relief: { back: 0.5, default: "start",
            lesson: { redlight: "light", stop: "light", noturn: "light", uturn: "light",
                      pedestrian: "zebra", horn: "zebra", nostop: "zebra",
                      giveway: "pullout", ringway: "pullout", noentry: "pullout", wrongway: "pullout",
                      signal: "slalom", overtake: "slalom", rightpass: "slalom", shoulder: "narrow",
                      speed: "start", seatbelt: "start" },
            why: {
              redlight: "Red means stop behind the line, every time. Amber means stop if you safely can. Look at the light early, so you are never surprised.",
              stop: "At a STOP sign the wheels must stop completely behind the line, even when the road looks empty. Then look both ways and go.",
              noturn: "A no-turn sign bans that turn at that junction. Plan your route: turn at the next junction instead.",
              uturn: "No U-turn here. Use a marked U-turn opening or go round the block.",
              pedestrian: "People crossing always go first. Slow down near zebras, shops and mosques, and stop until they are across.",
              horn: "The horn is a warning, not a greeting or a complaint. Near hospitals, schools and mosques it is not allowed.",
              nostop: "No stopping means not even for a moment. Find a legal place to stop.",
              giveway: "At a give-way or STOP, cars on the main road go first. Wait until the gap is big enough, then go.",
              ringway: "Cars already in the roundabout go first. Give way to the left, then join.",
              noentry: "No entry means the road is closed to you from this side. Turn round and take another way.",
              wrongway: "Always keep to your side of the road, and drive round a roundabout anticlockwise.",
              signal: "Signal before every turn and lane change, early enough that others can see it (about 30 m).",
              overtake: "Cross a median only at a marked opening. Overtake only where it is safe and allowed.",
              rightpass: "Never overtake on the right. Wait behind, flash once, and pass on the left when the driver moves over.",
              shoulder: "The pavement and the shoulder are not for driving. Keep all four wheels on the road.",
              speed: "The limit is a maximum, not a target. Check the signs and slow down early for a lower limit.",
              seatbelt: "Belt on before the car moves: for you and everyone in the car." } },
  hold: { fines: 3, minutes: 20, lesson: "light" },
  /* M9: the licence, step by step (planning doc): campaign (missions 1–14) -> independent practice -> theory test ->
     driving test (mission 15) -> application (mission 16) -> the owner's review on the admin page.
     practice: km driven in the story OUTSIDE missions and outside the palace grounds count; needed `km`, and over the last
       `window` km at most `maxFines` fines ("1 fine per 25 km over the last 50 km"). "More practice" from the owner = another
       `km` from that day on.
     licence: states the owner can give on the admin page (players/{uid}.licence.state). */
  practice: { km: 50, window: 50, maxFines: 2 },
  licence: { prefix: "MR-SA-", note: "Virtual — not an official licence",
             states: { applied: "Waiting for Mamu's review", approved: "Approved", practice: "More practice asked", retest: "Retest asked", declined: "Declined" } },
  /* M10: the graduation fund (planning doc): fund = max × (base + (1 − base) × (score ÷ 100)²), rounded to `round`, minus the
     campaign fines (after relief), never below `floor`; plus Mamu's merit bonus (admin page, ≤ meritMax). Frozen at the
     graduation (mission 16). score = the weighted parts below, each 0–100:
       recent: the last drives (record lastN): each drive 100 − fine·fines − mistake·mistakes, averaged (`none` = no drives yet)
       exams: average of theory (best ÷ n × 100 − theoryTry per extra try, ≥ theoryMin) and the driving test
              (100 − examMistake per mistake on the passing run − examTry per extra try, ≥ examMin)
       all: all-time per 100 km (km counted at least minKm): 100 − fine·fines − crash·crashes − hit·hits − hard·hard brakes
       missions: `missions` × share of missions passed + `medals` × medal points (gold 3, silver 2, bronze 1) out of the most possible
       resp: no fines = 100; else `relief` × share of fines relieved + `repeat` × share of fines that were NOT a repeat */
  fund: { max: 30000, floor: 6000, base: 0.2, round: 100, meritMax: 5000,
          weights: { recent: 0.40, exams: 0.25, all: 0.15, missions: 0.10, resp: 0.10 },
          recent: { fine: 30, mistake: 6, none: 50 },
          exams: { theoryTry: 5, theoryMin: 50, examMistake: 15, examTry: 10, examMin: 40 },
          all: { fine: 8, crash: 10, hit: 3, hard: 1, minKm: 20 },
          missions: { missions: 70, medals: 30 },
          resp: { relief: 70, repeat: 30 },
          titles: { recent: "Recent driving (last 10 drives)", exams: "Exams (theory + driving test)", all: "All-time record (per 100 km)",
                    missions: "Missions and courtyard medals", resp: "Responsibility (relief lessons, no repeats)" } },
  /* M11: Mamu's mentor lines (text; the planning doc's 40-line list, codes = future clip names). Shown inside the cards
     they belong to ("Mamu: “…”") or once as a side card. */
  mentor: {
      "a01": "Assalamu alaikum, and welcome. I'm Mamu. You're my guest here, and while you stay, I'll teach you to drive the Saudi way: calm, careful and by the rules.",
      "a02": "Nobody is racing here. A good driver is the one who brings everyone home safe. That's the only score that matters.",
      "a03": "This is reception. Come here for your car key, your next lesson, and to see how you're doing.",
      "a04": "Here's your key. Look after the car like it's your own, because one day it will be.",
      "a06": "Before anything else: seat belt. Every time, even for one metre.",
      "m01": "Today is simple. Belt on, foot on the brake, start the engine, and move off gently. Check your mirrors before you go.",
      "m02": "Your first roundabout. Whoever is already on the ring goes first. Wait for your gap, then signal before you leave.",
      "m03": "The signs talk to you all the way. A STOP sign means stop completely: wheels still, then look, then go.",
      "m04": "You're going to my press. Find a legal place to park close to the kerb. On the way back, no GPS. Remember the road.",
      "m05": "Amber means stop if you safely can, not hurry up. And never drive into a junction you can't get out of.",
      "m06": "Choose your lane early. If you want to turn right, be in the right lane and signal well before the turn.",
      "m07": "Today there's traffic. Keep two seconds behind the car in front. Patience is a driving skill too.",
      "m08": "Parking is slow work. Go slowly, use your mirrors, and correct calmly. Nobody is timing you.",
      "m09": "Watch for people. At a crossing, near a school or a mosque at prayer time, slow down and let them go first.",
      "m10": "On the fast road, match the traffic's speed before you merge. Signal, find your gap, and keep to the limit.",
      "m11": "Today things will surprise you. A hard stop to avoid danger is never a mistake. Brake early, brake firmly.",
      "m12": "At night, lights on early. When another car comes towards you, dip your high beam so you don't blind them.",
      "m13": "On the highway, overtake on the left only, then move back right. Never pass anyone on the right.",
      "m14": "No GPS voice and no hints today. Three places, your own route. I trust you. Show me what you've learned.",
      "m15": "This is your test. Breathe, take your time, and drive exactly the way you practised. You're ready.",
      "m16": "You've done it. Send your application, and I'll read every line of your record myself.",
      "f01": "Well done. That was safe, careful driving.",
      "f02": "Perfect. Not one fine, not one mistake. That's how a real driver drives.",
      "f03": "Not this time, and that's fine. Look at the one thing to improve, and try again.",
      "f04": "Every good driver failed something once. Take a break in the courtyard, then come back to it.",
      "f05": "Your first fine. It isn't real money, but on a real road it would be. Learn it now, here, where it's cheap.",
      "f06": "Slow down a little. Too many fines tell me you're rushing. Reception is keeping your key until you do a short courtyard lesson.",
      "f07": "That's better. Here's your key. Drive the way you just did.",
      "f08": "Stop. Breathe. A crash is a crash, even a small one. Look further ahead and keep more distance.",
      "r01": "This is the Fine Relief Office. Pick one fine, do a short lesson about it, and half of it comes back.",
      "r02": "Lesson passed. Half of that fine is back in your fund. The record still remembers it, and so should you.",
      "l01": "Twenty questions about signs and rules. Read each one slowly. There's no clock.",
      "l02": "Your application is with me now. I'll look at your whole record, not just the test.",
      "l03": "Mabrook! Your licence is approved. You've earned it.",
      "l04": "Not yet. You're close, but I want to see a bit more practice first. Check the note I left you.",
      "l05": "Congratulations, graduate. Your fund is yours. Remember: the licence is the beginning, the road is a story."
  },
  keys: [ { car: "sedan", after: "" }, { car: "pickup", after: "act1" }, { car: "cls", after: "act2" } ],
  list: [
    { id: "m1", act: 1, n: 1, title: "The Invitation", reward: 100, beltFirst: true,
      skill: "Seat belt, engine start, P-R-N-D, moving off",
      brief: "Your first drive, inside the palace walls.\n\nBelt ON before the car moves. Hold the brake, START, select D. Drive out of the bay, to the courtyard arena (gate at the end of the garage apron; the gold arrow shows it) and stop in the big green START zone between the cones, facing the line of cones. Then: move off gently and stop with your front bumper inside the STOP zone (between the two white lines, next to the STOP board). Then drive back and park in bay 1 (P).\n\nTo pass: belt before moving, a gentle start, stop in the STOP zone.",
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
      legs: [{ to: "place", place: "mosque1" }, { to: "bay" }] },
    // ---------------- Act III · Trusted Driver (M8)
    { id: "m10", act: 3, n: 10, title: "The Open Road", reward: 200, failMistakes: ["minspeed", "cutin", "tailgate"], checks: ["merge"], traffic: true,
      skill: "Makkah Road: joining fast traffic, lane changes through a real gap, minimum speed",
      brief: "Out of the city on Makkah Road, to the Highway roundabout and back.\n\nKeep RIGHT. The blue circle means a MINIMUM speed: stay at 60 km/h or more in that stretch.\n\nA slow truck will be in front of you, and faster cars come up in the left lane. Before you pull out: mirror, signal, and wait for a real gap — the car behind in that lane must be at least 2 seconds away. If it isn't, stay behind the truck: patience is never a mistake.\n\nTo pass: no fine, never cut in close, never too slow in the minimum-speed zone, no tailgating.",
      legs: [{ to: "road", from: "o163", to_node: "hw_ring", at: 1700, pass: true, label: "Makkah Road · Highway roundabout" }, { to: "bay" }] },
    { id: "m11", act: 3, n: 11, title: "Expect the Unexpected", reward: 200, failMistakes: ["accident", "tap", "cone", "tailgate"], checks: ["brake", "pullout"],
      events: { brake: 0, pullout: 1 },
      skill: "Road works, a car pulling out, sudden braking ahead",
      brief: "To Rawdah Park on Ash Shibsey, then through the town streets to Kayyal Mosque on Al Kayyal Street, and home. Things will happen that you can't plan for.\n\n• Road works on Ash Shibsey: the right lane is closed by cones and the limit drops to 50. Signal, move left early, slow down.\n• Someone ahead may brake hard without warning: your 2-second gap is your safety.\n• A parked car may pull out in front of you: watch parked cars, cover the brake.\n\nAn emergency stop is NOT a fault — a crash is.\n\nTo pass: no fine, no touch, no cone.",
      legs: [{ to: "place", place: "park1" }, { to: "place", place: "mosque2" }, { to: "bay" }] },
    { id: "m12", act: 3, n: 12, title: "Night Drive", reward: 200, failMistakes: ["lightsoff", "highbeam"], checks: ["lights"], traffic: true, time: "sunset",
      skill: "Headlights at dusk, high beam manners",
      brief: "The sun is going down. Drive to the Coffee Bean on Prince Saud Al Faisal Street, then out onto dark Makkah Road, and home.\n\nHeadlights ON as soon as it gets dusky — before night falls, not after. On a dark road with nobody ahead, use the HIGH beam; DIP it the moment a car comes towards you or you follow someone closely.\n\nTo pass: no fine, lights on the whole drive, never dazzle anyone.",
      legs: [{ to: "place", place: "cafe1" }, { to: "road", from: "o163", to_node: "hw_ring", at: 1300, pass: true, time: "night", label: "Makkah Road" }, { to: "bay" }] },
    { id: "m13", act: 3, n: 13, title: "The Expressway", reward: 220, failMistakes: ["keepright", "tailgate", "minspeed", "cutin"], checks: ["merge", "overtake"], traffic: true,
      skill: "Exits and ramps, turning round under the bridge, overtaking on the left",
      brief: "Out on the practice expressway, built like a real Saudi expressway: two separate carriageways, exits on the right, bridges.\n\n1. Drive to EXIT 3. The green signs over the road count it down: 1 km, 500 m. Move to the RIGHT lane early, signal right, and take the ramp slowly (60).\n2. The ramp runs down to a roundabout UNDER the bridge. Go round it and take the ramp up on the other side: you are back on the expressway, now heading for Jeddah. That is how you turn round on an expressway.\n3. Take EXIT 2 to the Camel market road.\n\nThen drive home. KEEP RIGHT unless you are overtaking. Overtake on the LEFT only, then come back to the right lane.\n\nTo pass: no fine, no cut-ins, back to the right lane after every overtake.",
      legs: [{ to: "road", from: "x3_ring", to_node: "x3_mn", at: 120, pass: true, label: "Exit 3 · turn round under the bridge" },
             { to: "road", from: "x2_ring", to_node: "x2_st", at: 300, pass: true, label: "Exit 2 · Camel market road" }, { to: "bay" }] },
    { id: "m14", act: 3, n: 14, title: "On Your Own", reward: 250, quiet: true, maxMistakes: 2,
      skill: "Your own route to 3 places, no GPS, no hints",
      brief: "No GPS, no hints. Three errands, then home:\n\n1. Kayyal Mosque on Al Kayyal Street\n2. Edmark Intl on Ali Al Harithi\n3. Albaik on Nahdat At Talif\n\nPlan your way on the map (they are marked there), stop at each one, then drive home and park in bay 1.\n\nTo pass: no fine and at most 2 mistakes.",
      legs: [{ to: "place", place: "mosque2", gps: false }, { to: "place", place: "market1", gps: false }, { to: "place", place: "food1", gps: false }, { to: "bay", gps: false }] },
    // ---------------- Act IV · The Graduate (M9)
    // needs: all of them before it opens. "theory" = the theory test passed (taken at the reception desk; the driving part
    // starts only then), "practice" = the independent practice above, "arena_test" = the courtyard test.
    { id: "m15", act: 4, n: 15, title: "The Examination", reward: 300, needs: ["arena_test", "practice"], theory: true, traffic: true, maxMistakes: 2,
      failMistakes: ["accident", "tap", "nosigstop", "cutin", "blockbox"], checks: ["sig30"],
      skill: "Theory test (20 questions), then the driving test route",
      brief: "The driving test. The examiner sits beside you; the GPS gives the route.\n\nA school street, the clinic, a café, then Makkah Road and back to the palace. Everything you have learned counts: belt first, signals about 30 m before every turn, full stops, give way, keep right, the 2-second gap.\n\nTo pass: no fine and at most 2 mistakes. A crash or a touch ends it as \"not passed\".",
      legs: [{ to: "place", place: "school1" }, { to: "place", place: "hospital1" }, { to: "place", place: "cafe2" },
             { to: "road", from: "o163", to_node: "hw_ring", at: 900, pass: true, label: "Makkah Road" }, { to: "bay" }] },
    { id: "m16", act: 4, n: 16, title: "The Graduation", reward: 0, kind: "licence",
      skill: "Apply for your licence; Mamu reviews your record",
      brief: "Apply for your virtual licence at the reception. Mamu reads your learner record and decides." }
  ]
};
