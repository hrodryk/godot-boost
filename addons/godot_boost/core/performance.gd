extends RefCounted
## Measures what a scene costs, from several views and in several states, and compares it with earlier measures.

const Runner := preload("runner.gd")
const Pictures := preload("pictures.gd")
const MAX_VIEWS := 40
## A time counts as changed when it differs by more than this part of it, and by more than this many milliseconds.
## The same scene gives times this far apart from one run to the next.
const TIME_TOLERANCE := 0.15
const TIME_TOLERANCE_MS := 0.1
const COLUMNS: Array[Array] = [
	["GPU ms", "gpu_ms"], ["CPU drawing ms", "cpu_ms"], ["Draw calls", "draw_calls"], ["of them shadows", "shadow_calls"],
	["Objects", "objects"], ["Triangles", "triangles"],
]


## Each state has a name and a source, which can be empty.
static func run(args: Dictionary, states: Array[Dictionary]) -> String:
	var views := Pictures.views_of(args)
	var problem := _check(args, views, states)
	if problem:
		return "Error: " + problem
	var files: Array[Dictionary] = []
	for state in states:
		# The empty name is for the running game.
		var names := {"": state.name}
		for view: Dictionary in views:
			names[view.name] = ["%s, %s" % [state.name, view.name] if state.name else view.name]
		files.append(names)
	var measures := Runner.work_dir().path_join("measures.json")
	DirAccess.remove_absolute(measures)
	var result := Pictures.play("performance", args, views, states, files, {"frames": 1, "step": 1, "samples": args.frames, "save_to": measures})
	var outcome := Pictures.read_outcome(result, states, args.seconds, "measures")
	if outcome.error:
		return "Error: " + outcome.error
	var now: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(measures))
	now["scene"] = args.scene
	DirAccess.remove_absolute(measures)
	var earlier: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_path(args.compare_to))) if args.compare_to else {}
	FileAccess.open(_path(args.save_as), FileAccess.WRITE).store_string(JSON.stringify(now))
	return result.note + _report(args, files, now, earlier, "GODOT_BOOST_STUDIO" in result.output) + outcome.issues


static func _check(args: Dictionary, views: Array, states: Array[Dictionary]) -> String:
	if not Pictures.is_set_name(args.save_as):
		return "save_as is used as a file name. Use letters, numbers, - and _."
	if args.compare_to:
		if args.compare_to == args.save_as:
			return "save_as and compare_to must be different, or the earlier measures would be replaced."
		if not Pictures.is_set_name(args.compare_to) or not FileAccess.file_exists(_path(args.compare_to)):
			var sets := Array(DirAccess.get_files_at(_root())).map(func(f: String) -> String: return f.get_basename())
			return "There are no measures called \"%s\". Available: %s" % [args.compare_to, ", ".join(sets) if sets else "none"]
	if views.size() * states.size() > MAX_VIEWS:
		return "%d views in %d states are too many. The limit is %d in all." % [views.size(), states.size(), MAX_VIEWS]
	return Pictures.check_views(views, states)


static func _report(args: Dictionary, files: Array[Dictionary], now: Dictionary, earlier: Dictionary, has_studio: bool) -> String:
	var lines := PackedStringArray(["Performance of %s, saved as \"%s\". %d x %d pixels, %s, %s. Times are the middle one of %d frames." % [
		args.scene, args.save_as, now.size[0], now.size[1], now.method, now.card, args.frames]])
	if now.size[0] != args.width or now.size[1] != args.height:
		lines.append("The window did not get the size asked for, which was %d x %d." % [args.width, args.height])
	if earlier:
		for key: String in ["scene", "method", "card", "size"]:
			if earlier[key] != now[key]:
				lines.append("CAREFUL: \"%s\" was measured with another %s: %s." % [args.compare_to, key, earlier[key]])
		lines.append("Each value is shown as \"%s\" → \"%s\". Times that changed too little to be sure are marked with ≈." % [args.compare_to, args.save_as])
	var old: Dictionary = earlier.get("results", {})
	lines.append("\n| View | %s |" % " | ".join(COLUMNS.map(func(c: Array) -> String: return c[0])))
	lines.append("|---".repeat(COLUMNS.size() + 1) + "|")
	var missing := PackedStringArray()
	var has_gpu_time := false
	for names in files:
		for view: String in names:
			if view.is_empty():
				continue
			var title: String = names[view][0]
			var values: Dictionary = now.results[title]
			if earlier and not old.has(title):
				missing.append(title)
			has_gpu_time = has_gpu_time or values.gpu_ms > 0.0
			lines.append("| %s | %s |" % [title, " | ".join(COLUMNS.map(func(c: Array) -> String: return _compare(old.get(title, {}), values, c[1])))])
	if not has_gpu_time:
		lines.append("\nThis graphics card or rendering method does not report its time. Compare the draw calls and triangles.")
	if missing:
		lines.append("\nNot in \"%s\": %s." % [args.compare_to, ", ".join(missing)])

	for names in files:
		var state: String = names[""]
		var values: Dictionary = now.results[state]
		var before: Dictionary = old.get(state, {})
		var show := func(key: String) -> String: return _compare(before, values, key)
		lines.append("\n%s:" % ("State %s" % state if state else "The running game"))
		lines.append("- _process(), animations and timers: %s ms, worst frame %.2f ms" % [show.call("process_ms"), values.process_worst_ms])
		lines.append("- _physics_process(): %s ms, worst frame %.2f ms" % [show.call("physics_process_ms"), values.physics_process_worst_ms])
		lines.append("- Physics and navigation engines: %s ms, worst frame %.2f ms" % [show.call("physics_engine_ms"), values.physics_engine_worst_ms])
		lines.append("- Video memory: %s MB, of which textures %s MB" % [show.call("video_mb"), show.call("texture_mb")])
		lines.append("- Nodes: %s" % show.call("nodes"))
		if values.mesh_nodes:
			lines.append("- Visible MeshInstance3D: %s, with %s different meshes and %s different materials" % [show.call("mesh_nodes"), show.call("meshes"), show.call("materials")])
		if values.lights:
			lines.append("- Lights in 3D: %s, of which %s with shadows" % [show.call("lights"), show.call("shadow_lights")])
		if values.get("changed_scene"):
			lines.append("- CAREFUL: the game changed to another scene while it was measured.")
	if has_studio:
		lines.append("\nThe scene has no camera, light or environment, so a plain light was added, and is part of the cost.")
	lines.append("\nA frame has 16.7 ms at 60 FPS. This is a debug run on this computer: use it to compare, and not as the speed that players get.")
	return "\n".join(lines)


static func _compare(before: Dictionary, after: Dictionary, key: String) -> String:
	var value: float = after[key]
	var text := _format(key, value)
	if not before.has(key):
		return text
	var old: float = before[key]
	var old_text := _format(key, old)
	if key.ends_with("_ms"):
		if absf(value - old) <= maxf(TIME_TOLERANCE_MS, maxf(old, value) * TIME_TOLERANCE):
			return "%s ≈ %s" % [old_text, text]
	elif old_text == text:
		return text
	return "%s → %s%s" % [old_text, text, " (%+d%%)" % roundi((value / old - 1.0) * 100.0) if old > 0.0 else ""]


static func _format(key: String, value: float) -> String:
	if key.ends_with("_ms"):
		return "%.2f" % value
	return "%.1f" % value if key.ends_with("_mb") else str(int(value))


static func _path(name: String) -> String:
	return _root().path_join(name + ".json")


static func _root() -> String:
	var dir := Runner.work_dir().path_join("performance")
	DirAccess.make_dir_recursive_absolute(dir)
	return dir
