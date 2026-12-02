/* =====================================================================
   MISSION / MAP DATA  —  edit this file to change the road and situations.
   ---------------------------------------------------------------------
   The road is built piece by piece like a turtle drawing:
     {t:'road',  len, type, limit, center, ev:[...]}      straight road
     {t:'curve', angle, r, type, ev:[...]}                 bend (+ = right, - = left), r = radius in m
     {t:'junction', turn:'L'|'R'|'S', control:'stop'|'light'|'none', arms:{L,S,R}, ev:[...]}
     {t:'roundabout', exit:1|2|3, arms:{1,2,3}, cars:n, ev:[...]}
   type:   'city' (1 lane each way + pavements), 'rural' (1 lane each way), 'highway' (2 lanes each way)
   arms:   'legal' (a normal road you must NOT take — wrong turn), 'noentry' (No Entry sign),
           'noturn' (turn banned by a sign), 'none' (no road there). The route's own exit needs no entry.
   center: 'broken' | 'solid' | 'double'  (centre line paint)
   Events (ev) — 'at' is metres from the start of the piece (negative = before it):
     {at, k:'sign', id, side:'R'|'L'}     place a sign (ids from SIGNS in signs.js)
     {at, k:'limit', v}                   speed limit sign + new limit from here
     {at, k:'zone', z, len}               z = 'school','nouturn','noovertake','nostop','minspeed','works','nohorn'
     {at, k:'bump'} {at, k:'crossing'} {at, k:'camel'} {at, k:'kids'}
     {at, k:'truck', v}                   slow truck ahead in your lane (v km/h)
     {at, k:'cones', len}                 cones closing the right lane (highway)
     {at, k:'finish'}                     green parking box = end of mission
     {at, k:'msg', text}                  instruction banner
   ===================================================================== */
