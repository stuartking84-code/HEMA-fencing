class_name SwordArm
extends RefCounted
## Guard positions, cuts and thrusts. Works in the fencer's own space:
## x = towards the opponent, y = up, z = the fencer's right.
## Pure logic with no nodes, so it can be tested headless.

enum Action { NONE, CUT, THRUST }

const ACTION_NAMES := { Action.NONE: "", Action.CUT: "Cut", Action.THRUST: "Thrust" }
const DIRS_8 := ["right", "high_right", "high", "high_left", "left", "low_left", "low", "low_right"]
const DIRS_4 := ["high_right", "high_left", "low_left", "low_right"]

var tuning: Tuning
var style: Dictionary
## The point between the shoulders. Guard positions are measured from here.
var shoulder := Vector3(0.0, 1.3, 0.0)
## How far the grip can be from the shoulder point, from the character's arm length.
var reach := 0.56

var mode: String = "point_forward"
var guard_key: String = "high_right"

## Current pose: where the hands hold the grip, and where the point is aimed.
var hands: Vector3
var point: Vector3
## Turn of the blade about its own length, in degrees. 0 = cross horizontal.
var roll: float = 0.0
## The rest of the body: hips, torso, head, elbows, knees, feet (see Pose).
var body: Dictionary = Pose.defaults()

var action: Action = Action.NONE
## Increases with every attack, so the judge scores each attack at most once.
var attack_id := 0
## Set by the judge once this attack has hit or met the other blade.
var attack_resolved := false
var attack_from := ""

# Pose moves are lists of segments: { dur, from_h, from_p, to_h, to_p, active }.
var _segments: Array = []
var _seg_index := 0
var _seg_elapsed := 0.0
var _end_guard := ""

func _init(p_tuning: Tuning, p_style: Dictionary, p_character: Dictionary = {}) -> void:
	tuning = p_tuning
	style = p_style
	if p_character.has("shoulder_centre"):
		var c: Array = p_character["shoulder_centre"]
		shoulder = Vector3(c[0], c[1], c[2])
		reach = float(p_character["arm_length"]) + float(p_character["shoulder_half_width"])
	mode = style.get("default_mode", "point_forward")
	guard_key = style.get("default_guard", "high_right")
	snap_to_guard()

## Jumps straight to the current guard with no transition.
func snap_to_guard() -> void:
	var g := guard_pose(mode, guard_key)
	hands = g[0]
	point = g[1]
	roll = g[2]
	body = g[3]
	_segments = []
	_seg_index = 0
	action = Action.NONE

## Shows any pose dictionary at once (used by the Pose Studio).
func show_pose(g: Dictionary) -> void:
	var h: Array = g["hands"]
	var p: Array = g["point"]
	hands = _within_reach(shoulder + Vector3(h[0], h[1], h[2]))
	point = Vector3(p[0], p[1], p[2]).normalized()
	roll = float(g.get("roll", 0.0))
	body = Pose.body_from(g)
	_segments = []
	_seg_index = 0
	action = Action.NONE

func guard_data(p_mode: String = "", key: String = "") -> Dictionary:
	return style["guards"][p_mode if p_mode != "" else mode][key if key != "" else guard_key]

## True when the arms cross in the guard being held or moved to.
func arms_crossed() -> bool:
	var key := _end_guard if _end_guard != "" else guard_key
	return bool(guard_data(mode, key).get("crossed", false))

func guard_pose(p_mode: String, key: String) -> Array:
	var g: Dictionary = style["guards"][p_mode][key]
	var h: Array = g["hands"]
	var p: Array = g["point"]
	return [_within_reach(shoulder + Vector3(h[0], h[1], h[2])), Vector3(p[0], p[1], p[2]).normalized(), float(g.get("roll", 0.0)), Pose.body_from(g)]

## Keeps the grip where the arms can actually hold it.
func _within_reach(h: Vector3) -> Vector3:
	return shoulder + (h - shoulder).limit_length(reach)

func guard_name() -> String:
	return style["guards"][mode][guard_key]["name"]

func is_attacking() -> bool:
	return action != Action.NONE

## True while the blade can score: the second half of the strike and the follow-through.
func is_active() -> bool:
	if action == Action.NONE or _seg_index >= _segments.size():
		return false
	var s: Dictionary = _segments[_seg_index]
	if not s["active"]:
		return false
	if s.get("active_from_half", false):
		return _seg_elapsed >= s["dur"] * 0.5
	return true

func update(guard_input: Vector2, toggle_point: bool, cut: bool, thrust: bool, delta: float) -> void:
	if action == Action.NONE:
		if toggle_point:
			mode = "point_back" if mode == "point_forward" else "point_forward"
			_move_to_guard(guard_key)
		var key := _guard_from_stick(guard_input)
		if key != "" and key != guard_key:
			_move_to_guard(key)
		if cut:
			_start_cut()
		elif thrust:
			_start_thrust()
	_advance(delta)

## Stops an attack where it is and recovers into the current guard position.
func interrupt() -> void:
	if action == Action.NONE:
		return
	var g := guard_pose(mode, _end_guard if _end_guard != "" else guard_key)
	_set_segments([_seg(tuning.cut_recovery, g[0], g[1], false, false, g[2], g[3])])

