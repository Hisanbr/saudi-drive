extends Control
class_name Intro
## First Hour (owner: "the first logo pop-up is ugly — make it blend in, add a simple animation"):
## the app opens on the same deep green as the logo (boot splash = res://icon.png on that green, see project.godot), so
## the logo never sits on a grey box. This overlay takes over from the boot splash with the logo at the same size and
## place, then animates: a gentle rise in size, a gold shine sweeping across, the name fading in under it — and fades out
## to the menu once the game has loaded (at least MIN_SECS). A tap skips it.

const GREEN := Color(0.012, 0.165, 0.098)   # the logo's own background (icon.png corner = rgb 3, 42, 25)
const MIN_SECS := 2.2

var t := 0.0
var ready_to_go := false   # main says: loaded
var _out := false
var logo := TextureRect.new()
var name_lbl := Label.new()
var sub_lbl := Label.new()
var _mat: ShaderMaterial

static func shine_shader() -> String:
	return """shader_type canvas_item;
uniform float sweep = -1.0;   // position of the shine band across the logo (-1 .. 2)
uniform float lift = 0.0;     // 0..1 extra warmth
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = (UV.x + UV.y * 0.6) - sweep;
	float band = exp(-d * d * 180.0) * 0.55;
	// the shine only lights the light parts (gold ring, cream wheel), never the green ground
	float lum = dot(c.rgb, vec3(0.3, 0.55, 0.15));
	c.rgb += vec3(1.0, 0.86, 0.5) * band * smoothstep(0.18, 0.5, lum);
	c.rgb *= 1.0 + lift * 0.06;
	COLOR = c;
}
"""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = GREEN; bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	logo.texture = load("res://icon.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new(); var sh := Shader.new(); sh.code = shine_shader(); _mat.shader = sh
	logo.material = _mat
	add_child(logo)
	for l in [name_lbl, sub_lbl]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.modulate.a = 0.0; add_child(l)
	name_lbl.text = "MINHAJUR RUKHSAH  ·  منهاج الرخصة"
	name_lbl.add_theme_color_override("font_color", Color(0.93, 0.8, 0.45))
	sub_lbl.text = "The licence is the beginning, the road is a story."
	sub_lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.84, 0.85))
	resized.connect(_layout)
	_layout()

## the logo where the boot splash had it: its native 512 px of the real screen, centred
func _base_side() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	var vp := size if size.y > 10 else Vector2(1280, 600)
	return 512.0 * (vp.y / maxf(win.y, 1.0)) if win.y > 10 else vp.y * 0.47

func _layout() -> void:
	var vp := size if size.y > 10 else Vector2(1280, 600)
	var side := _base_side() * (1.0 + 0.05 * _ease(clampf(t / 1.6, 0.0, 1.0)))
	var rise := 0.11 * vp.y * _ease(clampf((t - 0.5) / 0.9, 0.0, 1.0))   # the logo moves up a little to make room
	logo.size = Vector2(side, side)
	logo.position = Vector2((vp.x - side) * 0.5, (vp.y - side) * 0.5 - rise)
	var fs := int(maxf(vp.y * 0.045, 14.0))
	name_lbl.add_theme_font_size_override("font_size", fs)
	sub_lbl.add_theme_font_size_override("font_size", int(fs * 0.62))
	name_lbl.size = Vector2(vp.x, fs * 1.6); sub_lbl.size = Vector2(vp.x, fs * 1.2)
	name_lbl.position = Vector2(0, logo.position.y + side + fs * 0.3)
	sub_lbl.position = Vector2(0, name_lbl.position.y + fs * 1.45)

static func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)

func _process(dt: float) -> void:
	t += dt
	_mat.set_shader_parameter("sweep", lerpf(-0.8, 2.2, clampf((t - 0.35) / 1.3, 0.0, 1.0)))
	_mat.set_shader_parameter("lift", _ease(clampf(t / 1.2, 0.0, 1.0)))
	name_lbl.modulate.a = clampf((t - 0.8) / 0.5, 0.0, 1.0)
	sub_lbl.modulate.a = clampf((t - 1.15) / 0.5, 0.0, 1.0)
	_layout()
	if ready_to_go and t >= MIN_SECS and not _out:
		leave()

func _gui_input(e: InputEvent) -> void:
	if (e is InputEventScreenTouch or e is InputEventMouseButton) and e.pressed and ready_to_go:
		leave()

func leave() -> void:
	if _out:
		return
	_out = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(queue_free)
