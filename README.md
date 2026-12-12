# HEMA Fencing

A longsword duelling game prototype in Godot, aiming to feel as close to real fencing as possible.
Low-poly look for now, in the spirit of early 3D fighting games.

This first build is a **fencer sandbox**: two rigged fencers (arms and legs placed by IK) with the real sword model,
used to try out distance, tempo-based footwork, guards, cuts and thrusts before the rigged
models and physics arrive.

## Opening it

1. Install [Godot](https://godotengine.org/download) 4.7 or later (the standard version, not .NET).
2. Download this repository (green **Code** button, then **Download ZIP**), and unzip it.
3. In Godot's Project Manager, choose **Import**, pick the `project.godot` file, then press **Run** (F5).

## Controls (Xbox-style controller)

| Control | Action |
| --- | --- |
| Left stick, flick towards or away from the opponent | One advancing or retreating step (same leg stays forward) |
| Left stick, two quick flicks | Passing step (the lead leg changes) |
| Right stick | Place the guard: high, low, left, right (8 directions, or 4 in the settings) |
| Right stick click | Switch between point-forward and point-back guards |
| Right trigger | Cut from the current guard |
| Right bumper | Thrust |
| Start or Back | Reset the bout |

Player 1 is the first controller, player 2 the second. With one controller, player 2 stands in guard.

Keyboard for player 1: A / D step, arrow keys guard, Q point forward or back, J cut, K thrust, R reset.

The readout at the top shows each fencer's guard, lead leg and footwork, the gap between the
front feet, and whether each fencer can reach the body standing, with a step, or with a passing step.

## Tuning

All timings and distances are in `data/tuning.tres`. Open it in Godot and edit them in the Inspector:
step length and time, double-tap window, number of guard directions, cut and thrust timings, and more.

## How it is organised

| Path | What it holds |
| --- | --- |
| `data/weapons/` | One JSON file per weapon (model, length, grip) |
| `data/styles/` | One JSON file per tradition: guard positions and where each cut ends |
| `data/characters/` | One JSON file per fencer model: skeleton bone names, body sizes, hit boxes |
| `data/tuning.tres` | Timings and distances |
| `scripts/core/` | Game logic with no visuals: footwork, sword arm, judge, data loading |
| `scripts/input/` | Controller and keyboard input, turned into an `Intent` the fencer reads |
| `scripts/fencer.gd` | Turns the logic into the fencer model, its IK targets and hit boxes |
| `scripts/visual/limb_ik.gd` | Two-bone IK that puts the hands on the grip and the feet on the floor |
| `scripts/match.gd` | The sandbox scene: arena, camera, readout |
| `tests/` | Headless tests |

New weapons and traditions are new data files rather than new code.

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

## Placeholders

Guard positions are measured from the point between the shoulders, so they fit any body.
Turn on `show_hit_boxes` in the tuning file to see the boxes used for hits.

Guard positions, cut paths and hit detection are placeholders for trying out the controls.
The guard names are descriptive until the real guard list is set. Hit detection is geometric for now;
physics-driven bodies and binds come later.
