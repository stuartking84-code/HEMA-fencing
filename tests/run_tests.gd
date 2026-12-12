extends SceneTree
## Headless tests. Run with:
##   godot --headless --path . --script res://tests/run_tests.gd

const DT := 1.0 / 120.0

var failures := 0
var tuning: Tuning
var style: Dictionary
var weapon: Dictionary
var character: Dictionary

func _initialize() -> void:
	tuning = Tuning.new()
	style = Content.style("liechtenauer_longsword")
	weapon = Content.weapon("longsword")
	character = Content.character("renaissance_man")
	test_advance_step()
	test_retreat_step()
	test_passing_step_by_double_tap()
	test_slow_taps_make_two_steps()
	test_min_gap()
	test_guard_selection_8()
	test_guard_selection_4()
	test_default_guards()
	test_toggle_point()
	test_cut_out_of_distance_misses()
	test_cut_in_distance_hits()
	test_cut_with_step_hits()
	test_cut_into_guard_meets_blade()
	test_thrust_hits()
	test_guard_editor_mirror_and_save()
	test_body_pose_moves_the_body()
	test_pose_library()
	test_animation_keys()
	await test_pose_studio_drags()
	print("\n%s" % ("ALL TESTS PASSED" if failures == 0 else "%d FAILURE(S)" % failures))
	quit(1 if failures > 0 else 0)

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  FAIL ", msg)
		failures += 1

func pair(gap_centres: float) -> Array:
	var a := Fencer.new()
	a.setup("P1", tuning, style, weapon, Color.RED, character)
	a.place(-gap_centres * 0.5, 1)
	var b := Fencer.new()
	b.setup("P2", tuning, style, weapon, Color.BLUE, character)
	b.place(gap_centres * 0.5, -1)
	return [a, b]

func intent(move := 0.0, guard := Vector2.ZERO, cut := false, thrust := false, toggle := false) -> Intent:
	var i := Intent.new()
	i.move_x = move
	i.guard = guard
	i.cut_pressed = cut
	i.thrust_pressed = thrust
	i.toggle_point_pressed = toggle
	return i

func run(a: Fencer, b: Fencer, sa: ScriptedSource, sb: ScriptedSource, frames: int, judge: Judge = null) -> void:
	for n in frames:
		a.tick(sa.poll(DT), DT, b)
		b.tick(sb.poll(DT), DT, a)
		if judge:
			judge.update(a, b, DT)

func free_pair(p: Array) -> void:
	for f in p:
		f.free()

func test_advance_step() -> void:
	print("Advance step")
	var p := pair(4.0)
	var a: Fencer = p[0]
	var s := ScriptedSource.new()
	s.push(intent(1.0), 10)
	s.idle(100)
	var x0 := a.footwork.centre_x()
	run(a, p[1], s, ScriptedSource.new(), 110)
	check(is_equal_approx(a.footwork.centre_x() - x0, tuning.step_length), "one flick moves one step (%.2f m)" % (a.footwork.centre_x() - x0))
	check(a.footwork.lead_left, "same leg stays forward")
	free_pair(p)

func test_retreat_step() -> void:
	print("Retreat step (P2 faces the other way)")
	var p := pair(4.0)
	var b: Fencer = p[1]
	var s := ScriptedSource.new()
	s.push(intent(1.0), 10)  # stick right = away from P1 for P2
	s.idle(100)
	var x0 := b.footwork.centre_x()
	run(p[0], b, ScriptedSource.new(), s, 110)
	check(is_equal_approx(b.footwork.centre_x() - x0, tuning.step_length), "P2 steps back to the right")
	free_pair(p)

func test_passing_step_by_double_tap() -> void:
	print("Passing step")
	var p := pair(5.0)
	var a: Fencer = p[0]
	var s := ScriptedSource.new()
	s.push(intent(1.0), 6)
	s.idle(6)
	s.push(intent(1.0), 6)
	s.idle(150)
	var front0 := a.footwork.front_x()
	run(a, p[1], s, ScriptedSource.new(), 168)
	check(not a.footwork.lead_left, "lead leg switched to the right")
	check(is_equal_approx(a.footwork.front_x() - front0, tuning.pass_length), "front foot moved one pass length")
	free_pair(p)

