extends RefCounted
## Measures a 3D level in a process of its own. The work is in server/level.gd.

const Project := preload("project.gd")
const Runner := preload("runner.gd")
const Output := preload("output.gd")


## `args` are the ones of the check_level tool, with the scene already as res://.
static func check(args: Dictionary) -> String:
	if args.body_height < args.body_radius * 2:
		return "Error: body_height must be at least twice body_radius."
	if (args.jump_height > 0) != (args.jump_distance > 0):
		return "Error: A jump needs both jump_height and jump_distance."
	var note := Runner.ensure_class_cache()
	var job := Runner.work_dir().path_join("level.json")
	var file := FileAccess.open(job, FileAccess.WRITE)
	file.store_string(JSON.stringify(args))
	file.close()
	# With its own user:// folder, the level starts as in a new game and cannot change a save.
	var result: Dictionary = Runner.run_all([{
		"args": Runner.project_args() + PackedStringArray(["-s", Project.ADDON_DIR.path_join("server/level.gd"), "--", job]),
		"log_name": "level.log", "data_name": "level_data",
	}], args.seconds)[0]
	DirAccess.remove_absolute(job)
	var output: String = result.output
	var issues := Output.parse_issues(output.get_slice("GODOT_BOOST_LEVEL", 0))
	var issue_text := "\n\n%d distinct issue(s) while the level started:\n%s" % [issues.size(), Output.format_issues(issues)] if issues else ""
	if "GODOT_BOOST_PROBLEM " in output:
		return "Error: " + output.get_slice("GODOT_BOOST_PROBLEM ", 1).get_slice("\n", 0) + issue_text
	if not "GODOT_BOOST_LEVEL_DONE" in output:
		if result.timed_out:
			return "Error: The level was not measured after %ds. Raise seconds or cell, or choose a node." % args.seconds + issue_text
		return "Error: Godot ended before the level was measured, with exit code %d.\n%s" % [result.exit_code, Output.tail(output, 20)]
	return note + output.get_slice("GODOT_BOOST_LEVEL\n", 1).get_slice("GODOT_BOOST_LEVEL_DONE", 0).strip_edges() + issue_text
