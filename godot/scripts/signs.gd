class_name Signs
extends RefCounted
## Road signs: placed automatically from the map like the web (js/src/01-world.js: STOP / give way at approaches, No Entry
## at one-way ends, limit signs at each road start + zone limits, school, roundabout, lights ahead, STOP ahead, crossings,
## bumps, extra signs from the map), drawn from the 104 SVG drawings in signs.json. All sign faces live in ONE texture
## (an atlas, 128 px cells) so every sign in a 250 m cell is one draw call. Godot's SVG reader skips <text>, so the text
## (STOP / قف, speed numbers in Arabic + English digits) is drawn on top with real fonts when the atlas is baked.

const CELL := 128
const COLS := 8
var cells := {}            # key ("p_stop", "speed:80", "min:60") -> index
var list: Array = []       # placed signs {key, x, y, face (heading of the traffic that reads it), side}
var tex: ImageTexture
var mat: StandardMaterial3D

func cell_of(key: String) -> int:
	if not cells.has(key):
		cells[key] = cells.size()
	return cells[key]

func uv_rect(key: String) -> Rect2:
	var i := cell_of(key)
	var n := COLS
	return Rect2(float(i % n) / n, float(i / n) / n, 1.0 / n, 1.0 / n)

# ---------------------------------------------------------------- placement (web rules)
func place_all(net: Net) -> void:
	list.clear()
	for nd in net.nodes:
		if nd.kind != "junction":
			continue
		for e in nd.edges:
			var ctl: String = nd.ctl.get(e.id, "")
			var E := net.edge_end(e, nd)
			var f := G.F(E.hIn); var r := G.RT(E.hIn)
			var sp: Vector2 = E.p - f * 1.0 + r * (float(e.hw) + 1.3)
			if ctl == "stop":
				_put("p_stop", sp, E.hIn)
			elif ctl == "none":
				_put("p_yield", sp, E.hIn)
	for e in net.edges:
		if e.oneway != 0 and not (e.n1 if e.oneway > 0 else e.n0).def.get("fork", false):   # H1: not where a ramp merges
			var n: Dictionary = e.n1 if e.oneway > 0 else e.n0
			var E2 := net.edge_end(e, n)
			var f2 := G.F(E2.hIn); var r2 := G.RT(E2.hIn)
			for sd in [-1.0, 1.0]:
				_put("r_noentry", E2.p - f2 * 1.5 + r2 * (float(e.hw) + 1.2) * sd, E2.hIn + PI)
		for dir in [1, -1]:
			if e.oneway != 0 and e.oneway != dir:
				continue
			var L: float = e.len
			var S := func(dd: float) -> float: return dd if dir > 0 else L - dd
			var lim_at := func(s: float) -> int: return int(e.lim[net.idx_at(e, s)])
			if L > 40.0:
				_put_e(net, e, "speed:%d" % lim_at.call(S.call(14.0)), S.call(12.0), dir)
			for z in e.def.get("zones", []):
				var a0: float = float(z.at) if dir > 0 else L - float(z.at) - float(z.len)
				var a1: float = a0 + float(z.len)
				if z.z == "school":
					_put_e(net, e, "w_school", S.call(a0 - 25.0), dir)
				if z.z == "minspeed":
					_put_e(net, e, "min:60", S.call(a0 + 2.0), dir)
				if z.has("limit") and z.limit:
					_put_e(net, e, "speed:%d" % int(z.limit), S.call(a0), dir)
					_put_e(net, e, "speed:%d" % lim_at.call(S.call(a1 + 6.0)), S.call(a1 + 2.0), dir)
			for g in e.def.get("signs", []):
				if int(g.get("dir", 1)) == dir:
					_put_e(net, e, str(g.id), S.call(float(g.at)), dir)
			var end: Dictionary = e.n1 if dir > 0 else e.n0
			if end.kind == "ring":
				if L > 70.0:
					_put_e(net, e, "w_round", S.call(L - 60.0), dir)
				_put_e(net, e, "m_round", S.call(L - 20.0), dir)
				_put_e(net, e, "p_yield", S.call(L - 6.0), dir)
			if end.kind == "junction" and end.ctl.get(e.id, "") == "light" and L > 120.0:
				_put_e(net, e, "w_lights", S.call(L - 70.0), dir)
			if end.kind == "junction" and end.ctl.get(e.id, "") == "stop" and L > 120.0:
				_put_e(net, e, "w_stopahead", S.call(L - 60.0), dir)
			for cs in e.crossings:
				var from_start: float = cs if dir > 0 else L - cs
				_put_e(net, e, "i_ped", cs - dir * 3.0, dir)
				if from_start > 60.0:
					_put_e(net, e, "w_ped", cs - dir * 45.0, dir)
			for b in e.bumps:
				if (b if dir > 0 else L - b) > 45.0:
					_put_e(net, e, "w_bump", b - dir * 35.0, dir)
			for w in e.works:
				if int(w.dir) == dir:
					_put_e(net, e, "t_works", w.s0 - dir * 40.0, dir)

