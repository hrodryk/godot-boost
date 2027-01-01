extends RefCounted
## Runs the project's GUT tests and reports what failed.
##
## Results come from GUT's log, not from its XML file: the XML keeps only the first failure of each
## test, has no line for run-time errors, and does not exist when a test hangs.

const Project := preload("project.gd")
const Output := preload("output.gd")
const Runner := preload("runner.gd")
const TestChoice := preload("test_choice.gd")
const COMMAND := "res://addons/gut/gut_cmdln.gd"
const CONFIG := "res://.gutconfig.json"
## Used when neither the call nor the project says where the tests are.
const USUAL_DIRS: PackedStringArray = ["res://test", "res://tests"]
const MAX_FAILURES := 20
## Groups of scripts for each process. With more than one, a process that ends early takes another group.
const GROUPS_PER_PROCESS := 4
## A run that takes longer than this, in seconds, says where the time went.
const LONG_RUN := 30.0


static func is_installed() -> bool:
	return FileAccess.file_exists(COMMAND)


static func run(paths: Array, filter: String, seconds: float, repeat := 1, parallel := 1, show_output := false, changed := "") -> String:
	var config := {}
	if FileAccess.file_exists(CONFIG):
		# JSON.parse_string() writes to the error output, and a client that does not read it blocks the server.
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(CONFIG)) != OK or not json.data is Dictionary:
			return "Error: .gutconfig.json is not valid JSON."
		config = json.data
	for requested: String in paths:
		var path := Project.to_res(requested)
		if path.is_empty():
			return "Error: Path is outside the project: " + requested
		if not DirAccess.dir_exists_absolute(path) and not (FileAccess.file_exists(path) and path.get_extension() == "gd"):
			return "Error: Not a GDScript file or folder: " + requested
	var scripts := find_scripts(config, paths)
	if scripts.is_empty():
		return "Error: No test scripts found. Pass their files or folders in paths, or set \"dirs\" in .gutconfig.json."

	var snapshot := TestChoice.take_snapshot()
	var choice := ""
	if changed:
		var chosen := TestChoice.choose(scripts, config, snapshot, changed == "near")
		if chosen.scripts.is_empty():
			return ("OK: nothing to run. " if chosen.is_complete else "Nothing ran: no file changed since the last run. ") + chosen.note
		scripts = chosen.scripts
		choice = "\n\n" + chosen.note

	# GUT skips a script that does not load without failing, so it gets the exact list to compare with later.
	config.merge({
		"dirs": [], "selected": "", "unit_test_name": filter, "log_level": 1,
		"should_exit": true, "should_exit_on_success": false, "ignore_pause": true,
	}, true)
	var note := Runner.ensure_class_cache()
	parallel = clampi(parallel, 1, OS.get_processor_count())
	var jobs: Array[Dictionary] = []
	var watch := RegEx.create_from_string("^(res://.+?\\.gd)(\\.\\w+)?$|^= Run Summary$")
	for group in split(scripts, parallel, TestChoice.get_times()):
		config["tests"] = group
		var id := str(jobs.size())
		var config_path := Runner.work_dir().path_join("gutconfig-%s.json" % id)
		var file := FileAccess.open(config_path, FileAccess.WRITE)
		if file == null:
			return "Error: Could not write " + config_path
		file.store_string(JSON.stringify(config))
		file.close()
		# A fixed frame rate simulates the same frames without waiting for the clock.
		var command := Runner.project_args() + PackedStringArray(["--fixed-fps", "60", "-s", COMMAND, "-gconfig=" + config_path])
		var job := {"args": command, "log_name": "tests-%s.log" % id, "watch": watch}
		if parallel > 1:
			# Tests can write to user://, and would change each other's files there.
			job["data_name"] = id
		jobs.append(job)
	# The repeated runs go one after the other, so that each one is a complete run.
	var results: Array[Dictionary] = []
	var times: Dictionary[String, float] = {}
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	for index in repeat:
		var left := (deadline - Time.get_ticks_msec()) / 1000.0
		if left <= 0.0:
			break
		var raw := Runner.run_all(jobs, left, parallel)
		times.merge(measure(raw), true)
		results.append(merge(raw))
		var log: Dictionary = results[-1].log
		if results[-1].timed_out or log.tests.is_empty() or not _missing(scripts, log).is_empty():
			break  # The next run would say the same.
	if filter.is_empty():
		TestChoice.record(_passes(results, scripts), snapshot, times)
	var text := report(results[0], scripts, filter, seconds) if repeat == 1 else report_repeated(results, scripts, filter, seconds, repeat)
	return note + text + choice + _slowest(times) + (_printed(results) if show_output else "")


