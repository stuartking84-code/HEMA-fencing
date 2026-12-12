class_name Intent
extends RefCounted
## What a player (or a test, or later an AI) wants this frame.
## Fencers only ever read an Intent, so any input source can drive them.

## Left stick along the screen's horizontal axis, -1 to 1.
var move_x: float = 0.0
## Right stick, x right and y up, each -1 to 1.
var guard: Vector2 = Vector2.ZERO
## True only on the frame the button was pressed.
var toggle_point_pressed: bool = false
var cut_pressed: bool = false
var thrust_pressed: bool = false
var reset_pressed: bool = false
