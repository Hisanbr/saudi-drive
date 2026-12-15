class_name Cloud
extends Node
## M1 "Access + admin": the game's link to the owner's Firebase project (free Spark plan, no server code: the checks are
## the Firestore security rules in firebase/firestore.rules). Plain REST calls, no plugin.
##  • Each phone signs in anonymously once (uid + refresh token kept in user://cloud.json).
##  • First start: the phone gets a 6-character Phone ID (phones/{pid} → its uid). The player sends it to the owner, the
##    owner's admin page makes a password for that phone only (invites/{sha256(password)} → uid).
##  • The player types the password once → players/{uid} is created → the game unlocks (also offline afterwards).
##  • The owner can switch a player off (players/{uid}.active = false): checked at every online start.
##  • Learner record: every drive goes into a diary (user://journal.json) and uploads when online, one document per
##    drive (players/{uid}/drives/{id}); the server refuses a second copy of the same id, so a double upload counts once.
signal relaxed_changed(on: bool)   # the owner switched fines off/on for this player
signal licence_changed(l: Dictionary)   # M9: players/{uid}.licence (the application + Mamu's answer)
signal status_changed(st: String)   # "new" no Phone ID yet · "wait" waiting for a password · "ok" · "off" switched off

const PROJECT := "minhajur-rukhsah"
const API_KEY := "AIzaSyDlCRhPCLSBH0kNp3iYRIdg2N6e-cl8-N0"   # a Firebase web key is not a secret: the rules protect the data
const ALPHA := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # no 0/O, 1/I: easy to read out over the phone
const FILE := "user://cloud.json"
const JOURNAL := "user://journal.json"

var emu := ""            # tests: "127.0.0.1" = the local Firebase emulators
var fs_port := 8080      # tests: a dead port = "offline"
var dir := "user://"     # tests use their own folder
var st := {}             # saved: pid, uid, refresh, ok, off, name
var journal: Array = []  # drives not uploaded yet
var id_token := ""
var id_exp := 0.0
var online := false
var busy := false
var build := "dev"
var last_error := ""

func _init(test_dir := "") -> void:
	if test_dir != "":
		dir = test_dir
	_load()

# ---------------------------------------------------------------- saved state
func _p(f: String) -> String:
	return dir + f.get_file()

func _load() -> void:
	if FileAccess.file_exists(_p(FILE)):
		var d = JSON.parse_string(FileAccess.get_file_as_string(_p(FILE)))
		if d is Dictionary:
			st = d
	if FileAccess.file_exists(_p(JOURNAL)):
		var j = JSON.parse_string(FileAccess.get_file_as_string(_p(JOURNAL)))
		if j is Array:
			journal = j

func _save() -> void:
	var f := FileAccess.open(_p(FILE), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(st))

func _save_journal() -> void:
	var f := FileAccess.open(_p(JOURNAL), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(journal))

func status() -> String:
	if st.get("off", false):
		return "off"
	if st.get("ok", false):
		return "ok"
	return "wait" if str(st.get("pid", "")) != "" else "new"

## owner's switch "Fines off" for this player (no fines, no mistakes; the drive is still recorded)
func relaxed() -> bool:
	return unlocked() and bool(st.get("relaxed", false))

func unlocked() -> bool:
	return status() == "ok"

func phone_id() -> String:
	var p := str(st.get("pid", ""))
	return p.substr(0, 3) + " " + p.substr(3) if p.length() == 6 else ""

static func norm_password(s: String) -> String:
	var o := ""
	for ch in s.to_upper():
		if ch in ALPHA:   # dashes, spaces and look-alikes the password never uses are ignored
			o += ch
	return o

static func pw_hash(s: String) -> String:
	return norm_password(s).sha256_text()

# ---------------------------------------------------------------- HTTP
func _url_auth(path: String) -> String:
	if emu != "":
		return "http://%s:9099/%s?key=%s" % [emu, path, API_KEY]
	return "https://%s?key=%s" % [path, API_KEY]

func _url_fs(path: String) -> String:
	var base := ("http://%s:%d" % [emu, fs_port]) if emu != "" else "https://firestore.googleapis.com"
	return "%s/v1/projects/%s/databases/(default)/documents/%s" % [base, PROJECT, path]

## one request; returns {code, data}. code 0 = no connection
func _req(method: int, url: String, body = null, auth := true, timeout := 15.0) -> Dictionary:
	var h := HTTPRequest.new(); h.timeout = timeout; add_child(h)
	# chat #09: in the browser the answer is already unzipped by the browser; Godot unzipping it again failed
	# (stream_peer_gzip error), so every request looked like "no connection" and the laptop never got its ID
	h.accept_gzip = not OS.has_feature("web")
	var hdr := PackedStringArray(["Content-Type: application/json"])
	if auth and id_token != "":
		hdr.append("Authorization: Bearer " + id_token)
	var err := h.request(url, hdr, method, JSON.stringify(body) if body != null else "")
	if err != OK:
		h.queue_free(); return {"code": 0, "data": {}}
	var r: Array = await h.request_completed
	h.queue_free()
	if int(r[0]) != HTTPRequest.RESULT_SUCCESS:
		online = false
		return {"code": 0, "data": {}}
	online = true
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	return {"code": int(r[1]), "data": d if d is Dictionary else {}}