## Whether each script passed in every run. With a run that ended badly, it is not known who passed.
static func _passes(results: Array[Dictionary], scripts: PackedStringArray) -> Dictionary:
	var passes := {}
	for script in scripts:
		passes[script] = not results.is_empty()
	for result in results:
		var log := _log_of(result)
		var failed := {}
		for test: Dictionary in log.tests:
			if test.status in ["failed", "unfinished"]:
				# An inner class has its name after the file.
				failed[test.script.left(test.script.find(".gd") + 3)] = true
		var is_broken: bool = not log.finished or result.timed_out or (result.exit_code != 0 and failed.is_empty())
		for script in scripts:
			if is_broken or failed.has(script) or not script in log.scripts:
				passes[script] = false
	return passes


## How many seconds each script took, from the moments in which the log named it. Without the ones that did not end.
static func measure(results: Array[Dictionary]) -> Dictionary[String, float]:
	var times: Dictionary[String, float] = {}
	for result in results:
		var marks: Array = result.get("marks", [])
		for index in marks.size():
			if not marks[index][0].begins_with("res://") or (index == marks.size() - 1 and result.timed_out):
				continue
			var script: String = marks[index][0].left(marks[index][0].find(".gd") + 3)
			var end: int = marks[index + 1][1] if index + 1 < marks.size() else result.ended
			times[script] = times.get(script, 0.0) + (end - marks[index][1]) / 1000.0
	return times


static func _slowest(times: Dictionary[String, float]) -> String:
	var total := 0.0
	for script in times:
		total += times[script]
	if total < LONG_RUN or times.size() < 4:
		return ""
	var sorted := times.keys()
	sorted.sort_custom(func(a: String, b: String) -> bool: return times[a] > times[b])
	return "\n\nSlowest: " + ", ".join(sorted.slice(0, 3).map(func(script: String) -> String:
		return "%s %ds" % [script, roundi(times[script])])) + ", of %ds for all of them, one after the other." % roundi(total)


## Divides the scripts into groups that take similar time, by the seconds that they took before. Without those,
## the size of a file is a rough guess. The longest ones start first.
static func split(scripts: PackedStringArray, parallel: int, times := {}) -> Array[PackedStringArray]:
	if parallel == 1:
		return [scripts]
	var sizes: Dictionary[String, float] = {}
	var known_time := 0.0
	var known_size := 0.0
	for script in scripts:
		sizes[script] = FileAccess.get_file_as_bytes(script).size()
		if times.has(script):
			known_time += times[script]
			known_size += sizes[script]
	if known_time > 0.0:
		for script in scripts:
			sizes[script] = times.get(script, sizes[script] * known_time / maxf(known_size, 1.0))
	var sorted := Array(scripts)
	sorted.sort_custom(func(a: String, b: String) -> bool: return a < b if sizes[a] == sizes[b] else sizes[a] > sizes[b])
	var groups: Array[PackedStringArray] = []
	groups.resize(mini(scripts.size(), parallel * GROUPS_PER_PROCESS))
	var totals: Array[float] = []
	totals.resize(groups.size())
	totals.fill(0.0)
	for script: String in sorted:
		var lightest := totals.find(totals.min())
		groups[lightest].append(script)
		totals[lightest] += maxf(sizes[script], 0.01)
	return groups


## Joins the results of the processes of one run, as if a single one had run every script.
static func merge(results: Array[Dictionary]) -> Dictionary:
	var merged := {"output": "", "exit_code": 0, "timed_out": false}
	var log := {"tests": [] as Array[Dictionary], "scripts": PackedStringArray(), "skipped": PackedStringArray(),
			"loading": "", "finished": true, "last": PackedStringArray()}
	# The output is only shown to explain a run that ended badly, so it comes from the worst process.
	var worst := -1
	for result in results:
		var part := parse_log(result.output)
		log.tests.append_array(part.tests)
		log.scripts.append_array(part.scripts)
		log.skipped.append_array(part.skipped)
		log.last.append_array(part.last)
		log.loading += part.loading + "\n"
		log.finished = log.finished and part.finished
		merged.timed_out = merged.timed_out or result.timed_out
		var badness := (0 if part.finished else 2) + int(result.exit_code != 0) + int(not part.finished and not result.output.is_empty())
		if badness > worst:
			worst = badness
			merged.output = result.output
			merged.exit_code = result.exit_code
	merged["log"] = log
	return merged


