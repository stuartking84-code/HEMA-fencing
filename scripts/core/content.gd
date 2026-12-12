class_name Content
extends RefCounted
## Loads weapons and styles from the data folder.
## New weapons and traditions are new JSON files, not new code.

static func load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cannot open %s" % path)
		return {}
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Bad JSON in %s" % path)
		return {}
	return data

static func style(id: String) -> Dictionary:
	return load_json("res://data/styles/%s.json" % id)

static func weapon(id: String) -> Dictionary:
	return load_json("res://data/weapons/%s.json" % id)

static func character(id: String) -> Dictionary:
	return load_json("res://data/characters/%s.json" % id)

static func tuning() -> Tuning:
	var path := "res://data/tuning.tres"
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Tuning:
			return t
	return Tuning.new()