func test_slow_taps_make_two_steps() -> void:
	print("Two slow flicks")
	var p := pair(6.0)
	var a: Fencer = p[0]
	var s := ScriptedSource.new()
	s.push(intent(1.0), 6)
	s.idle(60)
	s.push(intent(1.0), 6)
	s.idle(120)
	var x0 := a.footwork.centre_x()
	run(a, p[1], s, ScriptedSource.new(), 192)
	check(is_equal_approx(a.footwork.centre_x() - x0, tuning.step_length * 2.0), "two advancing steps")
	check(a.footwork.lead_left, "no pass")
	free_pair(p)

func test_min_gap() -> void:
	print("Cannot walk through the opponent")
	var p := pair(1.6)
	var a: Fencer = p[0]
	var s := ScriptedSource.new()
	for n in 8:
		s.push(intent(1.0), 6)
		s.idle(60)
	run(a, p[1], s, ScriptedSource.new(), 8 * 66)
	var gap: float = p[1].footwork.front_x() - a.footwork.front_x()
	check(gap >= tuning.min_foot_gap - 0.001, "front feet stay at least %.2f m apart (%.2f)" % [tuning.min_foot_gap, gap])
	free_pair(p)

func test_guard_selection_8() -> void:
	print("Guards, 8 directions")
	var t := Tuning.new()
	t.guard_directions = 8
	t.neutral_returns_to_center = false
	var arm := SwordArm.new(t, style, character)
	var cases := {
		Vector2(0, 1): "high", Vector2(1, 1): "high_right", Vector2(1, 0): "right", Vector2(1, -1): "low_right",
		Vector2(0, -1): "low", Vector2(-1, -1): "low_left", Vector2(-1, 0): "left", Vector2(-1, 1): "high_left",
	}
	for v in cases:
		arm.update(v.normalized(), false, false, false, 0.5)
		check(arm.guard_key == cases[v], "stick %s -> %s" % [v, cases[v]])
	arm.update(Vector2.ZERO, false, false, false, 0.5)
	check(arm.guard_key == "high_left", "letting go keeps the guard")

func test_guard_selection_4() -> void:
	print("Guards, 4 directions")
	var t := Tuning.new()
	t.guard_directions = 4
	var arm := SwordArm.new(t, style, character)
	arm.update(Vector2(0.2, 0.9), false, false, false, 0.5)
	check(arm.guard_key == "high_right", "up and slightly right -> high right")
	arm.update(Vector2(-0.9, -0.2), false, false, false, 0.5)
	check(arm.guard_key == "low_left", "left and slightly down -> low left")

func test_default_guards() -> void:
	print("Default guard layout")
	var arm := SwordArm.new(tuning, style, character)
	check(arm.guard_name() == "Longpoint", "starts in Longpoint")
	var cases := { Vector2(1, 1): "Right Ochs", Vector2(-1, 1): "Left Ochs", Vector2(1, -1): "Right Pflug", Vector2(-1, -1): "Left Pflug" }
	for v in cases:
		arm.update(v.normalized(), false, false, false, 0.5)
		check(arm.guard_name() == cases[v], "stick %s -> %s" % [v, cases[v]])
	check(arm.arms_crossed() == false, "Left Pflug: arms not crossed")
	arm.update(Vector2(1, 1).normalized(), false, false, false, 0.5)
	check(arm.arms_crossed(), "Right Ochs: arms crossed")
	arm.update(Vector2.ZERO, false, false, false, 0.5)
	check(arm.guard_name() == "Longpoint", "letting go returns to Longpoint")
	check(arm.hands.distance_to(arm.shoulder) <= arm.reach + 0.001, "hands stay within reach")

