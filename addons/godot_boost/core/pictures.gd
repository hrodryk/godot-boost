extends RefCounted
## Takes pictures of a scene from several views and in several states, and compares them with earlier ones.

const Project := preload("project.gd")
const Runner := preload("runner.gd")
const Output := preload("output.gd")
const MAX_PICTURES := 40
## Counting every frame of the sequences.
const MAX_FRAMES := 240
const FPS := 60
## More pictures than this are only listed, because each one takes room in the agent's context.
const MAX_SHOWN := 8
const MAX_SHOWN_SIZE := 1568
const GAP := 8
## A difference up to this, from 0 to 255, does not count as a change.
const TOLERANCE := 8.0
## The pictures are compared in this many parts.
const PARTS := Vector2i(16, 9)


## Each state has a name and a source, which can be empty. Returns {text, images}, where each image is {title, data}.
static func run(args: Dictionary, states: Array[Dictionary]) -> Dictionary:
	var views := views_of(args)
	var problem := _check(args, views, states)
	if problem:
		return _error(problem)

	var folder := _root().path_join(args.save_as)
	Runner._remove_recursive(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	var step := maxi(1, roundi(args.every * FPS))
	var pictures: Array[Dictionary] = []
	var files: Array[Dictionary] = []
	for state in states:
		files.append({})
		for view: Dictionary in views:
			var title: String = "%s, %s" % [state.name, view.name] if state.name else view.name
			var file := folder.path_join(_file_name(title))
			var frames: Array[String] = [file]
			if args.frames > 1:
				DirAccess.make_dir_recursive_absolute(file.get_basename())
				frames.assign(range(args.frames).map(func(i: int) -> String: return file.get_basename().path_join("%02d.png" % (i + 1))))
			files[-1][view.name] = frames
			pictures.append({"title": title, "file": file, "frames": frames})
	var result := play("pictures", args, views, states, files, {"frames": args.frames, "step": step})
	return _report(args, pictures, states, result, result.note)


## Without views, the one of the game's camera.
static func views_of(args: Dictionary) -> Array:
	return args.views if args.views else [{"name": "game", "node": "", "side": "", "position": [], "look_at": [], "zoom": 1.0}]


## Opens the scene in a window with one of the scripts in server/, for every state and view. The files say where
## the result of each view goes, for each state. Returns the result of the run, with a note about the import.
static func play(helper: String, args: Dictionary, views: Array, states: Array[Dictionary], files: Array[Dictionary], more: Dictionary) -> Dictionary:
	var job_states: Array[Dictionary] = []
	for index in states.size():
		var script := ""
		if states[index].source:
			script = Runner.work_dir().path_join("state_%d.gd" % index)
			_write(script, states[index].source)
		job_states.append({"name": states[index].name, "script": script, "files": files[index]})

	var note := Runner.ensure_class_cache()
	var job := Runner.work_dir().path_join(helper + ".json")
	_write(job, JSON.stringify({
		"scene": args.scene, "views": views, "states": job_states,
		"wait": args.wait, "width": args.width, "height": args.height,
	}.merged(more)))
	# With a fixed frame rate, the same moment of the game is in the picture every time.
	var command := PackedStringArray([
		"--path", ProjectSettings.globalize_path("res://"), "--windowed", "--resolution", "%dx%d" % [args.width, args.height],
		"--fixed-fps", "60", "--disable-vsync", "--audio-driver", "Dummy",
		"-s", Project.ADDON_DIR.path_join("server/%s.gd" % helper), "--", job,
	])
	# With its own user:// folder, the game cannot change the player's save. The path is short because
	# Godot keeps its shader cache there, in names so long that Windows would refuse them.
	var result: Dictionary = Runner.run_all([{
		"args": command, "log_name": helper + ".log",
		"data_root": OS.get_temp_dir(), "data_name": "gboost-%d" % OS.get_process_id(),
	}], args.seconds)[0]
	for state in job_states:
		if state.script:
			DirAccess.remove_absolute(state.script)
	DirAccess.remove_absolute(job)
	result["note"] = note
	return result


static func _check(args: Dictionary, views: Array, states: Array[Dictionary]) -> String:
	if not is_set_name(args.save_as):
		return "save_as is used as a folder name. Use letters, numbers, - and _."
	if args.compare_to:
		if args.compare_to == args.save_as:
			return "save_as and compare_to must be different, or the earlier pictures would be replaced."
		var sets := DirAccess.get_directories_at(_root())
		if not args.compare_to in sets:
			return "There are no pictures called \"%s\". Available: %s" % [args.compare_to, ", ".join(sets) if sets else "none"]
	if views.size() * states.size() > MAX_PICTURES:
		return "%d views in %d states are too many. The limit is %d pictures." % [views.size(), states.size(), MAX_PICTURES]
	if views.size() * states.size() * args.frames > MAX_FRAMES:
		return "%d frames of %d views in %d states are too many. The limit is %d in all." % [args.frames, views.size(), states.size(), MAX_FRAMES]
	return check_views(views, states)


static func is_set_name(name: String) -> bool:
	return not name.is_empty() and name == name.validate_filename() and not name.begins_with(".")


## Names the views and states that have no name. Returns what is wrong with them, or an empty text.
static func check_views(views: Array, states: Array[Dictionary]) -> String:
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
		if view.side and (view.node.is_empty() or view.position):
			return "View \"%s\": side needs a node, and no position." % name
		if view.zoom <= 0:
			return "View \"%s\": zoom must be above 0." % name
	return ""


static func _report(args: Dictionary, pictures: Array[Dictionary], states: Array[Dictionary], result: Dictionary, note: String) -> Dictionary:
	var outcome := read_outcome(result, states, args.seconds, "pictures")
	if outcome.error:
		return _error(outcome.error)

	var lines := PackedStringArray()
	var images: Array[Dictionary] = []
	for picture in pictures:
		var line := "- %s: %s" % [picture.title, picture.file]
		if args.frames > 1:
			var sheet := _report_sequence(args, picture)
			lines.append(line + sheet.text)
			if images.size() < MAX_SHOWN:
				images.append({"title": picture.title, "data": _encode(sheet.image)})
			continue
		var image := Image.load_from_file(picture.file)
		if image.get_size() != Vector2i(args.width, args.height):
			line += "\n  It has %d x %d pixels, not the size asked for." % [image.get_width(), image.get_height()]
		if _is_plain(image):
			line += "\n  EMPTY: it has a single color. The camera may be inside something, or point at nothing."
		if args.compare_to:
			var earlier: String = _root().path_join(args.compare_to).path_join(picture.file.get_file())
			if FileAccess.file_exists(earlier):
				var before := Image.load_from_file(earlier)
				line += "\n  " + _compare(before, image)
				image = _join([before, image], 2)
			else:
				line += "\n  There is no picture with this name in \"%s\"." % args.compare_to
		lines.append(line)
		if images.size() < MAX_SHOWN:
			images.append({"title": picture.title, "data": _encode(image)})
	var text := "%s%d picture(s) of %s, saved as \"%s\":\n%s" % [note, pictures.size(), args.scene, args.save_as, "\n".join(lines)]
	if "GODOT_BOOST_STUDIO" in result.output:
		text += "\n\nThe scene has no camera, light or environment, so a plain light was added for the pictures."
	if args.frames > 1:
		text += "\n\nEach one has %d frames, %.3f s apart, in rows from left to right. The frames are also saved one by one, in a folder with the same name." % [
			args.frames, float(maxi(1, roundi(args.every * FPS))) / FPS]
	if args.compare_to:
		text += "\n\nBelow, \"%s\" is %s and \"%s\" %s." % [args.compare_to, "above" if args.frames > 1 else "on the left", args.save_as, "below it" if args.frames > 1 else "on the right"]
	if pictures.size() > images.size():
		text += "\n\nOnly the first %d are shown. Open the files to see the others." % images.size()
	return {"text": text + outcome.issues, "images": images}


## Returns {error, issues}: why the run did not finish, or an empty text, and the errors of the game.
static func read_outcome(result: Dictionary, states: Array[Dictionary], seconds: float, what: String) -> Dictionary:
	var output: String = _point_at_code(result.output, states)
	var issues := Output.parse_issues(output)
	var issue_text := "\n\n%d distinct issue(s):\n%s" % [issues.size(), Output.format_issues(issues)] if issues else ""
	if "GODOT_BOOST_NO_SCREEN" in output:
		return {"error": "%s need a screen, and this computer has none available." % what.capitalize(), "issues": ""}
	if "GODOT_BOOST_VIEWS_DONE" in output:
		return {"error": "", "issues": issue_text}
	var reason := "The %s were not finished after %ds. Raise seconds, or take fewer." % [what, seconds]
	if "GODOT_BOOST_PROBLEM " in output:
		reason = output.get_slice("GODOT_BOOST_PROBLEM ", 1).get_slice("\n", 0)
	elif not result.timed_out:
		reason = "The game ended before the %s were taken, with exit code %d." % [what, result.exit_code]
		if issues.is_empty():
			reason += "\n" + Output.tail(output, 20)
	return {"error": reason + issue_text, "issues": issue_text}


## Puts the frames of a sequence in a single picture, and saves it. Returns {text, image}.
static func _report_sequence(args: Dictionary, picture: Dictionary) -> Dictionary:
	var frames: Array[Image] = []
	var empty := PackedStringArray()
	var is_still := true
	for file: String in picture.frames:
		var image := Image.load_from_file(file)
		image.convert(Image.FORMAT_RGB8)
		if _is_plain(image):
			empty.append(str(frames.size() + 1))
		elif is_still and frames and _differs(frames[-1], image):
			is_still = false
		frames.append(image)
	var text := ""
	if empty:
		text += "\n  EMPTY frames, with a single color: %s. The camera may be inside something, or point at nothing." % ", ".join(empty)
	if is_still and empty.size() < frames.size():
		text += "\n  NOTHING MOVES in this view: all the frames are the same."
	var sheet := _join(frames, _count_columns(frames.size(), frames[0].get_size()))
	_shrink(sheet)
	sheet.save_png(picture.file)
	if args.compare_to.is_empty():
		return {"text": text, "image": sheet}

	var earlier: String = _root().path_join(args.compare_to).path_join(picture.file.get_file())
	var earlier_frames := DirAccess.get_files_at(earlier.get_basename()) if DirAccess.dir_exists_absolute(earlier.get_basename()) else PackedStringArray()
	if earlier_frames.is_empty():
		return {"text": text + "\n  There is no sequence with this name in \"%s\"." % args.compare_to, "image": sheet}
	if earlier_frames.size() != frames.size():
		text += "\n  Not compared: the earlier one has %d frames." % earlier_frames.size()
	else:
		var changes := PackedStringArray()
		for index in frames.size():
			var before := Image.load_from_file(earlier.get_basename().path_join("%02d.png" % (index + 1)))
			before.convert(Image.FORMAT_RGB8)
			if before.get_size() != frames[index].get_size() or _differs(before, frames[index]):
				changes.append(str(index + 1))
		text += "\n  Changed in frames: %s." % ", ".join(changes) if changes else "\n  No visible change."
	return {"text": text, "image": _join([Image.load_from_file(earlier), sheet], 1)}


## Both images must have the same size and format.
static func _differs(a: Image, b: Image) -> bool:
	return b.compute_image_metrics(a, false).max > TOLERANCE


## The number of columns that shows the frames in the largest size.
static func _count_columns(count: int, size: Vector2i) -> int:
	var best := 1
	var best_scale := 0.0
	for columns in range(count, 0, -1):
		var rows := ceili(float(count) / columns)
		var scale := minf(1.0, minf(float(MAX_SHOWN_SIZE) / (columns * (size.x + GAP)), float(MAX_SHOWN_SIZE) / (rows * (size.y + GAP))))
		if scale > best_scale + 0.001:
			best = columns
			best_scale = scale
	return best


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


## Puts images together in rows, from left to right, with white between them.
static func _join(images: Array[Image], columns: int) -> Image:
	var cell := Vector2i.ZERO
	for image in images:
		cell = cell.max(image.get_size())
	cell += Vector2i(GAP, GAP)
	var rows := ceili(float(images.size()) / columns)
	var all := Image.create_empty(cell.x * columns - GAP, cell.y * rows - GAP, false, Image.FORMAT_RGB8)
	all.fill(Color.WHITE)
	for index in images.size():
		images[index].convert(Image.FORMAT_RGB8)
		all.blit_rect(images[index], Rect2i(Vector2i.ZERO, images[index].get_size()), Vector2i(index % columns, index / columns) * cell)
	return all


static func _is_plain(image: Image) -> bool:
	var plain := Image.create_empty(image.get_width(), image.get_height(), false, image.get_format())
	plain.fill(image.get_pixel(0, 0))
	return image.compute_image_metrics(plain, false).max <= 2.0


static func _encode(image: Image) -> String:
	_shrink(image)
	return Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.9))


static func _shrink(image: Image) -> void:
	var scale := float(MAX_SHOWN_SIZE) / maxi(image.get_width(), image.get_height())
	if scale < 1.0:
		image.resize(maxi(1, roundi(image.get_width() * scale)), maxi(1, roundi(image.get_height() * scale)), Image.INTERPOLATE_LANCZOS)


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
