extends Node
## g25 "Speed": draws the city + the sign atlas once and writes them into res://baked (shipped with the laptop and
## browser game). Run before the export, with a screen (the sign atlas is drawn on the GPU):
##   xvfb-run godot --path . --rendering-driver opengl3 res://tests/bake.tscn -- bake
func _ready() -> void:
	G.load_all()
	G.SET.disc = 99; G.SET.map = "real"; G.SET.tex = "auto"; G.SET.quality = "high"; G.SET.cache = true
	for f in DirAccess.get_files_at("res://baked") if DirAccess.dir_exists_absolute("res://baked") else []:
		DirAccess.remove_absolute("res://baked/" + f)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var g := 0
	while not main._ready_done and g < 20000:
		await get_tree().process_frame; g += 1
	print("BAKE done: ", main._ready_done, " parts ", main.load_parts, " files ", DirAccess.get_files_at("res://baked"))
	get_tree().quit(0 if main._ready_done and DirAccess.get_files_at("res://baked").size() == 2 else 1)
