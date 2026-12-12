class_name ScriptedSource
extends InputSource
## Plays back a fixed list of intents, one per frame. Used by tests and demos.

var frames: Array[Intent] = []
var _index := 0

func push(intent: Intent, count: int = 1) -> void:
	for n in count:
		frames.append(intent)

func idle(count: int) -> void:
	push(Intent.new(), count)

func poll(_delta: float) -> Intent:
	if _index >= frames.size():
		return Intent.new()
	var i := frames[_index]
	_index += 1
	return i