## The test scripts in the given files and folders, or in those of the project's configuration.
static func find_scripts(config: Dictionary, paths: Array) -> PackedStringArray:
	var files: Array = paths
	var recursive := true
	if paths.is_empty():
		var dirs: Array = config.get("dirs", []) if config.get("dirs") is Array else []
		var tests: Array = config.get("tests", []) if config.get("tests") is Array else []
		files = dirs + tests
		recursive = config.get("include_subdirs") == true
		if files.is_empty():
			files = Array(USUAL_DIRS)
			recursive = true
	var prefix := str(config.get("prefix", "test_"))
	var suffix := str(config.get("suffix", ".gd"))
	var scripts := PackedStringArray()
	for entry: Variant in files:
		var path := Project.to_res(str(entry))
		var found := PackedStringArray()
		if DirAccess.dir_exists_absolute(path):
			for script in Project.list_files(["gd"], true, path):
				var is_direct := script.get_base_dir().trim_suffix("/") == path.trim_suffix("/")
				if (recursive or is_direct) and script.get_file().begins_with(prefix) and script.ends_with(suffix):
					found.append(script)
		elif FileAccess.file_exists(path):
			found.append(path)
		for script in found:
			if not script in scripts:
				scripts.append(script)
	return scripts


static func report(result: Dictionary, scripts: PackedStringArray, filter: String, seconds: float) -> String:
	var log := _log_of(result)
	var tests: Array[Dictionary] = log.tests
	var count := {"passed": 0, "failed": 0, "pending": 0, "risky": 0, "unfinished": 0}
	for test in tests:
		count[test.status] += 1
	var missing := _missing(scripts, log)
	var finished: bool = log.finished

	var totals := "%d passed, %d failed" % [count.passed, count.failed]
	if count.pending:
		totals += ", %d pending" % count.pending
	if count.risky:
		totals += ", %d without asserts" % count.risky
	totals += ", in %d of %d script(s)." % [scripts.size() - missing.size(), scripts.size()]
	var parts := PackedStringArray()
	if not finished:
		var last := ""
		if not log.last.is_empty():
			last = " The last test to start was %s." % ", and in other processes ".join(log.last)
		var why := "stopped after %ds" % seconds if result.timed_out else "ended early with exit code %d" % result.exit_code
		parts.append("INCOMPLETE: the tests %s.%s Up to there: %s" % [why, last, totals])
	elif count.failed or (result.exit_code != 0 and missing.is_empty()):
		parts.append("FAILED: " + totals)
	elif tests.is_empty() and missing.is_empty() and log.skipped.is_empty():
		parts.append("Error: No test ran%s." % (" because no name contains \"%s\"" % filter if filter else ""))
	elif not missing.is_empty():
		parts.append("INCOMPLETE: some scripts did not run. " + totals)
	else:
		parts.append("OK: " + totals)

	if not missing.is_empty():
		# When the run did not get to its end, it may just not have reached them.
		var section := ("Did not run, because they do not load or have no tests:" if finished else "Did not run:") + "\n- " + "\n- ".join(missing)
		var issues := _issues(log.loading)
		parts.append(section + ("\n" + Output.format_issues(issues, 20) if issues else ""))
	var failures := tests.filter(func(test: Dictionary) -> bool: return test.status == "failed")
	for test: Dictionary in failures.slice(0, MAX_FAILURES):
		parts.append("%s: %s\n%s" % [test.script, test.name, _details(test)])
	if failures.size() > MAX_FAILURES:
		parts.append("… and %d more failed tests. Use paths or filter to narrow the run." % (failures.size() - MAX_FAILURES))
	for status in ["pending", "risky"]:
		var names := tests.filter(func(t: Dictionary) -> bool: return t.status == status).map(
				func(t: Dictionary) -> String: return "- %s: %s" % [t.script, t.name])
		if names:
			parts.append(("Pending:\n" if status == "pending" else "Without asserts:\n") + "\n".join(names.slice(0, MAX_FAILURES)))
	if not log.skipped.is_empty():
		parts.append("Skipped by the script itself:\n- " + "\n- ".join(log.skipped))
	if not finished or (result.exit_code != 0 and failures.is_empty() and missing.is_empty()):
		parts.append("Output:\n" + Output.tail(result.output, 30, 4_000))
	return "\n\n".join(parts)


