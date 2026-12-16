extends Node
## g25 probe: triangles + nodes per world group, and what the camera sees from a city street
func _tri(m: Mesh) -> int:
	var t := 0
	if m == null: return 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var ix = a[Mesh.ARRAY_INDEX]
		t += (ix.size() if ix != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t
func _walk(n: Node, key: String, acc: Dictionary) -> void:
	var t := 0; var k := key
	if n is MeshInstance3D:
		t = _tri((n as MeshInstance3D).mesh)
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
		var mm := (n as MultiMeshInstance3D).multimesh
		t = _tri(mm.mesh) * mm.visible_instance_count if mm.visible_instance_count >= 0 else _tri(mm.mesh) * mm.instance_count
	if t > 0:
		var gi := n as GeometryInstance3D
		if not acc.has(k): acc[k] = [0, 0, 0, 0.0]
		acc[k][0] += t; acc[k][1] += 1
		if gi.visibility_range_end > 0: acc[k][2] += 1; acc[k][3] = maxf(acc[k][3], gi.visibility_range_end)
	for c in n.get_children():
		_walk(c, key, acc)
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.quality = "high"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 5000:
		await get_tree().process_frame; g += 1
	print("load parts ", main.load_parts)
	var acc := {}
	for c in main.world.get_children():
		_walk(c, str(c.name), acc)
	if main.traffic_view if "traffic_view" in main else null:
		pass
	var keys := acc.keys(); keys.sort_custom(func(a, b): return acc[a][0] > acc[b][0])
	var tot := 0
	for k in keys:
		tot += acc[k][0]
		print("%-22s tris %8d  meshes %5d  ranged %5d  max_end %.0f" % [k, acc[k][0], acc[k][1], acc[k][2], acc[k][3]])
	print("total world tris ", tot)
	var oth := {}
	for c in main.get_children():
		if c != main.world: _walk(c, "main/" + str(c.name), oth)
	for k in oth: print("%-22s tris %8d  meshes %5d" % [k, oth[k][0], oth[k][1]])
	get_tree().quit()