func test_toggle_point() -> void:
	print("Point forward or back")
	var arm := SwordArm.new(tuning, style, character)
	arm.update(Vector2.ZERO, true, false, false, 0.5)
	check(arm.mode == "point_back", "click switches to point back")
	check(arm.point.x < 0.0, "the point now aims backwards")
	arm.update(Vector2.ZERO, true, false, false, 0.5)
	check(arm.mode == "point_forward", "click again switches back")

func _cut_bout(gap_centres: float, step_first: bool) -> Array:
	var p := pair(gap_centres)
	var judge := Judge.new(tuning)
	var events: Array[String] = []
	judge.event.connect(func(t): events.append(t))
	var s := ScriptedSource.new()
	if step_first:
		s.push(intent(1.0), 6)
	s.push(intent(0.0, Vector2.ZERO, true))
	s.idle(120)
	# P2 holds Right Pflug, which leaves the line of a cut from Longpoint open.
	var s2 := ScriptedSource.new()
	s2.push(intent(0.0, Vector2(1, -1).normalized()), 200)
	run(p[0], p[1], s, s2, 200, judge)
	free_pair(p)
	return events

func test_cut_out_of_distance_misses() -> void:
	print("Cut from out of distance")
	var events := _cut_bout(2.6, false)
	check(events.is_empty(), "no hit (%s)" % ", ".join(events))

func test_cut_in_distance_hits() -> void:
	print("Cut in distance")
	var events := _cut_bout(1.5, false)
	check(events.size() == 1 and events[0].begins_with("P1 cuts P2"), "P1 lands a cut (%s)" % ", ".join(events))

func test_cut_with_step_hits() -> void:
	print("Cut with a step")
	var events := _cut_bout(1.9, true)
	check(events.size() == 1 and events[0].begins_with("P1 cuts P2"), "a step brings the cut into distance (%s)" % ", ".join(events))

func test_cut_into_guard_meets_blade() -> void:
	print("Cut into Longpoint")
	var p := pair(1.7)
	var judge := Judge.new(tuning)
	var events: Array[String] = []
	judge.event.connect(func(t): events.append(t))
	var s := ScriptedSource.new()
	var ochs := Vector2(1, 1).normalized()
	s.push(intent(0.0, ochs), 30)
	s.push(intent(0.0, ochs, true))
	s.push(intent(0.0, ochs), 120)
	# P1 cuts from Right Ochs into P2's Longpoint, which holds the centre line.
	var s2 := ScriptedSource.new()
	s2.idle(200)
	run(p[0], p[1], s, s2, 200, judge)
	check(events.size() >= 1 and events[0] == "Blades meet", "the blades meet first (%s)" % ", ".join(events))
	check(not events.any(func(e): return e.begins_with("P1 cuts")), "the cut does not land")
	free_pair(p)

func test_thrust_hits() -> void:
	print("Thrust in distance")
	var p := pair(1.6)
	var judge := Judge.new(tuning)
	var events: Array[String] = []
	judge.event.connect(func(t): events.append(t))
	var s := ScriptedSource.new()
	s.push(intent(0.0, Vector2.ZERO, false, true))
	s.idle(120)
	var s2 := ScriptedSource.new()
	s2.push(intent(0.0, Vector2(1, -1).normalized()), 200)
	run(p[0], p[1], s, s2, 200, judge)
	check(events.size() == 1 and events[0].begins_with("P1 thrusts P2"), "P1 lands a thrust (%s)" % ", ".join(events))
	free_pair(p)

func test_guard_editor_mirror_and_save() -> void:
	print("Guard editor")
	var st: Dictionary = style.duplicate(true)
	var f := Fencer.new()
	f.setup("P1", tuning, st, weapon, Color.RED, character)
	f.place(0.0, 1)
	var path := "user://test_guards.json"
	var ed := GuardEditor.new(f, st, path)
	ed.open()
	ed.key = "low_right"
	ed.guard()["hands"] = [0.2, -0.35, 0.21]
	ed.guard()["roll"] = 75
	ed._mirror()
	var left: Dictionary = st["guards"]["point_forward"]["low_left"]
	check(is_equal_approx(float(left["hands"][2]), -0.21), "mirror flips the hands to the left")
	check(is_equal_approx(float(left["roll"]), -75.0), "mirror flips the roll")
	ed._save()
	var saved := Content.load_json(path)
	check(saved["guards"]["point_forward"]["low_right"]["roll"] == 75.0, "save writes the guard file")
	ed.guard()["roll"] = 10
	ed._revert()
	check(ed.guard()["roll"] == 75.0, "undo restores the saved guard")
	ed._show()
	check(f.sword.guard_key == "low_right" and is_equal_approx(f.sword.roll, 75.0), "the fencer shows the guard being edited")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	f.free()


