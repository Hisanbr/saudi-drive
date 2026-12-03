// =====================================================================
// PLAYER
// =====================================================================
const P = { x: 0, y: 0, a: 0, v: 0, steer: 0, gear: 1, sel: "D", park: false, engine: true, belt: false, ind: 0, indT: 0, beam: 0, haz: false, braking: false, idx: 0, s: 0, d: 0, dot: 1, loc: null };
let PM, DASH, WHEEL, BL = [], INDL = [], REV;
// the player's car (garage choice) — see cars.js
const CARKEY = window.CARS && window.CARS[SET.car] ? SET.car : window.CARS && window.CARS.cls ? "cls" : "sedan", CAR = window.CARS[CARKEY];
const SEAT = new THREE.Vector3(-0.4, CAR.seat, 0.08);   // driver's eye in the car
function buildPlayer() {
  PM = carMesh(window.CAR_COLORS[SET.color ?? 0] ?? 0xf7f7f7, CARKEY, null, true);
  PM.rotation.order = "YXZ";   // heading, then pitch, then roll (for body lean)
  const ind = new THREE.MeshBasicMaterial({ color: 0x5a3a10 }), fz = -PM.userData.front + 0.15, bz = -PM.userData.back - 0.15, hx = PM.userData.hx || CAR.width / 2 - 0.04, iy = PM.userData.indY || 0.75;
  for (const [x, z, side] of [[-hx, fz, -1], [hx, fz, 1], [-hx, bz, -1], [hx, bz, 1]]) {
    const m = new THREE.Mesh(PM.userData.hero ? new THREE.SphereGeometry(0.06, 8, 6) : new THREE.BoxGeometry(0.12, 0.12, 0.12), ind.clone()); m.position.set(x, iy, z); m.userData.side = side; PM.add(m); INDL.push(m);
  }
  BL = [PM.userData.tail];
  REV = new THREE.MeshBasicMaterial({ color: 0x555555 });
  const rv = new THREE.Mesh(GEO.lamp, REV); rv.position.set(0, PM.userData.revY || CAR.wr + 0.3, -PM.userData.back + 0.06); PM.add(rv);
  // driver's-eye cockpit (Saudi cars are left-hand drive): dashboard, windscreen frame, doors, mirrors, big wheel.
  // Car-local coordinates: x right, y up, front = -z. The driver's eye is at SEAT.
  DASH = new THREE.Group();
  const cDash = lam(0x24282d), cTop = lam(0x1b1e22), cTrim = lam(0x3b4148), cDoor = lam(0x30353b);
  const box = (w, h, d, m, x, y, z, rx = 0, ry = 0, rz = 0) => { const o = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), m); o.position.set(x, y, z); o.rotation.set(rx, ry, rz); DASH.add(o); return o; };
  const beam = (p, q, t, m) => {   // a bar from point p to point q (car-local)
    const A = new THREE.Vector3(...p), B = new THREE.Vector3(...q), L = A.distanceTo(B);
    const o = new THREE.Mesh(new THREE.BoxGeometry(t, L, t * 1.4), m); o.position.copy(A).add(B).multiplyScalar(0.5);
    o.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), B.clone().sub(A).normalize()); DASH.add(o); return o;
  };
  box(1.74, 0.36, 0.6, cDash, 0, 0.72, -1.0);                   // dashboard body
  box(1.74, 0.045, 0.56, cTop, 0, 0.93, -1.03, 0.18);           // dashboard top, lower at the windscreen so a bit of bonnet shows
  box(0.62, 0.025, 0.2, cTop, -0.4, 1.1, -0.93, 0.22);           // visor over the instrument cluster (driver side)
  box(0.3, 0.36, 0.5, cDash, 0, 0.62, -0.62);                   // centre console
  // windscreen frame: thin A-pillars, header, and the roof lining above you
  beam([-0.86, 0.95, -1.22], [-0.71, 1.5, -0.45], 0.045, cTrim); beam([0.86, 0.95, -1.22], [0.71, 1.5, -0.45], 0.045, cTrim);
  box(1.44, 0.06, 0.1, cTrim, 0, 1.5, -0.45);
  box(1.6, 0.04, 1.1, cDoor, 0, 1.56, 0.1);
  box(1.66, 0.02, 1.5, cDash, 0, 0.93, -0.05);                  // cabin floor / seats area (hides the car body below you)
  // doors with window sill, and the door mirrors outside
  for (const sd of [-1, 1]) {
    box(0.06, 0.45, 1.45, cDoor, sd * 0.88, 0.72, -0.12);
    box(0.1, 0.04, 1.45, cTrim, sd * 0.86, 0.95, -0.12);
    box(0.06, 0.14, 0.22, cTop, sd * 1.04, 1.08, -0.98, 0, sd * 0.3);
    // mirror glass: a plane facing your eye; v0.34 shows a live picture (side mirrors, see SIDEMIR in the loop)
    const gl = new THREE.Mesh(new THREE.PlaneGeometry(0.19, 0.11), new THREE.MeshBasicMaterial({ color: 0x9fb4c4 }));
    gl.position.set(sd * 1.0 - sd * 0.012, 1.08, -0.98); DASH.add(gl); gl.lookAt(new THREE.Vector3(SEAT.x, SEAT.y - (CAR.seat - 1.3), SEAT.z));
    gl.userData.side = sd; (DASH.userData.mirrors = DASH.userData.mirrors || []).push(gl);
  }
  // steering wheel: rim, hub and three spokes, in a tilted holder so it turns about its own axis
  const holder = new THREE.Group(); holder.position.set(-0.4, 0.94, -0.6); holder.rotation.x = -0.45; DASH.add(holder);
  WHEEL = new THREE.Group(); holder.add(WHEEL);
  WHEEL.add(new THREE.Mesh(new THREE.TorusGeometry(0.19, 0.028, 8, 28), cTop));
  WHEEL.add(new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, 0.05, 14).rotateX(Math.PI / 2), cTrim));
  for (const ang of [0, Math.PI, -Math.PI / 2]) { const sp = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.035, 0.03), cTop); sp.position.set(Math.cos(ang) * 0.1, Math.sin(ang) * 0.1, 0); sp.rotation.z = ang; WHEEL.add(sp); }   // left, right, down
  const column = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.045, 0.3, 8).rotateX(Math.PI / 2), cDash); column.position.set(0, 0, -0.16); holder.add(column);
  DASH.position.y = CAR.seat - 1.3;   // taller cars: the cockpit sits higher
  PM.add(DASH);
  scene.add(PM);
}

