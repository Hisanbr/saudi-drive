/* =====================================================================
   ASSETS — downloadable art, loaded in the background after the game starts (the game never waits for them).
   Saved by the app for offline play after the first time (sw.js "assets" cache, kept across updates:
   if you change a file, give it a new name). Texture quality is a setting: Low = textures drawn in code
   (no download), Medium = 1K, High = 2K. All files here are CC0 (free for any use, no credit needed).
   ---------------------------------------------------------------------
   skies:    HDR sky per time of day -> lighting + reflections (Poly Haven, CC0). 1K is plenty: reflections are
             blurred to 256 px anyway. The visible sky stays the clean gradient dome (these photos are not Jeddah).
   textures: PBR sets (color, normal, roughness) per world material (ambientCG, CC0) at 1k/ and 2k/.
             mat = MAT key in the engine; tile = metres one texture covers; tint = colour multiplier (1 = as is)
   ===================================================================== */
window.ASSETS = {
  skies: {
    day:    { file: "skies/kloofendal_43d_clear_1k.hdr", src: "Poly Haven · Kloofendal 43d Clear (CC0)" },
    sunset: { file: "skies/venice_sunset_1k.hdr", src: "Poly Haven · Venice Sunset (CC0)" },
    night:  { file: "skies/cobblestone_street_night_1k.hdr", src: "Poly Haven · Cobblestone Street Night (CC0)" },
  },
  textures: {
    asphalt:  { dir: "textures/asphalt", mat: "asphalt", tile: 3.5, tint: 0xb4b4b4, src: "Poly Haven · Asphalt 04 (CC0)" },
    pavement: { dir: "textures/pavement", mat: "walk", tile: 1.8, tint: 0xf2ead8, src: "Poly Haven · Concrete Pavers (CC0)" },
    sand:     { dir: "textures/sand", mat: "sand", tile: 5, tint: 0xf3d9a6, src: "Poly Haven · Dense Sand (CC0)" },
  },
};
