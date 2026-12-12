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
var colour := Color(0.75, 0.2, 0.2)

var footwork: Footwork
var sword: SwordArm

var _meshes := {}
var _flash := {}
var _sword_pivot: Node3D
var _visuals_built := false

func setup(p_name: String, p_tuning: Tuning, p_style: Dictionary, p_weapon: Dictionary, p_colour: Color) -> void:
	player_name = p_name
	tuning = p_tuning
	style = p_style
	weapon = p_weapon
	colour = p_colour
	footwork = Footwork.new(tuning)
	sword = SwordArm.new(tuning, style)

func place(centre_x: float, facing: int) -> void:
	footwork.place(centre_x, facing)
	sword = SwordArm.new(tuning, style)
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
	_visuals_built = true
	update_visuals(0.0)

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

func _layout() -> Dictionary:
	var parts := {}
	var lf := Vector3(_local_fwd(footwork.left_x), 0.04 + footwork.foot_lift(true), -0.12)
	var rf := Vector3(_local_fwd(footwork.right_x), 0.04 + footwork.foot_lift(false), 0.12)
	var hip_l := Vector3(0.0, 0.95, -0.1)
	var hip_r := Vector3(0.0, 0.95, 0.1)
	parts["left_leg"] = _limb(hip_l, lf + Vector3(0, 0.04, 0), 0.14)
	parts["right_leg"] = _limb(hip_r, rf + Vector3(0, 0.04, 0), 0.14)
	parts["left_foot"] = [Transform3D(Basis(), lf + Vector3(0.05, 0, 0)), Vector3(0.24, 0.08, 0.1)]
	parts["right_foot"] = [Transform3D(Basis(), rf + Vector3(0.05, 0, 0)), Vector3(0.24, 0.08, 0.1)]
	parts["hips"] = [Transform3D(Basis(), Vector3(0.0, 1.0, 0.0)), Vector3(0.22, 0.18, 0.36)]
	parts["torso"] = [Transform3D(Basis(), Vector3(0.02, 1.33, 0.0)), Vector3(0.24, 0.5, 0.4)]
	parts["head"] = [Transform3D(Basis(), Vector3(0.04, 1.72, 0.0)), Vector3(0.2, 0.24, 0.2)]
	# Two hands on the grip: right hand nearer the cross, left hand nearer the pommel.
	var right_hand := sword.hands + sword.point * 0.05
	var left_hand := sword.hands - sword.point * 0.05
	var sh_l := Vector3(0.02, 1.52, -0.19)
	var sh_r := Vector3(0.02, 1.52, 0.19)
	var el_l := _elbow(sh_l, left_hand, -1.0)
	var el_r := _elbow(sh_r, right_hand, 1.0)
	parts["left_upper_arm"] = _limb(sh_l, el_l, 0.1)
	parts["right_upper_arm"] = _limb(sh_r, el_r, 0.1)
	parts["left_forearm"] = _limb(el_l, left_hand, 0.09)
	parts["right_forearm"] = _limb(el_r, right_hand, 0.09)
	return parts

func _elbow(shoulder: Vector3, hand: Vector3, side: float) -> Vector3:
	var upper := 0.3
	var fore := 0.3
	var d := hand - shoulder
	var dist := clampf(d.length(), 0.01, upper + fore - 0.001)
	var a := (dist * dist + upper * upper - fore * fore) / (2.0 * dist)
	var h := sqrt(maxf(upper * upper - a * a, 0.0))
	var dir := d.normalized()
	# Elbows bend down and slightly outwards.
	var bend := (Vector3(0, -1, side * 0.6) - dir * dir.dot(Vector3(0, -1, side * 0.6))).normalized()
	return shoulder + dir * a + bend * h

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
	# Sword: +X of the pivot runs along the blade, flats face up-ish.
	var x := sword.point.normalized()
	var hint := Vector3.UP if absf(x.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var y := (hint - x * x.dot(hint)).normalized()
	var z := x.cross(y)
	_sword_pivot.transform = Transform3D(Basis(x, y, z), sword.hands)
