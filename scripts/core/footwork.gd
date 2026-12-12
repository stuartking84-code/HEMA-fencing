class_name Footwork
extends RefCounted
## Tempo-based footwork along the line between the two fencers.
## One flick of the stick is one step. Two quick flicks the same way make a passing step.
## Pure logic with no nodes, so it can be tested headless.

enum Step { NONE, ADVANCE, RETREAT, PASS_FORWARD, PASS_BACK }

const STEP_NAMES := {
	Step.NONE: "Standing",
	Step.ADVANCE: "Advancing step",
	Step.RETREAT: "Retreating step",
	Step.PASS_FORWARD: "Passing step forward",
	Step.PASS_BACK: "Passing step back",
}

var tuning: Tuning

## Foot positions along the world X axis, in metres.
var left_x: float
var right_x: float
## True when the left foot is the front foot.
var lead_left: bool = true
## +1 when facing towards +X, -1 when facing towards -X.
var facing: int = 1

var step: Step = Step.NONE
var _elapsed := 0.0
var _duration := 0.0
var _start_left := 0.0
var _start_right := 0.0
var _target_left := 0.0
var _target_right := 0.0
var _queued: Step = Step.NONE

# Stick flick tracking for double taps.
var _clock := 0.0
var _stick_out := false
var _last_flick_dir := 0
var _last_flick_time := -100.0

func _init(p_tuning: Tuning) -> void:
	tuning = p_tuning

## Places the fencer in stance with the body centre at centre_x.
func place(centre_x: float, p_facing: int, p_lead_left: bool = true) -> void:
	facing = p_facing
	lead_left = p_lead_left
	var half := tuning.stance_length * 0.5
	var front := centre_x + facing * half
	var back := centre_x - facing * half
	left_x = front if lead_left else back
	right_x = back if lead_left else front
	step = Step.NONE
	_queued = Step.NONE

func centre_x() -> float:
	return (left_x + right_x) * 0.5

func front_x() -> float:
	return left_x if lead_left else right_x

func back_x() -> float:
	return right_x if lead_left else left_x

func is_stepping() -> bool:
	return step != Step.NONE

func progress() -> float:
	return 0.0 if _duration <= 0.0 else clampf(_elapsed / _duration, 0.0, 1.0)

func step_name() -> String:
	return STEP_NAMES[step]

## forward_input: stick value turned into the fencer's own direction (+ = towards the opponent).
## max_front_fwd: the furthest forward our front foot may go, in forward units (x * facing).
func update(forward_input: float, delta: float, max_front_fwd: float) -> void:
	_clock += delta
	_read_stick(forward_input, max_front_fwd)
	if step == Step.NONE:
		return
	_elapsed += delta
	_animate()
	if _elapsed >= _duration:
		_finish()
		if _queued != Step.NONE:
			var next := _queued
			_queued = Step.NONE
			_begin(next, max_front_fwd)

func _read_stick(v: float, max_front_fwd: float) -> void:
	var out := absf(v) >= tuning.stick_threshold
	if out and not _stick_out:
		var dir := 1 if v > 0.0 else -1
		var double := dir == _last_flick_dir and (_clock - _last_flick_time) <= tuning.double_tap_window
		_last_flick_dir = dir
		_last_flick_time = _clock
		_on_flick(dir, double, max_front_fwd)
	# The stick must come back towards the centre before it counts again.
	if absf(v) < tuning.stick_threshold * 0.5:
		_stick_out = false
	elif out:
		_stick_out = true

func _on_flick(dir: int, double: bool, max_front_fwd: float) -> void:
	var plain := Step.ADVANCE if dir > 0 else Step.RETREAT
	var passing := Step.PASS_FORWARD if dir > 0 else Step.PASS_BACK
	if double:
		# Turn a step that has only just started into a passing step.
		if step == plain and _elapsed <= tuning.double_tap_window:
			var sl := _start_left
			var sr := _start_right
			left_x = sl
			right_x = sr
			_begin(passing, max_front_fwd)
			return
		if step == Step.NONE:
			_begin(passing, max_front_fwd)
			return
		if _queued == plain:
			_queued = passing
			return
	if step == Step.NONE:
		_begin(plain, max_front_fwd)
	elif progress() >= 1.0 - tuning.step_buffer_fraction:
		_queued = plain

func _begin(kind: Step, max_front_fwd: float) -> void:
	step = kind
	_elapsed = 0.0
	_start_left = left_x
	_start_right = right_x
	var f := float(facing)
	var front := front_x()
	var back := back_x()
	var new_front := front
	var new_back := back
	match kind:
		Step.ADVANCE:
			new_front = front + f * tuning.step_length
			new_back = back + f * tuning.step_length
			_duration = tuning.step_time
		Step.RETREAT:
			new_front = front - f * tuning.step_length
			new_back = back - f * tuning.step_length
			_duration = tuning.step_time
		Step.PASS_FORWARD:
			# The back foot passes the front foot and becomes the new front foot.
			new_front = front + f * tuning.pass_length
			new_back = front
			_duration = tuning.pass_time
		Step.PASS_BACK:
			# The front foot passes behind and becomes the new back foot.
			new_front = back
			new_back = back - f * tuning.pass_length
			_duration = tuning.pass_time
	# Never step closer than the minimum gap to the opponent.
	var overshoot := maxf(new_front * f, new_back * f) - max_front_fwd
	if overshoot > 0.0:
		new_front -= f * overshoot
		new_back -= f * overshoot
	var passing := kind == Step.PASS_FORWARD or kind == Step.PASS_BACK
	# Work out where each physical foot ends up.
	var left_is_front_after := lead_left != passing
	_target_left = new_front if left_is_front_after else new_back
	_target_right = new_back if left_is_front_after else new_front

func _animate() -> void:
	var p := progress()
	var left_moves_first: bool
	match step:
		Step.ADVANCE:
			left_moves_first = lead_left  # front foot first
		Step.RETREAT:
			left_moves_first = not lead_left  # back foot first
		_:
			# Passing steps move one foot over the whole step; the other stays put.
			left_x = lerpf(_start_left, _target_left, _ease(p))
			right_x = lerpf(_start_right, _target_right, _ease(p))
			return
	var first := _ease(clampf(p * 2.0, 0.0, 1.0))
	var second := _ease(clampf(p * 2.0 - 1.0, 0.0, 1.0))
	left_x = lerpf(_start_left, _target_left, first if left_moves_first else second)
	right_x = lerpf(_start_right, _target_right, second if left_moves_first else first)

func _finish() -> void:
	left_x = _target_left
	right_x = _target_right
	if step == Step.PASS_FORWARD or step == Step.PASS_BACK:
		lead_left = not lead_left
	step = Step.NONE
	_elapsed = 0.0

## Height of a foot above the ground while it moves, for the visuals.
func foot_lift(is_left: bool) -> float:
	if step == Step.NONE:
		return 0.0
	var start := _start_left if is_left else _start_right
	var target := _target_left if is_left else _target_right
	var now := left_x if is_left else right_x
	var span := absf(target - start)
	if span < 0.001:
		return 0.0
	var t := clampf(absf(now - start) / span, 0.0, 1.0)
	return sin(t * PI) * 0.08

static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
