extends "links.gd"
## Remembers with which files each test script passed, and chooses the ones that a change can affect.
##
## A script is left out only when it passed before, and no file that it can reach has changed since then.
## When that cannot be known, the script runs.

const Runner := preload("runner.gd")
const STORE := "test_passes.json"
const VERSION := 1
const CONFIG := "res://.gutconfig.json"
## With "near", at most this many scripts for each changed file.
const MAX_NEAR := 5
## With "near", a script that took longer than this, in seconds, waits for "all", unless it has the name of the file.
const SLOW := 20.0

var _times: Dictionary = {}


## The state of every file, to call before the tests start: a file can change while they run.
static func take_snapshot() -> Dictionary:
	var hashes := {"engine": Engine.get_version_info().hash}
	var files := Project.list_files([], true)
	files.append(CONFIG)
	for path in files:
		if path.get_extension() != "uid" and FileAccess.file_exists(path):
			hashes[path] = FileAccess.get_md5(path).left(12)
	return hashes


## Records the result of a complete run: {script: whether it passed}.
static func record(results: Dictionary, snapshot: Dictionary, times := {}) -> void:
	var store := _load()
	store.times.merge(times, true)
	var id := str(snapshot.hash())
	store.snapshots[id] = snapshot
	store.last = id
	for script: String in results:
		if results[script]:
			store.scripts[script] = id
		else:
			store.scripts.erase(script)
	var used := {id: true}
	for script: String in store.scripts.keys():
		if FileAccess.file_exists(script):
			used[store.scripts[script]] = true
		else:
			store.scripts.erase(script)
	for old: String in store.snapshots.keys():
		if not used.has(old):
			store.snapshots.erase(old)
	var file := FileAccess.open(Runner.work_dir().path_join(STORE), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(store))


## The seconds that each script took the last time.
static func get_times() -> Dictionary:
	return _load().times


static func _load() -> Dictionary:
	var path := Runner.work_dir().path_join(STORE)
	var json := JSON.new()
	if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path)) == OK:
		if json.data is Dictionary and json.data.get("version") == VERSION:
			return json.data
	return {"version": VERSION, "snapshots": {}, "scripts": {}, "times": {}, "last": ""}


## Returns {scripts, note}: the ones to run, and why.
static func choose(scripts: PackedStringArray, config: Dictionary, snapshot: Dictionary, only_near: bool) -> Dictionary:
	return new()._choose(scripts, config, snapshot, only_near)


func _choose(scripts: PackedStringArray, config: Dictionary, snapshot: Dictionary, only_near: bool) -> Dictionary:
	var store := _load()
	_times = store.times
	_read_links()
	var shared := _get_shared(config)
	var unknown := PackedStringArray()
	var affected := PackedStringArray()
	# For each changed file, the scripts that reach it, and in how many steps.
	var near: Dictionary[String, Dictionary] = {}
	var changes_by_snapshot := {}
	for script in scripts:
		var id: String = store.scripts.get(script, "")
		if id.is_empty():
			unknown.append(script)
			continue
		if not changes_by_snapshot.has(id):
			changes_by_snapshot[id] = _compare(store.snapshots[id], snapshot)
		var changes: Dictionary = changes_by_snapshot[id]
		if changes.is_empty():
			continue
		var steps := _reach(script)
		var found := false
		for path: String in changes:
			var away: int = steps.get(path, 1000 if shared.has(path) or changes[path] == "removed" else -1)
			if away != -1:
				found = true
				near.get_or_add(path, {})[script] = away
		if found:
			affected.append(script)

	var chosen := unknown + affected
	if only_near:
		chosen = unknown.duplicate()
		# Only what changed since the last run: for the changes before that one, the closest scripts already ran.
		var recent: Dictionary = _compare(store.snapshots[store.last], snapshot) if store.last else {}
		for path in near:
			if not recent.has(path):
				continue
			for script in _closest(path, near[path]):
				if not script in chosen:
					chosen.append(script)
	return {"scripts": chosen, "is_complete": chosen.size() == unknown.size() + affected.size(), "note": _describe(scripts.size(), chosen, unknown, affected, near.keys())}


## The files that differ: {path: "changed", "new" or "removed"}.
func _compare(before: Dictionary, now: Dictionary) -> Dictionary:
	var changes := {}
	for path: String in now:
		if before.get(path) != now[path]:
			changes[path.trim_suffix(".import")] = "changed" if before.has(path) else "new"
	for path: String in before:
		# What named a removed file can be as it was, so every script may depend on it. Not on another test.
		if not now.has(path) and not path.get_file().begins_with("test_") and not path.get_extension() in DOCUMENTS:
			changes[path.trim_suffix(".import")] = "removed"
	return changes


