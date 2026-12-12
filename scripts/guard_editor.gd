class_name GuardEditor
extends RefCounted
## In-game guard editor. Move the hands, aim and roll the blade, then save to the style file.
## Back on the controller (or F1) opens and closes it.

const SAVE_NOTE := "Saving only works when the game is run from the Godot editor."
const HAND_SPEED := 0.35   # metres per second at full stick
const AIM_SPEED := 1.6     # radians per second at full stick
const ROLL_SPEED := 120.0  # degrees per second at full trigger
const VIEWS := ["Side", "Front", "Three-quarter", "Behind"]

var active := false
var fencer: Fencer
var style: Dictionary
var style_path: String
var device := -1
var mode := "point_forward"
var key := "center"
var view := 0
var message := ""
var _message_time := 0.0
var _prev := {}

func _init(p_fencer: Fencer, p_style: Dictionary, p_style_path: String) -> void:
	fencer = p_fencer
	style = p_style
	style_path = p_style_path

func open() -> void:
	active = true
	mode = fencer.sword.mode
	key = fencer.sword.guard_key
	_show()

func close() -> void:
	active = false
	fencer.sword.snap_to_guard()

func keys() -> Array:
	return (style["guards"][mode] as Dictionary).keys()

func guard() -> Dictionary:
	return style["guards"][mode][key]

# --- Input helpers --------------------------------------------------------------

func _btn(button: JoyButton, k: Key) -> bool:
	var down := Input.is_physical_key_pressed(k) or (device >= 0 and Input.is_joy_button_pressed(device, button))
	var id := "%d_%d" % [button, k]
	var was: bool = _prev.get(id, false)
	_prev[id] = down
	return down and not was

func _held(button: JoyButton, k: Key) -> bool:
	return Input.is_physical_key_pressed(k) or (device >= 0 and Input.is_joy_button_pressed(device, button))

func _axis(axis: JoyAxis) -> float:
	if device < 0:
		return 0.0
	var v := Input.get_joy_axis(device, axis)
	return 0.0 if absf(v) < 0.15 else v

func _keys(neg: Key, pos: Key) -> float:
	return (1.0 if Input.is_physical_key_pressed(pos) else 0.0) - (1.0 if Input.is_physical_key_pressed(neg) else 0.0)

## Returns true when the editor should toggle (Back button or F1).
func toggle_pressed(p_device: int) -> bool:
	device = p_device
	return _btn(JOY_BUTTON_BACK, KEY_F1)

# --- Editing --------------------------------------------------------------------

func update(delta: float) -> void:
	var g := guard()
	# Pick the guard.
	if _btn(JOY_BUTTON_DPAD_RIGHT, KEY_BRACKETRIGHT):
		_step_guard(1)
	if _btn(JOY_BUTTON_DPAD_LEFT, KEY_BRACKETLEFT):
		_step_guard(-1)
	if _btn(JOY_BUTTON_RIGHT_STICK, KEY_TAB):
		mode = "point_back" if mode == "point_forward" else "point_forward"
		if not style["guards"][mode].has(key):
			key = keys()[0]
		_say("Now editing %s guards" % mode.replace("_", " "))
	g = guard()
	# Hands: left stick moves forward/back and up/down; hold LB to move left/right instead.
	var lx := _axis(JOY_AXIS_LEFT_X) + _keys(KEY_A, KEY_D)
	var ly := -_axis(JOY_AXIS_LEFT_Y) + _keys(KEY_S, KEY_W)
	var lz := _keys(KEY_Z, KEY_C)
	var side_mode := _held(JOY_BUTTON_LEFT_SHOULDER, KEY_SHIFT)
	var h: Array = g["hands"]
	var rel := Vector3(h[0], h[1], h[2])
	if side_mode:
		rel.z += lx * HAND_SPEED * delta
	else:
		rel.x += lx * HAND_SPEED * delta
	rel.y += ly * HAND_SPEED * delta
	rel.z += lz * HAND_SPEED * delta
	rel = rel.limit_length(fencer.sword.reach)
	g["hands"] = [_r(rel.x), _r(rel.y), _r(rel.z)]
	# Aim: right stick turns the point left/right and up/down.
	var ax := _axis(JOY_AXIS_RIGHT_X) + _keys(KEY_LEFT, KEY_RIGHT)
	var ay := -_axis(JOY_AXIS_RIGHT_Y) + _keys(KEY_DOWN, KEY_UP)
	var pa: Array = g["point"]
	var p := Vector3(pa[0], pa[1], pa[2]).normalized()
	if absf(ax) > 0.0:
		p = p.rotated(Vector3.UP, -ax * AIM_SPEED * delta)
	if absf(ay) > 0.0:
		var axis := p.cross(Vector3.UP)
		if axis.length() < 0.01:
			axis = Vector3(0, 0, 1)
		p = p.rotated(axis.normalized(), ay * AIM_SPEED * delta)
	g["point"] = [_r(p.x), _r(p.y), _r(p.z)]
	# Roll: triggers turn the blade about its length.
	var roll_in := _axis(JOY_AXIS_TRIGGER_RIGHT) - _axis(JOY_AXIS_TRIGGER_LEFT) + _keys(KEY_Q, KEY_E)
	if absf(roll_in) > 0.0:
		g["roll"] = roundf(wrapf(float(g.get("roll", 0.0)) + roll_in * ROLL_SPEED * delta, -180.0, 180.0))
	# Other actions.
	if _btn(JOY_BUTTON_DPAD_UP, KEY_X):
		g["crossed"] = not bool(g.get("crossed", false))
		_say("Arms crossed" if g["crossed"] else "Arms not crossed")
	if _btn(JOY_BUTTON_Y, KEY_M):
		_mirror()
	if _btn(JOY_BUTTON_A, KEY_ENTER):
		_save()
	if _btn(JOY_BUTTON_B, KEY_BACKSPACE):
		_revert()
	if _btn(JOY_BUTTON_X, KEY_V):
		view = (view + 1) % VIEWS.size()
	_show()
	_message_time -= delta
	if _message_time <= 0.0:
		message = ""

