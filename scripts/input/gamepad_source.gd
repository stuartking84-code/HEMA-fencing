class_name GamepadSource
extends InputSource
## Reads one Xbox-style controller directly by device number.
## Left stick: footwork. Right stick: guard. Right stick click: point forward or back.
## Right trigger: cut. Right bumper: thrust. Start or Back: reset the bout.

const TRIGGER_ON := 0.55
const TRIGGER_OFF := 0.35

## Godot's device number, or -1 when no controller is assigned.
var device: int
var _trigger_down := false
var _prev := {}

func _init(p_device: int) -> void:
	device = p_device

func _pressed(button: JoyButton) -> bool:
	var down := Input.is_joy_button_pressed(device, button)
	var was: bool = _prev.get(button, false)
	_prev[button] = down
	return down and not was

func poll(_delta: float) -> Intent:
	var i := Intent.new()
	if device < 0:
		return i
	i.move_x = Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
	# Godot reports stick up as negative y; flip so up is positive.
	i.guard = Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X), -Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y))
	i.toggle_point_pressed = _pressed(JOY_BUTTON_RIGHT_STICK)
	i.thrust_pressed = _pressed(JOY_BUTTON_RIGHT_SHOULDER)
	var start := _pressed(JOY_BUTTON_START)
	var back := _pressed(JOY_BUTTON_BACK)
	i.reset_pressed = start or back
	# The trigger is an axis, so give it a little hysteresis.
	var t := Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT)
	if not _trigger_down and t > TRIGGER_ON:
		_trigger_down = true
		i.cut_pressed = true
	elif _trigger_down and t < TRIGGER_OFF:
		_trigger_down = false
	return i
