#!/usr/bin/env python3
"""v0.80 REAL JEDDAH: builds js/map-real.js (same format as js/map-jeddah.js) from OpenStreetMap.

    python3 tools/osm-jeddah.py --fetch     # download the area again from api.openstreetmap.org -> tools/osm/rawdah.json.gz
    python3 tools/osm-jeddah.py             # build js/map-real.js from that extract (needs: pip install shapely)
    python3 tools/osm-jeddah.py --png /tmp/map.png   # also draw the result

Map data © OpenStreetMap contributors, ODbL 1.0 (credit shown in the game). The district: Al-Rawdah, Jeddah — bounded by
Prince Sultan Road (west), Sari Road (north), King Fahd Road (east) and Tahlia / Al Saif Square (south).

Steps: keep the drivable streets (primary .. tertiary, unclassified, named residential) -> roundabouts collapse to one ring
node -> DUAL CARRIAGEWAYS MERGED: each one-way carriageway is paired with the opposite one of the same road (parallel,
5-75 m apart); the northbound/eastbound one becomes the centre line of a two-way avenue, the other is dropped -> every
line is cut where lines cross, side streets that stop at a carriageway are extended to the centre line -> nearby node
points are clustered into one junction -> junctions too close for their kerb corners are merged (same set-back formula
as godot/scripts/net.gd) -> straight-through pieces are joined into one road with `via` points -> short dead ends go ->
the largest connected network is kept. Saudi defaults: limits 80 / 70 / 50 / 40, traffic lights where OSM has signals
or two avenues meet, STOP for small streets meeting an avenue, give-way for the lesser street at small crossings.
Then the game parts are added: Makkah Road + the Desert Highway from the east end of Tahlia, the practice loop, Qasr
Hisan al-Mamu (palace plot + Palace Drive), places (from OSM names + Al-Habib Press), U-turn openings, crossings, bumps.
"""
import gzip, json, math, os, sys, urllib.request, xml.etree.ElementTree as ET
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
RAW = os.path.join(HERE, "osm", "rawdah.json.gz")
OUT = os.path.join(ROOT, "js", "map-real.js")

LAT0, LON0 = 21.556, 39.160            # map origin (0, 0) — middle of the district
KX = 111320.0 * math.cos(math.radians(LAT0))
KY = 111320.0
BBOX = (39.130, 21.535, 39.186, 21.585)  # fetch area (lon0, lat0, lon1, lat1)
# district polygon (metres, x east / y north), traced on the boundary roads
DISTRICT = [(-1537, 2085), (743, 2785), (1583, -35), (-1537, -835)]

RANK = {"trunk": 5, "primary": 4, "secondary": 3, "tertiary": 2, "unclassified": 1, "residential": 0}
LANE = 3.75
TYPES = {"city": (1, 0.0, 2.4), "avenue": (2, 3.0, 0.6), "avenue3": (3, 4.0, 0.6), "highway": (2, 0.0, 0.0), "freeway": (4, 8.0, 3.2), "rural": (1, 0.0, 0.0)}


def hw_of(t):
    lanes, med, edge = TYPES[t]
    return med / 2 + lanes * LANE + edge


def corner_r(hw):
    return 12.0 if hw > 8.0 else 9.0


# ---------------------------------------------------------------- fetch
def fetch():
    lon0, lat0, lon1, lat1 = BBOX
    nodes, ways = {}, {}
    step = 0.014
    lo = lon0
    while lo < lon1 - 1e-9:
        la = lat0
        while la < lat1 - 1e-9:
            url = "https://api.openstreetmap.org/api/0.6/map?bbox=%.4f,%.4f,%.4f,%.4f" % (lo, la, min(lo + step, lon1), min(la + step, lat1))
            print("fetch", url, file=sys.stderr)
            req = urllib.request.Request(url, headers={"User-Agent": "RoadToKSA-Rukhsa map builder (non-commercial game)"})
            root = ET.fromstring(urllib.request.urlopen(req, timeout=180).read())
            for n in root.findall("node"):
                t = {x.get("k"): x.get("v") for x in n.findall("tag")}
                nodes[n.get("id")] = [float(n.get("lat")), float(n.get("lon")), t]
            for w in root.findall("way"):
                t = {x.get("k"): x.get("v") for x in w.findall("tag")}
                ways[w.get("id")] = [[x.get("ref") for x in w.findall("nd")], t]
            la += step
        lo += step
    # keep only what the builder uses: streets, places with a name, signals
    keep_w = {}
    for wid, (nd, t) in ways.items():
        if t.get("highway") in RANK or (t.get("name") and (t.get("amenity") or t.get("shop") or t.get("leisure"))):
            keep_w[wid] = [nd, {k: v for k, v in t.items() if k in ("highway", "name", "name:en", "name:ar", "oneway", "lanes", "maxspeed", "junction", "amenity", "shop", "leisure", "religion", "area")}]
    used = set(i for nd, _ in keep_w.values() for i in nd)
    keep_n = {}
    for i, (la, lo, t) in nodes.items():
        tt = {k: v for k, v in t.items() if k in ("highway", "name", "name:en", "name:ar", "amenity", "shop", "leisure", "religion", "crossing")}
        if i in used or (tt.get("name") and (tt.get("amenity") or tt.get("shop") or tt.get("leisure"))) or tt.get("highway") in ("traffic_signals", "crossing", "stop", "give_way"):
            keep_n[i] = [round(la, 7), round(lo, 7), tt]
    os.makedirs(os.path.dirname(RAW), exist_ok=True)
    with gzip.open(RAW, "wt") as f:
        json.dump({"source": "© OpenStreetMap contributors (ODbL), api.openstreetmap.org", "bbox": BBOX, "nodes": keep_n, "ways": keep_w}, f)
    print("saved", RAW, len(keep_n), "nodes", len(keep_w), "ways", file=sys.stderr)


