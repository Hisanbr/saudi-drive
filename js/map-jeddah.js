/* =====================================================================
   JEDDAH DISTRICT (free drive)  —  inspired by Al-Rawdah / Al-Khalidiyah, not an exact copy.
   ---------------------------------------------------------------------
   Coordinates in metres: x = east, y = north.
   nodes: {id, x, y, kind: 'junction' | 'ring' | 'end', name,
           light: true            traffic lights on every approach (north-south and east-west take turns)
           stop: 'NS' | 'EW'      STOP sign + line for roads arriving from north/south (NS) or east/west (EW)
           yield: 'NS' | 'EW'     give-way line for those roads
           cars: n                (roundabout) cars already circulating }
   roads: {crossings: [at...] zebra crossings, bumps: [at...] speed bumps, works: [{at, len, dir}] road works closing the right lane for that direction,
           from, to, type: 'avenue3' (3 lanes each way) | 'avenue' (2 lanes each way) | 'city' (1 lane each way) | 'rural' | 'highway',
           name, limit (km/h), oneway: 1 (only from -> to), center: 'broken'|'solid'|'double',
           zones: [{z: 'uopen' (U-turn opening in the median) | 'school'|'nouturn'|'noovertake'|'nostop'|'nohorn'|'minspeed'|'works', at, len, limit?}]   (at = metres from 'from')
           signs: [{id, at, dir: 1 | -1}] }   extra signs (dir 1 = for traffic going from -> to; at measured from that direction's start)
   Speed-limit signs, STOP / give-way, No Entry, roundabout and traffic-light warnings are placed automatically.
   ===================================================================== */