func _put(key: String, p: Vector2, face: float, z := 0.0) -> void:
	cell_of(key)
	list.append({"key": key, "x": p.x, "y": p.y, "face": face, "z": z})

func _put_e(net: Net, e: Dictionary, key: String, s: float, dir: int) -> void:
	s = clampf(s, 1.0, float(e.len) - 1.0)
	var p := Net.at(e, s)
	var h: float = Net.hd_dir(e, s, dir)
	var o: float = float(e.hw) + (1.6 if Net.urban(e.type) else 2.4)
	# H1: on a bridge / ramp the sign stands on the deck, just inside the crash barrier
	var z := Net.z_at(e, s)
	if z > 0.5:
		o = float(e.hw) - 0.2
	_put(key, p + G.RT(h) * o, h, z)

## add every sign (plate + pole) into the world's mesh builders: plates use the atlas, poles are grey paint
var back_mb: World.MB
func build_meshes(plates: World.MB, poles: World.MB) -> void:
	back_mb = World.MB.new()
	for sg in list:
		var p := Vector2(sg.x, sg.y)
		var f := G.F(sg.face); var r := G.RT(sg.face)
		var w := 0.45
		var z0 := float(sg.get("z", 0.0))
		var h0 := 1.9 + z0
		var h1 := h0 + 0.9
		# the plate faces the drivers coming along `face`: its front looks back at them
		var a := p - r * w; var b := p + r * w
		var uv := uv_rect(sg.key)
		plates.vquad_uv(a, b, h0, h1, uv, -f)
		var pw := 0.05
		var q0 := p + f * 0.05
		for pr in [[q0 - r * pw, q0 + r * pw], [q0 + r * pw + f * 0.1, q0 - r * pw + f * 0.1]]:
			poles.vquad(pr[0], pr[1], z0, h0 + 0.1, Color(0.55, 0.57, 0.6))
		back_mb.vquad_uv(p + f * 0.03 + r * w, p + f * 0.03 - r * w, h0, h1, uv, f)   # back of the plate: same shape, dim grey (back_mat)

var back_mat: StandardMaterial3D
func make_material() -> StandardMaterial3D:
	mat = StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # the grey back plate sits just behind it
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.4
	mat.roughness = 0.6
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	G.lite_mat(mat)
	back_mat = mat.duplicate()
	back_mat.albedo_color = Color(0.18, 0.18, 0.19)
	mat.resource_name = "s:plate"; back_mat.resource_name = "s:back"   # v0.90 city cache
	return mat

# ---------------------------------------------------------------- atlas baking (needs a running scene: one SubViewport frame)
const ARABIC := "٠١٢٣٤٥٦٧٨٩"
static func arabic_digits(n: int) -> String:
	var s := str(n)
	var o := ""
	for ch in s:
		o += ARABIC[int(ch)]
	return o

func svg_of(key: String) -> Dictionary:
	## returns {svg (without <text>), texts: [{x, y, size, fill, text, arabic}]}
	var svg := ""
	var texts: Array = []
	if key.begins_with("speed:") or key.begins_with("min:"):
		var n := int(key.split(":")[1])
		var mn := key.begins_with("min:")
		if n >= 999 and not mn:
			return svg_of("r_endspeed")
		var col := "#fff" if mn else "#111"
		var ring := '<circle r="46" fill="#0b5cad"/>' if mn else '<circle r="42" fill="#fff" stroke="#d0202e" stroke-width="9"/>'
		svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-50 -50 100 100">%s</svg>' % ring
		texts = [{"x": 0.0, "y": -13.0, "size": 24.0, "fill": col, "text": arabic_digits(n), "arabic": true},
			{"x": 0.0, "y": 13.0, "size": 26.0, "fill": col, "text": str(n), "arabic": false}]
		return {"svg": svg, "texts": texts}
	svg = G.data["signs"]["svg"].get(key, "")
	var re := RegEx.create_from_string("<text([^>]*)>([^<]*)</text>")
	for m in re.search_all(svg):
		var attrs := m.get_string(1)
		var txt := m.get_string(2)
		var get_a := func(nm: String, def: String) -> String:
			var r2 := RegEx.create_from_string(nm + '="([^"]*)"')
			var mm := r2.search(attrs)
			return mm.get_string(1) if mm else def
		var is_ar := false
		for ch in txt:
			if ch.unicode_at(0) >= 0x600 and ch.unicode_at(0) <= 0x6FF:
				is_ar = true
		texts.append({"x": float(get_a.call("x", "0")), "y": float(get_a.call("y", "0")), "size": float(get_a.call("font-size", "16")),
			"fill": get_a.call("fill", "#000"), "text": txt.xml_unescape(), "arabic": is_ar})
	svg = re.sub(svg, "", true)
	return {"svg": svg, "texts": texts}