func test_body_pose_moves_the_body() -> void:
	print("Whole-body poses")
	var st: Dictionary = style.duplicate(true)
	var f := Fencer.new()
	f.setup("P1", tuning, st, weapon, Color.RED, character)
	f.place(0.0, 1)
	var g: Dictionary = st["guards"]["point_forward"]["center"].duplicate(true)
	f.sword.show_pose(g)
	var sh0 := f.shoulder_point(1.0)
	var lf0 := f.ankle_point(true)
	g["torso"] = [0, 0, -20]
	g["hips"] = [0, -0.1, 0]
	g["foot_left"] = [-0.1, 0, -0.05]
	g["elbow_right"] = [0, 1, 0]
	f.sword.show_pose(g)
	var sh1 := f.shoulder_point(1.0)
	check(sh1.x > sh0.x + 0.05, "leaning the torso forward brings the shoulders forward")
	check(sh1.y < sh0.y - 0.1, "lowering the hips lowers the shoulders")
	check(f.ankle_point(true).distance_to(lf0 + Vector3(-0.1, 0, -0.05)) < 0.001, "a foot offset moves the foot")
	var j := f.joints()
	check((j["right_elbow"] as Vector3).y > (j["right_shoulder"] as Vector3).y - 0.05, "the elbow goes where it is told to point")
	var boxes := f.hit_boxes()
	var torso_box: Dictionary = boxes.filter(func(b): return b["name"] == "torso")[0]
	check((torso_box["transform"] as Transform3D).origin.y < 1.0, "the torso hit box follows the body")
	f.free()

func test_pose_library() -> void:
	print("Pose library")
	var st: Dictionary = style.duplicate(true)
	var lib := PoseLibrary.new(st, "user://test_poses.json")
	var longpoint := { "kind": "guard", "mode": "point_forward", "key": "center" }
	var ref := lib.new_pose(lib.get_pose(longpoint), "Zornhut test")
	check(lib.has(ref) and lib.display_name(ref) == "Zornhut test", "new pose is made with its name")
	var copy := lib.duplicate_pose(ref)
	check(copy["key"] != ref["key"] and lib.display_name(copy) == "Zornhut test copy", "duplicate makes a separate copy")
	lib.rename(copy, "Vom Tag")
	check(lib.display_name(copy) == "Vom Tag", "rename")
	check(not lib.delete(longpoint), "guards cannot be deleted")
	check(lib.delete(copy) and not lib.has(copy), "own poses can be deleted")
	var p := lib.get_pose(ref)
	p["hands"] = [0.3, 0.1, 0.2]
	p["roll"] = 40.0
	p["torso"] = [5, 10, -8]
	p["elbow_left"] = [0, -1, -0.3]
	var before := PoseLibrary.complete(p)
	PoseLibrary.mirror(p)
	check(is_equal_approx(float(p["hands"][2]), -0.2) and is_equal_approx(float(p["roll"]), -40.0), "mirror flips the sword")
	check(is_equal_approx(float(p["elbow_right"][2]), 0.3) and is_equal_approx(float(p["torso"][1]), -10.0), "mirror swaps elbows and twist")
	PoseLibrary.mirror(p)
	check(JSON.stringify(PoseLibrary.complete(p)) == JSON.stringify(before), "mirroring twice gives the pose back")
	var ochs := { "kind": "guard", "mode": "point_forward", "key": "high_right" }
	var other := lib.mirror_to_other_side(ochs)
	check(other.get("key", "") == "high_left" and lib.display_name(other) == "Left Ochs", "copy to other side keeps the other guard's name")
	check(lib.save(), "save")
	var saved := Content.load_json(lib.path)
	check(saved["poses"].has(ref["key"]), "saved file holds the new pose")
	lib.get_pose(ref)["roll"] = 99.0
	lib.reload()
	check(is_equal_approx(float(lib.get_pose(ref)["roll"]), 40.0), "revert reads the saved file again")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(lib.path))

