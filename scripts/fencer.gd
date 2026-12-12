class_name Fencer
extends Node3D
## A block fencer in the Virtua Fighter 1 spirit: boxes for body parts, the real sword model.
## Footwork and SwordArm hold the logic; this node turns them into a body and hit boxes.

const PARTS := ["head", "torso", "hips", "left_upper_arm", "right_upper_arm", "left_leg", "right_leg"]
const TARGET_NAMES := {
	"head": "head", "torso": "body", "hips": "hips",
	"left_upper_arm": "left arm", "right_upper_arm": "right arm",
	"left_leg": "left leg", "right_leg": "right leg",
}

var player_name := "P1"
var tuning: Tuning
var style: Dictionary
var weapon: Dictionary
var character: Dictionary
var colour := Color(0.75, 0.2, 0.2)

var footwork: Footwork
var sword: SwordArm

var _meshes := {}
var _flash := {}
var _sword_pivot: Node3D
var _visuals_built := false
var _ik: LimbIK

func setup(p_name: String, p_tuning: Tuning, p_style: Dictionary, p_weapon: Dictionary, p_colour: Color, p_character: Dictionary = {}) -> void:
	player_name = p_name
	tuning = p_tuning
	style = p_style
	weapon = p_weapon
	character = p_character
	colour = p_colour
	footwork = Footwork.new(tuning)
	sword = SwordArm.new(tuning, style, character)

func place(centre_x: float, facing: int) -> void:
	footwork.place(centre_x, facing)
	sword = SwordArm.new(tuning, style, character)
	_sync_transform()

func build_visuals() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.85, 0.7, 0.55)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = colour.darkened(0.45)
	for part in PARTS + ["left_forearm", "right_forearm", "left_foot", "right_foot"]:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.name = part
		var m := mat
		if part == "head":
			m = skin
		elif part.ends_with("_foot") or part.ends_with("_leg"):
			m = dark
		mi.material_override = m.duplicate()
		add_child(mi)
		_meshes[part] = mi
	_sword_pivot = Node3D.new()
	_sword_pivot.name = "Sword"
	add_child(_sword_pivot)
	var scene: PackedScene = load(weapon["model"])
	if scene:
		var model := scene.instantiate() as Node3D
		var s: float = weapon["model_scale"]
		model.scale = Vector3.ONE * s
		model.position = Vector3(-float(weapon["model_grip_x"]) * s, -float(weapon["model_thickness_center_y"]) * s, 0.0)
		_sword_pivot.add_child(model)
	_build_model()
	_visuals_built = true
	update_visuals(0.0)

func _build_model() -> void:
	if not character.has("model"):
		return
	var scene: PackedScene = load(character["model"])
	if scene == null:
		return
	var model := scene.instantiate() as Node3D
	model.name = "Model"
	model.scale = Vector3.ONE * _num("model_scale", 1.0)
	# The model faces +Z; the fencer faces +X.
	model.rotation = Vector3(0.0, PI * 0.5, 0.0)
	model.position = Vector3(0.0, -_num("crouch", 0.0), 0.0)
	add_child(model)
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var sk: Skeleton3D = skels[0]
	_ik = LimbIK.new()
	sk.add_child(_ik)
	var b: Dictionary = character["bones"]
	for side in ["left", "right"]:
		_ik.add_chain(side + "_arm", b[side + "_upper_arm"], b[side + "_forearm"], b[side + "_hand"])
		_ik.add_chain(side + "_leg", b[side + "_thigh"], b[side + "_shin"], b[side + "_foot"])
		# Rest pose: palms down, so the thumbs point forwards (+Z in the model).
		_ik.add_hand(side + "_arm", Vector3(0.0, 0.0, 1.0))
	if b.has("hips"):
		_ik.set_body_bones(b["hips"], b.get("spine", ""), b.get("neck", ""))
	for part in _meshes:
		(_meshes[part] as Node3D).visible = tuning.show_hit_boxes

## One physics step. intent comes from any InputSource.
func tick(intent: Intent, delta: float, opponent: Fencer) -> void:
	var f := footwork.facing
	var max_front_fwd := opponent.footwork.front_x() * f - tuning.min_foot_gap
	footwork.update(intent.move_x * f, delta, max_front_fwd)
	sword.update(intent.guard, intent.toggle_point_pressed, intent.cut_pressed, intent.thrust_pressed, delta)
	var new_facing := 1 if opponent.footwork.centre_x() >= footwork.centre_x() else -1
	footwork.facing = new_facing
	_sync_transform()