## anonymous sign-in once, then refresh the 1-hour ID token when needed
func _auth() -> bool:
	if id_token != "" and Time.get_unix_time_from_system() < id_exp - 60.0:
		return true
	var now := Time.get_unix_time_from_system()
	if str(st.get("refresh", "")) == "":
		var r := await _req(HTTPClient.METHOD_POST, _url_auth("identitytoolkit.googleapis.com/v1/accounts:signUp"), {"returnSecureToken": true}, false)
		if r.code != 200:
			last_error = "sign-in %d" % r.code; return false
		st.uid = r.data.localId; st.refresh = r.data.refreshToken; _save()
		id_token = r.data.idToken; id_exp = now + float(r.data.get("expiresIn", "3600"))
		return true
	var r2 := await _req(HTTPClient.METHOD_POST, _url_auth("securetoken.googleapis.com/v1/token"), {"grant_type": "refresh_token", "refresh_token": st.refresh}, false)
	if r2.code != 200:
		last_error = "token %d" % r2.code; return false
	id_token = r2.data.id_token; id_exp = now + float(r2.data.get("expires_in", "3600"))
	st.refresh = r2.data.refresh_token; st.uid = r2.data.user_id; _save()
	return true

# ---------------------------------------------------------------- Firestore values
static func fs(v) -> Dictionary:
	match typeof(v):
		TYPE_BOOL: return {"booleanValue": v}
		TYPE_INT: return {"integerValue": str(v)}
		TYPE_FLOAT: return {"doubleValue": v}
		TYPE_STRING, TYPE_STRING_NAME: return {"stringValue": str(v)}
		TYPE_ARRAY:
			var a := []
			for x in v:
				a.append(fs(x))
			return {"arrayValue": {"values": a}}
		TYPE_DICTIONARY:
			return {"mapValue": {"fields": fields(v)}}
	return {"nullValue": null}

static func fields(d: Dictionary) -> Dictionary:
	var o := {}
	for k in d:
		o[str(k)] = fs(d[k])
	return o

static func unfs(v: Dictionary):
	if v.has("stringValue"): return v.stringValue
	if v.has("integerValue"): return int(v.integerValue)
	if v.has("doubleValue"): return float(v.doubleValue)
	if v.has("booleanValue"): return bool(v.booleanValue)
	if v.has("arrayValue"):
		var a := []
		for x in v.arrayValue.get("values", []):
			a.append(unfs(x))
		return a
	if v.has("mapValue"):
		return unfields(v.mapValue.get("fields", {}))
	return null

static func unfields(f: Dictionary) -> Dictionary:
	var o := {}
	for k in f:
		o[k] = unfs(f[k])
	return o

## create a document with a chosen id; 200 = made, 409 = it was already there
func _create(coll: String, id: String, data: Dictionary) -> int:
	var r := await _req(HTTPClient.METHOD_POST, _url_fs(coll) + "?documentId=" + id, {"fields": fields(data)})
	return r.code

func _fs_get(path: String) -> Dictionary:
	var r := await _req(HTTPClient.METHOD_GET, _url_fs(path))
	if r.code == 200:
		return {"code": 200, "doc": unfields(r.data.get("fields", {}))}
	return {"code": r.code, "doc": {}}

# ---------------------------------------------------------------- access
## first start online: sign in and get a Phone ID (made here, registered on the server; taken → another one)
func ensure_phone() -> bool:
	if not await _auth():
		return false
	if str(st.get("pid", "")) != "" and st.get("pid_ok", false):
		return true
	for attempt in 6:
		if str(st.get("pid", "")) == "":
			var p := ""
			for i in 6:
				p += ALPHA[randi() % ALPHA.length()]
			st.pid = p; _save()
		var code := await _create("phones", st.pid, {"uid": st.uid, "at": int(Time.get_unix_time_from_system()), "build": build})
		if code == 200:
			st.pid_ok = true; _save(); status_changed.emit(status()); return true
		if code == 409:   # already there: ours (an earlier try whose answer got lost) or another phone's
			var g := await _fs_get("phones/" + st.pid)
			if g.code == 200 and str(g.doc.get("uid", "")) == str(st.uid):
				st.pid_ok = true; _save(); status_changed.emit(status()); return true
			st.pid = ""
			continue
		last_error = "phone %d" % code
		return false
	return false

