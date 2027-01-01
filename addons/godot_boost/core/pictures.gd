extends RefCounted
## Takes pictures of a scene from several views and in several states, and compares them with earlier ones.

const Project := preload("project.gd")
const Runner := preload("runner.gd")
const Output := preload("output.gd")
const MAX_PICTURES := 40
## More pictures than this are only listed, because each one takes room in the agent's context.
const MAX_SHOWN := 8
const MAX_SHOWN_WIDTH := 1568
## A difference up to this, from 0 to 255, does not count as a change.
const TOLERANCE := 8.0
## The pictures are compared in this many parts.
const PARTS := Vector2i(16, 9)


## Each state has a name and a source, which can be empty. Returns {text, images}, where each image is {title, data}.
static func run(args: Dictionary, states: Array[Dictionary]) -> Dictionary:
	var views: Array = args.views if args.views else [{"name": "game", "node": "", "position": [], "look_at": [], "zoom": 1.0}]
	var problem := _check(args, views, states)
	if problem:
		return _error(problem)

	var folder := _root().path_join(args.save_as)
	Runner._remove_recursive(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	var pictures: Array[Dictionary] = []
	var job_states: Array[Dictionary] = []
	for index in states.size():
		var state := states[index]
		var files := {}
		for view: Dictionary in views:
			var title: String = "%s, %s" % [state.name, view.name] if state.name else view.name
			files[view.name] = folder.path_join(_file_name(title))
			pictures.append({"title": title, "file": files[view.name]})
		var script := ""
		if state.source:
			script = Runner.work_dir().path_join("state_%d.gd" % index)
			_write(script, state.source)
		job_states.append({"name": state.name, "script": script, "files": files})

	var note := Runner.ensure_class_cache()
	var job := Runner.work_dir().path_join("pictures.json")
	_write(job, JSON.stringify({
		"scene": args.scene, "views": views, "states": job_states,
		"wait": args.wait, "width": args.width, "height": args.height,
	}))
	# With a fixed frame rate, the same moment of the game is in the picture every time.
	var command := PackedStringArray([
		"--path", ProjectSettings.globalize_path("res://"), "--windowed", "--resolution", "%dx%d" % [args.width, args.height],
		"--fixed-fps", "60", "--disable-vsync", "--audio-driver", "Dummy",
		"-s", Project.ADDON_DIR.path_join("server/pictures.gd"), "--", job,
	])
	# With its own user:// folder, the game cannot change the player's save. The path is short because
	# Godot keeps its shader cache there, in names so long that Windows would refuse them.
	var result: Dictionary = Runner.run_all([{
		"args": command, "log_name": "pictures.log",
		"data_root": OS.get_temp_dir(), "data_name": "gboost-%d" % OS.get_process_id(),
	}], args.seconds)[0]
	for state in job_states:
		if state.script:
			DirAccess.remove_absolute(state.script)
	DirAccess.remove_absolute(job)
	return _report(args, pictures, states, result, note)


static func _check(args: Dictionary, views: Array, states: Array[Dictionary]) -> String:
	if args.save_as.is_empty() or args.save_as != args.save_as.validate_filename() or args.save_as.begins_with("."):
		return "save_as is used as a folder name. Use letters, numbers, - and _."
	if args.compare_to:
		if args.compare_to == args.save_as:
			return "save_as and compare_to must be different, or the earlier pictures would be replaced."
		var sets := DirAccess.get_directories_at(_root())
		if not args.compare_to in sets:
			return "There are no pictures called \"%s\". Available: %s" % [args.compare_to, ", ".join(sets) if sets else "none"]
	if views.size() * states.size() > MAX_PICTURES:
		return "%d views in %d states are too many. The limit is %d pictures." % [views.size(), states.size(), MAX_PICTURES]
	for list: Array in [views, states]:
		var names := {}
		for index in list.size():
			var kind := "view" if list == views else "state"
			if list[index].name.is_empty() and (kind == "view" or list.size() > 1):
				list[index].name = "%s %d" % [kind, index + 1]
			var file := _file_name(list[index].name).to_lower()
			if names.has(file):
				return "Two %ss are called \"%s\"." % [kind, list[index].name]
			names[file] = true
	for view: Dictionary in views:
		var name: String = view.name
		if not view.position.size() in [0, 2, 3]:
			return "View \"%s\": position needs 3 numbers in 3D, or 2 in 2D." % name
		if view.look_at and view.node:
			return "View \"%s\": use look_at or node, not both." % name
		if view.position.size() == 3 and view.look_at.size() != 3 and view.node.is_empty():
			return "View \"%s\": in 3D, position also needs look_at, with 3 numbers, or node." % name
		if view.look_at and view.position.size() != 3:
			return "View \"%s\": look_at needs a position with 3 numbers." % name
		if view.look_at and view.look_at == view.position:
			return "View \"%s\": position and look_at are the same place." % name
		if view.zoom <= 0:
			return "View \"%s\": zoom must be above 0." % name
	return ""


static func _report(args: Dictionary, pictures: Array[Dictionary], states: Array[Dictionary], result: Dictionary, note: String) -> Dictionary:
	var output: String = _point_at_code(result.output, states)
	var issues := Output.parse_issues(output)
	var issue_text := "\n\n%d distinct issue(s):\n%s" % [issues.size(), Output.format_issues(issues)] if issues else ""
	if "GODOT_BOOST_NO_SCREEN" in output:
		return _error("Pictures need a screen, and this computer has none available.")
	if not "GODOT_BOOST_PICTURES_DONE" in output:
		var reason := "The pictures were not finished after %ds. Raise seconds, or take fewer." % args.seconds
		if "GODOT_BOOST_PROBLEM " in output:
			reason = output.get_slice("GODOT_BOOST_PROBLEM ", 1).get_slice("\n", 0)
		elif not result.timed_out:
			reason = "The game ended before the pictures were taken, with exit code %d." % result.exit_code
			if issues.is_empty():
				reason += "\n" + Output.tail(output, 20)
		return _error(reason + issue_text)

	var lines := PackedStringArray()
	var images: Array[Dictionary] = []
	for picture in pictures:
		var image := Image.load_from_file(picture.file)
		var line := "- %s: %s" % [picture.title, picture.file]
		if image.get_size() != Vector2i(args.width, args.height):
			line += "\n  It has %d x %d pixels, not the size asked for." % [image.get_width(), image.get_height()]
		if _is_plain(image):
			line += "\n  EMPTY: it has a single color. The camera may be inside something, or point at nothing."
		if args.compare_to:
			var earlier: String = _root().path_join(args.compare_to).path_join(picture.file.get_file())
			if FileAccess.file_exists(earlier):
				var before := Image.load_from_file(earlier)
				line += "\n  " + _compare(before, image)
				image = _side_by_side(before, image)
			else:
				line += "\n  There is no picture with this name in \"%s\"." % args.compare_to
		lines.append(line)
		if images.size() < MAX_SHOWN:
			images.append({"title": picture.title, "data": _encode(image)})
	var text := "%s%d picture(s) of %s, saved as \"%s\":\n%s" % [note, pictures.size(), args.scene, args.save_as, "\n".join(lines)]
	if args.compare_to:
		text += "\n\nBelow, \"%s\" is on the left and \"%s\" on the right." % [args.compare_to, args.save_as]
	if pictures.size() > images.size():
		text += "\n\nOnly the first %d are shown. Open the files to see the others." % images.size()
	return {"text": text + issue_text, "images": images}


## Says how much changed and where, so that a small change is not missed.
static func _compare(before: Image, after: Image) -> String:
	if before.get_size() != after.get_size():
		return "Not compared: the earlier one has another size, %d x %d." % [before.get_width(), before.get_height()]
	before.convert(Image.FORMAT_RGB8)
	after.convert(Image.FORMAT_RGB8)
	var size := after.get_size()
	var changed := 0
	var area := Rect2i()
	for y in PARTS.y:
		for x in PARTS.x:
			var from := Vector2i(size.x * x / PARTS.x, size.y * y / PARTS.y)
			var part := Rect2i(from, Vector2i(size.x * (x + 1) / PARTS.x, size.y * (y + 1) / PARTS.y) - from)
			if after.get_region(part).compute_image_metrics(before.get_region(part), false).max > TOLERANCE:
				area = part if changed == 0 else area.merge(part)
				changed += 1
	if changed == 0:
		return "No visible change."
	var mean: float = after.compute_image_metrics(before, false).mean
	return "Changed in %d%% of the picture, from (%d, %d) to (%d, %d). Mean difference %.1f of 255." % [
		ceili(100.0 * changed / (PARTS.x * PARTS.y)), area.position.x, area.position.y, area.end.x, area.end.y, mean]


static func _side_by_side(before: Image, after: Image) -> Image:
	before.convert(Image.FORMAT_RGB8)
	after.convert(Image.FORMAT_RGB8)
	var gap := 8
	var both := Image.create_empty(before.get_width() + gap + after.get_width(), maxi(before.get_height(), after.get_height()), false, Image.FORMAT_RGB8)
	both.fill(Color.WHITE)
	both.blit_rect(before, Rect2i(Vector2i.ZERO, before.get_size()), Vector2i.ZERO)
	both.blit_rect(after, Rect2i(Vector2i.ZERO, after.get_size()), Vector2i(before.get_width() + gap, 0))
	return both


static func _is_plain(image: Image) -> bool:
	var plain := Image.create_empty(image.get_width(), image.get_height(), false, image.get_format())
	plain.fill(image.get_pixel(0, 0))
	return image.compute_image_metrics(plain, false).max <= 2.0


static func _encode(image: Image) -> String:
	if image.get_width() > MAX_SHOWN_WIDTH:
		image.resize(MAX_SHOWN_WIDTH, maxi(1, image.get_height() * MAX_SHOWN_WIDTH / image.get_width()), Image.INTERPOLATE_LANCZOS)
	return Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.9))


## Points errors at the lines the agent wrote, not at the wrapped file.
static func _point_at_code(output: String, states: Array[Dictionary]) -> String:
	for m in RegEx.create_from_string("[^\\s(]*state_(\\d+)\\.gd:(\\d+)").search_all(output):
		var state := states[m.get_string(1).to_int()]
		output = output.replace(m.get_string(), "res://code of the state %s:%d" % [state.name, maxi(1, m.get_string(2).to_int() - state.offset)])
	return output


static func _file_name(title: String) -> String:
	return title.replace(", ", "_").replace(" ", "_").validate_filename() + ".png"


static func _root() -> String:
	var dir := Runner.work_dir().path_join("pictures")
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


static func _error(message: String) -> Dictionary:
	return {"text": "Error: " + message, "images": []}


static func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