window.LEVEL = {
  name: "Zero-fine mission",
  arabic: "مهمة صفر مخالفات",
  start: { x: 0, y: 0, a: 0 },
  pieces: [
    // ---------- 1. Home street ----------
    { t: "road", len: 140, type: "city", limit: 40, name: "Home street", ev: [
      { at: 4, k: "msg", text: "Fasten your seat belt, then drive. Follow the GPS at the top." },
      { at: 18, k: "limit", v: 40 },
      { at: 45, k: "sign", id: "i_mosque" },
      { at: 70, k: "sign", id: "w_bump" },
      { at: 100, k: "bump" },
      { at: 112, k: "sign", id: "w_stopahead" },
    ]},
    // ---------- 2. STOP junction, turn right ----------
    { t: "junction", turn: "R", control: "stop", cross: true, arms: { L: "legal", S: "legal" }, name: "STOP junction" },
    // ---------- 3. School street with crossing ----------
    { t: "road", len: 190, type: "city", name: "School street", ev: [
      { at: 10, k: "limit", v: 50 },
      { at: 40, k: "sign", id: "w_school" },
      { at: 50, k: "limit", v: 30 },
      { at: 50, k: "zone", z: "school", len: 95 },
      { at: 70, k: "kids" },
      { at: 85, k: "sign", id: "w_ped" },
      { at: 118, k: "sign", id: "i_ped" },
      { at: 120, k: "crossing" },
      { at: 150, k: "limit", v: 50 },
      { at: 165, k: "sign", id: "w_lights" },
    ]},
    // ---------- 4. Traffic lights, turn left (straight is a one-way street) ----------
    { t: "junction", turn: "L", control: "light", arms: { S: "noentry", R: "legal" }, name: "Traffic lights" },
    // ---------- 5. Avenue to the first roundabout ----------
    { t: "road", len: 170, type: "city", name: "Avenue", ev: [
      { at: 12, k: "limit", v: 60 },
      { at: 30, k: "sign", id: "r_nou" },
      { at: 30, k: "zone", z: "nouturn", len: 110 },
      { at: 60, k: "sign", id: "i_hospital" },
      { at: 85, k: "sign", id: "r_nohorn" },
      { at: 85, k: "zone", z: "nohorn", len: 70 },
      { at: 110, k: "sign", id: "w_round" },
      { at: 150, k: "sign", id: "m_round" },
      { at: 162, k: "sign", id: "p_yield" },
    ]},
    // ---------- 6. Roundabout, 2nd exit ----------
    { t: "roundabout", exit: 2, arms: { 1: "legal", 3: "noentry" }, cars: 3, name: "Roundabout 1" },
    // ---------- 7. Priority road, no left turn ----------
    { t: "road", len: 150, type: "city", name: "Main road", ev: [
      { at: 10, k: "sign", id: "p_prio" },
      { at: 40, k: "sign", id: "i_fuel" },
      { at: 70, k: "sign", id: "w_cross" },
      { at: 120, k: "sign", id: "r_noleft" },
    ]},
    { t: "junction", turn: "S", control: "none", arms: { L: "noturn", R: "legal" }, name: "No-left-turn junction" },
    // ---------- 8. Leaving town -> highway ----------
    // limits rise step by step with room to react: 60 -> 80 (in town) -> 120 (well onto the highway)
    { t: "road", len: 420, type: "city", name: "Leaving town", ev: [
      { at: 20, k: "sign", id: "i_motorway" },
      { at: 30, k: "sign", id: "g_direction" },
      { at: 200, k: "limit", v: 80 },
    ]},
    { t: "road", len: 520, type: "highway", name: "Highway", ev: [
      { at: 260, k: "limit", v: 120 },
      { at: 290, k: "sign", id: "m_minspeed" },
      { at: 290, k: "zone", z: "minspeed", len: 150 },
      { at: 495, k: "sign", id: "w_curve_r" },
    ]},
    { t: "curve", angle: 55, r: 260, type: "highway", ev: [] },
    { t: "road", len: 330, type: "highway", name: "Camel country", ev: [
      { at: 30, k: "sign", id: "w_camel" },
      { at: 80, k: "sign", id: "w_dunes" },
      { at: 210, k: "camel" },
      { at: 300, k: "sign", id: "t_works" },
    ]},
    // road works: the limit steps down 120 -> 100 -> 80 -> 60, each with time to slow down
    { t: "road", len: 560, type: "highway", name: "Road works", works: true, ev: [
      { at: 10, k: "limit", v: 100 },
      { at: 80, k: "sign", id: "t_lane" },
      { at: 150, k: "limit", v: 80 },
      { at: 250, k: "limit", v: 60 },
      { at: 250, k: "zone", z: "works", len: 260 },
      { at: 300, k: "cones", len: 130 },
      { at: 520, k: "sign", id: "r_endall" },
      { at: 530, k: "limit", v: 100 },
    ]},
    { t: "curve", angle: -45, r: 280, type: "highway", ev: [{ at: -30, k: "sign", id: "w_curve_l" }] },
    { t: "road", len: 380, type: "highway", name: "Highway exit", ev: [
      { at: 20, k: "sign", id: "i_motorway_end" },
      { at: 200, k: "limit", v: 80 },
    ]},
    // ---------- 9. Rural road with slow truck, no overtaking ----------
    { t: "road", len: 330, type: "rural", center: "solid", name: "Rural road", ev: [
      { at: 50, k: "sign", id: "r_noovertake" },
      { at: 50, k: "zone", z: "noovertake", len: 260 },
      { at: 60, k: "truck", v: 45 },
      { at: 160, k: "sign", id: "w_slip" },
      { at: 310, k: "sign", id: "r_endovertake" },
    ]},
    { t: "road", len: 60, type: "rural", ev: [{ at: 20, k: "sign", id: "w_dcurve_r" }] },
    { t: "curve", angle: 35, r: 110, type: "rural", ev: [] },
    { t: "curve", angle: -35, r: 110, type: "rural", ev: [] },
    // ---------- 10. Back into town, second roundabout ----------
    { t: "road", len: 330, type: "city", name: "Town entrance", ev: [
      { at: 10, k: "limit", v: 60 },
      { at: 40, k: "sign", id: "i_hotel" },
      { at: 210, k: "limit", v: 50 },
      { at: 270, k: "sign", id: "w_round" },
      { at: 322, k: "sign", id: "p_yield" },
    ]},
    { t: "roundabout", exit: 3, arms: { 1: "legal", 2: "legal" }, cars: 4, name: "Roundabout 2" },
    // ---------- 11. Destination ----------
    { t: "road", len: 170, type: "city", name: "Destination street", ev: [
      { at: 10, k: "limit", v: 40 },
      { at: 25, k: "sign", id: "r_nostop" },
      { at: 25, k: "zone", z: "nostop", len: 95 },
      { at: 75, k: "sign", id: "i_food" },
      { at: 125, k: "sign", id: "i_parking" },
      { at: 150, k: "finish" },
    ]},
    { t: "road", len: 40, type: "city", ev: [] },
  ],
};
