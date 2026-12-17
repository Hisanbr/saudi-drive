extends Node
## g26 probe: load time per part (uses the shipped city in res://baked when it is there). Run with a screen (xvfb).
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.quality = "high"
	var t0 := Time.get_ticks_msec()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 20000:
		await get_tree().process_frame; g += 1
	print("LOADT baked ", main.world.baked, " total ", Time.get_ticks_msec() - t0, " parts ", main.load_parts)
	if main.world.has_method("prof_dump"): main.world.prof_dump()
	get_tree().quit()