## the password from the owner → join (players/{uid}). Returns "" or an error text for the player.
func redeem(password: String) -> String:
	if norm_password(password).length() < 6:
		return "Type the password exactly as Mamu sent it."
	if not await ensure_phone():
		return "No connection. Connect to the internet and try again." if not online else "The server did not answer (%s). Try again." % last_error
	var h := pw_hash(password)
	var g := await _fs_get("invites/" + h)
	if g.code != 200:
		return "That password is not for this phone. Check it, or send Mamu your Phone ID again." if g.code in [403, 404] else "The server did not answer (%d). Try again." % g.code
	var now := int(Time.get_unix_time_from_system())
	var code := await _create("players", st.uid, {"name": g.doc.get("name", ""), "pid": g.doc.get("pid", ""), "invite": h,
		"active": true, "joined": now, "seen": now, "build": build})
	if code == 200 or code == 409:
		var p := await _fs_get("players/" + st.uid)
		if p.code == 200:
			_apply_player(p.doc)
			return "" if unlocked() else "Your access is switched off. Ask Mamu."
	return "Could not join (%d). Try again." % code

func _apply_player(d: Dictionary) -> void:
	var was := status()
	st.ok = true
	st.off = not bool(d.get("active", false))
	st.name = str(d.get("name", ""))
	var lic = d.get("licence", {})
	if lic is Dictionary and not lic.is_empty() and JSON.stringify(lic) != JSON.stringify(st.get("licence", {})):
		st.licence = lic
		licence_changed.emit(lic)
	var rx := bool(d.get("relaxed", false))
	var rx_changed := rx != bool(st.get("relaxed", false))
	st.relaxed = rx
	_save()
	if rx_changed:
		relaxed_changed.emit(rx)
	if status() != was:
		status_changed.emit(status())

## every start (and coming back to the menu): online → check the account, say hello, upload the diary
func check_in() -> void:
	if busy:
		return
	busy = true
	if not await ensure_phone():
		busy = false; return
	if st.get("ok", false):
		var p := await _fs_get("players/" + st.uid)
		if p.code == 200:
			_apply_player(p.doc)
			if unlocked():
				await _req(HTTPClient.METHOD_PATCH, _url_fs("players/" + st.uid) + "?updateMask.fieldPaths=seen&updateMask.fieldPaths=build",
					{"fields": fields({"seen": int(Time.get_unix_time_from_system()), "build": build})})
		elif p.code in [403, 404]:   # the owner deleted the account: back to the Phone ID screen (same ID, registered again)
			for k in ["ok", "off", "name", "pid_ok"]:
				st.erase(k)
			_save(); status_changed.emit(status())
			await ensure_phone()
	busy = false
	await sync()

# ---------------------------------------------------------------- M9: the licence application
## send the application (players/{uid}.licence = {state "applied", name, at, sum}). Returns "" or an error for the player.
func apply_licence(name: String, sum: Dictionary) -> String:
	if not unlocked():
		return "Your account is not active."
	if not await _auth():
		return "No connection. Connect to the internet and try again." if not online else "The server did not answer (%s). Try again." % last_error
	var lic := {"state": "applied", "name": name.strip_edges().left(40), "at": int(Time.get_unix_time_from_system()), "sum": sum}
	var prev = st.get("licence", {})
	if prev is Dictionary and prev.has("dec_at"):
		lic.dec_at = int(prev.dec_at)   # the rules keep the last decision's time (the game knows which answer is new)
	var r := await _req(HTTPClient.METHOD_PATCH, _url_fs("players/" + st.uid) + "?updateMask.fieldPaths=licence", {"fields": fields({"licence": lic})})
	if r.code == 200:
		st.licence = lic; _save()
		return ""
	if r.code == 0:
		return "No connection. Connect to the internet and try again."
	return "The server refused the application (%d). Ask Mamu." % r.code

# ---------------------------------------------------------------- learner record (diary → server)
## one finished drive into the diary (kept until the server has it)
func add_drive(rec: Dictionary) -> void:
	if not rec.has("id"):
		rec.id = "d%d%s" % [int(Time.get_unix_time_from_system()), str(randi() % 100000).pad_zeros(5)]
	journal.append(rec)
	while journal.size() > 500:   # a phone offline for months: keep the newest
		journal.pop_front()
	_save_journal()

var syncing := false
func sync() -> int:
	if syncing or journal.is_empty() or not unlocked():
		return 0
	syncing = true
	var sent := 0
	if await _auth():
		while not journal.is_empty():
			var rec: Dictionary = journal[0].duplicate()
			var id: String = rec.id; rec.erase("id")
			var code := await _create("players/%s/drives" % st.uid, id, rec)
			if code == 200 or code == 409:   # 409 = it got there before (answer lost): counts once
				journal.pop_front(); _save_journal(); sent += 1
			elif code == 403:   # refused by the rules: switched off (keep it, stop) or a broken record (drop it)
				var p := await _fs_get("players/" + st.uid)
				if p.code == 200 and bool(p.doc.get("active", false)):
					push_warning("drive record refused by the server, dropped: " + JSON.stringify(rec))
					journal.pop_front(); _save_journal()
					continue
				last_error = "drive refused"; break
			else:
				break
	syncing = false
	return sent

func _access_test_emit() -> void:   # tests: show a status change on the access screen
	status_changed.emit(status())
