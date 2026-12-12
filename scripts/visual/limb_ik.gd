class_name LimbIK
extends SkeletonModifier3D
## Simple two-bone IK for arms and legs. The fencer sets a world-space target and a
## "pole" (which way the elbow or knee should point) for each limb every frame.

class Chain:
	var upper := -1
	var lower := -1
	var end := -1
	var target := Vector3.ZERO
	var pole := Vector3.ZERO
	var active := false

var chains := {}

func add_chain(key: String, upper: String, lower: String, end: String) -> void:
	var sk := get_skeleton()
	var c := Chain.new()
	c.upper = sk.find_bone(upper)
	c.lower = sk.find_bone(lower)
	c.end = sk.find_bone(end)
	if c.upper < 0 or c.lower < 0 or c.end < 0:
		push_warning("LimbIK: missing bones for %s" % key)
		return
	chains[key] = c

func set_target(key: String, target: Vector3, pole: Vector3) -> void:
	var c: Chain = chains.get(key)
	if c:
		c.target = target
		c.pole = pole
		c.active = true

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var to_skel := sk.global_transform.affine_inverse()
	for key in chains:
		var c: Chain = chains[key]
		if c.active:
			_solve(sk, c, to_skel * c.target, to_skel * c.pole)

func _solve(sk: Skeleton3D, c: Chain, target: Vector3, pole: Vector3) -> void:
	var gu := sk.get_bone_global_pose(c.upper)
	var gl := sk.get_bone_global_pose(c.lower)
	var ge := sk.get_bone_global_pose(c.end)
	var a := gu.origin
	var l1 := a.distance_to(gl.origin)
	var l2 := gl.origin.distance_to(ge.origin)
	var d := target - a
	var dist := clampf(d.length(), 0.001, l1 + l2 - 0.0005)
	var dir := d.normalized() if d.length() > 0.0001 else Vector3.DOWN
	var reach_point := a + dir * dist
	# Where the elbow or knee goes: on the circle of solutions, towards the pole.
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var bend := pole - a
	bend = bend - dir * bend.dot(dir)
	if bend.length() < 0.0001:
		bend = Vector3.FORWARD - dir * dir.dot(Vector3.FORWARD)
	bend = bend.normalized()
	var joint := a + dir * (l1 * cos_a) + bend * (l1 * sin_a)
	# Swing the upper bone so its child lands on the joint.
	var local_l := gu.affine_inverse() * gl
	var local_e := gl.affine_inverse() * ge
	var q1 := _arc((gl.origin - a).normalized(), (joint - a).normalized())
	var new_gu := Transform3D(Basis(q1) * gu.basis, a)
	var new_gl := new_gu * local_l
	var new_ge := new_gl * local_e
	# Swing the lower bone so the end lands on the target.
	var q2 := _arc((new_ge.origin - new_gl.origin).normalized(), (reach_point - new_gl.origin).normalized())
	new_gl = Transform3D(Basis(q2) * new_gl.basis, new_gl.origin)
	sk.set_bone_global_pose(c.upper, new_gu)
	sk.set_bone_global_pose(c.lower, new_gl)
	sk.set_bone_global_pose(c.end, new_gl * local_e)

static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.dot(to) > 0.99999:
		return Quaternion.IDENTITY
	if from.dot(to) < -0.99999:
		var axis := from.cross(Vector3.UP)
		if axis.length() < 0.001:
			axis = from.cross(Vector3.RIGHT)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(from, to)
