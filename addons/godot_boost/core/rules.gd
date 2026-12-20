extends RefCounted
## Project rules: conventions of this project that agents record and follow.
##
## Each rule is a Markdown file in .ai/rules. Its frontmatter lists the paths it applies to, as
## globs relative to the project folder. The files are meant to be committed and edited by hand.

const DIR := "res://.ai/rules"
const INDEX := DIR + "/index.md"
const MAX_NOTE := 2000


## Every rule: {file, title, paths, body}.
static func load_all() -> Array[Dictionary]:
	var rules: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(DIR):
		return rules
	for file in DirAccess.get_files_at(DIR):
		if file.get_extension() == "md" and file != INDEX.get_file():
			rules.append(_parse(file, FileAccess.get_file_as_string(DIR.path_join(file))))
	return rules


## Adds a note to the rule with this title, creating it if needed. Returns a message for the agent.
static func record(glob: String, title: String, note: String) -> String:
	glob = glob.strip_edges().replace("\\", "/").trim_prefix("res://")
	title = " ".join(title.strip_edges().split("\n", false))
	note = note.strip_edges()
	if glob.is_empty() or glob.is_absolute_path() or ".." in glob.split("/"):
		return "Error: The glob must be a path pattern inside the project, such as scenes/enemies/**/*.gd."
	if title.is_empty() or note.is_empty():
		return "Error: Both title and note are required."
	if note.length() > MAX_NOTE:
		return "Error: Keep the note under %d characters. Split it into several rules." % MAX_NOTE

	var file := slug(title) + ".md"
	var rule := {"title": title, "paths": PackedStringArray(), "body": "# %s\n" % title}
	if FileAccess.file_exists(DIR.path_join(file)):
		rule = _parse(file, FileAccess.get_file_as_string(DIR.path_join(file)))
	if not glob in rule.paths:
		rule.paths.append(glob)
	# Indents follow-up lines so a multi-line note stays one list item. A list starts after a blank line.
	var body: String = rule.body.strip_edges(false, true)
	var last_line := body.get_slice("\n", body.count("\n"))
	var separator := "\n" if last_line.begins_with("- ") or last_line.begins_with("  ") else "\n\n"
	rule.body = "%s%s- %s\n" % [body, separator, "\n  ".join(note.split("\n"))]

	DirAccess.make_dir_recursive_absolute(DIR)
	var error := _store(DIR.path_join(file), _serialize(rule))
	if error:
		return "Error: " + error
	write_index()
	return "Recorded in .ai/rules/%s, for %s." % [file, ", ".join(rule.paths)]


## The rules whose globs match any of the paths, with their full text.
static func for_paths(paths: PackedStringArray) -> String:
	var parts := PackedStringArray()
	for rule in load_all():
		var matched := PackedStringArray()
		for path in paths:
			if Array(rule.paths).any(func(glob: String) -> bool: return matches(glob, path)):
				matched.append(path)
		if not matched.is_empty():
			parts.append("## %s (.ai/rules/%s)\nApplies to: %s\n\n%s" % [rule.title, rule.file, ", ".join(matched), rule.body.strip_edges()])
	return "\n\n".join(parts)


## One line per rule, for the agent's guidelines and the index.
static func summary() -> PackedStringArray:
	var lines := PackedStringArray()
	for rule in load_all():
		lines.append("- %s: %s (`.ai/rules/%s`)" % [", ".join(Array(rule.paths).map(func(p: String) -> String: return "`%s`" % p)), rule.title, rule.file])
	return lines


static func write_index() -> void:
	var rules := load_all()
	if rules.is_empty() and not FileAccess.file_exists(INDEX):
		return
	var lines := PackedStringArray([
		"# Project rules", "",
		"Conventions of this project. Agents read the rules whose paths match the files they edit,",
		"and record new ones with Godot Boost's `record_rule` tool. Edit or delete them freely:",
		"Godot Boost rewrites this index.", "",
		"| Paths | Rule |", "|---|---|",
	])
	for rule in rules:
		var paths := ", ".join(Array(rule.paths).map(func(p: String) -> String: return "`%s`" % p.replace("|", "\\|")))
		lines.append("| %s | [%s](%s) |" % [paths, rule.title.replace("|", "\\|"), rule.file])
	_store(INDEX, "\n".join(lines) + "\n")


## Whether a path relative to the project matches a glob: `*` stays within a folder, `**` crosses them.
static func matches(glob: String, path: String) -> bool:
	return _glob_regex(glob).search(path.trim_prefix("res://")) != null


static func slug(title: String) -> String:
	var text := RegEx.create_from_string("[^a-z0-9]+").sub(title.to_lower(), "-", true).strip_edges().trim_prefix("-").trim_suffix("-")
	return text.left(60) if text else "rule"


static func _glob_regex(glob: String) -> RegEx:
	var pattern := ""
	var i := 0
	var in_braces := false
	while i < glob.length():
		var c := glob[i]
		if glob.substr(i, 3) == "**/":
			pattern += "(?:.*/)?"
			i += 3
			continue
		if glob.substr(i, 2) == "**":
			pattern += ".*"
			i += 2
			continue
		match c:
			"*": pattern += "[^/]*"
			"?": pattern += "[^/]"
			"{":
				pattern += "(?:"
				in_braces = true
			"}":
				pattern += ")" if in_braces else "\\}"
				in_braces = false
			",": pattern += "|" if in_braces else ","
			_:
				pattern += "\\" + c if c in ".+()[]^$|\\" else c
		i += 1
	return RegEx.create_from_string("^%s$" % pattern)


static func _parse(file: String, text: String) -> Dictionary:
	var src := text.replace("\r\n", "\n")
	var paths := PackedStringArray()
	var body := src
	if src.begins_with("---\n"):
		var end := src.find("\n---", 4)
		if end != -1:
			var in_paths := false
			for line in src.substr(4, end - 4).split("\n"):
				var stripped := line.strip_edges()
				if stripped.begins_with("paths:"):
					in_paths = true
					var inline := stripped.trim_prefix("paths:").strip_edges()
					for item in inline.trim_prefix("[").trim_suffix("]").split(",", false):
						paths.append(_unquote(item))
				elif in_paths and stripped.begins_with("- "):
					paths.append(_unquote(stripped.substr(2)))
				elif stripped and not line.begins_with(" "):
					in_paths = false
			body = src.substr(src.find("\n", end + 1) + 1)
	var heading := RegEx.create_from_string("(?m)^# (.+)$").search(body)
	return {"file": file, "title": heading.get_string(1).strip_edges() if heading else file.get_basename(), "paths": paths, "body": body}


static func _unquote(text: String) -> String:
	var value := text.strip_edges()
	if value.length() >= 2 and value[0] in "\"'" and value[-1] == value[0]:
		value = value.substr(1, value.length() - 2)
	return value


static func _serialize(rule: Dictionary) -> String:
	var lines := PackedStringArray(["---", "paths:"])
	for path: String in rule.paths:
		lines.append("  - " + JSON.stringify(path))
	lines.append("---")
	return "\n".join(lines) + "\n\n" + rule.body.strip_edges() + "\n"


static func _store(path: String, text: String) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "Could not write %s: %s" % [path, error_string(FileAccess.get_open_error())]
	file.store_string(text)
	return ""
