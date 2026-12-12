extends Node3D
## The sandbox: two block fencers on a marked strip, a side camera, and a readout.

const START_CENTRE := 1.6
const STYLE_ID := "liechtenauer_longsword"
const CHARACTER_ID := "renaissance_man"

var tuning: Tuning
var style: Dictionary
var weapon: Dictionary
var character: Dictionary
var p1: Fencer
var p2: Fencer
var src1: InputSource
var src2: InputSource
var pad1: GamepadSource
var pad2: GamepadSource
var last1 := Intent.new()
var last2 := Intent.new()
var input_label: Label
var editor: GuardEditor
var editor_label: Label
var judge: Judge
var camera: Camera3D
var hud: Label
var log_label: Label
var _events: Array[String] = []

func _ready() -> void:
	tuning = Content.tuning()
	style = Content.style(STYLE_ID)
	weapon = Content.weapon(style.get("weapon", "longsword"))
	character = Content.character(CHARACTER_ID)
	_build_world()
	p1 = _make_fencer("P1", Color(0.78, 0.22, 0.2))
	p2 = _make_fencer("P2", Color(0.2, 0.36, 0.8))
	pad1 = GamepadSource.new(-1)
	pad2 = GamepadSource.new(-1)
	src1 = CombinedSource.new([pad1, KeyboardSource.new()] as Array[InputSource])
	src2 = pad2
	_assign_controllers()
	Input.joy_connection_changed.connect(func(_d, _c): _assign_controllers())
	judge = Judge.new(tuning)
	judge.event.connect(_on_event)
	_build_hud()
	editor = GuardEditor.new(p1, style, "res://data/styles/%s.json" % STYLE_ID)
	reset_bout()

## The first connected controller is player 1, the second is player 2,
## whatever device numbers the system gives them.
func _assign_controllers() -> void:
	var pads := Input.get_connected_joypads()
	pad1.device = pads[0] if pads.size() > 0 else -1
	pad2.device = pads[1] if pads.size() > 1 else -1

func _make_fencer(n: String, c: Color) -> Fencer:
	var f := Fencer.new()
	f.name = n
	f.setup(n, tuning, style, weapon, c, character)
	add_child(f)
	f.build_visuals()
	return f

func reset_bout() -> void:
	p1.place(-START_CENTRE, 1)
	p2.place(START_CENTRE, -1)
	judge.reset()
	_on_event("En garde")

func _physics_process(delta: float) -> void:
	if editor.toggle_pressed(pad1.device):
		if editor.active:
			editor.close()
		else:
			editor.open()
	if editor.active:
		editor.update(delta)
		return
	var i1 := src1.poll(delta)
	var i2 := src2.poll(delta)
	last1 = i1
	last2 = i2
	if i1.reset_pressed or i2.reset_pressed:
		reset_bout()
	p1.tick(i1, delta, p2)
	p2.tick(i2, delta, p1)
	judge.update(p1, p2, delta)

func _process(delta: float) -> void:
	p1.update_visuals(delta)
	p2.update_visuals(delta)
	if editor.active:
		camera.global_transform = camera.global_transform.interpolate_with(editor.camera_transform(), clampf(delta * 6.0, 0.0, 1.0))
	else:
		_update_camera(delta)
	_update_hud()

# --- World ----------------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.62, 0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	e.ambient_light_energy = 0.6
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	# Floor with a mark every half metre so distance is easy to read.
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 8)
	floor_mesh.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.38, 0.32)
	floor_mesh.material_override = fm
	add_child(floor_mesh)
	var mark_mat := StandardMaterial3D.new()
	mark_mat.albedo_color = Color(0.85, 0.82, 0.7)
	for n in range(-20, 21):
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		var major := n % 2 == 0
		b.size = Vector3(0.02, 0.002, 1.2 if major else 0.6)
		m.mesh = b
		m.material_override = mark_mat
		m.position = Vector3(n * 0.5, 0.001, 0)
		add_child(m)
	camera = Camera3D.new()
	camera.fov = 45
	add_child(camera)

