// v0.85: prepare a hero car for the game (your car) or for traffic.
//   cd <dir with @gltf-transform/* + meshoptimizer> && node <repo>/tools/car-prep.mjs in.glb out.glb [--drop REGEX] [--ratio R] [--glass REGEX]
// 1. --drop: removes parts by material name (traffic cars have no interior: seats, dashboard, engine)
// 2. --ratio R [--error E]: simplifies the mesh to about R of its triangles, allowed shape error E (share of the size; meshoptimizer; wheels stay separate parts)
// 3. NORMALS: the shipped models had 8-bit normals (KHR_mesh_quantization i8). On a curved car body that smears the shine
//    into patches and makes panels look dented. Normals are recomputed from the geometry (angle-weighted); where the
//    recomputed one is within 30° of the model's own normal it replaces it (precision fix), otherwise the model's
//    authored normal is kept (hard edges stay hard).
// 4. meshopt compression again with 12-bit normals (i16) instead of 8-bit.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dequantize, weld, simplify, prune, meshopt, dedup } from '@gltf-transform/functions';
import { MeshoptDecoder, MeshoptEncoder, MeshoptSimplifier } from 'meshoptimizer';

const args = process.argv.slice(2);
const [inp, out] = args;
const opt = (k, d) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : d; };
const drop = opt('--drop', null) ? new RegExp(opt('--drop'), 'i') : null;
const ratio = parseFloat(opt('--ratio', '1'));

await Promise.all([MeshoptDecoder.ready, MeshoptEncoder.ready, MeshoptSimplifier.ready]);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder, 'meshopt.encoder': MeshoptEncoder });
const doc = await io.read(inp);
const root = doc.getRoot();
const tris = () => root.listMeshes().reduce((a, m) => a + m.listPrimitives().reduce((b, p) => b + (p.getIndices() ? p.getIndices().getCount() : p.getAttribute('POSITION').getCount()) / 3, 0), 0);
const t0 = tris();
if (drop) for (const m of root.listMeshes()) for (const p of m.listPrimitives()) {
  if (p.getMaterial() && drop.test(p.getMaterial().getName())) { m.removePrimitive(p); p.dispose(); }
}
await doc.transform(dequantize());
if (ratio < 0.999) await doc.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio, error: parseFloat(opt('--error', '0.004')) }));
// normals: recompute + blend with the authored ones
const cosKeep = Math.cos((30 * Math.PI) / 180);
let fixed = 0, kept = 0;
for (const m of root.listMeshes()) for (const p of m.listPrimitives()) {
  const pos = p.getAttribute('POSITION'), nor = p.getAttribute('NORMAL');
  if (!pos || !nor) continue;
  const n = pos.getCount(), acc = new Float32Array(n * 3);
  const idx = p.getIndices() ? p.getIndices().getArray() : Uint32Array.from({ length: n }, (_, i) => i);
  const a = [0, 0, 0], b = [0, 0, 0], c = [0, 0, 0];
  for (let t = 0; t < idx.length; t += 3) {
    const i0 = idx[t], i1 = idx[t + 1], i2 = idx[t + 2];
    pos.getElement(i0, a); pos.getElement(i1, b); pos.getElement(i2, c);
    const e1 = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], e2 = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
    const fn = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]];   // area-weighted
    for (const [i, p0, p1, p2] of [[i0, a, b, c], [i1, b, c, a], [i2, c, a, b]]) {
      // angle weight at this corner
      const u = [p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]], v = [p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]];
      const lu = Math.hypot(...u), lv = Math.hypot(...v);
      const w = lu > 0 && lv > 0 ? Math.acos(Math.max(-1, Math.min(1, (u[0] * v[0] + u[1] * v[1] + u[2] * v[2]) / (lu * lv)))) : 0;
      const lf = Math.hypot(...fn) || 1;
      acc[i * 3] += (fn[0] / lf) * w; acc[i * 3 + 1] += (fn[1] / lf) * w; acc[i * 3 + 2] += (fn[2] / lf) * w;
    }
  }
  const o = [0, 0, 0];
  for (let i = 0; i < n; i++) {
    nor.getElement(i, o);
    const lo = Math.hypot(...o) || 1;
    const x = acc[i * 3], y = acc[i * 3 + 1], z = acc[i * 3 + 2], l = Math.hypot(x, y, z);
    if (l < 1e-9) continue;
    const nn = [x / l, y / l, z / l];
    if ((nn[0] * o[0] + nn[1] * o[1] + nn[2] * o[2]) / lo > cosKeep) { nor.setElement(i, nn); fixed++; }
    else { nor.setElement(i, [o[0] / lo, o[1] / lo, o[2] / lo]); kept++; }
  }
}
await doc.transform(prune(), dedup(), meshopt({ encoder: MeshoptEncoder, level: 'medium', quantizeNormal: 12, quantizePosition: 14 }));
await io.write(out, doc);
console.log(`${out}: ${Math.round(t0)} -> ${Math.round(tris())} triangles; normals ${fixed} recomputed, ${kept} kept (hard edges)`);
