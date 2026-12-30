extends RefCounted
## Imports the project's files as the editor does, and says what changed and what failed.

const Output := preload("output.gd")
const Project := preload("project.gd")
const Runner := preload("runner.gd")
const MAX_FILES := 50


static func run(seconds: float) -> String:
	var before := _read_state()
	# Godot tries a failed file again, and says what is wrong with it, only without this mark. It
	# writes the mark again if the file still fails.
	var marked: Dictionary[String, String] = {}
	for path: String in before.failed:
		var settings := path + ".import"
		marked[settings] = FileAccess.get_file_as_string(settings)
		_write(settings, RegEx.create_from_string("(?m)^valid=false\\r?\\n").sub(marked[settings], ""))
	var uids := Project.list_files(["uid"], true)

	var result := Runner.run(Runner.project_args() + PackedStringArray(["--import"]), seconds)
	if result.timed_out or result.exit_code != 0:
		for settings in marked:
			_write(settings, marked[settings])
		return "Error: The import did not finish%s. Output:\n%s" % [
				" in %ds" % seconds if result.timed_out else " (exit code %d)" % result.exit_code, Output.tail(result.output, 40)]

	var after := _read_state()
	var imported := PackedStringArray()
	for path: String in after.times:
		if not path in after.failed and after.times[path] != before.times.get(path, 0):
			imported.append(path)
	var new_uids := Array(Project.list_files(["uid"], true)).filter(func(path: String) -> bool: return not path in uids)

	var lines := PackedStringArray()
	# Godot ends with exit code 0 even when files fail.
	if not after.failed.is_empty():
		lines.append("%d file(s) could not be imported:%s" % [after.failed.size(), _list(after.failed)])
	lines.append("Imported %d file(s)%s" % [imported.size(), ":" + _list(imported) if imported else ". Nothing else was new or changed."
			if after.failed else ". Everything was up to date."])
	if new_uids:
		lines.append("Created %d .uid file(s), to commit with their scripts:%s" % [new_uids.size(), _list(new_uids)])
	var issues := Output.parse_issues(result.output)
	if issues:
		lines.append("%d issue(s):\n%s" % [issues.size(), Output.format_issues(issues)])
	return "\n\n".join(lines)


## Returns {times, failed}: when each file was last imported, and the files that could not be.
static func _read_state() -> Dictionary:
	var times: Dictionary[String, int] = {}
	var failed := PackedStringArray()
	for settings in Project.list_files(["import"], true):
		var path := settings.trim_suffix(".import")
		if not FileAccess.file_exists(path):
			continue
		var record := _record_path(path)
		times[path] = FileAccess.get_modified_time(record) if FileAccess.file_exists(record) else 0
		var config := ConfigFile.new()
		if config.load(settings) == OK and config.get_value("remap", "valid", true) == false:
			failed.append(path)
	return {"times": times, "failed": failed}


## Where Godot keeps the checksums of an imported file.
static func _record_path(path: String) -> String:
	return "res://.godot/imported/%s-%s.md5" % [path.get_file(), path.md5_text()]


static func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(text)


static func _list(paths: Array) -> String:
	var text := "\n- " + "\n- ".join(paths.slice(0, MAX_FILES))
	return text + ("\n… and %d more" % (paths.size() - MAX_FILES) if paths.size() > MAX_FILES else "")
