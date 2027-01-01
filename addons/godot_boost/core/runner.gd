extends RefCounted
## Runs this same Godot executable as a child process, with a time limit.

const Project := preload("project.gd")
const Output := preload("output.gd")
const CLASS_CACHE := "res://.godot/global_script_class_cache.cfg"


## Folder for logs and temporary files. Godot and version control already ignore .godot/.
static func work_dir() -> String:
	var dir := ProjectSettings.globalize_path("res://.godot/godot_boost")
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


## Returns {output, exit_code, timed_out}. The output is read from a log file, which has prints and
## errors in order and leaves the game's own log rotation untouched.
##
## The child still needs its own pipes: by default it would inherit this process's standard input
## and output, which carry the MCP messages. They are drained so that a full pipe never blocks it.
static func run(args: PackedStringArray, seconds: float, log_name := "child.log") -> Dictionary:
	return run_all([{"args": args, "log_name": log_name}], seconds)[0]


## Runs several commands, at most `parallel` at a time, and returns their results in the same order.
## Each job is {args, log_name}. With "data_name", the child gets an empty user:// folder of its own,
## inside "data_root" if there is one.
## With "watch", a RegEx, the result has in "marks" each line of the log that matches it, as [line, msec], in the order in which they appeared.
## With "program", that one starts instead of this Godot. Jobs that had no time to start have an empty output.
static func run_all(jobs: Array[Dictionary], seconds: float, parallel := 1) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for job in jobs:
		results.append({"output": "", "exit_code": -1, "timed_out": true})
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	var running: Dictionary[int, Dictionary] = {}
	var next := 0
	while next < jobs.size() or not running.is_empty():
		var is_late := Time.get_ticks_msec() >= deadline
		while next < jobs.size() and running.size() < parallel and not is_late:
			var child := _start(jobs[next])
			if child.is_empty():
				results[next] = {"output": "Could not start Godot.", "exit_code": -1, "timed_out": false}
			else:
				running[next] = child
			next += 1
		for index: int in running.keys():
			var child := running[index]
			var is_running := OS.is_process_running(child.pid)
			if jobs[index].has("watch"):
				_watch(jobs[index], child)
			for pipe: FileAccess in [child.stdio, child.stderr]:
				while pipe.get_buffer(65536).size() == 65536:
					pass
			if is_running and not is_late:
				continue
			if is_running:
				OS.kill(child.pid)
			results[index] = {
				"output": FileAccess.get_file_as_string(_log_path(jobs[index])),
				"exit_code": -1 if is_running else OS.get_process_exit_code(child.pid),
				"timed_out": is_running,
				"marks": child.get("marks", []), "ended": Time.get_ticks_msec(),
			}
			running.erase(index)
			if jobs[index].has("data_name"):
				_remove_recursive(_data_dir(jobs[index]))
		if is_late:
			break
		if not running.is_empty():
			OS.delay_msec(20)
	return results


## Reads what the child added to its log. Godot writes each line at once when it is not an exported game.
static func _watch(job: Dictionary, child: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if now - child.get("watched", 0) < 100:
		return
	child["watched"] = now
	var file := FileAccess.open(_log_path(job), FileAccess.READ) if FileAccess.file_exists(_log_path(job)) else null
	if file == null:
		return
	file.seek(child.get("read", 0))
	var bytes := file.get_buffer(file.get_length() - file.get_position())
	# Only whole lines. The rest comes the next time.
	var end := bytes.rfind(10) + 1
	child["read"] = child.get("read", 0) + end
	for line in Output.strip_ansi(bytes.slice(0, end).get_string_from_utf8()).split("\n"):
		if job.watch.search(line.strip_edges()):
			child.get_or_add("marks", []).append([line.strip_edges(), now])


static func _start(job: Dictionary) -> Dictionary:
	DirAccess.remove_absolute(_log_path(job))
	var args: PackedStringArray = PackedStringArray(["--no-header", "--log-file", _log_path(job)]) + job.args
	var program: String = job.get("program", OS.get_executable_path())
	if not job.has("data_name"):
		return OS.execute_with_pipe(program, args, false)
	var data_dir := _data_dir(job)
	_remove_recursive(data_dir)
	DirAccess.make_dir_recursive_absolute(data_dir)
	# Godot has no option for the user:// folder. It works it out from this variable, which the child inherits.
	var variable: String = {"Windows": "APPDATA", "macOS": "HOME"}.get(OS.get_name(), "XDG_DATA_HOME")
	var had_value := OS.has_environment(variable)
	var value := OS.get_environment(variable)
	OS.set_environment(variable, data_dir)
	var child := OS.execute_with_pipe(program, args, false)
	if had_value:
		OS.set_environment(variable, value)
	else:
		OS.unset_environment(variable)
	return child


static func _log_path(job: Dictionary) -> String:
	return work_dir().path_join(job.log_name)


static func _data_dir(job: Dictionary) -> String:
	return job.get("data_root", work_dir().path_join("user_data")).path_join(job.data_name)


static func _remove_recursive(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for file in dir.get_files():
		dir.remove(file)
	for sub in dir.get_directories():
		# A link is removed, never followed.
		if dir.is_link(sub):
			dir.remove(sub)
		else:
			_remove_recursive(path.path_join(sub))
	DirAccess.remove_absolute(path)


static func project_args() -> PackedStringArray:
	return ["--headless", "--path", ProjectSettings.globalize_path("res://")]


## Runs a script from server/ inside the project, with its autoloads.
static func run_helper(helper: String, args: PackedStringArray, seconds: float) -> Dictionary:
	var script := Project.ADDON_DIR.path_join("server").path_join(helper)
	return run(project_args() + PackedStringArray(["-s", script, "--"]) + args, seconds)


## Godot only learns about new class_names when the editor scans the project. Without that,
## scripts using a just-created class fail with "Could not find type". Returns a note if it scanned.
static func ensure_class_cache() -> String:
	if not _cache_is_stale():
		return ""
	var result := run(project_args() + PackedStringArray(["--import"]), 300)
	if not FileAccess.file_exists(CLASS_CACHE):
		return "Warning: Godot could not import the project, so errors about unknown types may be false.\n%s\n" % Output.tail(result.output, 10)
	return "Note: the project was re-imported so Godot could register new classes.\n"


static func _cache_is_stale() -> bool:
	var cache := ConfigFile.new()
	if cache.load(CLASS_CACHE) != OK:
		return true
	var known := {}
	for entry: Dictionary in cache.get_value("", "list", []):
		known[str(entry["class"])] = entry.path
	for c in Project.list_classes(true):
		if known.get(c.name) != c.path:
			return true
	return false
