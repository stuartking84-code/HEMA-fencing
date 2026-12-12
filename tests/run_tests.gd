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

