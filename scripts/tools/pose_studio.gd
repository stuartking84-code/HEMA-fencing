extends Node3D
## Pose Studio: a separate tool for posing the fencer with the mouse and making animations.
## Open tools/pose_studio.tscn in Godot and press F6 (Run Current Scene).
## Poses are saved into the style file, so the game uses them straight away.

const STYLE_ID := "liechtenauer_longsword"
const CHARACTER_ID := "renaissance_man"
const PICK_PIXELS := 28.0
const HIGHLIGHT := Color(0.3, 0.95, 1.0, 0.5)

## Parts you can grab: [id, from joint, to joint, what it does, how to use it].
const PARTS := [
	["blade", "cross", "tip", "aim", "Blade: drag to aim the point.  Q / E (or the slider) rolls the edge."],
	["grip", "pommel", "cross", "hands", "Sword grip: drag to move both hands."],
	["right_hand", "right_hand", "right_hand", "hands", "Right hand: drag to move both hands with the sword."],
	["left_hand", "left_hand", "left_hand", "hands", "Left hand: drag to move both hands with the sword."],
	["right_forearm", "right_elbow", "right_hand", "elbow_right", "Right arm: drag to swing the elbow."],
	["right_upper_arm", "right_shoulder", "right_elbow", "elbow_right", "Right arm: drag to swing the elbow."],
	["left_forearm", "left_elbow", "left_hand", "elbow_left", "Left arm: drag to swing the elbow."],
	["left_upper_arm", "left_shoulder", "left_elbow", "elbow_left", "Left arm: drag to swing the elbow."],
	["head", "neck", "head", "head", "Head: drag to tilt.  Shift + drag left/right to turn it."],
	["torso", "pelvis", "neck", "torso", "Torso: drag to lean.  Shift + drag left/right to twist."],
	["hips", "left_hip", "right_hip", "hips", "Hips: drag to raise, lower or shift the hips."],
	["right_thigh", "right_hip", "right_knee", "knee_right", "Right leg: drag to point the knee."],
	["right_shin", "right_knee", "right_ankle", "knee_right", "Right leg: drag to point the knee."],
	["left_thigh", "left_hip", "left_knee", "knee_left", "Left leg: drag to point the knee."],
	["left_shin", "left_knee", "left_ankle", "knee_left", "Left leg: drag to point the knee."],
	["right_foot", "right_ankle", "right_toe", "foot_right", "Right foot: drag to slide it on the floor.  Shift + drag to lift it."],
	["left_foot", "left_ankle", "left_toe", "foot_left", "Left foot: drag to slide it on the floor.  Shift + drag to lift it."],
]

const HELP := """HOW TO USE IT
1. Pick a pose on the left.
2. Point at any part of the fencer. It lights up, and the bar at the bottom says what dragging it does.
3. Left-drag it. Shift + drag twists the torso or head, or lifts a foot. Q / E rolls the blade.

Camera: right-drag to orbit (or Alt + left-drag), middle-drag to pan, wheel to zoom, or the view buttons.

Animations: press New, pick a pose on the left, set the time, press Add key. Repeat. Click a key to edit it. Play blends between keys.

Ctrl+Z undo   Ctrl+S save   Space play   H hide help"""

var tuning: Tuning
var library: PoseLibrary
var fencer: Fencer
var camera: Camera3D
var highlight: MeshInstance3D

## The pose being edited (a dictionary in the library), and where it lives.
var current: Dictionary = {}
var current_ref: Dictionary = {}
var dirty := false
var undo_stack: Array = []

var yaw := 0.7
var pitch := -0.12
var dist := 3.6
var target := Vector3(0.3, 0.95, 0.0)

var hover := -1
var drag := -1
var _drag_plane: Plane
var _drag_start_point := Vector3.ZERO
var _drag_start_pose: Dictionary
var _drag_start_joints: Dictionary
var _drag_start_mouse := Vector2.ZERO
var _orbiting := false
var _panning := false

# Animation
var anim_id := ""
var anim_time := 0.0
var playing := false