# ---------------------------------------------------------------- build
def main():
    from shapely.geometry import LineString, Point, Polygon
    from shapely.strtree import STRtree
    from shapely import line_merge
    with gzip.open(RAW, "rt") as f:
        D = json.load(f)
    N, W = D["nodes"], D["ways"]

    def xy(i):
        la, lo, _ = N[i]
        return ((lo - LON0) * KX, (la - LAT0) * KY)

    district = Polygon(DISTRICT)
    inner = district.buffer(45)        # minor streets: up to the boundary roads
    outer = district.buffer(330)       # major roads run on a little and end in turnaround roundabouts

    def nm(t):
        return t.get("name:en") or t.get("name") or ""

    # ---- 1. roundabouts: connected junction=roundabout ways -> one ring node each
    rb_ways = [(wid, nd) for wid, (nd, t) in W.items() if t.get("highway") in RANK and t.get("junction") in ("roundabout", "circular")]
    parent = {}

    def find(a):
        while parent.setdefault(a, a) != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    for wid, nd in rb_ways:
        for i in nd[1:]:
            parent[find(i)] = find(nd[0])
    groups = defaultdict(set)
    for wid, nd in rb_ways:
        for i in nd:
            groups[find(i)].add(i)
    ring_of = {}       # osm node -> ring index
    rings = []         # {x, y}
    for g, ids in groups.items():
        pts = [xy(i) for i in ids if i in N]
        cx = sum(p[0] for p in pts) / len(pts)
        cy = sum(p[1] for p in pts) / len(pts)
        if not inner.contains(Point(cx, cy)):
            continue
        for i in ids:
            ring_of[i] = len(rings)
        rings.append({"x": cx, "y": cy})

    # ---- 2. kept streets as polylines (roundabout nodes replaced by the ring centre)
    lines = []   # {pts, name, ar, rank, oneway, lanes, maxspeed, ring0, ring1}
    for wid, (nd, t) in W.items():
        h = t.get("highway")
        if h not in RANK or t.get("area") == "yes" or t.get("junction") in ("roundabout", "circular"):
            continue
        nd = [i for i in nd if i in N]
        if len(nd) < 2:
            continue
        pts, r0, r1 = [], None, None
        for k, i in enumerate(nd):
            if i in ring_of:
                rp = (rings[ring_of[i]]["x"], rings[ring_of[i]]["y"])
                if k == 0:
                    r0 = ring_of[i]
                if k == len(nd) - 1:
                    r1 = ring_of[i]
                if not pts or pts[-1] != rp:
                    pts.append(rp)
            else:
                pts.append(xy(i))
        if len(pts) < 2:
            continue
        ls = LineString(pts)
        major = RANK[h] >= 3
        clip = ls.intersection(outer if major else inner)
        if clip.is_empty:
            continue
        name = nm(t)
        if h == "residential" and (not name or clip.length < 120):
            continue
        ow = t.get("oneway", "no")
        one = 1 if ow in ("yes", "1", "true") else (-1 if ow == "-1" else 0)
        parts = [clip] if clip.geom_type == "LineString" else [g for g in getattr(clip, "geoms", []) if g.geom_type == "LineString"]
        for p in parts:
            c = list(p.coords)
            if one == -1:
                c.reverse()
            if len(c) < 2 or p.length < 8:
                continue
            lanes = t.get("lanes", "")
            try:
                lanes = int(lanes)
            except ValueError:
                lanes = 0
            ms = t.get("maxspeed", "")
            try:
                ms = int(ms.split()[0])
            except (ValueError, IndexError):
                ms = 0
            lines.append({"pts": c, "name": name, "ar": fix_ar(t.get("name:ar") or (t.get("name") if has_ar(t.get("name")) else "")),
                          "rank": RANK[h], "oneway": 1 if one else 0, "lanes": lanes, "maxspeed": ms,
                          "ring0": r0 if c[0] == pts[0] or one == -1 else None, "ring1": r1})

    # ---- 3. dual carriageways merged into avenues
    def dens(c, step=4.0):
        out = [c[0]]
        for a, b in zip(c, c[1:]):
            L = math.dist(a, b)
            n = max(1, int(L / step))
            for k in range(1, n + 1):
                out.append((a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n))
        return out

    segs, seg_info = [], []
    for li, l in enumerate(lines):
        if not l["oneway"]:
            continue
        c = l["pts"]
        for a, b in zip(c, c[1:]):
            if math.dist(a, b) > 0.01:
                segs.append(LineString([a, b]))
                seg_info.append((li, ((b[0] - a[0]) / math.dist(a, b), (b[1] - a[1]) / math.dist(a, b))))
    tree = STRtree(segs)
    merged = []   # new line list
    for li, l in enumerate(lines):
        if not l["oneway"]:   # v0.80 fix: residential dual carriageways (e.g. Qasem Zaynal, Yanbu) are paired too
            merged.append(l)
            continue
        P = dens(l["pts"])
        state = []   # per point: ("keep", mid, gap) | ("drop",) | ("one",)
        for k, p in enumerate(P):
            a = P[max(0, k - 1)]
            b = P[min(len(P) - 1, k + 1)]
            L = math.dist(a, b) or 1.0
            t = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
            best = None
            for si in tree.query(Point(p).buffer(75)):
                lj, u = seg_info[si]
                if lj == li or t[0] * u[0] + t[1] * u[1] > -0.85:
                    continue
                o = lines[lj]
                if (l["name"] and o["name"] and l["name"] != o["name"]) or ((not l["name"] or not o["name"]) and abs(o["rank"] - l["rank"]) > 1):
                    continue
                s = segs[si]
                q = s.interpolate(s.project(Point(p)))
                v = (q.x - p[0], q.y - p[1])
                d = math.hypot(*v)
                if d < 5 or d > 75 or abs(v[0] * t[0] + v[1] * t[1]) > 0.35 * d:
                    continue
                if best is None or d < best[0]:
                    best = (d, (q.x, q.y), lj)
            if best is None:
                state.append(("one",))
            else:
                keep = t[1] > 1e-6 or (abs(t[1]) <= 1e-6 and t[0] > 0)
                state.append(("keep", ((p[0] + best[1][0]) / 2, (p[1] + best[1][1]) / 2), best[0], best[2]) if keep else ("drop",))
        # smooth: short "one" runs (< 12 points ~ 48 m) between paired runs follow their neighbours
        kinds = [s[0] for s in state]
        k = 0
        while k < len(kinds):
            j = k
            while j < len(kinds) and kinds[j] == kinds[k]:
                j += 1
            if kinds[k] == "one" and k > 0 and j < len(kinds) and kinds[k - 1] == kinds[j] and j - k < 12:
                for m in range(k, j):
                    kinds[m] = kinds[k - 1]
                    if kinds[m] == "keep":
                        # interpolate the centre between the two paired neighbours
                        A, B = state[k - 1], state[j]
                        f = (m - k + 1) / (j - k + 1)
                        state[m] = ("keep", (A[1][0] + (B[1][0] - A[1][0]) * f, A[1][1] + (B[1][1] - A[1][1]) * f), A[2], A[3])
            k = j
        k = 0
        while k < len(kinds):
            j = k
            while j < len(kinds) and kinds[j] == kinds[k]:
                j += 1
            run = state[k:j]
            if kinds[k] == "keep" and j - k >= 2:
                gaps = sorted(s[2] for s in run)
                gap = gaps[len(gaps) // 2]
                partner = lines[run[0][3]]
                lanes = max(l["lanes"], partner["lanes"])
                merged.append(dict(l, pts=[s[1] for s in run], oneway=0, dual=True, gap=gap, lanes=lanes,
                                   ring0=l["ring0"] if k == 0 else None, ring1=l["ring1"] if j == len(kinds) else None))
            elif kinds[k] == "one" and j - k >= 2:
                c = P[k:j]
                if math.dist(c[0], c[-1]) > 12:
                    # v0.80 fix: a piece of a carriageway whose other parts were paired is a leftover (becomes two-way
                    # later); a one-way street that was never paired is a REAL one-way street and stays one-way
                    merged.append(dict(l, pts=c, leftover="keep" in kinds, ring0=l["ring0"] if k == 0 else None, ring1=l["ring1"] if j == len(kinds) else None))
            k = j
    lines = merged

    # ---- 4. road type per line
    for l in lines:
        r = l["rank"]
        if l.get("dual"):
            l["type"] = "avenue3" if (l["lanes"] >= 3 or r >= 4) else "avenue"
        else:
            l["type"] = "city"
        default = {"avenue3": 80, "avenue": 70}.get(l["type"], 50 if r >= 1 else 40)
        l["limit"] = l["maxspeed"] if l["maxspeed"] in (30, 40, 50, 60, 70, 80, 90, 100, 120) else default
        if l["type"] == "city" and l["limit"] > 60:
            l["limit"] = 60

    # ---- 5. noding: cut where lines cross; side streets ending near a line are extended onto it
    geoms = [LineString(l["pts"]) for l in lines]
    tree2 = STRtree(geoms)
    cuts = defaultdict(list)    # line index -> [distance along]
    for i, g in enumerate(geoms):
        for j in tree2.query(g):
            if j <= i:
                continue
            x = g.intersection(geoms[j])
            if x.is_empty:
                continue
            pts = [x] if x.geom_type == "Point" else [p for p in getattr(x, "geoms", []) if p.geom_type == "Point"]
            for p in pts:
                cuts[i].append(g.project(p))
                cuts[j].append(geoms[j].project(p))
    hw_line = [hw_of(l["type"]) for l in lines]
    for i, g in enumerate(geoms):
        for end in (0, 1):
            c = lines[i]["pts"]
            p = Point(c[0] if end == 0 else c[-1])
            if (lines[i]["ring0"] if end == 0 else lines[i]["ring1"]) is not None:
                continue
            best = None
            for j in tree2.query(p.buffer(52)):
                if j == i:
                    continue
                d = geoms[j].distance(p)
                lim = hw_line[j] + (34.0 if lines[i]["type"] != "city" else 14.0)   # avenue ends reach further (carriageway ends)
                if 0.5 < d < lim and (best is None or d < best[0]):
                    best = (d, j)
            if best:
                j = best[1]
                q = geoms[j].interpolate(geoms[j].project(p))
                if end == 0:
                    lines[i]["pts"] = [(q.x, q.y)] + c
                else:
                    lines[i]["pts"] = c + [(q.x, q.y)]
                cuts[j].append(geoms[j].project(q))
                geoms[i] = LineString(lines[i]["pts"])
                cuts[i].append(0.0 if end == 0 else geoms[i].length)

    # ---- 6. split into pieces between node points; cluster node points
    pieces = []
    for i, g in enumerate(geoms):
        ds = sorted(set([0.0, g.length] + [round(d, 2) for d in cuts[i]]))
        ds = [d for d in ds if 0.0 <= d <= g.length]
        for a, b in zip(ds, ds[1:]):
            if b - a < 1.0:
                continue
            seg = substring(g, a, b)
            pieces.append({"pts": list(seg.coords), "line": i})
    # node points: piece ends + ring centres
    pts_all = []
    for k, pc in enumerate(pieces):
        pts_all.append((pc["pts"][0], k, 0))
        pts_all.append((pc["pts"][-1], k, 1))
    # cluster: 14 m, rings swallow everything within 30 m
    cl_par = list(range(len(pts_all)))

    def cf(a):
        while cl_par[a] != a:
            cl_par[a] = cl_par[cl_par[a]]
            a = cl_par[a]
        return a

    ptree = STRtree([Point(p[0]) for p in pts_all])
    for a, (p, k, e) in enumerate(pts_all):
        for b in ptree.query(Point(p).buffer(14.0)):
            if math.dist(p, pts_all[b][0]) <= 14.0:
                cl_par[cf(a)] = cf(b)
    clusters = defaultdict(list)
    for a in range(len(pts_all)):
        clusters[cf(a)].append(a)
    node_xy, node_ring, pt_node = [], [], {}
    for root, mem in clusters.items():
        xs = [pts_all[a][0][0] for a in mem]
        ys = [pts_all[a][0][1] for a in mem]
        c = (sum(xs) / len(xs), sum(ys) / len(ys))
        ring = None
        for ri, r in enumerate(rings):
            if math.dist(c, (r["x"], r["y"])) < 30.0:
                ring = ri
                c = (r["x"], r["y"])
        nid = len(node_xy)
        node_xy.append(c)
        node_ring.append(ring)
        for a in mem:
            pt_node[a] = nid
    # merge nodes of the same ring
    ring_node = {}
    remap = list(range(len(node_xy)))
    for nid, r in enumerate(node_ring):
        if r is not None:
            if r in ring_node:
                remap[nid] = ring_node[r]
            else:
                ring_node[r] = nid
    edges = []   # {a, b, pts, line}
    for k, pc in enumerate(pieces):
        a = remap[pt_node[2 * k]]
        b = remap[pt_node[2 * k + 1]]
        if a == b:
            continue
        edges.append({"a": a, "b": b, "pts": pc["pts"], "line": pc["line"]})

    graph = Graph(node_xy, node_ring, edges, lines)
    graph.cleanup()
    graph.junction_merge()
    graph.join_through()
    graph.prune()
    graph.junction_merge()
    graph.join_through()
    return graph, D


def substring(g, a, b):
    from shapely.ops import substring as ss
    return ss(g, a, b)


class Graph:
    def __init__(self, node_xy, node_ring, edges, lines):
        self.nx = [list(p) for p in node_xy]
        self.ring = node_ring
        self.E = edges
        self.L = lines
        self.alive = [True] * len(node_xy)

    def deg(self):
        d = defaultdict(list)
        for k, e in enumerate(self.E):
            d[e["a"]].append(k)
            d[e["b"]].append(k)
        return d

    def fix_ends(self):
        for e in self.E:
            e["pts"] = [tuple(self.nx[e["a"]])] + [p for p in e["pts"][1:-1]] + [tuple(self.nx[e["b"]])]
            # drop inner points that sit inside the end junctions (kinks)
            P = e["pts"]
            core = [p for p in P[1:-1] if math.dist(p, P[0]) > 12 and math.dist(p, P[-1]) > 12]
            e["pts"] = [P[0]] + core + [P[-1]]

    def node_crossings(self):
        """v0.95 (owner photos 5 Dec): after the joins and merges, two streets could still cross with no junction between
        them (a merged node moved, a join ran through) -> each one's pavement + kerb lay across the other's lanes
        (invisible walls). Every crossing becomes a junction: both roads are cut there (or at an end node of one road
        that lies on the other)."""
        from shapely.geometry import LineString, Point
        for _ in range(60):
            done = False
            geo = [LineString(e["pts"]) for e in self.E]
            for i in range(len(self.E)):
                for j in range(i + 1, len(self.E)):
                    ei, ej = self.E[i], self.E[j]
                    if self.ring[ei["a"]] is not None and self.ring[ei["b"]] is not None:
                        pass
                    if not geo[i].intersects(geo[j]):
                        continue
                    x = geo[i].intersection(geo[j])
                    pts = [x] if x.geom_type == "Point" else [q for q in getattr(x, "geoms", []) if q.geom_type == "Point"]
                    ends = {ei["a"], ei["b"], ej["a"], ej["b"]}
                    for q in pts:
                        if any(math.dist((q.x, q.y), self.nx[n]) < 12.0 for n in ends if n in (ei["a"], ei["b"]) and n in (ej["a"], ej["b"])):
                            continue   # at (next to) the junction they already share
                        # an end node of one road right there: cut the other road at it
                        near = [n for n in ends if math.dist((q.x, q.y), self.nx[n]) < 12.0]
                        if near:
                            n = near[0]
                        else:
                            n = len(self.nx)
                            self.nx.append([q.x, q.y]); self.ring.append(None); self.alive.append(True)
                        for k in (i, j):
                            e = self.E[k]
                            if n in (e["a"], e["b"]):
                                continue
                            g = geo[k]
                            t = g.project(Point(self.nx[n]))
                            if t < 1.0 or t > g.length - 1.0:
                                continue
                            p1 = list(substring(g, 0, t).coords)
                            p2 = list(substring(g, t, g.length).coords)
                            p1[-1] = tuple(self.nx[n]); p2[0] = tuple(self.nx[n])
                            self.E.append({"a": n, "b": e["b"], "pts": p2, "line": e["line"]})
                            e["b"] = n; e["pts"] = p1
                        done = True
                        break
                    if done:
                        break
                if done:
                    break
            if not done:
                return

    def length(self, e):
        P = e["pts"]
        return sum(math.dist(a, b) for a, b in zip(P, P[1:]))

    def merge_nodes(self, a, b):
        """b into a (a keeps a ring if either has one)"""
        if self.ring[b] is not None and self.ring[a] is None:
            a, b = b, a
        if self.ring[a] is None:
            # weighted to the bigger roads
            self.nx[a] = [(self.nx[a][0] + self.nx[b][0]) / 2, (self.nx[a][1] + self.nx[b][1]) / 2]
        for e in self.E:
            if e["a"] == b:
                e["a"] = a
            if e["b"] == b:
                e["b"] = a
        self.alive[b] = False
        self.E = [e for e in self.E if e["a"] != e["b"]]
        return a

    def cleanup(self):
        # duplicate parallel pieces between the same two nodes: keep the biggest road
        best = {}
        for e in self.E:
            k = (min(e["a"], e["b"]), max(e["a"], e["b"]))
            l = self.L[e["line"]]
            sc = (l["type"] != "city", not l["oneway"], l["rank"], -self.length(e))
            if k not in best or sc > best[k][0]:
                best[k] = (sc, e)
        self.E = [v[1] for v in best.values()]
        self.fix_ends()

    def arms(self, n, d):
        out = []
        for k in d[n]:
            e = self.E[k]
            P = e["pts"] if e["a"] == n else list(reversed(e["pts"]))
            # direction away from the node, looked at ~15 m out
            q = P[1]
            acc = 0.0
            for a, b in zip(P, P[1:]):
                acc += math.dist(a, b)
                q = b
                if acc > 15:
                    break
            u = (q[0] - P[0][0], q[1] - P[0][1])
            L = math.hypot(*u) or 1.0
            out.append((math.atan2(u[0] / L, u[1] / L), k, hw_of(self.L[e["line"]]["type"])))
        return out

    def trims(self, n, d):
        """set-back per edge index at node n, like net.gd _arm_trims"""
        if self.ring[n] is not None:
            return {k: 25.0 for k in d[n]}
        A = self.arms(n, d)
        if not A:
            return {}
        hw = max(a[2] for a in A)
        R = corner_r(hw)
        A.sort()
        out = {}
        for i, (h, k, _) in enumerate(A):
            if len(A) == 1:
                out[k] = 0.0 if len(d[n]) == 1 else hw + 3
                continue
            g1 = (A[(i + 1) % len(A)][0] - h) % (2 * math.pi)
            g0 = (h - A[i - 1][0]) % (2 * math.pi)
            need = lambda g: 0.0 if g > 2.7 else min(70.0, (hw + R) / math.tan(max(g, 0.25) / 2))
            out[k] = max(hw + 3.0, need(g1), need(g0))
        return out

    def junction_merge(self):
        """merge junctions whose road between them is too short for both set-backs (+ 12 m of road)"""
        for _ in range(40):
            d = self.deg()
            T = {n: self.trims(n, d) for n in d}
            worst = None
            for k, e in enumerate(self.E):
                need = T[e["a"]].get(k, 0) * (len(d[e["a"]]) > 1) + T[e["b"]].get(k, 0) * (len(d[e["b"]]) > 1) + 12.0
                L = self.length(e)
                if L < need and (worst is None or L - need < worst[0]):
                    worst = (L - need, k)
            if worst is None:
                return
            # merge every too-short edge this round (shortest first, skipping touched nodes)
            bad = []
            for k, e in enumerate(self.E):
                need = T[e["a"]].get(k, 0) * (len(d[e["a"]]) > 1) + T[e["b"]].get(k, 0) * (len(d[e["b"]]) > 1) + 12.0
                if self.length(e) < need:
                    bad.append((self.length(e), e["a"], e["b"]))
            bad.sort()
            touched = set()
            for _, a, b in bad:
                if a in touched or b in touched or not self.alive[a] or not self.alive[b]:
                    continue
                if len(d[a]) == 1 or len(d[b]) == 1:
                    # a short dead end: just drop it
                    self.E = [e for e in self.E if not ((e["a"] == a and e["b"] == b) or (e["a"] == b and e["b"] == a))]
                else:
                    self.merge_nodes(a, b)
                touched.add(a); touched.add(b)
            self.cleanup()

    def join_through(self):
        """a node with exactly two roads of the same kind is not a junction: join them (via points)"""
        changed = True
        while changed:
            changed = False
            d = self.deg()
            for n, ks in d.items():
                if len(ks) != 2 or self.ring[n] is not None or ks[0] == ks[1]:
                    continue
                e1, e2 = self.E[ks[0]], self.E[ks[1]]
                l1, l2 = self.L[e1["line"]], self.L[e2["line"]]
                if l1["type"] != l2["type"] or l1["oneway"] != l2["oneway"] or l1["limit"] != l2["limit"]:
                    continue
                if l1["oneway"]:
                    if not (e1["b"] == n and e2["a"] == n) and not (e2["b"] == n and e1["a"] == n):
                        continue
                    if e2["b"] == n:
                        e1, e2 = e2, e1
                    P = e1["pts"] + e2["pts"][1:]
                    a, b = e1["a"], e2["b"]
                else:
                    P1 = e1["pts"] if e1["b"] == n else list(reversed(e1["pts"]))
                    P2 = e2["pts"] if e2["a"] == n else list(reversed(e2["pts"]))
                    P = P1 + P2[1:]
                    a = e1["a"] if e1["b"] == n else e1["b"]
                    b = e2["b"] if e2["a"] == n else e2["a"]
                if a == b:
                    continue
                keep = e1 if self.length(e1) >= self.length(e2) else e2
                ne = {"a": a, "b": b, "pts": P, "line": keep["line"]}
                self.E = [e for e in self.E if e is not e1 and e is not e2] + [ne]
                self.alive[n] = False
                changed = True
                break

    def drop_parallel(self):
        """two roads leaving a node less than 20° apart and running side by side (a service road or carriageway left over
        beside the main road): drop the lesser one"""
        from shapely.geometry import LineString
        for _ in range(30):
            d = self.deg()
            gone = None
            for n, ks in d.items():
                A = self.arms(n, d)
                for i in range(len(A)):
                    for j in range(i + 1, len(A)):
                        da = abs((A[i][0] - A[j][0] + math.pi) % (2 * math.pi) - math.pi)
                        if da > math.radians(20):
                            continue
                        e1, e2 = self.E[A[i][1]], self.E[A[j][1]]
                        g1, g2 = LineString(e1["pts"]), LineString(e2["pts"])
                        sh, lo = (g1, g2) if g1.length < g2.length else (g2, g1)
                        k = 8
                        close = sum(lo.distance(sh.interpolate(t / k, normalized=True)) < 45 for t in range(k + 1))
                        if close < 0.7 * (k + 1):
                            continue
                        sc = lambda e: (self.L[e["line"]]["type"] != "city", bool(self.L[e["line"]]["name"]), self.L[e["line"]]["rank"], self.length(e))
                        gone = e1 if sc(e1) < sc(e2) else e2
                        break
                    if gone:
                        break
                if gone:
                    break
            if not gone:
                return
            self.E = [e for e in self.E if e is not gone]

    def prune(self):
        from shapely.geometry import Polygon, Point
        # short dead ends go (they are driveways and stubs); then keep the biggest connected network
        for _ in range(6):
            d = self.deg()
            drop = set()
            for n, ks in d.items():
                if len(ks) == 1 and self.ring[n] is None:
                    e = self.E[ks[0]]
                    if self.length(e) < 90:
                        drop.add(ks[0])
            # minor streets cut off at the district edge (they would end in a wall at the edge of the city)
            edge = Polygon(DISTRICT).exterior
            for n, ks in d.items():
                if len(ks) == 1 and self.ring[n] is None and self.L[self.E[ks[0]]["line"]]["type"] == "city":
                    if edge.distance(Point(*self.nx[n])) < 70 or not Polygon(DISTRICT).contains(Point(*self.nx[n])):
                        drop.add(ks[0])
            # a one-way street must never lead into a dead end (you could not get out legally): a short one goes, a
            # longer one becomes two-way (v0.80 fix: real one-way streets are kept wherever they connect)
            for n, ks in d.items():
                if len(ks) == 1 and self.ring[n] is None and self.L[self.E[ks[0]]["line"]]["oneway"]:
                    if self.length(self.E[ks[0]]) < 90:
                        drop.add(ks[0])
                    else:
                        self.L[self.E[ks[0]]["line"]]["oneway"] = 0
            if not drop:
                break
            self.E = [e for k, e in enumerate(self.E) if k not in drop]
        adj = defaultdict(set)
        for e in self.E:
            adj[e["a"]].add(e["b"]); adj[e["b"]].add(e["a"])
        seen, best = set(), set()
        for s in adj:
            if s in seen:
                continue
            comp, st = set(), [s]
            while st:
                x = st.pop()
                if x in comp:
                    continue
                comp.add(x)
                st.extend(adj[x] - comp)
            seen |= comp
            if len(comp) > len(best):
                best = comp
        self.E = [e for e in self.E if e["a"] in best]
        self.fix_ends()


# ---------------------------------------------------------------- output
def dp(P, eps):
    """Douglas-Peucker"""
    if len(P) < 3:
        return P
    a, b = P[0], P[-1]
    L = math.dist(a, b) or 1e-9
    dmax, imax = 0.0, 0
    for i in range(1, len(P) - 1):
        p = P[i]
        dd = abs((b[0] - a[0]) * (a[1] - p[1]) - (a[0] - p[0]) * (b[1] - a[1])) / L
        if dd > dmax:
            dmax, imax = dd, i
    if dmax <= eps:
        return [a, b]
    return dp(P[:imax + 1], eps)[:-1] + dp(P[imax:], eps)


def fix_oneways(G):
    """one-way pieces of big roads are carriageway leftovers (where the pairing stopped): two-way. A one-way street that
    is not part of the main strongly connected network (you could get in but not out, or the reverse) becomes two-way."""
    for e in G.E:
        l = G.L[e["line"]]
        if l["oneway"] and (l["rank"] >= 3 or l.get("dual") or l.get("leftover")):
            l["oneway"] = 0
            if l["type"] == "city" and l["rank"] >= 3:
                l["type"] = "avenue"
                l["limit"] = max(l["limit"], 60)
    for _ in range(20):
        adj = defaultdict(list)
        for e in G.E:
            adj[e["a"]].append(e["b"])
            if not G.L[e["line"]]["oneway"]:
                adj[e["b"]].append(e["a"])
        # Kosaraju
        order, seen = [], set()
        for s0 in list(adj):
            if s0 in seen:
                continue
            st = [(s0, iter(adj[s0]))]
            seen.add(s0)
            while st:
                v, it = st[-1]
                nxt = next(it, None)
                if nxt is None:
                    order.append(v); st.pop()
                elif nxt not in seen:
                    seen.add(nxt); st.append((nxt, iter(adj[nxt])))
        radj = defaultdict(list)
        for v, ws in adj.items():
            for w in ws:
                radj[w].append(v)
        comp = {}
        for v in reversed(order):
            if v in comp:
                continue
            st = [v]; comp[v] = v
            while st:
                x = st.pop()
                for w in radj[x]:
                    if w not in comp:
                        comp[w] = v; st.append(w)
        size = defaultdict(int)
        for v, c in comp.items():
            size[c] += 1
        main = max(size, key=size.get)
        changed = False
        for e in G.E:
            l = G.L[e["line"]]
            if l["oneway"] and (comp.get(e["a"]) != main or comp.get(e["b"]) != main):
                l["oneway"] = 0; changed = True
        if not changed:
            return


def write(graph, D, png=None):
    from shapely.geometry import Point, Polygon
    G = graph
    fix_oneways(G)
    G.join_through()
    for _ in range(2):
        G.drop_parallel()
        G.prune()
        G.junction_merge()
        G.join_through()
    G.node_crossings()
    d = G.deg()
    used = sorted(d.keys())
    ids = {n: "o%d" % i for i, n in enumerate(used)}
    nodes, roads = [], []
    signals = [(lo, la) for la, lo, t in D["nodes"].values() if t.get("highway") == "traffic_signals"]
    sig_xy = [((lo - LON0) * KX, (la - LAT0) * KY) for lo, la in signals]
    # road order (the node control refers to road indices)
    E = sorted(G.E, key=lambda e: (G.nx[e["a"]][0], G.nx[e["a"]][1], G.nx[e["b"]][0]))
    for e in E:
        l = G.L[e["line"]]
        P = dp([tuple(p) for p in e["pts"]], 2.5)
        # no via point in the first / last 25 m: the arm direction at a junction (and its kerb corners) follows the
        # road, not a small kink right at the node
        # (v0.95: 55 m at a roundabout: its set-back is 25 m, a bend right at the mouth folded the pavement onto the lanes)
        ra = 55 if G.ring[e["a"]] is not None else 25
        rb = 55 if G.ring[e["b"]] is not None else 25
        P = [P[0]] + [q for q in P[1:-1] if math.dist(q, P[0]) > ra and math.dist(q, P[-1]) > rb] + [P[-1]]
        r = {"from": ids[e["a"]], "to": ids[e["b"]], "type": l["type"], "name": l["name"] or "", "limit": l["limit"]}
        if l["ar"]:
            r["ar"] = l["ar"]
        if l["oneway"]:
            r["oneway"] = 1
        if len(P) > 2:
            r["via"] = [[round(p[0], 1), round(p[1], 1)] for p in P[1:-1]]
            r["r"] = 30 if l["type"] != "city" else 18
        r["_len"] = sum(math.dist(a, b) for a, b in zip(P, P[1:]))
        roads.append(r)
    road_of = {}
    for ri, e in enumerate(E):
        road_of[id(e)] = ri
    for n in used:
        x, y = G.nx[n]
        node = {"id": ids[n], "x": round(x, 1), "y": round(y, 1), "kind": "junction"}
        ks = d[n]
        if G.ring[n] is not None:
            node["kind"] = "ring"; node["cars"] = 2; node["name"] = "Roundabout"
        elif len(ks) == 1:
            node["kind"] = "end"
        else:
            types = [G.L[G.E[k]["line"]]["type"] for k in ks]
            big = [t != "city" for t in types]
            near_sig = any(math.dist((x, y), s) < 45 for s in sig_xy)
            # lights: where OSM has signals, or where three or more big-road arms meet
            if len(ks) >= 3 and (near_sig or sum(big) >= 3):
                node["light"] = True
            if not node.get("light") and len(ks) >= 3:
                ctl = {}
                ranks = [(G.L[G.E[k]["line"]]["type"] != "city", G.L[G.E[k]["line"]]["rank"]) for k in ks]
                top = max(ranks)
                for k, rk in zip(ks, ranks):
                    ri = road_of[id(G.E[k])]
                    if rk < top:
                        ctl[str(ri)] = "stop" if top[0] and not rk[0] else "none"
                if ctl:
                    node["ctl"] = ctl
        nodes.append(node)
    return nodes, roads


# ---- H1 (owner, Dec 2026, after driving Jeddah -> Makkah: "everything looked different: the exits, ramps, the
# expressway ... you can take an exit, go down and make a U-turn to return on the same elevated road"): the made-up 12 km
# Desert Highway (one 2-way freeway with a roundabout at its end) becomes the Jeddah–Makkah Expressway the way it is
# built: two separate one-way carriageways (4 lanes, concrete barriers), and at every interchange the expressway rises
# onto a bridge; its exit ramp leaves on the right BEFORE the bridge, runs down to a roundabout UNDER the bridge, and the
# entry ramps climb back on — so one exit is also the way to turn round. Three exits, 12 km, a turnaround at the end of
# the map (the road to Makkah itself comes later). Heights: road "zp" [[metres from its `from` node, height], ...].
XWAY = {"gantries": [], "cameras": []}
def xway(N, roads, by, P_of, HX, Y):
    XW, XA = "Expressway (practice)", "الطريق السريع (تدريب)"   # g27: a practice road, not the real one (real road -> Minhajur Rihlah)
    C = 11.5          # carriageway centre line, metres from the axis (3 m median between the two barriers)
    H = 8.0           # bridge deck height
    HE = HX + 12000
    N("hw_end", HE, Y, kind="ring", cars=2, name="Expressway turnaround")
    IC = [(HX + 3000, 1, "Rest area", "استراحة", "S"), (HX + 6500, 2, "Camel market road", "طريق سوق الإبل", "N"),
          (HX + 9500, 3, "U-turn", "الرجوع", None)]
    def length(r):
        P = P_of(r)
        return sum(math.dist(a, b) for a, b in zip(P, P[1:]))
    def carr(a, b, via=None, zp=None, zones=None, signs=None):
        r = {"from": a, "to": b, "type": "carriage", "name": XW, "ar": XA, "limit": 120, "oneway": 1, "center": "none"}
        if via:
            r["via"] = [[round(x, 1), round(y, 1)] for x, y in via]; r["r"] = 120
        if zp:
            r["zp"] = zp
        if zones:
            r["zones"] = zones
        if signs:
            r["signs"] = signs
        roads.append(r)
        return r
    def ramp(a, b, via, kind, k, name, ar):
        r = {"from": a, "to": b, "type": "ramp", "name": "Exit %d" % k, "ar": "مخرج %d" % k, "limit": 60, "oneway": 1,
             "center": "none", "ramp": kind, "exit": "Exit %d · %s" % (k, name), "via": [[round(x, 1), round(y, 1)] for x, y in via], "r": 45}
        roads.append(r)
        return r
    ZP = [[0, 0], [190, 0], [390, H], [650, H], [850, 0], [1040, 0]]
    # fork nodes: south carriageway (eastbound) diverge before / merge after each bridge; north (westbound) mirrored
    for X, k, name, ar, st in IC:
        N("x%d_ds" % k, X - 520, Y - C, fork=True); N("x%d_ms" % k, X + 520, Y - C, fork=True)
        N("x%d_dn" % k, X + 520, Y + C, fork=True); N("x%d_mn" % k, X - 520, Y + C, fork=True)
        N("x%d_ring" % k, X, Y, kind="ring", cars=1, name="Exit %d roundabout" % k)
    # eastbound (towards Makkah)
    first = carr("hw_ring", "x1_ds", via=[(HX + 40, Y - 24), (HX + 170, Y - C)],
                 signs=[{"id": "i_motorway", "at": 90, "dir": 1}, {"id": "g_mecca", "at": 600, "dir": 1}, {"id": "w_camel", "at": 1500, "dir": 1}])
    first["zones"] = [{"z": "limit", "at": 0, "len": 450, "limit": 100}]
    XWAY["start"] = first
    eb = [first]
    for i, (X, k, name, ar, st) in enumerate(IC):
        eb.append(carr("x%d_ds" % k, "x%d_ms" % k, zp=ZP))
        nxt = "x%d_ds" % IC[i + 1][1] if i + 1 < len(IC) else "hw_end"
        via = [(HE - 170, Y - C), (HE - 40, Y - 24)] if nxt == "hw_end" else None
        eb.append(carr("x%d_ms" % k, nxt, via=via, signs=[{"id": "w_dunes", "at": 900, "dir": 1}] if k == 2 else None))
    # westbound (back to Jeddah)
    wb = [carr("hw_end", "x3_dn", via=[(HE - 40, Y + 24), (HE - 170, Y + C)], signs=[{"id": "w_camel", "at": 1200, "dir": 1}])]
    for i, (X, k, name, ar, st) in reversed(list(enumerate(IC))):
        wb.append(carr("x%d_dn" % k, "x%d_mn" % k, zp=ZP))
        nxt = "x%d_dn" % IC[i - 1][1] if i > 0 else "hw_ring"
        via = [(HX + 170, Y + C), (HX + 40, Y + 24)] if nxt == "hw_ring" else None
        wb.append(carr("x%d_mn" % k, nxt, via=via))
    last = wb[-1]
    L = length(last)
    last["zones"] = [{"z": "limit", "at": round(L - 650), "len": 650, "limit": 100}]
    last["signs"] = [{"id": "i_motorway_end", "at": round(L - 250), "dir": 1}]
    XWAY["back"] = last
    # ramps + the roundabout under each bridge (+ the street the exit is named after)
    for X, k, name, ar, st in IC:
        rg = "x%d_ring" % k
        ex_e = ramp("x%d_ds" % k, rg, [(X - 400, Y - 24), (X - 200, Y - 28.5), (X - 45, Y - 48)], "exit", k, name, ar)
        en_e = ramp(rg, "x%d_ms" % k, [(X + 45, Y - 48), (X + 200, Y - 28.5), (X + 400, Y - 24)], "entry", k, name, ar)
        ex_w = ramp("x%d_dn" % k, rg, [(X + 400, Y + 24), (X + 200, Y + 28.5), (X + 45, Y + 48)], "exit", k, name, ar)
        en_w = ramp(rg, "x%d_mn" % k, [(X - 45, Y + 48), (X - 200, Y + 28.5), (X - 400, Y + 24)], "entry", k, name, ar)
        for rr in (ex_e, ex_w):   # the ramp starts / ends in the carriageway's right lane (its lane carries straight on)
            rr["aoff"] = 5.6
        for rr in (en_e, en_w):
            rr["boff"] = 5.6
        by["x%d_ms" % k]["_ctl"] = [(en_e, "none")]   # joining the expressway: give way to the traffic on it
        by["x%d_mn" % k]["_ctl"] = [(en_w, "none")]
        if st:
            sy = -1 if st == "S" else 1
            N("x%d_st" % k, X, Y + sy * 520, kind="ring", cars=1, name="%s turnaround" % name)
            roads.append({"from": rg, "to": "x%d_st" % k, "type": "rural", "name": name, "ar": ar, "limit": 60})
            XWAY.setdefault("streets", []).append((roads[-1], k, name, ar))
        # overhead exit signs on the carriageway before each exit: 1 km, 500 m, and at the exit itself
        for chain, d_node in ((eb, "x%d_ds" % k), (wb, "x%d_dn" % k)):
            r_in = next(r for r in chain if r["to"] == d_node)
            Lr = length(r_in)
            for dist, label in ((1000, "1 km"), (500, "500 m"), (45, "")):
                if Lr - dist > 30:
                    XWAY["gantries"].append({"road": r_in, "at": round(Lr - dist), "k": k, "en": name, "ar": ar, "dist": label})
    # Saher speed cameras (fixed boxes on poles at the roadside) — fines are judged everywhere in the game; these are
    # the real road's furniture
    for chain in (eb, wb):
        for r in chain:
            if not r.get("zp") and length(r) > 1500:
                XWAY["cameras"].append({"road": r, "at": round(length(r) * 0.55)})


def build_all(png=None):
    graph, D = main()
    nodes, roads = write(graph, D)
    extras(nodes, roads, D)
    for r in roads:
        r.pop("_len", None)
    # v0.80 (ChatGPT review #1): every named road gets an Arabic name — OSM name:ar, else the same street's other
    # pieces, else tools/osm/ar-names.json; an Arabic-only name is its own Arabic name
    same = {}
    for r in roads:
        if r.get("ar"):
            r["ar"] = fix_ar(r["ar"])
            same.setdefault(r["name"], r["ar"])
    for r in roads:
        if not r.get("ar") and r.get("name"):
            a = same.get(r["name"]) or AR_TABLE["roads"].get(r["name"]) or (r["name"] if has_ar(r["name"]) else "")
            if a:
                r["ar"] = a
    idx = {id(r): i for i, r in enumerate(roads)}
    for n in nodes:
        c = {str(idx[id(rr)]): v for rr, v in n.pop("_ctl", []) if id(rr) in idx and n["id"] in (rr["from"], rr["to"])}
        if c and not n.get("light"):
            n["ctl"] = c
    M = {"name": "Jeddah — Al-Rawdah (real streets)", "arabic": "جدة — حي الروضة",
         "credit": "Map data © OpenStreetMap contributors (ODbL)", "nodes": nodes, "roads": roads,
         "spawn": SPAWN, "reserved": RESERVED, "places": PLACES_OUT, "missions": [],
         # H1: the expressway's overhead exit signs + speed cameras (road index + metres along it)
         "gantries": [dict({k: v for k, v in g.items() if k != "road"}, road=idx[id(g["road"])]) for g in XWAY["gantries"]],
         "cameras": [{"road": idx[id(c["road"])], "at": c["at"]} for c in XWAY["cameras"]]}
    with open(OUT, "w") as f:
        f.write("/* GENERATED by tools/osm-jeddah.py from OpenStreetMap (© OpenStreetMap contributors, ODbL). Do not edit by hand:\n"
                "   change the builder and run it again. Same format as js/map-jeddah.js, plus: node.ctl {road index: 'stop'|'none'}\n"
                "   (per-approach control at odd-angle junctions), road.ar (Arabic name), map.reserved (plots kept free of buildings),\n"
                "   map.places (destinations: road index + metres). */\n")
        f.write("window.JEDDAH_REAL = " + json.dumps(M, ensure_ascii=False, separators=(",", ":")) + ";\n")
    print("map-real: %d nodes, %d roads, %.1f km of street" % (len(nodes), len(roads), sum(rd_len(nodes, r) for r in roads) / 1000))
    if png:
        draw(nodes, roads, png)


SPAWN, RESERVED, PLACES_OUT = {}, [], []
AR_TABLE = json.load(open(os.path.join(HERE, "osm", "ar-names.json"), encoding="utf-8"))
KIND_AR = {"mosque": "مسجد", "school": "مدرسة", "hospital": "عيادة", "mall": "مركز تسوق", "food": "مطعم", "cafe": "مقهى",
           "fuel": "محطة وقود", "park": "حديقة", "market": "سوبرماركت", "office": "بنك"}


def has_ar(x):
    return any("\u0600" <= ch <= "\u06ff" for ch in (x or ""))


def has_lat(x):
    return any("a" <= ch.lower() <= "z" for ch in (x or ""))


def fix_ar(x):
    """OSM typos in Arabic street names (v0.80, ChatGPT review #1): شارح -> شارع, الجاسد -> الجاسر (Hamad Al Jaser)"""
    return (x or "").replace("شارح ", "شارع ").replace("الجاسد", "الجاسر")


def split_mixed(x):
    """'Dr.Maha Dahlan Clinics عيادات الدكتورة مها دحلان' -> (latin part, arabic part)"""
    words = (x or "").split()
    lat = " ".join(w for w in words if not has_ar(w))
    ar = " ".join(w for w in words if has_ar(w))
    return lat.strip(), ar.strip()
KIND_EN = {"mosque": "Mosque", "school": "School", "hospital": "Clinic", "mall": "Shopping centre", "food": "Restaurant", "cafe": "Café",
           "fuel": "Fuel station", "park": "Park", "market": "Supermarket", "office": "Bank"}


def rd_len(nodes, r):
    by = {n["id"]: n for n in nodes}
    P = [(by[r["from"]]["x"], by[r["from"]]["y"])] + [tuple(v) for v in r.get("via", [])] + [(by[r["to"]]["x"], by[r["to"]]["y"])]
    return sum(math.dist(a, b) for a, b in zip(P, P[1:]))


def extras(nodes, roads, D):
    """game parts on top of the real streets"""
    global SPAWN, RESERVED, PLACES_OUT
    by = {n["id"]: n for n in nodes}
    # node control by road OBJECT while roads are added / removed (turned back into road indices at the end)
    for n in nodes:
        n["_ctl"] = [(roads[int(k)], v) for k, v in n.pop("ctl", {}).items()]
    deg = defaultdict(int)
    for r in roads:
        deg[r["from"]] += 1; deg[r["to"]] += 1

    def P_of(r):
        return [(by[r["from"]]["x"], by[r["from"]]["y"])] + [tuple(v) for v in r.get("via", [])] + [(by[r["to"]]["x"], by[r["to"]]["y"])]

    # ---- turnaround roundabouts at the open ends of the big roads (they ran on out of the district)
    district = DISTRICT
    from shapely.geometry import Polygon, Point
    poly = Polygon(district).buffer(60)
    endroad = {}
    for r in roads:
        endroad[r["from"]] = r; endroad[r["to"]] = r
    # a dead end right next to another junction is a missed connection: join it to that junction
    gone = set()
    for n in nodes:
        if n["kind"] != "end":
            continue
        r = endroad[n["id"]]
        other = r["to"] if r["from"] == n["id"] else r["from"]
        near = [m for m in nodes if m is not n and m["id"] != other and m["kind"] != "end" and math.dist((m["x"], m["y"]), (n["x"], n["y"])) < 70]
        if near:
            m = min(near, key=lambda m: math.dist((m["x"], m["y"]), (n["x"], n["y"])))
            if r["from"] == n["id"]:
                r["from"] = m["id"]
            else:
                r["to"] = m["id"]
            if m["kind"] == "junction" and not m.get("light"):
                m.setdefault("_ctl", []).append((r, "stop" if r["type"] == "city" else "none"))
            gone.add(n["id"])
    nodes[:] = [n for n in nodes if n["id"] not in gone]
    # a dead end lying on top of another road is a leftover carriageway piece: drop it (repeat: dropping makes new ends)
    from shapely.geometry import LineString as LS
    for _ in range(10):
        by2 = {n["id"]: n for n in nodes}
        deg2 = defaultdict(int)
        for r in roads:
            deg2[r["from"]] += 1; deg2[r["to"]] += 1
        geo = [LS([(by2[r["from"]]["x"], by2[r["from"]]["y"])] + [tuple(v) for v in r.get("via", [])] + [(by2[r["to"]]["x"], by2[r["to"]]["y"])]) for r in roads]
        drop = set()
        for ri, r in enumerate(roads):
            for end, other in ((r["from"], r["to"]), (r["to"], r["from"])):
                if deg2[end] != 1 or r.get("private"):
                    continue
                pe = Point(by2[end]["x"], by2[end]["y"])
                for rj, g in enumerate(geo):
                    if rj != ri and end not in (roads[rj]["from"], roads[rj]["to"]) and g.distance(pe) < hw_of(roads[rj]["type"]) + 28 and geo[ri].length < 260:
                        drop.add(ri); break
        if not drop:
            break
        roads[:] = [r for ri, r in enumerate(roads) if ri not in drop]
        used = set()
        for r in roads:
            used.add(r["from"]); used.add(r["to"])
        nodes[:] = [n for n in nodes if n["id"] in used]
    endroad = {}
    for r in roads:
        endroad[r["from"]] = r; endroad[r["to"]] = r
    for n in nodes:
        # big roads never end in a wall: a turnaround roundabout at the end (also inside the district)
        if n["kind"] == "end" and (not poly.contains(Point(n["x"], n["y"])) or endroad[n["id"]]["type"] != "city"):
            n["kind"] = "ring"; n["cars"] = 1; n["name"] = "Turnaround roundabout"
            # v0.95: no bend right at the ring mouth (its 25 m set-back left the bend at the road's start: pavement on lanes)
            r = endroad[n["id"]]
            if r.get("via"):
                r["via"] = [v for v in r["via"] if math.dist(v, (n["x"], n["y"])) > 55]
                if not r["via"]:
                    r.pop("via"); r.pop("r", None)
    # ---- Makkah Road + Desert Highway: from the most south-easterly turnaround (the east end of Tahlia)
    rings = [n for n in nodes if n.get("name") == "Turnaround roundabout"]
    se = max(rings, key=lambda n: n["x"] - n["y"] * 0.6)
    se["name"] = "Makkah Road roundabout"; se["cars"] = 3
    x0, y0 = se["x"], se["y"]

    def N(i, x, y, **o):
        nodes.append(dict({"id": i, "x": round(x, 1), "y": round(y, 1), "kind": "junction"}, **o))
        by[i] = nodes[-1]

    N("hw_ring", x0 + 2000, y0, kind="ring", cars=1, name="Highway roundabout")
    roads.append({"from": se["id"], "to": "hw_ring", "type": "highway", "name": "Makkah Road", "ar": "طريق مكة", "limit": 120,
                  "zones": [{"z": "limit", "at": 0, "len": 260, "limit": 80}, {"z": "limit", "at": 260, "len": 300, "limit": 100}, {"z": "minspeed", "at": 700, "len": 600},
                            {"z": "limit", "at": 1460, "len": 270, "limit": 100}, {"z": "limit", "at": 1730, "len": 300, "limit": 80}],
                  "signs": [{"id": "m_minspeed", "at": 700, "dir": 1}, {"id": "w_camel", "at": 1000, "dir": 1}, {"id": "w_dunes", "at": 500, "dir": -1}]})
    HW0 = x0 + 2000
    xway(N, roads, by, P_of, HW0, y0)
    # v0.95 (owner, g5-b check: "the palace is too far from the city — it will be a major part of the game"): Qasr Hisan
    # al-Mamu moves to the city's own edge, the Makkah Road roundabout (east end of Tahlia): Palace Road leaves the ring
    # south (its free side) to the gate junction, Palace Drive east into the estate. The whole estate plot stays reserved
    # (MINHAJ: Zone A, the guest estate, is built first by the gate; B / C behind it later); it lies 180 m south of Makkah
    # Road, so passing drivers see its walls. Open desert: no real street or house is covered. The practice ground stays
    # at the Highway roundabout (its own access road), north of it stays free for the future Madinah / Tabuk / Al-Qassim road.
    X, Y = x0, y0
    N("pal_gate", X, Y - 320, name="Qasr Hisan al-Mamu gate junction")
    N("pal_end", X + 175, Y - 320, kind="end", nowall=True, name="Qasr Hisan al-Mamu")
    roads.append({"from": se["id"], "to": "pal_gate", "type": "avenue", "name": "Palace Road", "ar": "طريق القصر", "limit": 60, "bare": True})   # desert: no town buildings
    roads.append({"from": "pal_gate", "to": "pal_end", "type": "city", "name": "Palace Drive", "ar": "ممر القصر", "limit": 30, "private": True})
    PAL_DRIVE = len(roads) - 1
    by["pal_gate"]["_ctl"] = [(roads[PAL_DRIVE], "stop")]
    PX = HW0
    px, py = PX - 120 - 560, Y - 200
    sq = [(px, py), (px + 560, py), (px + 560, Y - 320), (px + 560, py - 360), (px, py - 360)]
    for i, (x, y) in enumerate(sq):
        N("pr%d" % i, x, y)
    for i in range(5):
        roads.append({"from": "pr%d" % i, "to": "pr%d" % ((i + 1) % 5), "type": "rural", "name": "Practice loop", "ar": "حلقة التدريب", "limit": 80, "practice": True})
    roads.append({"from": "hw_ring", "to": "pr2", "type": "rural", "name": "Practice access", "ar": "مدخل التدريب", "limit": 40, "practice": True})
    by["pr2"]["_ctl"] = [(roads[-1], "stop")]
    RESERVED[:] = [{"kind": "practice", "x": px + 30, "y": py - 330, "w": 500, "h": 300},
                   {"kind": "palace", "x": X + 25, "y": Y - 320 - 140, "w": 585, "h": 280}]
    # g5-b (owner note 1): start on Palace Road facing the city (the roundabout)
    SPAWN.update({"road": PAL_DRIVE - 1, "at": 150, "dir": -1})

    # ---- per road: U-turn openings, zebra crossings, bumps (Saudi street furniture, deterministic)
    for ri, r in enumerate(roads):
        if "_len" not in r:
            continue
        # v0.80 fix: measure on the road as the game builds it (node to node through the via points); _len is the
        # length before junctions were merged and could put a crossing near the far end or past it
        L = sum(math.dist(a, b) for a, b in zip(P_of(r), P_of(r)[1:]))
        if r["type"] in ("avenue", "avenue3") and L > 360:
            r["zones"] = [{"z": "uopen", "at": round(L / 2 - 11), "len": 22}]
        if r["type"] in ("avenue", "avenue3") and L > 240 and ri % 3 == 0:
            r["crossings"] = [round(L * 0.3)]
        if r["type"] == "city" and L > 200:
            if ri % 4 == 1:
                r["bumps"] = [round(L * 0.45)]
            if ri % 5 == 2:
                r["crossings"] = [round(L * 0.6)]

    # M8 (mission 11 "Expect the Unexpected"): road works on Ash Shibsey, westbound (towards Rawdah Park): cones close the
    # right lane for 120 m, limit 50 around them
    for r in roads:
        if r["name"] == "Ash Shibsey":
            r["works"] = [{"at": 480, "len": 120, "dir": 1}]

    from shapely.geometry import LineString
    from shapely.strtree import STRtree
    # ---- places: real names from OSM where there are some, on the nearest street; Al-Habib Press + the palace first
    lines = [LineString(P_of(r)) for r in roads]
    tree = STRtree(lines)
    want = [("mosque", lambda t: t.get("amenity") == "place_of_worship"), ("school", lambda t: t.get("amenity") == "school"),
            ("hospital", lambda t: t.get("amenity") in ("hospital", "clinic")),
            ("mall", lambda t: t.get("shop") in ("mall", "department_store") and not any(w in (t.get("name:en", "") + " " + t.get("name", "")).lower() for w in ("office", "service", "ادارة", "إدارة"))),
            ("food", lambda t: t.get("amenity") in ("restaurant", "fast_food")), ("cafe", lambda t: t.get("amenity") == "cafe"),
            ("fuel", lambda t: t.get("amenity") == "fuel"), ("park", lambda t: t.get("leisure") == "park"), ("market", lambda t: t.get("shop") == "supermarket"),
            ("office", lambda t: t.get("amenity") == "bank")]
    pois = []
    for i, (la, lo, t) in D["nodes"].items():
        if t.get("name"):
            pois.append(((lo - LON0) * KX, (la - LAT0) * KY, t))
    for wid, (nd, t) in D["ways"].items():
        if t.get("name") and not t.get("highway") and nd and nd[0] in D["nodes"]:
            la, lo, _ = D["nodes"][nd[0]]
            pois.append(((lo - LON0) * KX, (la - LAT0) * KY, t))
    dpoly = Polygon(DISTRICT)
    out = []
    pal_road = PAL_DRIVE
    # Al-Habib Press: on a big street near the middle, right-hand side (the spot) ...
    av = [(ri2, r2_) for ri2, r2_ in enumerate(roads) if r2_["type"] in ("avenue", "avenue3") and r2_.get("_len", 0) > 300 and dpoly.contains(lines[ri2].interpolate(0.5, normalized=True))]
    hab = min(av, key=lambda x: lines[x[0]].interpolate(0.5, normalized=True).distance(Point(0, 0)))
    # ... M3 (mission 4 "Errand to Al-Habib Press" = parking at the kerb): the press stands on the first small street off
    # that avenue to the right after the spot — a city street with a parking edge, seen from the main road
    hp = lines[hab[0]].interpolate(hab[1]["_len"] * 0.4)
    side = [(ri2, r2_) for ri2, r2_ in enumerate(roads) if r2_["type"] == "city" and r2_.get("_len", 0) > 90 and not r2_.get("private")
            and (r2_["from"] in (hab[1]["from"], hab[1]["to"]))]
    if side:
        sr = min(side, key=lambda x: lines[x[0]].distance(hp))
        out.append({"id": "alhabib", "kind": "press", "name": "Al-Habib Digital Printing Press", "ar": "مطبعة الحبيب الرقمية", "star": True, "road": sr[0], "at": 52, "dir": 1})
    else:
        out.append({"id": "alhabib", "kind": "press", "name": "Al-Habib Digital Printing Press", "ar": "مطبعة الحبيب الرقمية", "star": True, "road": hab[0], "at": round(hab[1]["_len"] * 0.4), "dir": 1})
    out.append({"id": "palace", "kind": "palace", "name": "Qasr Hisan al-Mamu", "ar": "قصر حسان المامو", "star": True, "road": pal_road, "at": 110, "dir": 1})
    for kind, f in want:
        got = 0
        for (x, y, t) in sorted(pois, key=lambda p: math.hypot(p[0], p[1])):
            if not f(t) or not dpoly.contains(Point(x, y)):
                continue
            name = t.get("name:en") or t.get("name")
            arab = t.get("name:ar") or (t.get("name") if has_ar(t.get("name")) and t.get("name") != name else "")
            if has_ar(name) and has_lat(name):
                name, a2 = split_mixed(name)   # "Clinics عيادات ..." -> English + Arabic halves
                arab = arab or a2
            if has_ar(name) and name in AR_TABLE["brands_en"]:
                name = AR_TABLE["brands_en"][name]
                arab = AR_TABLE["places"].get(name, t.get("name"))
            if not has_lat(name):
                # Arabic-only name: English label = kind + street, the real name stays as the Arabic line
                arab = name
                st = roads[int(min(tree.query(Point(x, y).buffer(120)), key=lambda j: lines[j].distance(Point(x, y)), default=0))]["name"] or "Al-Rawdah"
                name = "%s on %s" % (KIND_EN[kind], st)
            if any(o["name"] == name for o in out):
                continue
            j = min(tree.query(Point(x, y).buffer(120)), key=lambda j: lines[j].distance(Point(x, y)), default=None)
            if j is not None and lines[j].distance(Point(x, y)) > 60:
                continue   # v0.80: a place must stand on the street it is listed on (not 100 m back in a block)
            if j is None or roads[j].get("private") or roads[j]["type"] in ("highway", "freeway", "rural"):
                continue
            s = lines[j].project(Point(x, y))
            if s < 25 or s > lines[j].length - 25:
                continue
            # which side: the entrance is on the right of the direction we drive
            q = lines[j].interpolate(s); q2 = lines[j].interpolate(min(lines[j].length, s + 1))
            side = (x - q.x) * (q2.y - q.y) - (y - q.y) * (q2.x - q.x)
            dr = 1 if side > 0 else -1
            if roads[j].get("oneway"):
                dr = 1
            arab = fix_ar(arab) or AR_TABLE["places"].get(name) or KIND_AR[kind]
            out.append({"id": "%s%d" % (kind, got + 1), "kind": kind, "name": name, "ar": arab,
                        "road": int(j), "at": round(s if dr > 0 else lines[j].length - s), "dir": dr})
            got += 1
            if got >= (2 if kind in ("food", "mosque", "cafe") else 1):
                break
    mk = next(ri2 for ri2, r2_ in enumerate(roads) if r2_["name"] == "Makkah Road")
    out.append({"id": "makkah", "kind": "road", "name": "Makkah Road (east)", "ar": "طريق مكة", "road": mk, "at": 600, "dir": 1})
    # H1: the expressway and the two exit streets
    xs = next(ri2 for ri2, r2_ in enumerate(roads) if r2_ is XWAY["start"])
    out.append({"id": "xway", "kind": "road", "name": "Expressway (practice)", "ar": "الطريق السريع (تدريب)", "road": xs, "at": 1500, "dir": 1})
    for rr, k, name, ar in XWAY.get("streets", []):
        ri3 = next(ri2 for ri2, r2_ in enumerate(roads) if r2_ is rr)
        out.append({"id": "exit%d" % k, "kind": "road", "name": "Exit %d · %s" % (k, name), "ar": "مخرج %d · %s" % (k, ar), "road": ri3, "at": 300, "dir": 1})
    PLACES_OUT[:] = out


def draw(nodes, roads, png):
    from PIL import Image, ImageDraw, ImageFont
    by = {n["id"]: n for n in nodes}
    xs = [n["x"] for n in nodes if not n["id"].startswith(("hw", "pr"))]
    ys = [n["y"] for n in nodes if not n["id"].startswith(("hw", "pr"))]
    x0, x1, y0, y1 = min(xs) - 100, max(xs) + 100, min(ys) - 100, max(ys) + 100
    S = 0.5
    im = Image.new("RGB", (int((x1 - x0) * S), int((y1 - y0) * S)), "white")
    d = ImageDraw.Draw(im)
    T = lambda x, y: ((x - x0) * S, (y1 - y) * S)
    col = {"avenue3": (220, 120, 0), "avenue": (230, 170, 0), "city": (120, 120, 120), "highway": (200, 0, 0), "freeway": (200, 0, 0), "rural": (0, 120, 0), "carriage": (200, 0, 0), "ramp": (0, 0, 220)}
    f = ImageFont.load_default(size=14)
    for r in roads:
        P = [(by[r["from"]]["x"], by[r["from"]]["y"])] + [tuple(v) for v in r.get("via", [])] + [(by[r["to"]]["x"], by[r["to"]]["y"])]
        d.line([T(*p) for p in P], fill=col[r["type"]] if not r.get("private") else (150, 0, 150), width=6 if r["type"] == "avenue3" else (4 if r["type"] == "avenue" else 2))
        if r.get("oneway"):
            m = P[len(P) // 2]
            d.ellipse([T(*m)[0] - 3, T(*m)[1] - 3, T(*m)[0] + 3, T(*m)[1] + 3], fill=(0, 0, 255))
    for n in nodes:
        p = T(n["x"], n["y"])
        c = (0, 160, 0) if n.get("light") else ((200, 0, 0) if n.get("ctl") else ((0, 0, 200) if n["kind"] == "ring" else (0, 0, 0)))
        rr = 6 if n["kind"] == "ring" else 3
        d.ellipse([p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr], outline=c, width=2)
    for rv in RESERVED:
        d.rectangle([T(rv["x"], rv["y"] + rv["h"]), T(rv["x"] + rv["w"], rv["y"])], outline=(150, 0, 150), width=2)
    im.save(png)


if __name__ == "__main__":
    if "--fetch" in sys.argv:
        fetch()
    png = sys.argv[sys.argv.index("--png") + 1] if "--png" in sys.argv else None
    build_all(png)