window.JEDDAH = (() => {
  // ---- inner district (Al-Rawdah): 4 x 4 grid, 320 m blocks
  const X = [-480, -160, 160, 480], Y = [-480, -160, 160, 480];
  const id = (x, y) => `n${x}_${y}`;
  const nodes = [], roads = [];
  const N = (x, y, o = {}) => nodes.push(Object.assign({ id: id(x, y), x, y, kind: "junction" }, o));
  for (const x of X) for (const y of Y) {
    const o = {};
    if (x === 160 && y === -160) { o.light = true; o.name = "Prince Sultan Rd / Sari St"; }
    else if (x === 160 && y === 480) { o.kind = "ring"; o.cars = 4; o.name = "Al-Rawdah roundabout"; }
    else if (x === 160) o.stop = "EW";                     // side streets meeting Prince Sultan Road
    else if (y === -160) o.stop = "NS";                    // side streets meeting Sari Street
    else if (Math.abs(x) === 480 && Math.abs(y) === 480 && !(x === -480 && y === -480)) {}   // plain corners
    else o.yield = "NS";                                   // local crossings: north-south gives way
    N(x, y, o);
  }
  // ---- outer ring of big roads, 1.6 km square (stage 2): King Abdulaziz Rd (west, 3 lanes), Palestine St (south, 3 lanes),
  //      Tahlia St (east), Quraish St (north). Junctions with the inner avenues have lights.
  const L = (x, y, name) => N(x, y, { light: true, name });
  L(-800, -800, "King Abdulaziz Rd / Palestine St"); L(160, -800, "Prince Sultan Rd / Palestine St"); L(800, -800, "Tahlia St / Palestine St");
  L(-800, -160, "King Abdulaziz Rd / Sari St"); L(800, -160, "Tahlia St / Sari St");
  L(-800, 800, "King Abdulaziz Rd / Quraish St"); L(160, 800, "Prince Sultan Rd / Quraish St");
  N(800, 800, { kind: "ring", cars: 4, name: "Tahlia roundabout" });
  N(-800, -480, { stop: "EW" }); N(800, 160, { stop: "EW" });
  // roads leaving the area (dead ends for now; the city grows here later)
  // the big roads run on out of the district and end in small turnaround roundabouts (no dead-end walls)
  const E = 1460;
  for (const [x, y] of [[-800, -E], [-800, E], [-E, -800], [160, -E], [160, E], [800, -E], [800, E], [-E, 800], [E, 800]]) N(x, y, { kind: "ring", cars: 1, name: "Turnaround roundabout" });
  // east: Palestine Street meets the road to Makkah at a roundabout; a 2 km highway with stepped limits (patience!)
  N(E, -800, { kind: "ring", cars: 3, name: "Makkah Road roundabout" });
  N(3460, -800, { kind: "ring", cars: 1, name: "Highway roundabout" });
  const R = (a, b, o) => roads.push(Object.assign({ from: id(...a), to: id(...b) }, o));
  const chain = (pts, o) => { for (let i = 0; i < pts.length - 1; i++) R(pts[i], pts[i + 1], typeof o === "function" ? o(i) : o); };
  // outer big roads
  chain([[-800, -E], [-800, -800], [-800, -480], [-800, -160], [-800, 800], [-800, E]], (i) => ({ type: "avenue3", name: "King Abdulaziz Road", limit: 80,
    zones: i === 3 ? [{ z: "uopen", at: 300, len: 22 }, { z: "uopen", at: 640, len: 22 }] : i === 1 ? [{ z: "uopen", at: 150, len: 22 }] : [],
    works: i === 3 ? [{ at: 380, len: 200, dir: -1 }] : [] }));
  chain([[-E, -800], [-800, -800], [160, -800], [800, -800], [E, -800]], (i) => ({ type: "avenue3", name: "Palestine Street", limit: 80,
    zones: i === 1 ? [{ z: "uopen", at: 460, len: 22 }] : i === 2 ? [{ z: "uopen", at: 420, len: 22 }] : [],
    works: i === 2 ? [{ at: 150, len: 200, dir: 1 }] : [] }));
  chain([[800, -E], [800, -800], [800, -160], [800, 160], [800, 800], [800, E]], (i) => ({ type: "avenue", name: "Tahlia Street", limit: 70,
    works: i === 1 ? [{ at: 230, len: 180, dir: 1 }] : [] }));
  chain([[-E, 800], [-800, 800], [160, 800], [800, 800], [E, 800]], (i) => ({ type: "avenue", name: "Quraish Street", limit: 70,
    crossings: i === 1 ? [500] : i === 2 ? [250] : [] }));
  chain([[E, -800], [3460, -800]], { type: "highway", name: "Makkah Road", limit: 120,
    zones: [{ z: "limit", at: 0, len: 260, limit: 80 }, { z: "limit", at: 260, len: 300, limit: 100 }, { z: "minspeed", at: 700, len: 600 },
            { z: "limit", at: 1460, len: 270, limit: 100 }, { z: "limit", at: 1730, len: 300, limit: 80 }],
    signs: [{ id: "m_minspeed", at: 700, dir: 1 }, { id: "w_camel", at: 1000, dir: 1 }, { id: "w_dunes", at: 500, dir: -1 }] });
  // v0.37: the DESERT HIGHWAY out of Jeddah (freeway, 4 lanes each way): 12 km east from the Makkah Road roundabout.
  // Limits step one at a time (100 -> 120 -> 140 -> no limit -> 140 -> 120 -> 100, same both ways), a U-turn opening
  // in the median halfway, and a big turnaround at the far end. Later highways to Makkah, Madinah, Riyadh... use the
  // same layout data (see 'corridor' below).
  const HW0 = 3460, HWL = 12000;
  N(HW0 + HWL, -800, { kind: "ring", cars: 2, name: "Desert turnaround" });
  const corridor = { len: HWL, limits: [[0, 100], [1000, 120], [2500, 140], [4500, 999], [7500, 140], [9500, 120], [11000, 100]], uturn: [5980], minspeed: [[2600, 1800]] };
  R([HW0, -800], [HW0 + HWL, -800], { type: "freeway", name: "Desert Highway", limit: 100,
    zones: corridor.limits.map(([at, v], i) => ({ z: "limit", at, len: (corridor.limits[i + 1] ? corridor.limits[i + 1][0] : HWL) - at, limit: v }))
      .concat(corridor.uturn.map((at) => ({ z: "uopen", at, len: 40 })), corridor.minspeed.map(([at, len]) => ({ z: "minspeed", at, len }))),
    signs: [{ id: "i_motorway", at: 60, dir: 1 }, { id: "i_motorway", at: 60, dir: -1 }, { id: "g_mecca", at: 400, dir: 1 }, { id: "w_camel", at: 3200, dir: 1 }, { id: "w_camel", at: 3200, dir: -1 },
            { id: "w_dunes", at: 6800, dir: 1 }, { id: "w_dunes", at: 6800, dir: -1 }, { id: "m_minspeed", at: 2620, dir: 1 }, { id: "m_minspeed", at: 7620, dir: -1 }, { id: "i_motorway_end", at: 11800, dir: 1 }] });
  // v0.38 PRACTICE GROUND: a two-lane loop road round the practice lot (lot drawn by js/src/16c-practice.js), south of
  // Makkah Road. Not joined to the city roads: you get there from the menu ("Practice ground").
  for (const [x, y] of [[2000, -1000], [2560, -1000], [2560, -1360], [2000, -1360]]) N(x, y);
  chain([[2000, -1000], [2560, -1000], [2560, -1360], [2000, -1360], [2000, -1000]], { type: "rural", name: "Practice loop", limit: 80 });
  // inner avenues (now joined to the outer roads)
  chain([[160, -E], [160, -800], [160, -480], [160, -160], [160, 160], [160, 480], [160, 800], [160, E]], (i) => ({ type: "avenue", name: "Prince Sultan Road", limit: 70,
    crossings: i === 3 ? [180] : [] }));
  chain([[-800, -160], [-480, -160], [-160, -160], [160, -160], [480, -160], [800, -160]], (i) => ({ type: "avenue", name: "Sari Street", limit: 70,
    crossings: i === 2 ? [150] : i === 4 ? [120] : [] }));
  // local streets
  chain([[-800, -480], [-480, -480], [-160, -480], [160, -480], [480, -480]], (i) => ({ type: "city", name: "Ibn Zaidoun Street", limit: 50,
    crossings: i === 1 ? [150] : [], bumps: i === 2 ? [100] : i === 0 ? [160] : [] }));
  chain([[-480, 160], [-160, 160], [160, 160], [480, 160], [640, 160], [800, 160]], (i) => ({ type: "city", name: "Hira Street", limit: 50,
    crossings: [[160], [200], [110], [], []][i] || [], bumps: [[60], [], [], [70], []][i] || [],
    signs: i === 0 ? [{ id: "i_mosque", at: 90, dir: 1 }] : i === 2 ? [{ id: "i_hospital", at: 120, dir: 1 }, { id: "r_nohorn", at: 130, dir: 1 }] : [],
    zones: i === 2 ? [{ z: "nohorn", at: 130, len: 120 }] : [] }));
  chain([[-480, 480], [-160, 480], [160, 480], [480, 480]], (i) => ({ type: "city", name: "Al-Khalidiyah Street", limit: 50,
    crossings: i === 0 ? [200] : [], bumps: i === 2 ? [140] : [],
    signs: i === 0 ? [{ id: "i_food", at: 150, dir: 1 }, { id: "i_parking", at: 200, dir: -1 }] : [] }));
  chain([[-480, -480], [-480, -160], [-480, 160], [-480, 480]], (i) => ({ type: "city", name: "Al-Andalus Street", limit: 50,
    crossings: i === 1 ? [160] : [], bumps: i === 1 ? [112, 205] : [],
    zones: i === 1 ? [{ z: "school", at: 100, len: 120, limit: 30 }] : [] }));
  chain([[-160, -480], [-160, -160], [-160, 160], [-160, 480]], (i) => ({ type: "city", name: "Al-Rawdah Street", limit: 40, oneway: i === 2 ? 1 : 0,
    bumps: i === 2 ? [150] : i === 0 ? [120] : [] }));
  // v0.40: QASR HISAN AL-MAMU (the owner's palace, "Uncle Hisan's Palace") fills the block between Hira St, Al-Mohammadiyah St,
  // Tahlia St and Quraish St (walls x 500–780, y 195–780). Palace Drive comes in from Hira Street (STOP when you come out)
  // through the Grand Mamu Gate (y 195), past the forecourt and the Diwan lawn, to the palace porch. Behind the palace a big
  // open ground is kept for later (garage course, 4x4 start, games...). The grounds are drawn and run by js/src/16b-city.js.
  // private: no traffic, no jobs or random addresses on it.   nowall: no dead-end wall (the porch is open ground)
  N(640, 160, { stop: "NS", name: "Qasr Hisan al-Mamu gate junction" }); N(640, 335, { kind: "end", nowall: true, name: "Qasr Hisan al-Mamu" });
  R([640, 160], [640, 335], { type: "city", name: "Palace Drive", limit: 30, private: true });
  chain([[480, -480], [480, -160], [480, 160], [480, 480]], (i) => ({ type: "city", name: "Al-Mohammadiyah Street", limit: 50,
    crossings: i === 0 ? [150] : [],
    zones: i === 1 ? [{ z: "nostop", at: 60, len: 200 }] : [], signs: i === 1 ? [{ id: "r_nostop", at: 60, dir: 1 }, { id: "r_nostop", at: 60, dir: -1 }] : [] }));
  return {
    name: "Jeddah — Al-Rawdah district", arabic: "جدة — حي الروضة",
    nodes, roads,
    spawn: { road: roads.findIndex((r) => r.name === "Hira Street"), at: 40, dir: 1 },
    // GPS missions on this map (stage 3). from/to = a road given by its two end nodes (driving from -> to), at = metres from 'from'.
    // The shortest legal route is found automatically; leave it and the GPS re-routes (no checkpoints).
    missions: [
      { name: "Hira Street to the restaurant", level: "Easy",
        brief: "Short city drive: give way, a one-way street, then park at the restaurant on Al-Khalidiyah Street.",
        from: { from: "n-480_160", to: "n-160_160", at: 40 }, to: { from: "n-160_480", to: "n-480_480", at: 160 } },
      { name: "School run on Al-Andalus", level: "Easy",
        brief: "Sari Street through the traffic lights, then into the 30 km/h school zone.",
        from: { from: "n480_-160", to: "n160_-160", at: 90 }, to: { from: "n-480_-160", to: "n-480_160", at: 260 } },
      { name: "Roundabout and lights to Quraish Street", level: "Medium",
        brief: "Round Al-Rawdah roundabout, lights on Prince Sultan Road, then Quraish Street.",
        from: { from: "n-160_480", to: "n160_480", at: 60 }, to: { from: "n160_800", to: "n800_800", at: 420 } },
      { name: "Big roads: Palestine and Tahlia", level: "Hard",
        brief: "3-lane Palestine Street, road works closing the right lane (signal, change lane early) and light junctions with turns.",
        from: { from: "n160_-160", to: "n160_-480", at: 60 }, to: { from: "n800_-160", to: "n800_160", at: 200 } },
      { name: "Patience on Makkah Road", level: "Medium",
        brief: "Out on the highway: limits step up 80-100-120 and down again, minimum speed, then round the turnaround and back. Stay patient.",
        from: { from: "n800_-800", to: "n1460_-800", at: 60 }, to: { from: "n1460_-800", to: "n800_-800", at: 330 } },
      { name: "School, hospital and mosque", level: "Medium",
        brief: "Local streets: zebra crossings, speed bumps, the hospital's no-horn zone and STOP signs at every big road.",
        from: { from: "n480_-480", to: "n480_-160", at: 40 }, to: { from: "n-480_160", to: "n-160_160", at: 120 } },
      { name: "Rush hour across town", level: "Hard",
        brief: "From King Abdulaziz Road across the whole district to Tahlia Street, in heavy traffic. Lanes, lights, people crossing.",
        from: { from: "n-800_-480", to: "n-480_-480", at: 60 }, to: { from: "n800_160", to: "n800_800", at: 320 } },
    ],
  };
})();
