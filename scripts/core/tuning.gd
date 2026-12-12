class_name Tuning
extends Resource
## Every number you might want to tweak while testing lives here.
## Edit data/tuning.tres in the Godot inspector, or change the defaults below.

@export_group("Footwork")
## Distance between the feet in the fencing stance, in metres.
@export var stance_length: float = 0.8
## How far an advancing or retreating step moves the fencer, in metres.
@export var step_length: float = 0.45
## How far a passing step moves the new front foot past the old one, in metres.
@export var pass_length: float = 0.6
## Time for one advancing or retreating step, in seconds.
@export var step_time: float = 0.38
## Time for one passing step, in seconds.
@export var pass_time: float = 0.5
## Two flicks of the left stick inside this window make a passing step.
@export var double_tap_window: float = 0.25
## How far the stick must be pushed to count as a flick (0 to 1).
@export var stick_threshold: float = 0.6
## A step input made in the last part of a step is queued for the next one.
@export_range(0.0, 1.0) var step_buffer_fraction: float = 0.3
## Fencers cannot get closer than this, front foot to front foot, in metres.
@export var min_foot_gap: float = 0.35

@export_group("Guards")
## 4 = high and low on each side. 8 = adds straight up, down, left and right.
@export_enum("4:4", "8:8") var guard_directions: int = 4
## How far the right stick must be pushed to pick a guard (0 to 1).
@export var guard_threshold: float = 0.5
## Time to move from one guard to another, in seconds.
@export var guard_change_time: float = 0.15
## If true, letting go of the right stick returns to the centre guard (Longpoint).
## If false, the last guard is held until the stick picks another.
@export var neutral_returns_to_center: bool = true
## If true, pushing the stick right means the fencer's right side.
## If false, right on the stick means the side nearer the camera.
@export var guard_stick_x_is_fencer_right: bool = true

@export_group("Cut")
@export var cut_windup: float = 0.08
@export var cut_to_strike: float = 0.16
@export var cut_follow_through: float = 0.12
@export var cut_recovery: float = 0.22

@export_group("Thrust")
@export var thrust_windup: float = 0.06
@export var thrust_to_strike: float = 0.14
@export var thrust_hold: float = 0.06
@export var thrust_recovery: float = 0.2

@export_group("Display")
## Shows the boxes used for hit detection over the fencer models.
@export var show_hit_boxes: bool = false

@export_group("Judging")
## Hits by both fencers within this time count as a double hit, in seconds.
@export var double_hit_window: float = 0.3
## Blades closer than this count as meeting, in metres.
@export var blade_contact_radius: float = 0.035
## If true, a cut that meets the other blade stops there (a crude parry).
@export var blade_contact_stops_attack: bool = true
