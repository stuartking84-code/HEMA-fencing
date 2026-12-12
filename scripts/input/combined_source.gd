class_name CombinedSource
extends InputSource
## Merges several sources, so player 1 can use a controller or the keyboard.

var sources: Array[InputSource] = []

func _init(p_sources: Array[InputSource]) -> void:
	sources = p_sources

func poll(delta: float) -> Intent:
	var out := Intent.new()
	for s in sources:
		var i := s.poll(delta)
		if absf(i.move_x) > absf(out.move_x):
			out.move_x = i.move_x
		if i.guard.length() > out.guard.length():
			out.guard = i.guard
		out.toggle_point_pressed = out.toggle_point_pressed or i.toggle_point_pressed
		out.cut_pressed = out.cut_pressed or i.cut_pressed
		out.thrust_pressed = out.thrust_pressed or i.thrust_pressed
		out.reset_pressed = out.reset_pressed or i.reset_pressed
	return out
