// Prepare a Sketchfab car whose four wheels are merged into one mesh per material (e.g. the 2006 Camry):
// splits the wheel materials into four corner pieces (so the game can spin and steer each wheel) and turns the
// model so its length runs along z. Then compress with gltf-transform (see docs/HANDOVER.md, "Assets").
//   NODE_PATH=<dir>/node_modules node tools/hero-split.js in.glb out.glb "^(tyre|rims)$"
const { NodeIO } = require("@gltf-transform/core");
const { ALL_EXTENSIONS } = require("@gltf-transform/extensions");
const { compactPrimitive } = require("@gltf-transform/functions");
(async () => {
  const [inp, out, pat] = process.argv.slice(2), re = new RegExp(pat, "i");
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS), doc = await io.read(inp), root = doc.getRoot();
  // car centre from the wheel parts (local mesh space; this exporter leaves mesh nodes without transforms)
  let mn = [1e9, 1e9, 1e9], mx = [-1e9, -1e9, -1e9];
  const wheelPrims = [];
  for (const m of root.listMeshes()) for (const p of m.listPrimitives()) if (p.getMaterial() && re.test(p.getMaterial().getName())) {
    wheelPrims.push([m, p]); const a = p.getAttribute("POSITION"); const lo = a.getMin([]), hi = a.getMax([]);
    for (let i = 0; i < 3; i++) { mn[i] = Math.min(mn[i], lo[i]); mx[i] = Math.max(mx[i], hi[i]); }
  }
  const mid = mn.map((v, i) => (v + mx[i]) / 2), ext = mx.map((v, i) => v - mn[i]);
  const ax = [0, 1, 2].sort((a, b) => ext[b] - ext[a]).slice(0, 2);   // the two long axes = length and width
  for (const [m, p] of wheelPrims) {
    const pos = p.getAttribute("POSITION"), idx = p.getIndices().getArray(), parts = [[], [], [], []], v = [];
    for (let t = 0; t < idx.length; t += 3) {
      const c = [0, 0, 0]; for (let k = 0; k < 3; k++) { pos.getElement(idx[t + k], v); c[0] += v[0]; c[1] += v[1]; c[2] += v[2]; }
      const q = (c[ax[0]] / 3 < mid[ax[0]] ? 0 : 1) + (c[ax[1]] / 3 < mid[ax[1]] ? 0 : 2);
      parts[q].push(idx[t], idx[t + 1], idx[t + 2]);
    }
    parts.forEach((list, q) => {
      if (!list.length) return;
      const np = p.clone(); np.setIndices(doc.createAccessor().setType("SCALAR").setArray(new Uint32Array(list)));
      compactPrimitive(np); m.addPrimitive(np);
    });
    m.removePrimitive(p); p.dispose();
  }
  // length along z: wrap the scene's roots in a node turned 90° about y (the game reads which end is the front from cars.js)
  for (const sc of root.listScenes()) {
    const turn = doc.createNode("turn").setRotation([0, Math.SQRT1_2, 0, Math.SQRT1_2]);
    for (const n of sc.listChildren()) { sc.removeChild(n); turn.addChild(n); }
    sc.addChild(turn);
  }
  await io.write(out, doc);
  console.log("split", wheelPrims.length, "wheel primitives; centre", mid.map((x) => x.toFixed(0)).join(","));
})();