## Counts in how many of the runs each test failed, to tell an unstable test from a broken one.
static func report_repeated(results: Array[Dictionary], scripts: PackedStringArray, filter: String, seconds: float, wanted: int) -> String:
	var failures: Dictionary[String, Dictionary] = {}
	var completed := 0
	var passed_runs := 0
	var most_tests := 0
	for result in results:
		var log := _log_of(result)
		# Without time for this run, the ones before it still count.
		if result.timed_out and completed > 0:
			break
		# Something is wrong with the run itself, and one report says it best.
		if log.tests.is_empty() or not _missing(scripts, log).is_empty():
			return report(result, scripts, filter, seconds)
		if result.timed_out:
			break
		completed += 1
		most_tests = maxi(most_tests, log.tests.size())
		var failed: Array = log.tests.filter(func(t: Dictionary) -> bool: return t.status in ["failed", "unfinished"])
		# GUT can also fail for reasons that belong to no test.
		if failed.is_empty() and (result.exit_code != 0 or not log.finished):
			failed = [{"script": "GUT", "name": "exit code %d" % result.exit_code, "status": "failed",
					"messages": PackedStringArray([Output.tail(result.output, 15, 2_000)]), "text": ""}]
		passed_runs += int(failed.is_empty())
		for test: Dictionary in failed:
			var id := "%s: %s" % [test.script, test.name]
			if not failures.has(id):
				failures[id] = {"count": 0, "details": PackedStringArray()}
			failures[id].count += 1
			var details := _details(test) if test.status == "failed" else "  The run ended during this test, with exit code %d." % result.exit_code
			# Unstable tests often fail with other numbers each time. A few show the range.
			if not details in failures[id].details and failures[id].details.size() < 3:
				failures[id].details.append(details)
	if completed == 0:
		return report(results[0], scripts, filter, seconds)

	var ids := failures.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return failures[a].count > failures[b].count)
	var is_unstable := ids.any(func(id: String) -> bool: return failures[id].count < completed)
	var status := "OK" if ids.is_empty() else ("UNSTABLE" if is_unstable else "FAILED")
	var parts := PackedStringArray(["%s: %d of %d run(s) passed, with %d test(s) each." % [status, passed_runs, completed, most_tests]])
	if completed < wanted:
		parts.append("Only %d of the %d runs finished in %ds. Raise seconds, or narrow the run with paths or filter." % [completed, wanted, seconds])
	for id: String in ids.slice(0, MAX_FAILURES):
		parts.append("%s\n  Failed in %d of %d runs%s\n%s" % [id, failures[id].count, completed,
				"." if failures[id].details.size() == 1 else ". Different failures:", "\n".join(failures[id].details)])
	if ids.size() > MAX_FAILURES:
		parts.append("… and %d more tests." % (ids.size() - MAX_FAILURES))
	return "\n\n".join(parts)