# UI
var pose_list: ItemList
var pose_refs: Array = []
var name_edit: LineEdit
var roll_slider: HSlider
var roll_label: Label
var anim_pick: OptionButton
var anim_name: LineEdit
var anim_loop: CheckBox
var key_list: ItemList
var key_time: SpinBox
var time_slider: HSlider
var time_label: Label
var play_button: Button
var status: Label
var title: Label
var help_label: Label
var _ui_lock := false
var _message := ""
var _message_time := 0.0

func _ready() -> void:
	tuning = Content.tuning()
	var style := Content.style(STYLE_ID)
	library = PoseLibrary.new(style, "res://data/styles/%s.json" % STYLE_ID)
	var weapon := Content.weapon(style.get("weapon", "longsword"))
	var character := Content.character(CHARACTER_ID)
	library.shoulder = _vec(character.get("shoulder_centre", [0, 1.27, 0]))
	_build_world()
	fencer = Fencer.new()
	fencer.name = "Fencer"
	fencer.setup("Studio", tuning, style, weapon, Color(0.78, 0.22, 0.2), character)
	add_child(fencer)
	fencer.place(0.0, 1)
	fencer.build_visuals()
	_build_ui()
	_refresh_pose_list()
	_refresh_animations()
	select_pose({ "kind": "guard", "mode": style.get("default_mode", "point_forward"), "key": style.get("default_guard", "center") })
	_update_camera()

static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

# --- World ----------------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.32, 0.36, 0.42)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.65, 0.65, 0.7)
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.35
	add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	floor_mesh.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.38, 0.32)
	floor_mesh.material_override = fm
	add_child(floor_mesh)
	# A line towards the opponent, so "forward" is always clear.
	var line := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(4.0, 0.002, 0.02)
	line.mesh = lb
	line.position = Vector3(1.5, 0.001, 0.0)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.85, 0.82, 0.7)
	line.material_override = lm
	add_child(line)
	var arrow := Label3D.new()
	arrow.text = "towards the opponent  →"
	arrow.position = Vector3(1.4, 0.005, 0.35)
	arrow.rotation_degrees = Vector3(-90, 0, 0)
	arrow.font_size = 32
	arrow.pixel_size = 0.003
	arrow.modulate = Color(0.95, 0.92, 0.8)
	add_child(arrow)
	camera = Camera3D.new()
	camera.fov = 40
	add_child(camera)
	highlight = MeshInstance3D.new()
	highlight.mesh = CapsuleMesh.new()
	var hm := StandardMaterial3D.new()
	hm.albedo_color = HIGHLIGHT
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.no_depth_test = true
	highlight.material_override = hm
	highlight.visible = false
	add_child(highlight)

func _update_camera() -> void:
	var dir := Vector3(cos(pitch) * sin(yaw), -sin(pitch), cos(pitch) * cos(yaw))
	var eye := target + dir * dist
	camera.global_transform = Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)

func set_view(v: String) -> void:
	match v:
		"side": yaw = 0.0; pitch = -0.05
		"front": yaw = PI * 0.5; pitch = -0.05
		"back": yaw = -PI * 0.5; pitch = -0.1
		"top": yaw = 0.0; pitch = -1.45
		"three_quarter": yaw = 0.7; pitch = -0.12
	_update_camera()

# --- UI -------------------------------------------------------------------------

func _panel(rect: Rect2) -> VBoxContainer:
	var p := PanelContainer.new()
	p.position = rect.position
	p.size = rect.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.13, 0.88)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	$UI.add_child(p)
	return v

