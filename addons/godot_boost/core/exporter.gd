extends RefCounted
## Exports the game with one of its presets, says what went into it, and starts the result away from
## the project and from the player's saves.

const Output := preload("output.gd")
const Project := preload("project.gd")
const Runner := preload("runner.gd")
const PRESETS := "res://export_presets.cfg"
const MAX_LINES := 15
## The files that each system can start.
const RUNS_ON: Dictionary[String, String] = {"Windows Desktop": "Windows", "Linux": "Linux", "Linux/X11": "Linux", "macOS": "macOS"}


## In "check" mode, only a temporary pack is made, which needs no export templates.
static func run(preset_name: String, mode: String, seconds: float, run_seconds: float) -> String:
	var presets := read_presets()
	if presets.is_empty():
		return "Error: The project has no export presets. Follow the godot-export skill to write export_presets.cfg, or ask the user to add one in Project > Export."
	var names: Array = presets.map(func(p: Dictionary) -> String: return p.name)
	if preset_name.is_empty() and presets.size() == 1:
		preset_name = names[0]
	if not preset_name in names:
		return "Error: %s Available: %s" % ["Choose a preset." if preset_name.is_empty() else "There is no preset \"%s\"." % preset_name, ", ".join(names)]
	var preset: Dictionary = presets[names.find(preset_name)]

	var is_check := mode == "check"
	var target := Runner.work_dir().path_join("export_check.pck")
	if not is_check:
		if preset.path.is_empty():
			return "Error: The preset \"%s\" has no export_path. Set it in export_presets.cfg." % preset_name
		target = preset.path if preset.path.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(preset.path).simplify_path()
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var previous := FileAccess.get_modified_time(target) if FileAccess.file_exists(target) else 0
	if is_check:
		DirAccess.remove_absolute(target)

	# The messages follow the language of the editor, and agents know the English ones.
	var arguments: PackedStringArray = Runner.project_args() + PackedStringArray(
			["--language", "en", "--export-pack" if is_check else "--export-" + mode, preset_name, target])
	var result := Runner.run(arguments, seconds, "export.log")
	var output := Output.strip_ansi(result.output)
	var exists := FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target)
	if result.timed_out or result.exit_code != 0 or not exists:
		var hint := ""
		if "No export template found" in output:
			hint = "\nThe export templates of this Godot version are missing. Ask the user to install them in Editor > Manage Export Templates, which is a large download. Meanwhile, the check mode works without them."
		return "Error: The export %s.\n%s%s" % ["did not finish in %ds" % seconds if result.timed_out else "failed", _without_progress(output), hint]

	var parts := PackedStringArray()
	if is_check:
		parts.append("Checked the preset \"%s\" with a temporary pack. No build was made or replaced." % preset_name)
	else:
		parts.append("Exported \"%s\" (%s) to %s%s%s" % [
			preset_name, mode, target, ", " + _size(_length(target)) if FileAccess.file_exists(target) else "",
			". It replaced the build from %s UTC." % Time.get_datetime_string_from_unix_time(previous, true) if previous else "."])
	var issues := Output.parse_issues(output)
	if issues:
		parts.append("%d issue(s) while exporting:\n%s" % [issues.size(), Output.format_issues(issues)])
	parts.append(describe_contents(output, _project_files(preset.path)))
	if run_seconds > 0:
		parts.append(_start(target, preset.platform, is_check, run_seconds))
	if is_check:
		DirAccess.remove_absolute(target)
	return "\n\n".join(parts)


## The presets of the project: name, platform and path. Their options can have passwords, so they
## are never shown.
static func read_presets() -> Array[Dictionary]:
	var presets: Array[Dictionary] = []
	var config := ConfigFile.new()
	if config.load(PRESETS) != OK:
		return presets
	for section in config.get_sections():
		if RegEx.create_from_string("^preset\\.\\d+$").search(section):
			presets.append({
				"name": str(config.get_value(section, "name", "")),
				"platform": str(config.get_value(section, "platform", "")),
				"path": str(config.get_value(section, "export_path", "")).trim_prefix("res://"),
			})
	return presets


