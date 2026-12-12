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
| Start | Reset the bout |
| Back | Open or close the guard editor |

Player 1 is the first controller, player 2 the second. With one controller, player 2 stands in guard.

Keyboard for player 1: A / D step, arrow keys guard, Q point forward or back, J cut, K thrust, R reset, F1 guard editor.

### Guards

With the right stick let go, the fencer holds Longpoint. Push it up-right for Right Ochs, up-left for
Left Ochs, down-right for Right Pflug and down-left for Left Pflug. Both behaviours can be changed in
the tuning file (`guard_directions`, `neutral_returns_to_center`).

## Guard editor

Press Back (or F1) to open it. The fencer holds the guard being edited and the camera moves round.

| Control | Action |
| --- | --- |
| Left stick | Move the hands forward/back and up/down |
| LB + left stick | Move the hands left/right |
| Right stick | Aim the point |
| Triggers | Roll the blade about its length |
| D-pad up | Arms crossed or not |
| D-pad left / right | Previous / next guard |
| Right stick click | Switch between point-forward and point-back guards |
| X | Change camera view |
| Y | Mirror this guard onto the other side |
| A | Save all guards to `data/styles/liechtenauer_longsword.json` |
| B | Undo unsaved changes to this guard |

Saving works when the game is run from the Godot editor. Commit or send the saved file to keep it.

Keyboard: W/S/A/D hands, Z/C hands left/right, arrow keys aim, Q/E roll, X crossed, [ ] change guard,
Tab point forward/back, V camera, M mirror, Enter save, Backspace undo, F1 leave.

The readout at the top shows each fencer's guard, lead leg and footwork, the gap between the
front feet, and whether each fencer can reach the body standing, with a step, or with a passing step.

## Pose Studio (mouse and keyboard)

A separate tool for posing the fencer, not part of the game. In Godot, open `tools/pose_studio.tscn`
from the FileSystem panel and press **F6** (Run Current Scene).

- Pick a pose on the left. The guards are the ones the game uses; "Other poses" are your own.
- Point at any part of the fencer: it lights up and the bar at the bottom says what dragging it does.
  No bones are shown.
- Left-drag to move it: the sword grip or a hand moves the hands, the blade aims the point, an arm
  swings its elbow, the torso leans, the head tilts, the hips move, a leg points its knee, a foot slides.
  Shift + drag twists the torso or head, or lifts a foot. Q / E (or the slider) rolls the blade.
- Camera: right-drag (or Alt + left-drag) to orbit, middle-drag to pan, wheel to zoom, or the view buttons.
- New, Duplicate, Delete and rename your poses. Mirror swaps left and right. Copy to other side writes
  a mirror image of a left or right guard over the guard on the other side.
- Animations: press New, pick a pose, set the time, press Add key, and repeat. Click a key to edit its
  pose. Play blends from key to key.
- Ctrl + Z undo, Ctrl + S save, Space play, H hide the help. Save writes everything to
  `data/styles/liechtenauer_longsword.json`; the game picks up guard changes straight away.

Poses store the sword (hands, point, roll) and the body: hips, torso, head, which way each elbow and
knee points, and a shift for each foot. Animations are saved under `"animations"` in the same file.

The fencer model is `assets/characters/fencer_simple.glb`, built by `tools/build_simple_fencer.py`
from the rigged upload: real-length arms and one bone per hand and foot.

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
| `scripts/core/pose.gd` | The body part of a pose, and blending between poses |
| `scripts/tools/` | The Pose Studio and the pose library it edits |
| `tools/` | The Pose Studio scene and model build scripts |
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
