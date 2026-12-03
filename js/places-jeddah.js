/* =====================================================================
   PLACES (Jeddah map) — fixed named destinations, ready for the map update (destination picker + route planning).
   Each place sits on a road of map-jeddah.js: road = its two end node ids (driving from -> to) + metres from 'from';
   the entrance is on the right-hand side of that direction. Names are made up for the game (inspired, not exact).
   kind: mosque | school | hospital | mall | food | fuel | park | office | market | cafe | press | palace | road
   star: shown first in the destination list and with a gold star on the map
   ===================================================================== */
window.PLACES = [
  { id: "alhabib",  kind: "press",    name: "Al-Habib Digital Printing Press", ar: "مطبعة الحبيب الرقمية", star: true, road: { from: "n160_-160", to: "n480_-160", at: 150 } },
  { id: "palace",   kind: "palace",   name: "My Palace",               ar: "قصري",                   star: true, road: { from: "n480_370", to: "n660_370", at: 150 } },
  { id: "mosque",   kind: "mosque",   name: "Al-Rawdah Mosque",        ar: "مسجد الروضة",          road: { from: "n-160_-160", to: "n-160_160", at: 150 } },
  { id: "school",   kind: "school",   name: "Al-Andalus School",       ar: "مدرسة الأندلس",         road: { from: "n-480_-160", to: "n-480_160", at: 260 } },
  { id: "hospital", kind: "hospital", name: "Al-Rawdah Hospital",      ar: "مستشفى الروضة",         road: { from: "n-480_160", to: "n-160_160", at: 120 } },
  { id: "mall",     kind: "mall",     name: "Tahlia Mall",             ar: "مول التحلية",            road: { from: "n800_-160", to: "n800_160", at: 200 } },
  { id: "food",     kind: "food",     name: "Al-Khalidiyah Restaurants", ar: "مطاعم الخالدية",       road: { from: "n-160_480", to: "n-480_480", at: 160 } },
  { id: "food2",    kind: "food",     name: "Quraish Shawarma",        ar: "شاورما قريش",            road: { from: "n160_800", to: "n800_800", at: 260 } },
  { id: "fuel",     kind: "fuel",     name: "Sari Street Fuel Station", ar: "محطة وقود شارع صاري",  road: { from: "n-480_-160", to: "n-160_-160", at: 150 } },
  { id: "park",     kind: "park",     name: "Hira Park",               ar: "حديقة حراء",             road: { from: "n160_160", to: "n480_160", at: 160 } },
  { id: "offices",  kind: "office",   name: "Palestine Street Offices", ar: "مكاتب شارع فلسطين",    road: { from: "n-800_-800", to: "n160_-800", at: 500 } },
  { id: "market",   kind: "market",   name: "Quraish Market",          ar: "سوق قريش",               road: { from: "n-800_800", to: "n160_800", at: 400 } },
  { id: "cafe",     kind: "cafe",     name: "Roundabout Café",         ar: "مقهى الدوار",            road: { from: "n160_160", to: "n160_480", at: 200 } },
  { id: "makkah",   kind: "road",     name: "Makkah Road (east)",      ar: "طريق مكة",               road: { from: "n1460_-800", to: "n3460_-800", at: 600 } },
];
