/* =====================================================================
   FINES & MISTAKES  —  edit amounts and wording here.
   Amounts are SAR ranges as published by Saudi traffic sources (late 2025 / 2026).
   They change: check Absher / moi.gov.sa and update this table.
   'sign' = which sign picture shows on the fine card (ids from signs.js), or null.
   ===================================================================== */
window.FINES = {
  rightpass:  { en: "Overtook on the right",                ar: "التجاوز من جهة اليمين",            min: 300,  max: 500,  sign: null },
  seatbelt:   { en: "No seat belt",                          ar: "عدم ربط حزام الأمان",              min: 150,  max: 300,  sign: null },
  stop:       { en: "Did not stop fully at the STOP sign",   ar: "عدم التوقف عند إشارة قف",          min: 500,  max: 900,  sign: "p_stop" },
  giveway:    { en: "Did not give way",                      ar: "عدم إعطاء الأولوية",               min: 500,  max: 900,  sign: "p_yield" },
  ringway:    { en: "Did not give way at the roundabout",    ar: "عدم إعطاء الأولوية في الدوار",      min: 500,  max: 900,  sign: "p_yield" },
  pedestrian: { en: "Did not give way to a pedestrian",      ar: "عدم إعطاء الأولوية للمشاة",         min: 500,  max: 900,  sign: "i_ped" },
  redlight:   { en: "Ran a red light",                       ar: "قطع الإشارة الحمراء",               min: 3000, max: 6000, sign: "w_lights" },
  noentry:    { en: "Entered a no-entry road",               ar: "الدخول في طريق ممنوع الدخول",       min: 3000, max: 6000, sign: "r_noentry" },
  wrongway:   { en: "Driving against traffic",               ar: "السير عكس الاتجاه",                 min: 3000, max: 6000, sign: "r_noentry" },
  noturn:     { en: "Turned where the sign bans it",         ar: "مخالفة إشارة منع الانعطاف",         min: 500,  max: 900,  sign: "r_noleft" },
  uturn:      { en: "U-turn where it is banned",             ar: "الدوران للخلف في مكان ممنوع",       min: 500,  max: 900,  sign: "r_nou" },
  overtake:   { en: "Overtaking / crossing a solid line where banned", ar: "التجاوز في الأماكن الممنوعة", min: 1000, max: 2000, sign: "r_noovertake" },
  shoulder:   { en: "Driving on the shoulder or pavement",   ar: "القيادة على الأكتاف أو الأرصفة",     min: 1000, max: 2000, sign: null },
  signal:     { en: "No turn signal",                        ar: "عدم استخدام إشارات الانعطاف",       min: 150,  max: 300,  sign: null },
  horn:       { en: "Horn used in a no-horn zone",           ar: "استخدام المنبه في مكان ممنوع",       min: 300,  max: 500,  sign: "r_nohorn" },
  nostop:     { en: "Stopping in a no-stopping zone",        ar: "التوقف في مكان ممنوع",              min: 100,  max: 150,  sign: "r_nostop" },
  speed:      { en: "Speeding",                              ar: "تجاوز السرعة المحددة",              min: 0,    max: 0,    sign: "speed" },
};

// Speeding fines by km/h over the limit. Table A: limit up to 120. Table B: limit 140.
window.SPEED_TABLE = {
  A: [ { over: 10, min: 150, max: 300 }, { over: 20, min: 300, max: 500 }, { over: 30, min: 800, max: 1000 },
       { over: 40, min: 1200, max: 1500 }, { over: 50, min: 1500, max: 2000 } ],
  B: [ { over: 5, min: 300, max: 500 }, { over: 10, min: 800, max: 1000 }, { over: 20, min: 1200, max: 1500 }, { over: 30, min: 1500, max: 2000 } ],
};

// Mistakes: no fine, but they count against a perfect run.
window.MISTAKES = {
  keepright: { en: "Stayed in the left lanes",           tip: "On the highway keep right unless you are overtaking." },
  tailgate:  { en: "Too close to the car ahead",        tip: "Keep at least 2 seconds behind (count: one thousand one, one thousand two)." },
  nosigstop: { en: "Pulled over without signalling",   tip: "Signal right (or hazards) before you stop at the kerb." },
  tap:       { en: "Bumped another car",                tip: "A small knock still counts. Leave more room." },
  accident:  { en: "Accident!",                         tip: "Keep your distance and watch the road." },
  wrongturn: { en: "Wrong turn",                        tip: "Follow the GPS arrow at the top." },
  amber:     { en: "Went through on amber",             tip: "Amber means stop if you safely can." },
  bump:      { en: "Too fast over the speed bump",      tip: "Slow to about 20 km/h for bumps." },
  overlimit: { en: "Over the speed limit",              tip: "Keep under the number in the red circle." },
  keepright: { en: "Keep right",                        tip: "Drive in the right lane; the left is for oncoming traffic." },
  minspeed:  { en: "Too slow for the minimum speed",    tip: "Blue circle = minimum speed." },
  cone:      { en: "Hit a cone",                        tip: "Change lane early at road works." },
  offroad:   { en: "Left the road",                     tip: "Stay on the asphalt." },
  lightsoff: { en: "Driving at night without headlights", tip: "Switch your headlights on (Lights button or L)." },
  highbeam: { en: "High beam dazzling oncoming traffic", tip: "Dip to low beam when a car comes towards you (Lights button)." },
  solidlane: { en: "Changed lane over a solid line",    tip: "The lines go solid before a junction: choose your lane earlier." },
  wronglane: { en: "Turned from the wrong lane",        tip: "Left turns from the left lane, right turns from the right lane." },
};