## Files that count for every script: the settings, what starts with every run and what the links do not show.
func _get_shared(config: Dictionary) -> Dictionary:
	var shared := {"engine": true, "res://project.godot": true, CONFIG: true}
	var roots := PackedStringArray()
	for property in ProjectSettings.get_property_list():
		if property.name.begins_with("autoload/"):
			roots.append(Project.to_res(ResourceUID.ensure_path(str(ProjectSettings.get_setting(property.name)).trim_prefix("*"))))
	for key in ["pre_run_script", "post_run_script"]:
		if config.get(key):
			roots.append(Project.to_res(str(config[key])))
	for path in _files:
		if path.get_extension().to_lower() in ["cs", "csproj", "gdextension", "dll", "so", "dylib"] or path.begins_with("res://addons/gut/"):
			shared[path] = true
	for path in roots:
		shared.merge(_reach(path))
	return shared


## Every file that this one can lead to, and in how many steps.
func _reach(start: String) -> Dictionary:
	var steps := {start: 0}
	var queue := PackedStringArray([start])
	var at := 0
	while at < queue.size():
		var path := queue[at]
		at += 1
		var targets: Array = _links.get(path, {}).keys()
		for folder: String in _folder_links.get(path, {}):
			for file in _files:
				if file.begins_with(folder + "/"):
					targets.append(file)
		if path.get_extension() == "gd" and not path.begins_with("res://addons/") and "application/run/main_scene" in FileAccess.get_file_as_string(path):
			targets.append(Project.load_info().main_scene)
		for target: String in targets:
			# The settings name the autoloads and the main scene. They are looked at apart.
			if not steps.has(target) and target != "res://project.godot":
				steps[target] = steps[path] + 1
				queue.append(target)
	return steps


## The scripts with the name of the file, such as test_door.gd for door_settings.gd, and then those in the fewest
## steps from it. Among those, the ones that mention it, by file or class, most often.
func _closest(path: String, steps: Dictionary) -> Array:
	var stem := path.get_file().get_basename()
	if steps.has(path):
		return [path]
	var named: Array = steps.keys().filter(func(script: String) -> bool:
		var subject := script.get_file().get_basename().trim_prefix("test_").trim_suffix("_test")
		return "_%s_" % subject in "_%s_" % stem or "_%s_" % stem in "_%s_" % subject)
	named.sort_custom(func(a: String, b: String) -> bool: return a < b if steps[a] == steps[b] else steps[a] < steps[b])
	var others: Array = steps.keys().filter(func(script: String) -> bool: return not script in named)
	var fewest: int = steps.values().min()
	if named.size() >= MAX_NEAR:
		return named.slice(0, MAX_NEAR)
	var closest: Array = others.filter(func(script: String) -> bool: return steps[script] == fewest)
	var quick := closest.filter(func(script: String) -> bool: return _times.get(script, 0.0) <= SLOW)
	if quick.is_empty() and named.is_empty():
		closest.sort_custom(func(a: String, b: String) -> bool: return _times[a] < _times[b])
		return closest.slice(0, 1)
	closest = quick
	var words := RegEx.create_from_string("(?i)%s|%s" % [stem, stem.to_pascal_case()])
	var mentions := {}
	for script: String in closest:
		mentions[script] = words.search_all(FileAccess.get_file_as_string(script)).size()
	closest.sort_custom(func(a: String, b: String) -> bool: return a < b if mentions[a] == mentions[b] else mentions[a] > mentions[b])
	return named + closest.slice(0, MAX_NEAR - named.size())


func _describe(total: int, chosen: PackedStringArray, unknown: PackedStringArray, affected: PackedStringArray, changes: Array) -> String:
	var unchanged := total - unknown.size() - affected.size()
	var reasons := PackedStringArray()
	if affected:
		reasons.append("%d can be affected by what changed since they passed (%s%s)" % [
			affected.size(), ", ".join(changes.slice(0, 5)).replace("res://", ""), " and %d more" % (changes.size() - 5) if changes.size() > 5 else ""])
	if unknown:
		reasons.append("%d failed in their last run or have no complete run yet" % unknown.size())
	if unchanged:
		reasons.append("%d passed with the files as they are now" % unchanged)
	var text := "Of %d test script(s), %s." % [total, ", ".join(reasons)]
	var left := unknown.size() + affected.size() - chosen.size()
	if left > 0:
		text += " Only %d were chosen, the closest to what changed since the last run. The other %d are NOT known to pass: run with changed \"all\" before the work is done." % [chosen.size(), left]
	return text
