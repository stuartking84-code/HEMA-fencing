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
	# Optional hand orientation: which way the fingers and the thumb should point (world space).
	var finger_bone := -1
	var thumb_bone := -1
	var finger_dir := Vector3.ZERO
	var thumb_dir := Vector3.ZERO
	var curl_bones: Array[int] = []
	var curl := 0.0

## Bodies the elbows and knees must stay out of: capsules as [a, b, radius] in world space.
var avoid: Array = []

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

## Lets a hand be turned to hold a grip, and its fingers curled round it.
func add_hand(key: String, finger: String, thumb: String, curl_bones: Array) -> void:
	var c: Chain = chains.get(key)
	if c == null:
		return
	var sk := get_skeleton()
	c.finger_bone = sk.find_bone(finger)
	c.thumb_bone = sk.find_bone(thumb)
	for n in curl_bones:
		var i := sk.find_bone(n)
		if i >= 0:
			c.curl_bones.append(i)

func set_hand(key: String, finger_dir: Vector3, thumb_dir: Vector3, curl: float) -> void:
	var c: Chain = chains.get(key)
	if c:
		c.finger_dir = finger_dir
		c.thumb_dir = thumb_dir
		c.curl = curl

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
	var caps := []
	for cap in avoid:
		caps.append([to_skel * (cap[0] as Vector3), to_skel * (cap[1] as Vector3), float(cap[2]) / sk.global_transform.basis.get_scale().x])
	for key in chains:
		var c: Chain = chains[key]
		if c.active:
			_solve(sk, c, to_skel * c.target, to_skel * c.pole, caps)
			if c.finger_bone >= 0 and c.finger_dir != Vector3.ZERO:
				_orient_hand(sk, c, to_skel.basis * c.finger_dir, to_skel.basis * c.thumb_dir)

func _solve(sk: Skeleton3D, c: Chain, target: Vector3, pole: Vector3, caps: Array = []) -> void:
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
	# Keep the elbow or knee out of the body: turn the bend round the limb until it is clear.
	if _inside(joint, caps):
		for step in range(1, 12):
			for sgn in [1.0, -1.0]:
				var b2 := bend.rotated(dir, sgn * step * PI / 12.0)
				var j2 := a + dir * (l1 * cos_a) + b2 * (l1 * sin_a)
				if not _inside(j2, caps):
					joint = j2
					break
			if not _inside(joint, caps):
				break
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

static func _inside(p: Vector3, caps: Array) -> bool:
	for cap in caps:
		var q := Geometry3D.get_closest_point_to_segment(p, cap[0], cap[1])
		if p.distance_to(q) < float(cap[2]):
			return true
	return false

## Turns the hand so the fingers wrap the grip and the thumb runs along it, then curls the fingers.
func _orient_hand(sk: Skeleton3D, c: Chain, finger_dir: Vector3, thumb_dir: Vector3) -> void:
	var gh := sk.get_bone_global_pose(c.end)
	var gf := sk.get_bone_global_pose(c.finger_bone)
	var gt := sk.get_bone_global_pose(c.thumb_bone)
	var from := _frame(gf.origin - gh.origin, gt.origin - gh.origin)
	var to := _frame(finger_dir, thumb_dir)
	if from == Basis() or to == Basis():
		return
	var r := to * from.transposed()
	sk.set_bone_global_pose(c.end, Transform3D(r * gh.basis, gh.origin))
	for i in c.curl_bones:
		var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(i, rest * Quaternion(Vector3.RIGHT, c.curl))

static func _frame(a: Vector3, b: Vector3) -> Basis:
	if a.length() < 0.0001 or b.length() < 0.0001:
		return Basis()
	var x := a.normalized()
	var z := x.cross(b).normalized()
	if z.length() < 0.5:
		return Basis()
	var y := z.cross(x)
	return Basis(x, y, z)

static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.dot(to) > 0.99999:
		return Quaternion.IDENTITY
	if from.dot(to) < -0.99999:
		var axis := from.cross(Vector3.UP)
		if axis.length() < 0.001:
			axis = from.cross(Vector3.RIGHT)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(from, to)
