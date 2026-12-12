class_name Judge
extends RefCounted
## Watches both fencers and reports blade contact, hits and double hits.
## Geometric checks only for now; the physics bind comes later.

signal event(text: String)

var tuning: Tuning
var clock := 0.0
var _last_hit_time := {}
# Blade positions from the previous step, so fast blades cannot pass through each other.
var _prev_blade := {}

func _init(p_tuning: Tuning) -> void:
	tuning = p_tuning

func reset() -> void:
	_last_hit_time.clear()
	_prev_blade.clear()

func update(a: Fencer, b: Fencer, delta: float) -> void:
	clock += delta
	_check_blades(a, b)
	_check_hit(a, b)
	_check_hit(b, a)
	_prev_blade[a] = a.blade_segment()
	_prev_blade[b] = b.blade_segment()

func _check_blades(a: Fencer, b: Fencer) -> void:
	var a_live := a.sword.is_active() and not a.sword.attack_resolved
	var b_live := b.sword.is_active() and not b.sword.attack_resolved
	if not a_live and not b_live:
		return
	if not blades_touch(_prev_blade.get(a, a.blade_segment()), a.blade_segment(),
			_prev_blade.get(b, b.blade_segment()), b.blade_segment(), tuning.blade_contact_radius):
		return
	event.emit("Blades meet")
	for f in [a, b]:
		var live := a_live if f == a else b_live
		if live:
			f.sword.attack_resolved = true
			if tuning.blade_contact_stops_attack:
				f.sword.interrupt()

func _check_hit(attacker: Fencer, defender: Fencer) -> void:
	if not attacker.sword.is_active() or attacker.sword.attack_resolved:
		return
	var seg := attacker.blade_segment()
	var part := blade_hits(seg[0], seg[1], defender.hit_boxes())
	if part == "":
		return
	attacker.sword.attack_resolved = true
	defender.flash(part)
	var kind := "cuts" if attacker.sword.action == SwordArm.Action.CUT else "thrusts"
	var target: String = Fencer.TARGET_NAMES.get(part, part)
	var other_time: float = _last_hit_time.get(defender.player_name, -100.0)
	_last_hit_time[attacker.player_name] = clock
	if clock - other_time <= tuning.double_hit_window:
		event.emit("Double hit: %s %s the %s as well" % [attacker.player_name, kind, target])
	else:
		event.emit("%s %s %s's %s" % [attacker.player_name, kind, defender.player_name, target])

## Returns the name of the first box the blade touches, or "".
static func blade_hits(from: Vector3, to: Vector3, boxes: Array) -> String:
	const SAMPLES := 16
	const MARGIN := 0.015
	for box in boxes:
		var inv: Transform3D = (box["transform"] as Transform3D).affine_inverse()
		var half: Vector3 = (box["size"] as Vector3) * 0.5 + Vector3.ONE * MARGIN
		for i in SAMPLES + 1:
			var p := inv * from.lerp(to, float(i) / SAMPLES)
			if absf(p.x) <= half.x and absf(p.y) <= half.y and absf(p.z) <= half.z:
				return box["name"]
	return ""

## Checks the blades at several moments between the last step and this one.
static func blades_touch(a0: Array, a1: Array, b0: Array, b1: Array, radius: float) -> bool:
	const SUBSTEPS := 6
	for i in SUBSTEPS + 1:
		var t := float(i) / SUBSTEPS
		var pa: Vector3 = (a0[0] as Vector3).lerp(a1[0], t)
		var qa: Vector3 = (a0[1] as Vector3).lerp(a1[1], t)
		var pb: Vector3 = (b0[0] as Vector3).lerp(b1[0], t)
		var qb: Vector3 = (b0[1] as Vector3).lerp(b1[1], t)
		if segment_distance(pa, qa, pb, qb) <= radius:
			return true
	return false

## Shortest distance between two line segments.
static func segment_distance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var pts := Geometry3D.get_closest_points_between_segments(p1, q1, p2, q2)
	return (pts[0] as Vector3).distance_to(pts[1])
