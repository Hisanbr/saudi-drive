class_name G
## Shared helpers + game data (read from res://data/*.json — made by tools/export-data.js from the web js files).
## Coordinates are the web game's: x = east, y = north (metres), heading a: 0 = north, + clockwise.
## In 3D: Vector3(x, height, -y). A node faces -Z, so its rotation.y = -a.

static var data := {}          # file name (no .json) -> parsed JSON
static var SET := {}           # settings (saved in user://settings.json)
static var loaded := false
static var testing := false    # headless tests never write the real settings file

const DEF_SET := {
	"car": "cls", "color": 0, "ctl": "wheel", "wlock": 0, "steer": 1.0, "ret": 1.0, "side": "left", "tiltInv": false,
	"cam": "chase", "speedFeel": "normal", "look": false, "mirror": true, "sidemir": true, "aids": true, "cards": true, "trail": true, "cardLang": "en", "dash": "gt", "dashv": 1, "hudpc": "gauge", "dashSize": 1.0, "chase": 0.85, "mini": true, "map": "real", "mapv": 2, "traffic": "normal",
	"snd": true, "chime": true, "good": true, "vib": "light", "quality": "auto", "tex": "auto", "carDetail": "auto",
	"time": "day", "fps": false, "btnSize": 1.0, "btnAlpha": 0.85, "layout": {}, "ptab": "drive", "pace": "auto", "pacev": 1, "updates": "auto", "steerv": 2,
}

## #21: the night-light globals of shaders/nightlight.gdshaderinc, made at run time (a content patch can't add project
## settings, so they are not in project.godot). Must run before any shader that includes it is compiled.
static var _nl_made := false
static func night_globals() -> void:
	if _nl_made:
		return
	_nl_made = true
	var defs := [["nl_on", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0],
		["nl_map", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, null],
		["nl_rect", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, 0, 0.001, 0.001)],
		["nl_car", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, 0, 0, -1)],
		["nl_right", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(1, 0, 0, 0.7)],
		["nl_gain", RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(1, 1, 0, 0)]]
	for d in defs:
		RenderingServer.global_shader_parameter_add(d[0], d[1], d[2])

static func load_all() -> void:
	night_globals()
	if loaded:
		return
	for f in ["cars", "rules", "signs", "map-jeddah", "map-real", "places-jeddah", "training-route", "assets", "tuning", "net-check", "index", "missions", "arena", "theory"]:
		var p := "res://data/%s.json" % f
		if FileAccess.file_exists(p):
			data[f] = JSON.parse_string(FileAccess.get_file_as_string(p))
	SET = DEF_SET.duplicate(true)
	if FileAccess.file_exists("user://settings.json"):
		var s = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		if s is Dictionary:
			for k in s:
				SET[k] = s[k]
			var cd: Dictionary = data.get("cars", {}).get("cars", {}).get(str(SET.get("car", "cls")), {})
			if cd.is_empty() or cd.get("locked", false):
				SET["car"] = "cls"   # v0.85: the Kenney hatchback / SUV are locked slots now: back to your CLS
			if not s.has("dashv"):   # g5-b (owner note 3): everyone moves once to the new GT speed readout (bonnet fully visible)
				SET["dash"] = "gt"; SET["dashv"] = 1
			if int(s.get("mapv", 0)) < 2:   # v0.80 / g9: everyone back on Real Jeddah once (the old map left Settings; it
				SET["map"] = "real"; SET["mapv"] = 2   # returns as "Old Town" in Free Roam, M4)
			if int(s.get("steerv", 0)) < 2:   # #23 new stick steering: old values were set to fight the old one
				for k in ["padSens", "wspd", "kret", "sspd", "sPreset"]:
					SET.erase(k)
				SET["steerv"] = 2
			if not s.has("pacev"):   # #23: "Vsync" was only the old default: everyone on it moves once to Auto
				if str(s.get("pace", "vsync")) == "vsync":
					SET["pace"] = "auto"
				SET["pacev"] = 1
	loaded = true

## v0.80: which city map the game drives on — "real" = Al-Rawdah from OpenStreetMap (default), "district" = the old
## made-up grid (kept for the tests and as a fallback; setting Map in the Drive tab)
static func map_data() -> Dictionary:
	if SET.get("map", "real") == "real" and data.has("map-real"):
		return data["map-real"]
	return data["map-jeddah"]

## v0.90: the version the game is running — the app's BUILD, or the content update loaded over it (res://version.json)
static func build(app_build: String) -> String:
	var v := version()
	return str(v.get("build", app_build)) if not v.is_empty() else app_build

static func version() -> Dictionary:
	if FileAccess.file_exists("res://version.json"):
		var v = JSON.parse_string(FileAccess.get_file_as_string("res://version.json"))
		if v is Dictionary:
			return v
	return {}

## v0.90 career save (user://career.json): the open-world fines debt for now; money, rating and cars come later
static var _career := {}
static func career() -> Dictionary:
	if _career.is_empty() and not testing and FileAccess.file_exists("user://career.json"):
		var c = JSON.parse_string(FileAccess.get_file_as_string("user://career.json"))
		if c is Dictionary:
			_career = c
	return _career

static func save_career() -> void:
	if testing:
		return
	var f := FileAccess.open("user://career.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_career))

static func save_settings() -> void:
	if testing:
		return
	var f := FileAccess.open("user://settings.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(SET))

static func car(key := "") -> Dictionary:
	var cars: Dictionary = data["cars"]["cars"]
	if key == "":
		key = SET.get("car", "cls")
	return cars.get(key, cars["cls"])

static func tuning() -> Dictionary:
	return data.get("tuning", {})

## phone build (or "-- phone" on the command line, to test the phone look on a PC)
static func is_phone() -> bool:
	return OS.has_feature("mobile") or OS.get_cmdline_user_args().has("phone")

## light per vertex instead of per pixel (phones): flat roads and walls look the same, the graphics chip does far less work
static func lite() -> bool:
	return is_phone()

static func lite_mat(m: Material) -> void:
	if lite() and m is BaseMaterial3D and (m as BaseMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
		var b := m as BaseMaterial3D
		b.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		b.normal_enabled = false

static func tune(path: String, def):
	var d = tuning()
	for k in path.split("."):
		if d is Dictionary and d.has(k):
			d = d[k]
		else:
			return def
	return d

# ---- maths (same as js/net.js)
static func F(a: float) -> Vector2:
	return Vector2(sin(a), cos(a))
static func RT(a: float) -> Vector2:
	return Vector2(cos(a), -sin(a))
static func wrapA(a: float) -> float:
	while a > PI:
		a -= TAU
	while a < -PI:
		a += TAU
	return a
static func v3(x: float, y: float, h := 0.0) -> Vector3:
	return Vector3(x, h, -y)
static func hexcol(s: String) -> Color:
	return Color.html(s)