func _update_camera(delta: float) -> void:
	var a := p1.footwork.centre_x()
	var b := p2.footwork.centre_x()
	var mid := (a + b) * 0.5
	var gap := absf(b - a)
	var dist := maxf(4.2, gap * 1.15 + 2.6)
	var target := Vector3(mid, 1.35, dist)
	var t := Transform3D(Basis.looking_at(Vector3(0, 1.1 - 1.35, -dist), Vector3.UP), target)
	camera.global_transform = t if camera.position == Vector3.ZERO else camera.global_transform.interpolate_with(t, clampf(delta * 4.0, 0.0, 1.0))

# --- HUD ------------------------------------------------------------------------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(16, 12)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)
	log_label = Label.new()
	log_label.position = Vector2(16, 640)
	log_label.add_theme_font_size_override("font_size", 20)
	log_label.add_theme_color_override("font_outline_color", Color.BLACK)
	log_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(log_label)
	input_label = Label.new()
	input_label.anchor_left = 1.0
	input_label.anchor_right = 1.0
	input_label.offset_left = -560
	input_label.offset_top = 12
	input_label.offset_right = -16
	input_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	input_label.add_theme_font_size_override("font_size", 16)
	input_label.add_theme_color_override("font_outline_color", Color.BLACK)
	input_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(input_label)
	editor_label = Label.new()
	editor_label.position = Vector2(16, 12)
	editor_label.add_theme_font_size_override("font_size", 17)
	editor_label.add_theme_color_override("font_outline_color", Color.BLACK)
	editor_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(editor_label)

func _fencer_line(f: Fencer) -> String:
	var lead := "left" if f.footwork.lead_left else "right"
	var act: String = SwordArm.ACTION_NAMES[f.sword.action]
	if act != "":
		act = "  |  %s from %s" % [act, f.sword.attack_from.to_lower()]
	return "%s: %s  |  %s leg forward  |  %s%s" % [
		f.player_name, f.sword.guard_name(), lead, f.footwork.step_name(), act]

## Roughly how far the point reaches forward from the body centre at full extension.
func reach() -> float:
	return 0.62 + float(weapon.get("grip_to_tip", 1.08)) * 0.92

## What it takes for f to reach the other's body: standing, a step, a passing step, or more.
func reach_needed(f: Fencer, other: Fencer) -> String:
	var body_front := absf(other.footwork.centre_x() - f.footwork.centre_x()) - 0.14
	var r := reach()
	if body_front <= r:
		return "can hit the body without stepping"
	if body_front <= r + tuning.step_length:
		return "needs one step to hit the body"
	if body_front <= r + tuning.pass_length + tuning.stance_length * 0.5:
		return "needs a passing step to hit the body"
	return "out of distance"

func _update_hud() -> void:
	var gap := absf(p2.footwork.front_x() - p1.footwork.front_x())
	hud.text = "%s\n%s\n\nFront foot to front foot: %.2f m\nP1 %s\nP2 %s" % [
		_fencer_line(p1), _fencer_line(p2), gap, reach_needed(p1, p2), reach_needed(p2, p1)]
	log_label.text = "\n".join(_events)
	input_label.text = _input_text()
	editor_label.visible = editor.active
	hud.visible = not editor.active
	log_label.visible = not editor.active
	if editor.active:
		editor_label.text = editor.text()
	else:
		editor_label.text = ""

## Shows which controllers Godot can see and what each player is pressing.
func _input_text() -> String:
	var lines: Array[String] = []
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		lines.append("No controller detected. Keyboard works for P1.")
	for d in pads:
		var who := "P1" if d == pad1.device else ("P2" if d == pad2.device else "unused")
		lines.append("Controller %d (%s): %s" % [d, who, Input.get_joy_name(d)])
	lines.append("")
	lines.append(_intent_text("P1", last1, pad1.device))
	lines.append(_intent_text("P2", last2, pad2.device))
	return "\n".join(lines)

func _intent_text(who: String, i: Intent, device: int) -> String:
	var trig := Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT) if device >= 0 else 0.0
	return "%s  move %+.2f  guard (%+.2f, %+.2f)  trigger %.2f" % [who, i.move_x, i.guard.x, i.guard.y, trig]

func _on_event(text: String) -> void:
	_events.append(text)
	while _events.size() > 5:
		_events.pop_front()
	print(text)