func _guard_from_stick(v: Vector2) -> String:
	if v.length() < tuning.guard_threshold:
		if tuning.neutral_returns_to_center:
			return "center"
		return ""
	if not tuning.guard_stick_x_is_fencer_right:
		v.x = -v.x
	var angle := fposmod(atan2(v.y, v.x), TAU)
	if tuning.guard_directions == 8:
		var i := int(round(angle / (TAU / 8.0))) % 8
		return DIRS_8[i]
	var q := int(angle / (TAU / 4.0)) % 4
	# Quadrants counted from the right, anticlockwise: up-right, up-left, down-left, down-right.
	return DIRS_4[q]

func _seg(dur: float, to_h: Vector3, to_p: Vector3, active: bool, from_half := false, to_r := NAN, to_b: Dictionary = {}) -> Dictionary:
	return { "dur": maxf(dur, 0.001), "to_h": to_h, "to_p": to_p.normalized(), "to_r": to_r, "to_b": to_b, "active": active, "active_from_half": from_half }

func _move_to_guard(key: String) -> void:
	guard_key = key
	var g := guard_pose(mode, key)
	_set_segments([_seg(tuning.guard_change_time, g[0], g[1], false, false, g[2], g[3])])

func _start_cut() -> void:
	action = Action.CUT
	attack_id += 1
	attack_resolved = false
	attack_from = guard_name()
	var start := guard_pose(mode, guard_key)
	var sh: Vector3 = start[0]
	var sp: Vector3 = start[1]
	var rel := sh - shoulder
	var side := signf(rel.z)
	var high := rel.y >= -0.25
	var windup_h := _within_reach(sh + Vector3(-0.06, 0.03, 0.0))
	var windup_p := (sp + Vector3(-0.3, 0.15, 0.0)).normalized()
	var strike_h := _within_reach(shoulder + Vector3(0.55, clampf(rel.y * 0.5 - 0.05, -0.3, 0.0), rel.z * 0.3))
	var strike_p := Vector3(1.0, -0.3 if high else 0.3, -side * 0.4)
	_end_guard = style["cut_ends"][guard_key]
	var end := guard_pose(mode, _end_guard)
	_set_segments([
		_seg(tuning.cut_windup, windup_h, windup_p, false),
		_seg(tuning.cut_to_strike, strike_h, strike_p, true, true),
		_seg(tuning.cut_follow_through, end[0], end[1], true, false, end[2], end[3]),
		_seg(tuning.cut_recovery, end[0], end[1], false, false, end[2], end[3]),
	])

func _start_thrust() -> void:
	action = Action.THRUST
	attack_id += 1
	attack_resolved = false
	attack_from = guard_name()
	var start := guard_pose(mode, guard_key)
	var sh: Vector3 = start[0]
	var rel := sh - shoulder
	var high := rel.y >= -0.25
	var windup_h := _within_reach(sh + Vector3(-0.08, 0.0, 0.0))
	var strike_h := _within_reach(shoulder + Vector3(0.65, clampf(rel.y, -0.35, 0.05), 0.0))
	var strike_p := Vector3(1.0, -0.08 if high else 0.08, 0.0)
	_end_guard = guard_key
	_set_segments([
		_seg(tuning.thrust_windup, windup_h, start[1], false),
		_seg(tuning.thrust_to_strike, strike_h, strike_p, true, true),
		_seg(tuning.thrust_hold, strike_h, strike_p, true),
		_seg(tuning.thrust_recovery, sh, start[1], false, false, start[2], start[3]),
	])

func _set_segments(list: Array) -> void:
	var from_h := hands
	var from_p := point
	var from_r := roll
	var from_b := body
	for s in list:
		if is_nan(s["to_r"]):
			s["to_r"] = from_r
		if (s["to_b"] as Dictionary).is_empty():
			s["to_b"] = from_b
		s["from_h"] = from_h
		s["from_p"] = from_p
		s["from_r"] = from_r
		s["from_b"] = from_b
		from_h = s["to_h"]
		from_p = s["to_p"]
		from_r = s["to_r"]
		from_b = s["to_b"]
	_segments = list
	_seg_index = 0
	_seg_elapsed = 0.0

func _advance(delta: float) -> void:
	var remaining := delta
	while _seg_index < _segments.size():
		var s: Dictionary = _segments[_seg_index]
		_seg_elapsed += remaining
		if _seg_elapsed < s["dur"]:
			var t := _ease(_seg_elapsed / s["dur"])
			hands = (s["from_h"] as Vector3).lerp(s["to_h"], t)
			point = _slerp(s["from_p"], s["to_p"], t)
			roll = lerpf(s["from_r"], s["to_r"], t)
			body = Pose.lerp_body(s["from_b"], s["to_b"], t)
			return
		remaining = _seg_elapsed - s["dur"]
		hands = s["to_h"]
		point = s["to_p"]
		roll = s["to_r"]
		body = s["to_b"]
		_seg_index += 1
		_seg_elapsed = 0.0
		# Re-base the next segment on where we actually are (matters after an interrupt).
		if _seg_index < _segments.size():
			_segments[_seg_index]["from_h"] = hands
			_segments[_seg_index]["from_p"] = point
			_segments[_seg_index]["from_r"] = roll
			_segments[_seg_index]["from_b"] = body
	if action != Action.NONE:
		action = Action.NONE
		if _end_guard != "":
			guard_key = _end_guard
		_end_guard = ""
	_segments = []
	_seg_index = 0

static func _slerp(a: Vector3, b: Vector3, t: float) -> Vector3:
	# Vector3.slerp misbehaves for nearly opposite vectors, so nudge them apart.
	if a.dot(b) < -0.999:
		a = (a + Vector3(0.0, 0.05, 0.0)).normalized()
	return a.slerp(b, t).normalized()

static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