func _sync_transform() -> void:
	position = Vector3(footwork.centre_x(), 0.0, 0.0)
	rotation = Vector3(0.0, 0.0 if footwork.facing > 0 else PI, 0.0)

## Converts a world X position on the line into this fencer's forward offset.
func _local_fwd(x: float) -> float:
	return (x - footwork.centre_x()) * footwork.facing

func flash(part: String) -> void:
	_flash[part] = 0.4

# --- Body layout, shared by the visuals and the hit boxes -------------------------

func _num(key: String, fallback: float) -> float:
	return float(character.get(key, fallback))

func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func _box(part: String, centre: Vector3, size: Vector3) -> Array:
	var hb: Dictionary = character.get("hit_boxes", {})
	if hb.has(part):
		return [Transform3D(Basis(), _vec(hb[part]["centre"])), _vec(hb[part]["size"])]
	return [Transform3D(Basis(), centre), size]

static func turn(deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))

func _hips_offset() -> Vector3:
	return sword.body["hips"]

## Where the upper body sits: hips shifted, then the torso turned about the bottom of the spine.
func torso_transform() -> Transform3D:
	var pivot := Vector3(0.0, _num("spine_height", 0.92), 0.0) + _hips_offset()
	var r := turn(sword.body["torso"])
	return Transform3D(Basis(), pivot) * Transform3D(r, Vector3.ZERO) * Transform3D(Basis(), -Vector3(0.0, _num("spine_height", 0.92), 0.0))

## The head turns on top of the torso, about the neck.
func head_transform() -> Transform3D:
	var neck := Vector3(0.0, _num("neck_height", 1.32), 0.0)
	return torso_transform() * Transform3D(Basis(), neck) * Transform3D(turn(sword.body["head"]), Vector3.ZERO) * Transform3D(Basis(), -neck)

func shoulder_point(side: float) -> Vector3:
	var c: Vector3 = sword.shoulder
	return torso_transform() * (c + Vector3(0.0, 0.0, side * _num("shoulder_half_width", 0.19)))

func hip_point(side: float) -> Vector3:
	return Vector3(0.0, _num("hip_height", 0.95), side * 0.09) + _hips_offset()

func ankle_point(is_left: bool) -> Vector3:
	var x := footwork.left_x if is_left else footwork.right_x
	var spread := _num("foot_spread", 0.12)
	var shift: Vector3 = sword.body["foot_left" if is_left else "foot_right"]
	return Vector3(_local_fwd(x), _num("ankle_height", 0.04) + footwork.foot_lift(is_left), -spread if is_left else spread) + shift

## Which way an elbow or knee points (a direction in the fencer's space).
func elbow_dir(side: float) -> Vector3:
	return sword.body["elbow_left" if side < 0.0 else "elbow_right"]

func knee_dir(side: float) -> Vector3:
	return sword.body["knee_left" if side < 0.0 else "knee_right"]

## Where each wrist goes: right hand nearer the cross, left hand nearer the pommel.
func hand_points() -> Array:
	return [sword.hands - sword.point * 0.05, sword.hands + sword.point * 0.05]

