class_name Pose
extends RefCounted
## The whole-body part of a pose, beyond where the sword is.
## All values are in the fencer's own space: x = towards the opponent, y = up, z = the fencer's right.
##   hips:        offset of the hips, in metres
##   torso, head: turn in degrees about x (side bend), y (twist) and z (lean back +, forward -)
##   elbow_*, knee_*: which way the elbow or knee points, as a direction from the shoulder or hip
##   foot_*:      shift of each foot from the stance, in metres (x forward, z to the right)

const FIELDS := ["hips", "torso", "head", "elbow_left", "elbow_right", "knee_left", "knee_right", "foot_left", "foot_right"]

static func defaults(crossed := false) -> Dictionary:
	var d := {
		"hips": Vector3.ZERO,
		"torso": Vector3.ZERO,
		"head": Vector3.ZERO,
		"elbow_left": Vector3(-0.15, -0.5, -0.45).normalized(),
		"elbow_right": Vector3(-0.15, -0.5, 0.45).normalized(),
		"knee_left": Vector3(1.0, -0.35, -0.15).normalized(),
		"knee_right": Vector3(1.0, -0.35, 0.15).normalized(),
		"foot_left": Vector3.ZERO,
		"foot_right": Vector3.ZERO,
	}
	if crossed:
		# Arms crossed: the right elbow rises and comes across, the left stays low.
		d["elbow_right"] = Vector3(0.1, 0.5, -0.6).normalized()
		d["elbow_left"] = Vector3(-0.1, -0.5, -0.2).normalized()
	return d

## Reads the body part of a pose dictionary, filling in anything missing.
static func body_from(g: Dictionary) -> Dictionary:
	var b := defaults(bool(g.get("crossed", false)))
	for f in FIELDS:
		if g.has(f):
			var a: Array = g[f]
			b[f] = Vector3(a[0], a[1], a[2])
	return b

## Writes the body part into a pose dictionary, rounded for a tidy file.
static func write_body(g: Dictionary, b: Dictionary) -> void:
	for f in FIELDS:
		var v: Vector3 = b[f]
		g[f] = [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]

static func lerp_body(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for f in FIELDS:
		var va: Vector3 = a[f]
		var vb: Vector3 = b[f]
		if f.begins_with("elbow") or f.begins_with("knee"):
			out[f] = va.slerp(vb, t) if va.dot(vb) > -0.99 else vb
		else:
			out[f] = va.lerp(vb, t)
	return out

## Blends two whole pose dictionaries (sword and body), for animations.
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := a.duplicate(true)
	var ha: Array = a["hands"]
	var hb: Array = b["hands"]
	var pa: Array = a["point"]
	var pb: Array = b["point"]
	var h := Vector3(ha[0], ha[1], ha[2]).lerp(Vector3(hb[0], hb[1], hb[2]), t)
	var p := Vector3(pa[0], pa[1], pa[2]).normalized().slerp(Vector3(pb[0], pb[1], pb[2]).normalized(), t)
	out["hands"] = [h.x, h.y, h.z]
	out["point"] = [p.x, p.y, p.z]
	out["roll"] = lerpf(float(a.get("roll", 0.0)), float(b.get("roll", 0.0)), t)
	write_body(out, lerp_body(body_from(a), body_from(b), t))
	out.erase("crossed")
	return out