func _r(v: float) -> float:
	return snappedf(v, 0.005)

func _show() -> void:
	fencer.sword.mode = mode
	fencer.sword.guard_key = key
	fencer.sword.snap_to_guard()

func _step_guard(dir: int) -> void:
	var list := keys()
	var i := (list.find(key) + dir + list.size()) % list.size()
	key = list[i]

func _say(text: String) -> void:
	message = text
	_message_time = 2.5

func _mirror() -> void:
	var other := key
	if "right" in key:
		other = key.replace("right", "left")
	elif "left" in key:
		other = key.replace("left", "right")
	if other == key:
		_say("This guard has no other side to mirror to")
		return
	var g := guard()
	var o: Dictionary = style["guards"][mode][other]
	var h: Array = g["hands"]
	var p: Array = g["point"]
	o["hands"] = [h[0], h[1], -float(h[2])]
	o["point"] = [p[0], p[1], -float(p[2])]
	o["roll"] = -float(g.get("roll", 0.0))
	_say("Copied a mirror image to %s" % o["name"])

func _save() -> void:
	var f := FileAccess.open(style_path, FileAccess.WRITE)
	if f == null:
		_say("Could not save. " + SAVE_NOTE)
		return
	f.store_string(JSON.stringify(style, "  ", false) + "\n")
	f.close()
	_say("Saved all guards to %s" % style_path)

func _revert() -> void:
	var saved := Content.load_json(style_path)
	if saved.is_empty():
		return
	style["guards"][mode][key] = saved["guards"][mode][key]
	_say("Undid unsaved changes to %s" % guard()["name"])

# --- Camera and text ------------------------------------------------------------

## Where the camera should sit to look at the fencer, in world space.
func camera_transform() -> Transform3D:
	var gt := fencer.global_transform
	var offsets := [Vector3(0.3, 0.0, 3.6), Vector3(3.4, 0.1, 0.0), Vector3(2.5, 0.2, 2.5), Vector3(-3.0, 0.3, 0.5)]
	var local: Vector3 = offsets[view]
	local.y += 1.05
	var eye := gt * local
	var target := gt * Vector3(0.3, 0.95, 0.0)
	return Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)

func text() -> String:
	var g := guard()
	var h: Array = g["hands"]
	var p: Array = g["point"]
	var lines := PackedStringArray([
		"GUARD EDITOR  (%s guards, view: %s)" % [mode.replace("_", " "), VIEWS[view]],
		"%s   (%s)" % [g["name"], key],
		"Hands  forward %.2f  up %.2f  right %.2f   (metres from between the shoulders)" % [h[0], h[1], h[2]],
		"Point  %.2f, %.2f, %.2f    Roll %d°    Arms crossed: %s" % [p[0], p[1], p[2], int(g.get("roll", 0)), "yes" if g.get("crossed", false) else "no"],
		"",
		"Left stick: hands forward/back and up/down   LB + left stick: hands left/right",
		"Right stick: aim the point   Triggers: roll the blade   D-pad up: arms crossed",
		"D-pad left/right: change guard   Right stick click: point forward/back   X: camera",
		"Y: mirror to the other side   A: save   B: undo unsaved changes   Back: leave editor",
	])
	if message != "":
		lines.append("")
		lines.append(">> " + message)
	return "\n".join(lines)
