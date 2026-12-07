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

// Mistakes: no fine, but they count against a perfect run. ar / tipAr = the Arabic card (v0.75 setting Card language).
window.MISTAKES = {
  keepright: { en: "Stayed in the left lanes",           tip: "On the highway keep right unless you are overtaking.", ar: "البقاء في المسارات اليسرى", tipAr: "على الطريق السريع التزم باليمين إلا عند التجاوز." },
  tailgate:  { en: "Too close to the car ahead",        tip: "Keep at least 2 seconds behind (count: one thousand one, one thousand two).", ar: "قريب جدًا من السيارة الأمامية", tipAr: "اترك ثانيتين على الأقل بينك وبين السيارة الأمامية." },
  nosigstop: { en: "Pulled over without signalling",   tip: "Signal right (or hazards) before you stop at the kerb.", ar: "التوقف على جانب الطريق دون إشارة", tipAr: "استخدم إشارة اليمين (أو الطوارئ) قبل التوقف عند الرصيف." },
  tap:       { en: "Bumped another car",                tip: "A small knock still counts. Leave more room.", ar: "اصطدام خفيف بسيارة أخرى", tipAr: "حتى الاصطدام الخفيف يُحسب. اترك مسافة أكبر." },
  accident:  { en: "Accident!",                         tip: "Keep your distance and watch the road.", ar: "حادث!", tipAr: "حافظ على المسافة وانتبه للطريق." },
  wrongturn: { en: "Wrong turn",                        tip: "Follow the GPS arrow at the top.", ar: "انعطاف خاطئ", tipAr: "اتبع سهم الملاحة في الأعلى." },
  amber:     { en: "Went through on amber",             tip: "Amber means stop if you safely can.", ar: "المرور أثناء الإشارة الصفراء", tipAr: "الأصفر يعني التوقف إن أمكنك ذلك بأمان." },
  bump:      { en: "Too fast over the speed bump",      tip: "Slow to about 20 km/h for bumps.", ar: "سرعة عالية فوق المطب", tipAr: "خفف السرعة إلى نحو 20 كم/س عند المطبات." },
  overlimit: { en: "Over the speed limit",              tip: "Keep under the number in the red circle.", ar: "تجاوز الحد الأقصى للسرعة", tipAr: "ابقَ تحت الرقم في الدائرة الحمراء." },
  keepright2: { en: "Keep right",                       tip: "Drive in the right lane; the left is for oncoming traffic.", ar: "التزم باليمين", tipAr: "قُد في المسار الأيمن؛ اليسار لحركة المرور المقابلة." },
  minspeed:  { en: "Too slow for the minimum speed",    tip: "Blue circle = minimum speed.", ar: "أبطأ من الحد الأدنى للسرعة", tipAr: "الدائرة الزرقاء = الحد الأدنى للسرعة." },
  cone:      { en: "Hit a cone",                        tip: "Change lane early at road works.", ar: "اصطدام بمخروط", tipAr: "غيّر المسار مبكرًا عند أعمال الطريق." },
  offroad:   { en: "Left the road",                     tip: "Stay on the asphalt.", ar: "الخروج عن الطريق", tipAr: "ابقَ على الإسفلت." },
  lightsoff: { en: "Driving at night without headlights", tip: "Switch your headlights on (Lights button or L).", ar: "القيادة ليلًا دون أضواء أمامية", tipAr: "شغّل الأضواء الأمامية (زر الأضواء أو L)." },
  highbeam: { en: "High beam dazzling oncoming traffic", tip: "Dip to low beam when a car comes towards you (Lights button).", ar: "الضوء العالي يبهر القادمين", tipAr: "انتقل إلى الضوء المنخفض عند اقتراب سيارة مقابلة." },
  solidlane: { en: "Changed lane over a solid line",    tip: "The lines go solid before a junction: choose your lane earlier.", ar: "تغيير المسار فوق خط متصل", tipAr: "تصبح الخطوط متصلة قبل التقاطع: اختر مسارك مبكرًا." },
  wronglane: { en: "Turned from the wrong lane",        tip: "Left turns from the left lane, right turns from the right lane.", ar: "الانعطاف من المسار الخطأ", tipAr: "الانعطاف لليسار من المسار الأيسر، ولليمين من المسار الأيمن." },
  // M6 (Act II missions)
  blockbox:  { en: "Stopped inside the junction",        tip: "Only drive into the junction when your exit is clear: wait behind the line.", ar: "التوقف داخل التقاطع", tipAr: "لا تدخل التقاطع إلا إذا كان مخرجك خاليًا: انتظر خلف الخط." },
  latesignal: { en: "Signalled too late",                tip: "Signal at least 30 m before you turn, so others know early.", ar: "استخدام الإشارة متأخرًا", tipAr: "استخدم الإشارة قبل الانعطاف بـ 30 مترًا على الأقل." },
  // M8 (Act III missions)
  cutin:     { en: "Cut in too close",                  tip: "Before you change lane, check the mirror: the car behind in that lane must be at least 2 seconds away.", ar: "الدخول إلى المسار بمسافة قريبة جدًا", tipAr: "قبل تغيير المسار انظر في المرآة: يجب أن تكون السيارة الخلفية في ذلك المسار على بعد ثانيتين على الأقل." },
};
