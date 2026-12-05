extends Node
## v0.90 boot: loads a downloaded content update (user://update/patch.pck) over the app's own files, then starts the game.
## A patch is only used with the app version (base) it was made for; an update downloaded while playing is switched in here,
## at the next start (never mid-drive). Keep this file tiny: it is never updated by a patch.
const DIR := "user://update/"

func _ready() -> void:
	var base := _base()
	if FileAccess.file_exists(DIR + "patch-ready.pck") and FileAccess.file_exists(DIR + "patch-ready.json"):
		DirAccess.remove_absolute(DIR + "patch.pck"); DirAccess.remove_absolute(DIR + "patch.json")
		DirAccess.rename_absolute(DIR + "patch-ready.pck", DIR + "patch.pck")
		DirAccess.rename_absolute(DIR + "patch-ready.json", DIR + "patch.json")
	if FileAccess.file_exists(DIR + "patch.pck"):
		var meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "patch.json")) if FileAccess.file_exists(DIR + "patch.json") else null
		if base >= 0 and meta is Dictionary and int(meta.get("base", -2)) == base and not OS.get_cmdline_user_args().has("nopatch"):
			if not ProjectSettings.load_resource_pack(DIR + "patch.pck", true):
				push_warning("update pack could not be loaded")
		else:   # made for another app version (a new APK was installed): drop it
			DirAccess.remove_absolute(DIR + "patch.pck"); DirAccess.remove_absolute(DIR + "patch.json")
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")

## the app version the installed APK was built as (written by the build into res://version.json); -1 = a desktop/dev run
static func _base() -> int:
	if not FileAccess.file_exists("res://version.json"):
		return -1
	var v = JSON.parse_string(FileAccess.get_file_as_string("res://version.json"))
	return int(v.get("base", -1)) if v is Dictionary else -1
