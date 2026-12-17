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
	var log_path := work_dir().path_join(log_name)
	DirAccess.remove_absolute(log_path)
	var child := OS.execute_with_pipe(OS.get_executable_path(), PackedStringArray(["--no-header", "--log-file", log_path]) + args, false)
	if child.is_empty():
		return {"output": "Could not start Godot.", "exit_code": -1, "timed_out": false}
	var pid: int = child.pid
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	var timed_out := false
	while OS.is_process_running(pid):
		for pipe: FileAccess in [child.stdio, child.stderr]:
			while pipe.get_buffer(65536).size() == 65536:
				pass
		if Time.get_ticks_msec() >= deadline:
			timed_out = true
			OS.kill(pid)
			break
		OS.delay_msec(20)
	var output := FileAccess.get_file_as_string(log_path)
	return {"output": output, "exit_code": -1 if timed_out else OS.get_process_exit_code(pid), "timed_out": timed_out}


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
