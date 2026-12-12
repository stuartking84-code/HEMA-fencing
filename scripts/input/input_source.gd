class_name InputSource
extends RefCounted
## Base class for anything that produces an Intent each physics frame.

func poll(_delta: float) -> Intent:
	return Intent.new()