func _button(parent: Control, text: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b

func _heading(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	parent.add_child(l)

func _row(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	parent.add_child(h)
	return h

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	var vp := Vector2(1600, 900)
	# Left: poses.
	var left := _panel(Rect2(10, 10, 300, vp.y - 20))
	_heading(left, "POSES")
	pose_list = ItemList.new()
	pose_list.custom_minimum_size = Vector2(0, 430)
	pose_list.item_selected.connect(func(i): select_pose(pose_refs[i]))
	left.add_child(pose_list)
	var nl := Label.new()
	nl.text = "Name"
	left.add_child(nl)
	name_edit = LineEdit.new()
	name_edit.text_submitted.connect(func(_t): _rename_current())
	name_edit.focus_exited.connect(_rename_current)
	left.add_child(name_edit)
	var r1 := _row(left)
	_button(r1, "New", "A new pose, starting from the one shown", _on_new_pose)
	_button(r1, "Duplicate", "A copy of this pose", _on_duplicate)
	_button(r1, "Delete", "Delete this pose (your own poses only, not guards)", _on_delete)
	var r2 := _row(left)
	_button(r2, "Mirror", "Swap left and right in this pose", _on_mirror)
	_button(r2, "Copy to other side", "Write a mirror image of this guard over the guard on the other side", _on_copy_other_side)
	_button(left, "Reset body (keep sword)", "Put the elbows, torso, head, hips, knees and feet back to normal", _on_reset_body)
	roll_label = Label.new()
	left.add_child(roll_label)
	roll_slider = HSlider.new()
	roll_slider.min_value = -180
	roll_slider.max_value = 180
	roll_slider.step = 1
	roll_slider.value_changed.connect(_on_roll_slider)
	left.add_child(roll_slider)
	var r3 := _row(left)
	_button(r3, "Undo", "Ctrl + Z", undo)
	_button(r3, "Save all", "Ctrl + S: write every pose and animation to the style file", save)
	_button(r3, "Revert all", "Throw away everything not saved", _on_revert)
	# Right: animations.
	var right := _panel(Rect2(vp.x - 330, 10, 320, vp.y - 20))
	_heading(right, "ANIMATIONS")
	anim_pick = OptionButton.new()
	anim_pick.item_selected.connect(func(i): _select_animation(anim_pick.get_item_metadata(i)))
	right.add_child(anim_pick)
	var a1 := _row(right)
	_button(a1, "New", "A new, empty animation", _on_new_animation)
	_button(a1, "Delete", "Delete this animation", _on_delete_animation)
	anim_loop = CheckBox.new()
	anim_loop.text = "Loop"
	anim_loop.toggled.connect(_on_loop)
	a1.add_child(anim_loop)
	var al := Label.new()
	al.text = "Name"
	right.add_child(al)
	anim_name = LineEdit.new()
	anim_name.text_submitted.connect(func(_t): _rename_animation())
	anim_name.focus_exited.connect(_rename_animation)
	right.add_child(anim_name)
	time_label = Label.new()
	right.add_child(time_label)
	time_slider = HSlider.new()
	time_slider.min_value = 0.0
	time_slider.max_value = 2.0
	time_slider.step = 0.01
	time_slider.value_changed.connect(_on_time_slider)
	right.add_child(time_slider)
	var a2 := _row(right)
	play_button = _button(a2, "Play", "Space", toggle_play)
	_button(a2, "Add key", "Copy the pose being edited into the animation at this time", _on_add_key)
	_button(a2, "Delete key", "Remove the selected key", _on_delete_key)
	var kl := Label.new()
	kl.text = "Keys (click one to edit its pose)"
	right.add_child(kl)
	key_list = ItemList.new()
	key_list.custom_minimum_size = Vector2(0, 170)
	key_list.item_selected.connect(_on_key_selected)
	right.add_child(key_list)
	var a3 := _row(right)
	var ktl := Label.new()
	ktl.text = "Key time (s)"
	a3.add_child(ktl)
	key_time = SpinBox.new()
	key_time.min_value = 0.0
	key_time.max_value = 10.0
	key_time.step = 0.01
	key_time.value_changed.connect(_on_key_time)
	a3.add_child(key_time)
	# Help, under the animations.
	help_label = Label.new()
	help_label.text = HELP
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.add_theme_font_size_override("font_size", 12)
	help_label.add_theme_color_override("font_color", Color(0.82, 0.85, 0.9))
	right.add_child(help_label)
	# Top: what is being edited.
	title = Label.new()
	title.position = Vector2(330, 12)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	ui.add_child(title)
	# Bottom: views and status.
	var bottom := HBoxContainer.new()
	bottom.position = Vector2(330, vp.y - 80)
	ui.add_child(bottom)
	var vl := Label.new()
	vl.text = "View: "
	bottom.add_child(vl)
	for v in [["Side", "side"], ["Front", "front"], ["Behind", "back"], ["Top", "top"], ["3/4", "three_quarter"]]:
		_button(bottom, v[0], "", set_view.bind(v[1]))
	_button(bottom, "Help (H)", "", func(): help_label.visible = not help_label.visible)
	status = Label.new()
	status.position = Vector2(330, vp.y - 42)
	status.add_theme_font_size_override("font_size", 18)
	status.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	ui.add_child(status)

func _refresh_pose_list() -> void:
	pose_list.clear()
	pose_refs.clear()
	for e in library.entries():
		if e.has("header"):
			var i := pose_list.add_item(e["header"])
			pose_list.set_item_disabled(i, true)
			pose_list.set_item_selectable(i, false)
			pose_list.set_item_custom_fg_color(i, Color(1.0, 0.85, 0.4))
			pose_refs.append({})
		else:
			pose_list.add_item("    " + e["label"])
			pose_refs.append(e["ref"])
	_mark_selected_pose()

func _mark_selected_pose() -> void:
	pose_list.deselect_all()
	for i in pose_refs.size():
		if pose_refs[i] == current_ref:
			pose_list.select(i)
			pose_list.ensure_current_is_visible()

func _refresh_animations() -> void:
	_ui_lock = true
	anim_pick.clear()
	var ids := library.animation_ids()
	if ids.is_empty():
		anim_pick.add_item("(no animations yet: press New)")
		anim_pick.set_item_metadata(0, "")
		anim_id = ""
	else:
		if not anim_id in ids:
			anim_id = ids[0]
		for i in ids.size():
			anim_pick.add_item(str(library.animation(ids[i]).get("name", ids[i])))
			anim_pick.set_item_metadata(i, ids[i])
			if ids[i] == anim_id:
				anim_pick.select(i)
	anim_name.text = str(library.animation(anim_id).get("name", "")) if anim_id != "" else ""
	anim_loop.button_pressed = bool(library.animation(anim_id).get("loop", false)) if anim_id != "" else false
	_refresh_keys()
	_ui_lock = false

func _refresh_keys() -> void:
	var was := _ui_lock
	_ui_lock = true
	key_list.clear()
	if anim_id != "":
		var k := library.keys(anim_id)
		for i in k.size():
			key_list.add_item("Key %d   at %.2f s" % [i + 1, float(k[i]["t"])])
		if current_ref.get("kind", "") == "key" and current_ref["anim"] == anim_id and int(current_ref["index"]) < k.size():
			key_list.select(current_ref["index"])
			key_time.value = float(k[current_ref["index"]]["t"])
	time_slider.max_value = maxf(2.0, library.duration(anim_id) + 0.5) if anim_id != "" else 2.0
	_ui_lock = was

# --- Selecting and editing --------------------------------------------------------

func select_pose(ref: Dictionary) -> void:
	if not library.has(ref):
		return
	playing = false
	current_ref = ref
	current = library.get_pose(ref)
	_ui_lock = true
	name_edit.text = library.display_name(ref)
	name_edit.editable = ref["kind"] != "key"
	_ui_lock = false
	_mark_selected_pose()
	if ref["kind"] != "key":
		key_list.deselect_all()
	_show(current)

func _show(g: Dictionary) -> void:
	fencer.sword.show_pose(PoseLibrary.complete(g))
	_ui_lock = true
	roll_slider.value = float(g.get("roll", 0.0))
	roll_label.text = "Blade roll: %d°   (0 = cross flat)" % int(g.get("roll", 0.0))
	_ui_lock = false

func _changed() -> void:
	dirty = true
	_show(current)

func _push_undo() -> void:
	if current.is_empty():
		return
	undo_stack.append([current_ref.duplicate(), current.duplicate(true)])
	if undo_stack.size() > 100:
		undo_stack.pop_front()

func undo() -> void:
	if undo_stack.is_empty():
		say("Nothing to undo")
		return
	var u: Array = undo_stack.pop_back()
	if not library.has(u[0]):
		say("That pose no longer exists")
		return
	select_pose(u[0])
	PoseLibrary.restore(current, u[1])
	_changed()
	say("Undone")

func say(text: String) -> void:
	_message = text
	_message_time = 3.0

func _rename_current() -> void:
	if _ui_lock or current_ref.is_empty() or current_ref["kind"] == "key":
		return
	if name_edit.text.strip_edges() == "" or name_edit.text == str(current.get("name", "")):
		return
	library.rename(current_ref, name_edit.text)
	dirty = true
	_refresh_pose_list()

func _on_new_pose() -> void:
	var ref := library.new_pose(current if not current.is_empty() else {}, "New pose")
	_refresh_pose_list()
	select_pose(ref)
	dirty = true
	name_edit.grab_focus()
	name_edit.select_all()
	say("Made a new pose. Type a name for it.")

func _on_duplicate() -> void:
	if current.is_empty():
		return
	var ref := library.duplicate_pose(current_ref) if current_ref["kind"] != "key" else library.new_pose(current, "Pose from key")
	_refresh_pose_list()
	select_pose(ref)
	dirty = true
	say("Copied to \"%s\"" % library.display_name(ref))

func _on_delete() -> void:
	if not library.can_delete(current_ref):
		say("Guards cannot be deleted: the game uses them. Only your own poses can.")
		return
	var name := library.display_name(current_ref)
	library.delete(current_ref)
	dirty = true
	_refresh_pose_list()
	for r in pose_refs:
		if not r.is_empty():
			select_pose(r)
			break
	say("Deleted \"%s\" (Revert all brings it back until you save)" % name)

func _on_mirror() -> void:
	if current.is_empty():
		return
	_push_undo()
	PoseLibrary.mirror(current)
	_changed()
	say("Swapped left and right")

func _on_copy_other_side() -> void:
	var o := library.other_side(current_ref)
	if o.is_empty():
		say("Only left and right guards have another side to copy to")
		return
	undo_stack.append([o.duplicate(), library.get_pose(o).duplicate(true)])
	library.mirror_to_other_side(current_ref)
	dirty = true
	say("Wrote a mirror image to \"%s\"" % library.display_name(o))

func _on_reset_body() -> void:
	if current.is_empty():
		return
	_push_undo()
	PoseLibrary.reset_body(current)
	_changed()
	say("Body back to normal; the sword stayed where it was")

func _on_roll_slider(v: float) -> void:
	if _ui_lock or current.is_empty():
		return
	if not _rolling:
		_push_undo()
		_rolling = true
	current["roll"] = v
	_changed()

var _rolling := false

func save() -> void:
	_rename_current()
	if library.save():
		dirty = false
		say("Saved every pose and animation to %s" % library.path)
	else:
		say("Could not save to %s. Run the studio from the Godot editor." % library.path)

func _on_revert() -> void:
	library.reload()
	undo_stack.clear()
	dirty = false
	_refresh_pose_list()
	_refresh_animations()
	var ref := current_ref if library.has(current_ref) else { "kind": "guard", "mode": "point_forward", "key": "center" }
	select_pose(ref)
	say("Went back to the saved file")

# --- Animations -----------------------------------------------------------------

func _select_animation(id: String) -> void:
	if _ui_lock:
		return
	anim_id = id
	playing = false
	anim_time = 0.0
	_refresh_animations()
	if anim_id != "" and not library.keys(anim_id).is_empty():
		_on_time_slider(0.0)

func _on_new_animation() -> void:
	anim_id = library.new_animation("New animation")
	dirty = true
	_refresh_animations()
	anim_name.grab_focus()
	anim_name.select_all()
	say("Made a new animation. Pick a pose, set the time and press Add key.")

func _on_delete_animation() -> void:
	if anim_id == "":
		return
	library.delete_animation(anim_id)
	if current_ref.get("kind", "") == "key" and current_ref["anim"] == anim_id:
		select_pose({ "kind": "guard", "mode": "point_forward", "key": "center" })
	anim_id = ""
	dirty = true
	_refresh_animations()
	say("Deleted the animation (Revert all brings it back until you save)")

func _rename_animation() -> void:
	if _ui_lock or anim_id == "":
		return
	if anim_name.text.strip_edges() == "" or anim_name.text == str(library.animation(anim_id).get("name", "")):
		return
	library.rename_animation(anim_id, anim_name.text)
	dirty = true
	_refresh_animations()

func _on_loop(on: bool) -> void:
	if _ui_lock or anim_id == "":
		return
	library.animation(anim_id)["loop"] = on
	dirty = true

func _on_add_key() -> void:
	if anim_id == "":
		_on_new_animation()
	if current.is_empty():
		return
	var i := library.add_key(anim_id, anim_time, current)
	dirty = true
	select_pose({ "kind": "key", "anim": anim_id, "index": i })
	_refresh_keys()
	say("Key %d added at %.2f s. Move the time slider and add the next key." % [i + 1, anim_time])

func _on_delete_key() -> void:
	if current_ref.get("kind", "") != "key" or current_ref["anim"] != anim_id:
		say("Click a key in the list first")
		return
	library.delete_key(anim_id, current_ref["index"])
	dirty = true
	current_ref = {}
	current = {}
	_refresh_keys()
	_on_time_slider(anim_time)
	say("Key deleted")

func _on_key_selected(i: int) -> void:
	if _ui_lock:
		return
	var t := float(library.keys(anim_id)[i]["t"])
	anim_time = t
	_ui_lock = true
	time_slider.value = t
	key_time.value = t
	_ui_lock = false
	_update_time_label()
	select_pose({ "kind": "key", "anim": anim_id, "index": i })

func _on_key_time(v: float) -> void:
	if _ui_lock or current_ref.get("kind", "") != "key" or current_ref["anim"] != anim_id:
		return
	var i := library.set_key_time(anim_id, current_ref["index"], v)
	current_ref = { "kind": "key", "anim": anim_id, "index": i }
	anim_time = v
	dirty = true
	_refresh_keys()
	_ui_lock = true
	time_slider.value = v
	_ui_lock = false
	_update_time_label()

## Moving the time shows the animation at that time. On a key, that key becomes editable.
func _on_time_slider(v: float) -> void:
	if _ui_lock:
		return
	anim_time = v
	_update_time_label()
	if anim_id == "" or library.keys(anim_id).is_empty():
		return
	var k := library.key_at(anim_id, v)
	if k >= 0 and not playing:
		_on_key_selected(k)
		_refresh_keys()
		return
	if current_ref.get("kind", "") == "key":
		current_ref = {}
		current = {}
		key_list.deselect_all()
		name_edit.text = ""
	fencer.sword.show_pose(library.sample(anim_id, v))

func _update_time_label() -> void:
	var d := library.duration(anim_id) if anim_id != "" else 0.0
	time_label.text = "Time %.2f s   (animation lasts %.2f s)" % [anim_time, d]

func toggle_play() -> void:
	if anim_id == "" or library.keys(anim_id).size() < 2:
		say("An animation needs at least two keys to play")
		return
	playing = not playing
	if playing:
		if anim_time >= library.duration(anim_id):
			anim_time = 0.0
		current_ref = {}
		current = {}
		pose_list.deselect_all()
		key_list.deselect_all()

# --- Frame update -----------------------------------------------------------------

func _process(delta: float) -> void:
	if playing:
		anim_time += delta
		var d := library.duration(anim_id)
		if anim_time > d:
			if library.animation(anim_id).get("loop", false):
				anim_time = fmod(anim_time, maxf(d, 0.01))
			else:
				anim_time = d
				playing = false
		fencer.sword.show_pose(library.sample(anim_id, anim_time))
		_ui_lock = true
		time_slider.value = anim_time
		_ui_lock = false
		_update_time_label()
	play_button.text = "Stop" if playing else "Play"
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_rolling = false
	var roll_in := (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0)
	if roll_in != 0.0 and not current.is_empty() and not _text_has_focus():
		if not _rolling:
			_push_undo()
			_rolling = true
		current["roll"] = roundf(wrapf(float(current.get("roll", 0.0)) + roll_in * 120.0 * delta, -180.0, 180.0))
		_changed()
	elif roll_in == 0.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_rolling = false
	fencer.update_visuals(delta)
	_update_highlight()
	_message_time -= delta
	var what := ""
	if current_ref.is_empty():
		what = "Showing the animation at %.2f s (pick a key to edit)" % anim_time if anim_id != "" else "Nothing picked"
	else:
		what = "Editing: %s" % library.display_name(current_ref)
		if current_ref["kind"] == "guard":
			what += "   (a guard the game uses)"
	title.text = "POSE STUDIO   %s%s" % [what, "      * unsaved changes" if dirty else ""]
	if _message_time > 0.0:
		status.text = _message
	elif drag >= 0:
		status.text = PARTS[drag][4]
	elif hover >= 0:
		status.text = PARTS[hover][4]
	else:
		status.text = "Point at a part of the fencer to see what you can do with it."

func _text_has_focus() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is SpinBox

func _update_highlight() -> void:
	var i := drag if drag >= 0 else hover
	if i < 0 or current.is_empty() and drag < 0 and playing:
		highlight.visible = false
		return
	var j := fencer.joints()
	var gt := fencer.global_transform
	var a: Vector3 = gt * (j[PARTS[i][1]] as Vector3)
	var b: Vector3 = gt * (j[PARTS[i][2]] as Vector3)
	var cap := highlight.mesh as CapsuleMesh
	var r := 0.07 if PARTS[i][0] in ["torso", "hips", "head"] else 0.045
	if PARTS[i][0] == "head":
		r = 0.11
	cap.radius = r
	cap.height = a.distance_to(b) + r * 2.0
	var y := (b - a).normalized() if a.distance_to(b) > 0.001 else Vector3.UP
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	highlight.global_transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	highlight.visible = true

# --- Mouse ----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.ctrl_pressed and k.physical_keycode == KEY_Z:
			undo()
		elif k.ctrl_pressed and k.physical_keycode == KEY_S:
			save()
		elif k.physical_keycode == KEY_SPACE:
			toggle_play()
		elif k.physical_keycode == KEY_H:
			help_label.visible = not help_label.visible
		elif k.physical_keycode == KEY_1:
			set_view("side")
		elif k.physical_keycode == KEY_3:
			set_view("front")
		elif k.physical_keycode == KEY_7:
			set_view("top")
		elif k.physical_keycode == KEY_5:
			set_view("three_quarter")
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			dist = maxf(0.8, dist * 0.9)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			dist = minf(10.0, dist * 1.1)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and mb.alt_pressed):
			_orbiting = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				get_viewport().gui_release_focus()
				hover = pick(mb.position)
				if hover >= 0:
					if current.is_empty():
						say("Pick a pose or a key first: the animation in between is worked out for you")
					else:
						begin_drag(hover, mb.position)
			else:
				drag = -1
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting:
			yaw -= mm.relative.x * 0.008
			pitch = clampf(pitch - mm.relative.y * 0.006, -1.5, 1.2)
			_update_camera()
		elif _panning:
			var basis := camera.global_transform.basis
			target += (-basis.x * mm.relative.x + basis.y * mm.relative.y) * dist * 0.0012
			_update_camera()
		elif drag >= 0:
			drag_to(mm.position, mm.shift_pressed)
		else:
			hover = pick(mm.position)

## Which part is under the mouse, or -1.
func pick(mouse: Vector2) -> int:
	var j := fencer.joints()
	var gt := fencer.global_transform
	var best := -1
	var best_d := PICK_PIXELS
	for i in PARTS.size():
		var a: Vector3 = gt * (j[PARTS[i][1]] as Vector3)
		var b: Vector3 = gt * (j[PARTS[i][2]] as Vector3)
		if camera.is_position_behind(a) or camera.is_position_behind(b):
			continue
		var sa := camera.unproject_position(a)
		var sb := camera.unproject_position(b)
		var d := Geometry2D.get_closest_point_to_segment(mouse, sa, sb).distance_to(mouse)
		# Thick parts are easier to hit; the hands and sword win a close call.
		if PARTS[i][0] == "head":
			d -= 14.0
		elif PARTS[i][0] in ["torso", "hips"]:
			d += 6.0
		if d < best_d:
			best_d = d
			best = i
	return best

func begin_drag(i: int, mouse: Vector2) -> void:
	_push_undo()
	drag = i
	_drag_start_pose = current.duplicate(true)
	_drag_start_joints = fencer.joints()
	_drag_start_mouse = mouse
	var a: Vector3 = _drag_start_joints[PARTS[i][1]]
	var b: Vector3 = _drag_start_joints[PARTS[i][2]]
	# Grab the point on the part nearest the mouse.
	var gt := fencer.global_transform
	var sa := camera.unproject_position(gt * a)
	var sb := camera.unproject_position(gt * b)
	var f := 0.0
	if sa.distance_to(sb) > 0.5:
		f = clampf((mouse - sa).dot(sb - sa) / (sb - sa).length_squared(), 0.0, 1.0)
	_drag_start_point = gt * a.lerp(b, f)
	_drag_plane = Plane(-camera.global_transform.basis.z, _drag_start_point)

func _ray_hit(mouse: Vector2, plane: Plane) -> Variant:
	var o := camera.project_ray_origin(mouse)
	var d := camera.project_ray_normal(mouse)
	return plane.intersects_ray(o, d)

## Moves the dragged part to follow the mouse.
func drag_to(mouse: Vector2, shift: bool) -> void:
	var what: String = PARTS[drag][3]
	var to_local := fencer.global_transform.affine_inverse()
	var hit: Variant = _ray_hit(mouse, _drag_plane)
	if hit == null:
		return
	var delta: Vector3 = to_local.basis * ((hit as Vector3) - _drag_start_point)
	var p: Vector3 = to_local * (hit as Vector3)
	var j := _drag_start_joints
	var g := current
	var s := _drag_start_pose
	var shoulder := library.shoulder
	match what:
		"hands":
			var h := shoulder + _vec(s["hands"]) + delta
			h = shoulder + (h - shoulder).limit_length(fencer.sword.reach)
			g["hands"] = _arr(h - shoulder)
		"aim":
			var hands: Vector3 = fencer.sword.hands
			var dir := (p - hands).normalized()
			if (p - hands).length() > 0.05:
				g["point"] = _arr(dir)
		"elbow_left", "elbow_right":
			var side := "left" if what == "elbow_left" else "right"
			var e: Vector3 = j[side + "_elbow"] + delta
			g[what] = _arr((e - (j[side + "_shoulder"] as Vector3)).normalized())
		"knee_left", "knee_right":
			var side := "left" if what == "knee_left" else "right"
			var kp: Vector3 = j[side + "_knee"] + delta
			g[what] = _arr((kp - (j[side + "_hip"] as Vector3)).normalized())
		"torso", "head":
			var start := _vec(s.get(what, [0, 0, 0]))
			if shift:
				var twist := start.y - (mouse.x - _drag_start_mouse.x) * 0.4
				g[what] = _arr(Vector3(start.x, clampf(twist, -90.0, 90.0), start.z))
			else:
				var pivot: Vector3
				var tip: Vector3
				var frame := Basis()
				if what == "torso":
					pivot = Vector3(0.0, fencer._num("spine_height", 0.92), 0.0) + Pose.body_from(s)["hips"]
					tip = j["neck"]
				else:
					pivot = j["neck"]
					tip = j["head"]
					frame = Fencer.turn(Pose.body_from(s)["torso"])
				var d: Vector3 = frame.inverse() * ((tip + delta) - pivot)
				var lean := -rad_to_deg(atan2(d.x, d.y))
				var bend := rad_to_deg(atan2(d.z, d.y))
				var lim := 60.0 if what == "torso" else 50.0
				g[what] = _arr(Vector3(clampf(bend, -lim, lim), start.y, clampf(lean, -lim, lim)))
		"hips":
			var hp := _vec(s.get("hips", [0, 0, 0])) + delta
			g["hips"] = _arr(Vector3(clampf(hp.x, -0.3, 0.3), clampf(hp.y, -0.35, 0.1), clampf(hp.z, -0.25, 0.25)))
		"foot_left", "foot_right":
			var start := _vec(s.get(what, [0, 0, 0]))
			var off: Vector3
			if shift:
				off = Vector3(start.x, clampf(start.y + delta.y, 0.0, 0.4), start.z)
			else:
				var ground: Variant = _ray_hit(mouse, Plane(Vector3.UP, _drag_start_point.y))
				var start_ground: Variant = _ray_hit(_drag_start_mouse, Plane(Vector3.UP, _drag_start_point.y))
				if ground == null or start_ground == null:
					return
				var m: Vector3 = to_local.basis * ((ground as Vector3) - (start_ground as Vector3))
				off = Vector3(start.x + m.x, start.y, start.z + m.z)
			g[what] = _arr(Vector3(clampf(off.x, -0.6, 0.6), off.y, clampf(off.z, -0.4, 0.4)))
	_changed()

static func _arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