## Splits GUT's log into tests. Returns {tests, scripts, skipped, loading, finished, last}: the scripts that
## GUT started, those that asked to be skipped, what was printed before the first one, and whether it
## got to the end. "last" has the test that was running, when it did not.
static func parse_log(output: String) -> Dictionary:
	var script_regex := RegEx.create_from_string("^(res://.+?\\.gd)(\\.\\w+)?$")
	var test_regex := RegEx.create_from_string("^\\* ((?:test|before_all|after_all)\\w*)(?:<parameterized>)?$")
	var skipped_regex := RegEx.create_from_string("^\\s+- \\[Script skipped\\]:\\s*(.*)$")
	var total_regex := RegEx.create_from_string("^\\d+/\\d+ passed\\.$")
	var status_regex := RegEx.create_from_string("^\\s+\\[(Failed|Pending|Risky)\\]:?\\s*(.*)$")
	var scripts := PackedStringArray()
	var tests: Array[Dictionary] = []
	var loading := PackedStringArray()
	var skipped := PackedStringArray()
	var script := ""
	var test := {}
	var finished := false
	var in_message := false
	for line in Output.strip_ansi(output).split("\n"):
		if line == "= Run Summary" or line.begins_with("[ERROR]:  Nothing was run") or line.begins_with("[GUT ERROR]:  Nothing was run"):
			finished = true
			break
		var heading := script_regex.search(line)
		var started := test_regex.search(line)
		if heading:
			script = line
			test = {}
			if not heading.get_string(1) in scripts:
				scripts.append(heading.get_string(1))
			continue
		if script.is_empty():
			loading.append(line)
			continue
		var skip := skipped_regex.search(line)
		if skip:
			skipped.append("%s: %s" % [script, skip.get_string(1)])
			continue
		var status := status_regex.search(line)
		if started:
			test = {"script": script, "name": started.get_string(1), "status": "passed", "messages": PackedStringArray(), "text": "", "printed": PackedStringArray()}
			tests.append(test)
			in_message = false
		if started or test.is_empty():
			continue
		test.text += line + "\n"
		if status:
			var kind := status.get_string(1).to_lower()
			if kind == "failed" or test.status == "passed":
				test.status = kind
			in_message = kind == "failed"
			if in_message:
				# GUT leaves the text out when the assert has no message.
				var message := status.get_string(2).strip_edges()
				test.messages.append("  " + (message if message else "(assert without a message)"))
		elif in_message and line.begins_with("    ") and not line.strip_edges().begins_with("--- "):
			# GUT writes line -1 for errors raised by the engine. Those are reported with their own location.
			if line.strip_edges() != "at line -1":
				test.messages.append("    " + line.strip_edges())
		else:
			in_message = false
			var content := line.strip_edges()
			# The line of "=" belongs to the summary that follows.
			if content.lstrip("=") and not content.begins_with("--- Awaiting") and not total_regex.search(line):
				test.printed.append(content)
	var last := PackedStringArray()
	if not finished and not tests.is_empty():
		last.append("%s in %s" % [tests[-1].name, tests[-1].script])
	# The test that was running did not get to its end, so it is not known to have passed.
	if not finished and not tests.is_empty() and tests[-1].status == "passed":
		tests[-1].status = "unfinished"
	# GUT also names before_all and after_all when they print something. They only matter when they fail.
	tests = tests.filter(func(t: Dictionary) -> bool: return t.name.begins_with("test") or t.status in ["failed", "unfinished"])
	return {"tests": tests, "scripts": scripts, "skipped": skipped, "loading": "\n".join(loading), "finished": finished, "last": last}


static func _log_of(result: Dictionary) -> Dictionary:
	return result.log if result.has("log") else parse_log(result.output)


## What the tests printed, also when they passed.
static func _printed(results: Array[Dictionary]) -> String:
	var parts := PackedStringArray()
	for index in results.size():
		var lines := PackedStringArray()
		for test: Dictionary in _log_of(results[index]).tests:
			if not test.printed.is_empty():
				lines.append("%s: %s\n  %s" % [test.script, test.name, "\n  ".join(test.printed)])
		if not lines.is_empty():
			parts.append(("Run %d:\n" % (index + 1) if results.size() > 1 else "") + "\n".join(lines))
	return "\n\nPrinted by the tests:\n" + (Output.tail("\n".join(parts), 200, 12_000) if parts else "(nothing)")


static func _missing(scripts: PackedStringArray, log: Dictionary) -> Array:
	return Array(scripts).filter(func(path: String) -> bool: return not path in log.scripts)


static func _details(test: Dictionary) -> String:
	var lines: PackedStringArray = test.messages.duplicate()
	var issues := _issues(test.text)
	if issues:
		lines.append(Output.format_issues(issues, 10).indent("  "))
	return "\n".join(lines)


## Errors in a part of the log, without the frames of GUT itself.
static func _issues(text: String) -> Array[Dictionary]:
	var issues := Output.parse_issues(text).filter(func(issue: Dictionary) -> bool:
		return issue.level == "ERROR" and not issue.message.begins_with("Failed to load script"))
	for issue in issues:
		issue.trace = PackedStringArray(Array(issue.trace).filter(
				func(frame: String) -> bool: return not "res://addons/gut/" in frame))
	return issues
