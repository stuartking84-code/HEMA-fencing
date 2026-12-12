class_name PoseLibrary
extends RefCounted
## The poses and animations kept in a style file, and everything the Pose Studio does to them.
## Pure data, so it can be tested headless.
##
## A pose is a dictionary: { name, hands, point, roll } for the sword plus the body fields in Pose.
## Guards live in style["guards"][mode][key] and are the ones the game uses.
## Other poses live in style["poses"][key]. Animations live in style["animations"][key]:
##   { name, loop, keys: [ { t, pose } ] } with keys sorted by time.
## A "ref" says where a pose lives: { kind: "guard", mode, key }, { kind: "pose", key }
## or { kind: "key", anim, index }.

const GROUPS := [["point_forward", "Point-forward guards"], ["point_back", "Point-back guards"]]

var style: Dictionary
var path: String
var shoulder := Vector3(0.0, 1.27, 0.0)

func _init(p_style: Dictionary, p_path: String) -> void:
	style = p_style
	path = p_path
	if not style.has("poses"):
		style["poses"] = {}
	if not style.has("animations"):
		style["animations"] = {}

# --- Poses ----------------------------------------------------------------------

## Every pose in list order: [{ header } or { ref, label }].
func entries() -> Array:
	var out := []
	for g in GROUPS:
		out.append({ "header": g[1] })
		var guards: Dictionary = style["guards"].get(g[0], {})
		for key in guards:
			out.append({ "ref": { "kind": "guard", "mode": g[0], "key": key }, "label": str(guards[key].get("name", key)) })
	out.append({ "header": "Other poses" })
	for key in style["poses"]:
		out.append({ "ref": { "kind": "pose", "key": key }, "label": str(style["poses"][key].get("name", key)) })
	return out

func get_pose(ref: Dictionary) -> Dictionary:
	match ref.get("kind", ""):
		"guard":
			return style["guards"][ref["mode"]][ref["key"]]
		"pose":
			return style["poses"][ref["key"]]
		"key":
			var keys: Array = style["animations"][ref["anim"]]["keys"]
			return keys[ref["index"]]["pose"]
	return {}

func has(ref: Dictionary) -> bool:
	match ref.get("kind", ""):
		"guard":
			return style["guards"].has(ref["mode"]) and style["guards"][ref["mode"]].has(ref["key"])
		"pose":
			return style["poses"].has(ref["key"])
		"key":
			return style["animations"].has(ref["anim"]) and int(ref["index"]) < (style["animations"][ref["anim"]]["keys"] as Array).size()
	return false

func display_name(ref: Dictionary) -> String:
	if ref.get("kind", "") == "key":
		var a: Dictionary = style["animations"][ref["anim"]]
		return "%s, key %d" % [a.get("name", ref["anim"]), int(ref["index"]) + 1]
	return str(get_pose(ref).get("name", "?"))

## A complete pose: every field filled in, so it can be copied and edited freely.
static func complete(g: Dictionary) -> Dictionary:
	var out := g.duplicate(true)
	if not out.has("hands"):
		out["hands"] = [0.5, -0.1, 0.0]
	if not out.has("point"):
		out["point"] = [1.0, 0.0, 0.0]
	out["roll"] = float(out.get("roll", 0.0))
	Pose.write_body(out, Pose.body_from(out))
	return out

func _unique_key(base: String) -> String:
	var k := base
	var n := 2
	while style["poses"].has(k):
		k = "%s_%d" % [base, n]
		n += 1
	return k

static func _slug(text: String) -> String:
	var s := ""
	for c in text.to_lower():
		s += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	while "__" in s:
		s = s.replace("__", "_")
	s = s.strip_edges().trim_prefix("_").trim_suffix("_")
	return s if s != "" else "pose"

## A new pose, starting from the one given (or the default guard).
func new_pose(from: Dictionary, name: String = "New pose") -> Dictionary:
	var p := complete(from)
	p["name"] = name
	p.erase("crossed")
	var key := _unique_key(_slug(name))
	style["poses"][key] = p
	return { "kind": "pose", "key": key }

func duplicate_pose(ref: Dictionary) -> Dictionary:
	return new_pose(get_pose(ref), "%s copy" % display_name(ref))

func rename(ref: Dictionary, name: String) -> void:
	if ref.get("kind", "") in ["guard", "pose"] and name.strip_edges() != "":
		get_pose(ref)["name"] = name.strip_edges()

## Only your own poses can be deleted. Guards are slots the game uses.
func can_delete(ref: Dictionary) -> bool:
	return ref.get("kind", "") == "pose"

func delete(ref: Dictionary) -> bool:
	if not can_delete(ref):
		return false
	return style["poses"].erase(ref["key"])