## bake all used signs into the atlas texture; call with a node in the tree (waits two frames)
static var bake_out := false   # g25: tests/bake.tscn (CI, before the export) writes the atlas into res://baked

func bake(host: Node, latin: Font, arabic: Font, cache_key := "") -> void:
	var n := COLS
	var cpath := ""
	# g25 "Speed": the atlas drawn at build time and shipped with the game (laptop + browser: no drawing at the first start)
	var ks0: Array = cells.keys(); ks0.sort()
	var bpath := "res://baked/signs-%d.res" % (str(ks0) + str(cells.values())).hash()
	if bake_out:
		cpath = bpath
	elif ResourceLoader.exists(bpath):
		var bim = ResourceLoader.load(bpath, "", ResourceLoader.CACHE_MODE_IGNORE)
		if bim is Image:
			_set_atlas(bim)
			return
	if cache_key != "" and not bake_out:   # v0.90: the atlas is drawn once and kept in user://cache (saves ~3 s per start)
		var ks: Array = cells.keys(); ks.sort()
		cpath = "user://cache/signs-%s-%d.res" % [cache_key, (str(ks) + str(cells.values())).hash()]
		if FileAccess.file_exists(cpath):
			var im = ResourceLoader.load(cpath, "", ResourceLoader.CACHE_MODE_IGNORE)
			if im is Image:
				_set_atlas(im)
				return
	var vp := SubViewport.new()
	vp.size = Vector2i(CELL * n, CELL * n)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Control.new()
	canvas.size = Vector2(vp.size)
	vp.add_child(canvas)
	host.add_child(vp)
	var items: Array = []
	for key in cells:
		var sv := svg_of(key)
		var img := Image.new()
		if img.load_svg_from_string(sv.svg, float(CELL) / 100.0 * 1.0) != OK:
			continue
		items.append({"i": cells[key], "tex": ImageTexture.create_from_image(img), "texts": sv.texts})
	canvas.draw.connect(func():
		for it in items:
			var o := Vector2(float(it.i % n) * CELL, float(it.i / n) * CELL)
			canvas.draw_texture_rect(it.tex, Rect2(o, Vector2(CELL, CELL)), false)
			for t in it.texts:
				var fnt: Font = arabic if t.arabic else latin
				var fs := int(float(t.size) * CELL / 100.0)
				var w := fnt.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var asc := fnt.get_ascent(fs); var dsc := fnt.get_descent(fs)
				var c := o + Vector2((float(t.x) + 50.0) * CELL / 100.0, (float(t.y) + 50.0) * CELL / 100.0)
				canvas.draw_string(fnt, c + Vector2(-w / 2.0, (asc - dsc) / 2.0), t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.html(t.fill)))
	canvas.queue_redraw()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var atlas := vp.get_texture().get_image()
	atlas.generate_mipmaps()
	_set_atlas(atlas)
	vp.queue_free()
	if cpath != "" and bake_out:
		DirAccess.make_dir_recursive_absolute("res://baked")
		print("BAKED ", cpath, " ", ResourceSaver.save(atlas, cpath, ResourceSaver.FLAG_COMPRESS))
	elif cpath != "":
		DirAccess.make_dir_recursive_absolute("user://cache")
		for f in DirAccess.get_files_at("user://cache"):
			if f.begins_with("signs-"):
				DirAccess.remove_absolute("user://cache/" + f)
		ResourceSaver.save(atlas, cpath, ResourceSaver.FLAG_COMPRESS)

func _set_atlas(atlas: Image) -> void:
	tex = ImageTexture.create_from_image(atlas)
	if mat:
		mat.albedo_texture = tex
	if back_mat:
		back_mat.albedo_texture = tex

## a sign picture for the HUD cards (a piece of the atlas)
func card_tex(key: String) -> Texture2D:
	if tex == null or not cells.has(key):
		return null
	var at := AtlasTexture.new()
	at.atlas = tex
	var r := uv_rect(key)
	at.region = Rect2(r.position * float(CELL * COLS), r.size * float(CELL * COLS))
	return at
