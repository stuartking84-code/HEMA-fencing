class_name KeyboardSource
extends InputSource
## Keyboard fallback for testing without a controller (player 1 only).
## A / D: step. Arrow keys: guard. Q: point forward or back. J: cut. K: thrust. R: reset. F1: guard editor.

var _prev := {}

func _pressed(key: Key) -> bool:
	var down := Input.is_physical_key_pressed(key)
	var was: bool = _prev.get(key, false)
	_prev[key] = down
	return down and not was

func _held(key: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(key) else 0.0

func poll(_delta: float) -> Intent:
	var i := Intent.new()
	i.move_x = _held(KEY_D) - _held(KEY_A)
	i.guard = Vector2(_held(KEY_RIGHT) - _held(KEY_LEFT), _held(KEY_UP) - _held(KEY_DOWN))
	i.toggle_point_pressed = _pressed(KEY_Q)
	i.cut_pressed = _pressed(KEY_J)
	i.thrust_pressed = _pressed(KEY_K)
	i.reset_pressed = _pressed(KEY_R)
	return i
