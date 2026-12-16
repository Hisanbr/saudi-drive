class_name Updater
extends Node
## v0.90 auto-updater. At start (and from Settings → Check for updates) it reads the manifest of the GitHub release "content":
##   {"base": <app version code>, "build": "g5-a", "patch": <url of the .pck>, "size": bytes, "md5": "...", "apk": <release page>}
## Same base + newer build → the patch downloads in the background to user://update and is switched in at the next start
## (boot.gd). Another base → a new app (APK) is needed: the player is told where to get it. Offline → nothing happens.
signal ready_to_apply(build: String)
signal info(text: String)
signal new_app(url: String, build: String)
signal new_win(url: String, build: String)   # chat #12
const WIN_ZIP := "https://github.com/Hisanbr/minhajur-rukhsah-releases/releases/download/app/MinhajurRukhsah-Windows.zip"

const URL := "https://github.com/Hisanbr/minhajur-rukhsah-releases/releases/download/content/manifest.json"
const DIR := "user://update/"
var busy := false
var app_build := ""
var http: HTTPRequest

func check(manual := false) -> void:
	if OS.has_feature("web"):   # chat #09: the browser game is refreshed by its page (new files on the next load)
		if manual:
			info.emit("The browser version updates itself: reload the page when a new version is out.")
		return
	var win := OS.has_feature("windows")   # chat #11: the Windows game is one file — a new version is a new download
	var v := {} if win else G.version()
	if v.is_empty() and not win:
		if manual:
			info.emit("Updates come to the installed phone app only.")
		return
	if busy:
		return
	busy = true
	http = HTTPRequest.new(); http.timeout = 20.0; add_child(http)
	http.request_completed.connect(func(res: int, code: int, _h, body: PackedByteArray) -> void:
		http.queue_free(); busy = false
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			if manual:
				info.emit("Could not reach the update server (offline?). The game works without it.")
			return
		var m = JSON.parse_string(body.get_string_from_utf8())
		if m is Dictionary:
			_got(m, manual, v))
	if http.request(URL) != OK:
		http.queue_free(); busy = false

func _got(m: Dictionary, manual: bool, v: Dictionary) -> void:
	var have := G.build(app_build)
	# chat #12 (owner: "does the laptop version update itself?"): Windows only tells — every release ships a new zip
	if OS.has_feature("windows"):
		var nb := str(m.get("build", ""))
		if nb != "" and nb != have and nb != app_build:
			new_win.emit(WIN_ZIP, nb)
		elif manual:
			info.emit("You have the latest version (%s)." % have)
		return
	if int(m.get("base", -1)) != int(v.get("base", -2)):
		new_app.emit(str(m.get("apk", "")), str(m.get("build", "")))
		return
	if str(m.get("build", "")) == have or str(m.get("patch", "")) == "":
		if manual:
			info.emit("You have the latest version (%s)." % have)
		return
	var meta_p := DIR + "patch-ready.json"
	if FileAccess.file_exists(meta_p) and FileAccess.file_exists(DIR + "patch-ready.pck"):
		var mm = JSON.parse_string(FileAccess.get_file_as_string(meta_p))
		if mm is Dictionary and str(mm.get("build", "")) == str(m.build):
			ready_to_apply.emit(str(m.build)); return
	if manual:
		info.emit("Downloading update %s in the background…" % str(m.build))
	_download(m)

func _download(m: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	busy = true
	http = HTTPRequest.new(); http.timeout = 600.0; http.download_file = DIR + "patch-dl.pck"; http.use_threads = true; add_child(http)
	http.request_completed.connect(func(res: int, code: int, _h, _b) -> void:
		http.queue_free(); busy = false
		var f := DIR + "patch-dl.pck"
		var good := res == HTTPRequest.RESULT_SUCCESS and code == 200 and FileAccess.file_exists(f)
		if good and int(m.get("size", 0)) > 0:
			good = FileAccess.open(f, FileAccess.READ).get_length() == int(m.size)
		if good and str(m.get("md5", "")) != "":
			good = FileAccess.get_md5(f) == str(m.md5)
		if not good:
			DirAccess.remove_absolute(f); return
		DirAccess.remove_absolute(DIR + "patch-ready.pck")
		DirAccess.rename_absolute(f, DIR + "patch-ready.pck")
		var w := FileAccess.open(DIR + "patch-ready.json", FileAccess.WRITE)
		w.store_string(JSON.stringify({"base": int(m.base), "build": str(m.build)}))
		w.close()
		ready_to_apply.emit(str(m.build)))
	if http.request(str(m.patch)) != OK:
		http.queue_free(); busy = false
