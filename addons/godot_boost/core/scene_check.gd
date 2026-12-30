extends RefCounted
## Finds what is broken in scenes: first in their text, then by loading them in another process.

const GodotText := preload("godot_text.gd")
const Output := preload("output.gd")
const Runner := preload("runner.gd")
const SCENE_MARK := "GODOT_BOOST_SCENE "
const DONE_MARK := "GODOT_BOOST_CHECK_DONE"
const BROKEN_SCRIPT_MARK := "GODOT_BOOST_BROKEN_SCRIPT"


static func run(scenes: PackedStringArray, seconds: float) -> String:
	var note := Runner.ensure_class_cache()
	var issues: Array[Dictionary] = []
	for path in scenes:
		if path.get_extension() == "tscn":
			for message in check_text(FileAccess.get_file_as_string(path)):
				issues.append(_issue(message, path))

	var list := Runner.work_dir().path_join("scenes.txt")
	var file := FileAccess.open(list, FileAccess.WRITE)
	file.store_string("\n".join(scenes))
	file.close()
	var result := Runner.run_helper("check_scenes.gd", [list], seconds)
	# What comes after the end is only about closing Godot.
	var output := Output.strip_ansi(result.output)
	var is_done := DONE_MARK in output
	var parts := output.get_slice(DONE_MARK, 0).split(SCENE_MARK)
	for index in parts.size():
		# The first part has what the autoloads printed.
		issues.append_array(_read_issues(parts[index], parts[index].get_slice("\n", 0) if index else ""))

	issues = _without_repeated(issues)
	var text := Output.format_issues(issues)
	if not is_done:
		var last := parts[-1].get_slice("\n", 0) if parts.size() > 1 else "the first scene"
		return "Error: %sThe check stopped at %s%s. Issues until then:\n%s\n\nOutput:\n%s" % [
				note, last, " (timed out)" if result.timed_out else ", because Godot closed", text if text else "none", Output.tail(result.output, 20)]
	if issues.is_empty():
		return "%sOK: %d scene(s) load without problems." % [note, scenes.size()]
	var hint := ""
	if issues.any(_needs_import):
		hint = "\nSome of these files exist but are not imported. Run import_project, then check again."
	return "%sChecked %d scene(s), %d issue(s):\n%s%s" % [note, scenes.size(), issues.size(), text, hint]


## Mistakes in the text of a scene that Godot ignores, or reports without saying what is wrong.
static func check_text(text: String) -> PackedStringArray:
	var problems := PackedStringArray()
	var use_regex := RegEx.create_from_string("(Ext|Sub)Resource\\(\\s*\"?([^\")\\s]+)\"?\\s*\\)")
	var declared := {}
	var reported := {}
	var nodes := {}
	var unique_ids := {}
	for section in GodotText.parse(text):
		var attrs: Dictionary = section.attrs
		for raw: String in attrs.values() + section.props.values():
			for m in use_regex.search_all(raw):
				var key := "%s_resource %s" % [m.get_string(1).to_lower(), m.get_string(2)]
				if not declared.has(key) and not reported.has(key):
					reported[key] = true
					problems.append("%s is used, but not declared before that." % m.get_string())
		if section.name in ["ext_resource", "sub_resource"]:
			var id := GodotText.unquote(attrs.get("id", ""))
			var key := "%s %s" % [section.name, id]
			if declared.has(key):
				problems.append("Two %s sections have the id \"%s\"." % [section.name, id])
			declared[key] = true
		# Without a type or an instance, it only changes a node that comes from another scene.
		elif section.name == "node" and (attrs.has("type") or attrs.has("instance")):
			var name := GodotText.unquote(attrs.get("name", ""))
			var parent := GodotText.unquote(attrs.get("parent", ""))
			var path := name if parent in ["", "."] else parent + "/" + name
			if attrs.has("parent"):
				if nodes.has(path):
					problems.append("Two nodes have the path \"%s\"." % path)
				nodes[path] = true
			if attrs.has("unique_id"):
				if unique_ids.has(attrs.unique_id):
					problems.append("%s and %s have the same unique_id, %s." % [unique_ids[attrs.unique_id], path, attrs.unique_id])
				unique_ids[attrs.unique_id] = path
	return problems


static func _read_issues(output: String, scene: String) -> Array[Dictionary]:
	# Without rendering, Godot complains about materials that are fine.
	var issues := Output.parse_issues(output).filter(
			func(issue: Dictionary) -> bool: return not issue.location.begins_with("servers/rendering/dummy/"))
	for issue in issues:
		issue.trace = PackedStringArray(Array(issue.trace).filter(
				func(frame: String) -> bool: return not "godot_boost/server/" in frame))
		# Without a place in the project, the scene is the useful one.
		if scene and not issue.location.begins_with("res://") and issue.trace.is_empty():
			issue.location = scene
	# These only say that something failed, which the other issues explain.
	var vague := "Failed to load script|Failed loading resource|The scene could not be"
	var has_broken_script := BROKEN_SCRIPT_MARK in output
	if has_broken_script:
		# Without its script, a node has none of the signals, methods and properties in it.
		vague += "|Failed to get property|Cannot connect to|In Object of type .*nonexistent signal|Cannot set object script"
	var vague_regex := RegEx.create_from_string("^(%s)" % vague)
	var specific := issues.filter(func(issue: Dictionary) -> bool: return not vague_regex.search(issue.message))
	# The errors of a script appear only in the first scene that uses it.
	return specific if specific or has_broken_script else issues


static func _without_repeated(issues: Array[Dictionary]) -> Array[Dictionary]:
	var seen := {}
	return issues.filter(func(issue: Dictionary) -> bool:
		var key := "%s|%s" % [issue.location, issue.message]
		var is_new := not seen.has(key)
		seen[key] = true
		return is_new)


static func _needs_import(issue: Dictionary) -> bool:
	if "res://.godot/imported/" in issue.message:
		return true
	var m := RegEx.create_from_string("No loader found for resource: (res://.+?)(?: \\(expected type|\\.?$)").search(issue.message)
	return m != null and FileAccess.file_exists(m.get_string(1))


static func _issue(message: String, location: String) -> Dictionary:
	return {"level": "ERROR", "message": message, "location": location, "trace": PackedStringArray()}