func _layout() -> Dictionary:
	var parts := {}
	var lf := ankle_point(true)
	var rf := ankle_point(false)
	var hip_l := hip_point(-1.0)
	var hip_r := hip_point(1.0)
	parts["left_leg"] = _limb(hip_l, lf, 0.14)
	parts["right_leg"] = _limb(hip_r, rf, 0.14)
	parts["left_foot"] = [Transform3D(Basis(), lf + Vector3(0.05, -lf.y + 0.04, 0)), Vector3(0.24, 0.08, 0.1)]
	parts["right_foot"] = [Transform3D(Basis(), rf + Vector3(0.05, -rf.y + 0.04, 0)), Vector3(0.24, 0.08, 0.1)]
	parts["hips"] = _box("hips", Vector3(0.0, 1.0, 0.0), Vector3(0.22, 0.18, 0.36))
	(parts["hips"] as Array)[0] = Transform3D(Basis(), _hips_offset()) * ((parts["hips"] as Array)[0] as Transform3D)
	parts["torso"] = _box("torso", Vector3(0.02, 1.33, 0.0), Vector3(0.24, 0.5, 0.4))
	(parts["torso"] as Array)[0] = torso_transform() * ((parts["torso"] as Array)[0] as Transform3D)
	parts["head"] = _box("head", Vector3(0.04, 1.72, 0.0), Vector3(0.2, 0.24, 0.2))
	(parts["head"] as Array)[0] = head_transform() * ((parts["head"] as Array)[0] as Transform3D)
	var hp := hand_points()
	var left_hand: Vector3 = hp[0]
	var right_hand: Vector3 = hp[1]
	var sh_l := shoulder_point(-1.0)
	var sh_r := shoulder_point(1.0)
	var el_l := _elbow(sh_l, left_hand, -1.0)
	var el_r := _elbow(sh_r, right_hand, 1.0)
	parts["left_upper_arm"] = _limb(sh_l, el_l, 0.1)
	parts["right_upper_arm"] = _limb(sh_r, el_r, 0.1)
	parts["left_forearm"] = _limb(el_l, left_hand, 0.09)
	parts["right_forearm"] = _limb(el_r, right_hand, 0.09)
	return parts

func _elbow(shoulder: Vector3, hand: Vector3, side: float) -> Vector3:
	var upper := _num("upper_arm_length", _num("arm_length", 0.6) * 0.5)
	var fore := _num("forearm_length", _num("arm_length", 0.6) * 0.5)
	return _joint(shoulder, hand, upper, fore, elbow_dir(side))

## Where the middle joint of a two-part limb sits, bending towards pole_dir.
static func _joint(a: Vector3, b: Vector3, l1: float, l2: float, pole_dir: Vector3) -> Vector3:
	var d := b - a
	var dist := clampf(d.length(), 0.01, l1 + l2 - 0.001)
	var x := (dist * dist + l1 * l1 - l2 * l2) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var dir := d.normalized()
	var bend := pole_dir - dir * dir.dot(pole_dir)
	bend = bend.normalized() if bend.length() > 0.001 else Vector3.DOWN
	return a + dir * x + bend * h

## The main points of the body and sword, in the fencer's own space. The Pose Studio uses
## these to know which part is under the mouse.
func joints() -> Dictionary:
	var j := {}
	var hp := hand_points()
	var thigh := _num("thigh_length", 0.42)
	var shin := _num("shin_length", 0.44)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var k := "left" if i == 0 else "right"
		var sh := shoulder_point(side)
		j[k + "_shoulder"] = sh
		j[k + "_hand"] = hp[i]
		j[k + "_elbow"] = _elbow(sh, hp[i], side)
		var hip := hip_point(side)
		var ank := ankle_point(i == 0)
		j[k + "_hip"] = hip
		j[k + "_knee"] = _joint(hip, ank, thigh, shin, knee_dir(side))
		j[k + "_ankle"] = ank
		j[k + "_toe"] = Vector3(ank.x + 0.17, 0.03, ank.z)
	var tx := torso_transform()
	j["pelvis"] = Vector3(0.0, _num("hip_height", 0.9), 0.0) + _hips_offset()
	j["chest"] = tx * Vector3(0.0, _num("spine_height", 0.92) + 0.3, 0.0)
	j["neck"] = tx * Vector3(0.0, _num("neck_height", 1.32), 0.0)
	j["head"] = head_transform() * Vector3(0.03, _num("neck_height", 1.32) + 0.22, 0.0)
	j["pommel"] = sword.hands - sword.point * 0.22
	j["cross"] = sword.hands + sword.point * 0.12
	j["tip"] = sword.hands + sword.point * float(weapon["grip_to_tip"])
	return j

func _limb(a: Vector3, b: Vector3, thick: float) -> Array:
	var mid := (a + b) * 0.5
	var axis := b - a
	var length := axis.length()
	var y := axis.normalized() if length > 0.0001 else Vector3.UP
	var x := Vector3.FORWARD.cross(y)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	return [Transform3D(Basis(x, y, z), mid), Vector3(thick, length, thick)]