func test_animation_keys() -> void:
	print("Animations")
	var st: Dictionary = style.duplicate(true)
	var lib := PoseLibrary.new(st, "user://test_anim.json")
	var a := lib.get_pose({ "kind": "guard", "mode": "point_forward", "key": "high_right" })
	var b := lib.get_pose({ "kind": "guard", "mode": "point_forward", "key": "center" })
	var id := lib.new_animation("Zornhau")
	check(lib.add_key(id, 0.5, b) == 0, "first key")
	check(lib.add_key(id, 0.0, a) == 0, "an earlier key goes first")
	check(lib.duration(id) == 0.5, "duration is the last key's time")
	var mid := lib.sample(id, 0.25)
	var ha: Array = a["hands"]
	var hb: Array = b["hands"]
	check(is_equal_approx(float(mid["hands"][0]), (float(ha[0]) + float(hb[0])) * 0.5), "half way between keys is half way between poses")
	check(is_equal_approx(float(lib.sample(id, 9.0)["roll"]), float(b.get("roll", 0.0))), "after the end it holds the last key")
	var i := lib.set_key_time(id, 0, 0.8)
	check(i == 1 and lib.duration(id) == 0.8, "moving a key in time re-orders the keys")
	lib.delete_key(id, 0)
	check(lib.keys(id).size() == 1, "delete key")
	check(lib.delete_animation(id), "delete animation")

func test_pose_studio_drags() -> void:
	print("Pose Studio")
	var studio: Node3D = (load("res://tools/pose_studio.tscn") as PackedScene).instantiate()
	root.add_child(studio)
	await process_frame
	await process_frame
	studio.library.path = "user://test_studio.json"
	studio.select_pose({ "kind": "pose", "key": studio.library.new_pose(studio.current, "Drag test")["key"] })
	var ids: Array = studio.PARTS.map(func(p): return p[0])
	var cam: Camera3D = studio.camera
	var drag_part := func(part: String, by: Vector2, shift := false) -> void:
		var j: Dictionary = studio.fencer.joints()
		var pa: Array = studio.PARTS[ids.find(part)]
		var at := cam.unproject_position(((j[pa[1]] as Vector3) + (j[pa[2]] as Vector3)) * 0.5)
		studio.begin_drag(ids.find(part), at)
		studio.drag_to(at + by, shift)
		studio.drag = -1
	var h0: Array = studio.current["hands"].duplicate()
	drag_part.call("grip", Vector2(0, -60))
	check(float(studio.current["hands"][1]) > float(h0[1]) + 0.02, "dragging the grip up raises the hands")
	drag_part.call("torso", Vector2(60, 0))
	check(absf(float(studio.current["torso"][2])) > 3.0, "dragging the torso leans it")
	drag_part.call("right_forearm", Vector2(0, -80))
	check(float(studio.current["elbow_right"][1]) > -0.4, "dragging the arm raises the elbow")
	drag_part.call("left_foot", Vector2(-80, 0))
	check(Vector3(studio.current["foot_left"][0], 0, studio.current["foot_left"][2]).length() > 0.02, "dragging a foot moves it")
	drag_part.call("blade", Vector2(0, -100))
	check(float(studio.current["point"][1]) > 0.1, "dragging the blade up raises the point")
	var before: Array = studio.current["point"].duplicate()
	studio.undo()
	check(studio.current["point"] != before, "undo takes back the last drag")
	check(studio.pick(Vector2(-500, -500)) == -1, "nothing is picked off the fencer")
	studio.queue_free()