## Swaps left and right, in place.
static func mirror(g: Dictionary) -> void:
	var b := Pose.body_from(g)
	var h: Array = g["hands"]
	var p: Array = g["point"]
	g["hands"] = [h[0], h[1], -float(h[2])]
	g["point"] = [p[0], p[1], -float(p[2])]
	g["roll"] = -float(g.get("roll", 0.0))
	var f := func(v: Vector3) -> Vector3: return Vector3(v.x, v.y, -v.z)
	var t := func(v: Vector3) -> Vector3: return Vector3(-v.x, -v.y, v.z)
	var m := {
		"hips": f.call(b["hips"]),
		"torso": t.call(b["torso"]),
		"head": t.call(b["head"]),
		"elbow_left": f.call(b["elbow_right"]),
		"elbow_right": f.call(b["elbow_left"]),
		"knee_left": f.call(b["knee_right"]),
		"knee_right": f.call(b["knee_left"]),
		"foot_left": f.call(b["foot_right"]),
		"foot_right": f.call(b["foot_left"]),
	}
	Pose.write_body(g, m)
	g.erase("crossed")

## For a left or right guard: the guard on the other side, or {} if there is none.
func other_side(ref: Dictionary) -> Dictionary:
	if ref.get("kind", "") != "guard":
		return {}
	var key: String = ref["key"]
	var other := key.replace("right", "left") if "right" in key else key.replace("left", "right")
	if other == key or not style["guards"][ref["mode"]].has(other):
		return {}
	return { "kind": "guard", "mode": ref["mode"], "key": other }

## Writes a mirror image of this guard over the guard on the other side.
func mirror_to_other_side(ref: Dictionary) -> Dictionary:
	var o := other_side(ref)
	if o.is_empty():
		return {}
	var target := get_pose(o)
	var name: String = target.get("name", o["key"])
	var copy := complete(get_pose(ref))
	mirror(copy)
	target.clear()
	target.merge(copy)
	target["name"] = name
	return o

## Puts a pose back to a saved copy, keeping the same dictionary.
static func restore(target: Dictionary, copy: Dictionary) -> void:
	target.clear()
	target.merge(copy.duplicate(true))

## Sets the body back to the defaults, keeping the sword where it is.
static func reset_body(g: Dictionary) -> void:
	for f in Pose.FIELDS:
		g.erase(f)
	g.erase("crossed")
	Pose.write_body(g, Pose.defaults())

# --- Animations -----------------------------------------------------------------

func animation_ids() -> Array:
	return (style["animations"] as Dictionary).keys()

func animation(id: String) -> Dictionary:
	return style["animations"].get(id, {})

func new_animation(name: String = "New animation") -> String:
	var base := _slug(name)
	var id := base
	var n := 2
	while style["animations"].has(id):
		id = "%s_%d" % [base, n]
		n += 1
	style["animations"][id] = { "name": name, "loop": false, "keys": [] }
	return id

func rename_animation(id: String, name: String) -> void:
	if style["animations"].has(id) and name.strip_edges() != "":
		style["animations"][id]["name"] = name.strip_edges()

func delete_animation(id: String) -> bool:
	return style["animations"].erase(id)

func keys(id: String) -> Array:
	return animation(id).get("keys", [])

func duration(id: String) -> float:
	var k := keys(id)
	return 0.0 if k.is_empty() else float(k[-1]["t"])

## Adds a key holding a copy of the pose, at time t. Returns its index.
func add_key(id: String, t: float, pose: Dictionary) -> int:
	var k := keys(id)
	var p := complete(pose)
	p.erase("name")
	p.erase("crossed")
	var entry := { "t": snappedf(maxf(t, 0.0), 0.01), "pose": p }
	# A key at the same time is replaced.
	for i in k.size():
		if is_equal_approx(float(k[i]["t"]), entry["t"]):
			k[i] = entry
			return i
	k.append(entry)
	return _sort(id, entry)

func delete_key(id: String, index: int) -> void:
	var k := keys(id)
	if index >= 0 and index < k.size():
		k.remove_at(index)

## Moves a key in time. Returns its new index.
func set_key_time(id: String, index: int, t: float) -> int:
	var k := keys(id)
	var entry: Dictionary = k[index]
	entry["t"] = snappedf(maxf(t, 0.0), 0.01)
	return _sort(id, entry)

func _sort(id: String, entry: Dictionary) -> int:
	var k := keys(id)
	k.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	return k.find(entry)

## The pose at time t, blended between the keys either side.
func sample(id: String, t: float) -> Dictionary:
	var k := keys(id)
	if k.is_empty():
		return {}
	if animation(id).get("loop", false) and duration(id) > 0.0:
		t = fmod(t, duration(id))
	if t <= float(k[0]["t"]):
		return complete(k[0]["pose"])
	for i in range(1, k.size()):
		var t1 := float(k[i]["t"])
		if t <= t1:
			var t0 := float(k[i - 1]["t"])
			var f := 1.0 if t1 <= t0 else (t - t0) / (t1 - t0)
			return Pose.blend(complete(k[i - 1]["pose"]), complete(k[i]["pose"]), f)
	return complete(k[-1]["pose"])

## The key exactly at time t, or -1.
func key_at(id: String, t: float) -> int:
	var k := keys(id)
	for i in k.size():
		if absf(float(k[i]["t"]) - t) < 0.005:
			return i
	return -1

# --- Saving ---------------------------------------------------------------------

func save() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(style, "  ", false) + "\n")
	f.close()
	return true

## Throws away unsaved changes by reading the file again.
func reload() -> void:
	var saved := Content.load_json(path)
	if saved.is_empty():
		return
	style.clear()
	style.merge(saved)
	if not style.has("poses"):
		style["poses"] = {}
	if not style.has("animations"):
		style["animations"] = {}