## Hit boxes in world space: [{ name, transform, size }].
func hit_boxes() -> Array:
	var out := []
	var lay := _layout()
	var gt := _world_transform()
	for part in PARTS:
		var item: Array = lay[part]
		out.append({ "name": part, "transform": gt * (item[0] as Transform3D), "size": item[1] })
	# Forearms count as arm hits.
	for part in ["left_forearm", "right_forearm"]:
		var item: Array = lay[part]
		var arm := "left_upper_arm" if part.begins_with("left") else "right_upper_arm"
		out.append({ "name": arm, "transform": gt * (item[0] as Transform3D), "size": item[1] })
	return out

## The blade from the cross to the tip, in world space.
func blade_segment() -> Array:
	var gt := _world_transform()
	var cross := sword.hands + sword.point * 0.12
	var tip := sword.hands + sword.point * float(weapon["grip_to_tip"])
	return [gt * cross, gt * tip]

func _world_transform() -> Transform3D:
	# Computed from the logic, so hit tests work even without a scene tree.
	var b := Basis(Vector3.UP, 0.0 if footwork.facing > 0 else PI)
	return Transform3D(b, Vector3(footwork.centre_x(), 0.0, 0.0))

func update_visuals(delta: float) -> void:
	if not _visuals_built:
		return
	var lay := _layout()
	for part in lay:
		var mi: MeshInstance3D = _meshes[part]
		var item: Array = lay[part]
		var t: Transform3D = item[0]
		mi.transform = Transform3D(t.basis.orthonormalized(), t.origin)
		(mi.mesh as BoxMesh).size = item[1]
	for part in _flash.keys():
		_flash[part] -= delta
		var mi: MeshInstance3D = _meshes.get(part)
		if mi:
			var mat := mi.material_override as StandardMaterial3D
			mat.emission_enabled = _flash[part] > 0.0
			mat.emission = Color(1, 1, 0.3)
		if _flash[part] <= 0.0:
			_flash.erase(part)
	if _ik:
		_update_ik()
	# Sword: +X of the pivot runs along the blade, flats face up-ish.
	var x := sword.point.normalized()
	var hint := Vector3.UP if absf(x.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var y := (hint - x * x.dot(hint)).normalized()
	var z := x.cross(y)
	var b := Basis(x, y, z).rotated(x, deg_to_rad(sword.roll))
	_sword_pivot.transform = Transform3D(b, sword.hands)

func _update_ik() -> void:
	var gt := global_transform
	var hp := hand_points()
	var blade := (gt.basis * sword.point).normalized()
	var palm := _num("palm_length", 0.07)
	_ik.hips_offset = gt.basis * _hips_offset()
	_ik.torso_turn = gt.basis.orthonormalized() * turn(sword.body["torso"]) * gt.basis.orthonormalized().inverse()
	_ik.head_turn = gt.basis.orthonormalized() * turn(sword.body["head"]) * gt.basis.orthonormalized().inverse()
	# The torso as a capsule the elbows keep out of.
	var torso_r := _num("torso_radius", 0.13)
	var tx := torso_transform()
	_ik.avoid = [[gt * (tx * Vector3(0.0, _num("hip_height", 0.9) + 0.05, 0.0)), gt * (tx * (sword.shoulder + Vector3(0.0, -0.08, 0.0))), torso_r]]
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var key := "left" if i == 0 else "right"
		var sh := shoulder_point(side)
		var pole := sh + elbow_dir(side) * 0.5
		# Fingers wrap the grip from the side away from the shoulder; the wrist sits a palm back.
		var grip: Vector3 = gt * (hp[i] as Vector3)
		var out := grip - gt * sh
		var fingers := (out - blade * out.dot(blade)).normalized()
		if fingers.length() < 0.5:
			fingers = (gt.basis * Vector3.DOWN)
		# The thumb runs along the grip towards the point (right hand) or the pommel (left hand).
		var thumb := blade if side > 0.0 else -blade
		_ik.set_target(key + "_arm", grip - fingers * palm * 0.6, gt * pole)
		_ik.set_hand(key + "_arm", fingers, thumb)
		var hip := hip_point(side)
		_ik.set_target(key + "_leg", gt * ankle_point(i == 0), gt * (hip + knee_dir(side)))