## Compares the files that Godot says it stored with the files of the project.
static func describe_contents(output: String, project_files: PackedStringArray) -> String:
	var stored := {}
	var sizes: Array[Array] = []
	for m in RegEx.create_from_string("(?m)savepack \\|.*?: (res://.+?)\\s*$").search_all(output):
		var path := m.get_string(1)
		var is_converted := path.begins_with("res://.godot/imported/") or path.begins_with("res://.godot/exported/")
		if is_converted or not path.begins_with("res://.godot/"):
			# The name of a converted file has a checksum before or after the original one.
			var name := path.get_file() if is_converted else path.trim_prefix("res://")
			sizes.append([_length(path), RegEx.create_from_string("^export-[0-9a-f]{32}-|-[0-9a-f]{32}(?=\\.)").sub(name, "")])
		if not path.begins_with("res://.godot/") and path != "res://project.binary":
			# Godot stores a converted file, and one of these beside it.
			stored[path.trim_suffix(".remap").trim_suffix(".import")] = true
	sizes = sizes.filter(func(s: Array) -> bool: return s[0] > 0)
	if stored.is_empty():
		return "Godot did not list the files that it stored."

	var inside := {}
	var outside := {}
	for path in project_files:
		var folder := path.trim_prefix("res://").get_slice("/", 0) + "/" if path.count("/") > 2 else "(project folder)"
		if folder == "addons/":
			folder += path.get_slice("/", 3) + "/"
		if stored.has(path):
			inside[folder] = inside.get(folder, 0) + 1
		else:
			outside.get_or_add(folder, []).append(path.trim_prefix("res://"))
	var lines := PackedStringArray(["Files of the project in it: " + ", ".join(inside.keys().map(
			func(folder: String) -> String: return "%s %d" % [folder, inside[folder]]))])
	var hidden := stored.keys().filter(func(path: String) -> bool: return path.begins_with("res://."))
	if hidden:
		lines.append("Hidden files in it, which the game rarely needs: " + ", ".join(hidden.map(
				func(path: String) -> String: return path.trim_prefix("res://"))))
	if outside:
		lines.append("Left out:")
		for folder: String in outside:
			var files: Array = outside[folder]
			# Files missing from a folder that is included are the ones that can be a mistake.
			var shown := ": " + ", ".join(files.slice(0, MAX_LINES)) if inside.has(folder) else " (the whole folder)"
			lines.append("- %s %d%s%s" % [folder, files.size(), shown, "…" if inside.has(folder) and files.size() > MAX_LINES else ""])
	sizes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	lines.append("Largest: " + ", ".join(sizes.slice(0, 5).map(func(s: Array) -> String: return "%s %s" % [s[1], _size(s[0])])))
	return "\n".join(lines)


static func _start(target: String, platform: String, is_check: bool, seconds: float) -> String:
	var job := {"log_name": "exported.log", "data_name": "exported", "args": PackedStringArray(["--headless"])}
	if is_check:
		# In the folder of the project, Godot would read the files that are missing from the pack.
		var empty := Runner.work_dir().path_join("empty")
		DirAccess.make_dir_recursive_absolute(empty)
		job.args.append_array(["--path", empty, "--main-pack", target])
	else:
		if RUNS_ON.get(platform, "") != OS.get_name():
			return "Not started, because it is for another system. The check mode starts its files with this Godot."
		job["program"] = target
		if target.get_extension() == "app":
			var programs := DirAccess.get_files_at(target.path_join("Contents/MacOS"))
			job.program = target.path_join("Contents/MacOS").path_join(programs[0]) if programs else ""
		elif OS.get_name() == "macOS":
			return "Not started, because it is inside a %s file. Set an export_path that ends in .app to start it here." % target.get_extension()
	job.args.append_array(["--quit-after", str(int(seconds * 1000))])
	var result := Runner.run_all([job], seconds)[0]
	var issues := Output.parse_issues(result.output)
	var status := "ended with exit code %d" % result.exit_code
	if result.timed_out:
		status = "ran for %ds and was stopped" % seconds
	return "Started without a window, with an empty user:// folder: it %s. %s\n\nOutput:\n%s" % [
		status, "%d issue(s):\n%s" % [issues.size(), Output.format_issues(issues)] if issues else "No errors or warnings.",
		Output.tail(result.output, 30, 4_000)]


## Every file that a person would expect to find in the game or to be left out of it.
static func _project_files(export_path: String) -> PackedStringArray:
	var build_dir := "res://" + export_path.get_base_dir()
	var files := PackedStringArray()
	for path in Project.list_files([], true):
		var is_build := build_dir != "res://" and path.begins_with(build_dir + "/")
		if not is_build and not path.get_extension() in ["import", "uid"] and not path in ["res://project.godot", PRESETS]:
			files.append(path)
	return files


static func _without_progress(output: String) -> String:
	return Output.tail("\n".join(Array(output.split("\n")).filter(func(line: String) -> bool:
		return not RegEx.create_from_string("^\\[\\s*(\\d+%|DONE)\\s*\\]").search(line))).strip_edges(), 40)


static func _length(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file else 0


static func _size(bytes: int) -> String:
	return "%.1f MB" % (bytes / 1_000_000.0) if bytes >= 100_000 else "%.1f kB" % (bytes / 1000.0)
