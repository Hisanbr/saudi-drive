extends Node
## #18 probe: what the 7.7k nodes are (per type and per parent group)
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.quality = "high"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 20000:
		await get_tree().process_frame; g += 1
	main._start()
	for i in 30: await get_tree().process_frame
	var types := {}
	var groups := {}
	var procs := {}
	var st := [main]
	while not st.is_empty():
		var n: Node = st.pop_back()
		types[n.get_class()] = int(types.get(n.get_class(), 0)) + 1
		var p := n.get_path()
		var key := "/".join(str(p).split("/").slice(0, 6))
		groups[key] = int(groups.get(key, 0)) + 1
		if n.is_processing() or n.is_physics_processing():
			procs[str(p)] = n.get_script().resource_path if n.get_script() else n.get_class()
		for c in n.get_children(): st.append(c)
	var tk := types.keys(); tk.sort_custom(func(a, b): return types[a] > types[b])
	for k in tk.slice(0, 15): print("TYPE ", k, " ", types[k])
	var gk := groups.keys(); gk.sort_custom(func(a, b): return groups[a] > groups[b])
	for k in gk.slice(0, 20): print("GROUP ", k, " ", groups[k])
	for k in procs: print("PROC ", k, " ", procs[k])
	get_tree().quit()
