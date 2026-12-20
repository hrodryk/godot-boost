extends RefCounted
## Extracts structured errors and warnings from Godot's console output.


static func parse_issues(output: String) -> Array[Dictionary]:
	var header_regex := RegEx.create_from_string("^(?:(?:SCRIPT|USER|USER SCRIPT|SHADER) )?(ERROR|WARNING): (.*)$")
	var at_regex := RegEx.create_from_string("^\\s+at: .*\\((.+:\\d+)\\)\\s*$")
	var frame_regex := RegEx.create_from_string("^\\s+\\[\\d+\\] (.+)$")
	var issues: Array[Dictionary] = []
	var seen := {}
	var current := {}
	for line in (strip_ansi(output) + "\nend").split("\n"):
		var header := header_regex.search(line)
		if not current.is_empty() and (header or not (line.begins_with(" ") or line.begins_with("\t"))):
			var key := "%s|%s|%s" % [current.level, current.message, current.location]
			if not seen.has(key):
				seen[key] = true
				issues.append(current)
			current = {}
		if header:
			current = {"level": header.get_string(1), "message": header.get_string(2), "location": "", "trace": PackedStringArray()}
		elif not current.is_empty():
			var at := at_regex.search(line)
			var frame := frame_regex.search(line)
			if at:
				current.location = at.get_string(1)
			elif frame and "res://" in frame.get_string(1):
				current.trace.append(frame.get_string(1))
	return issues


static func format_issues(issues: Array[Dictionary], limit := 50) -> String:
	var lines := PackedStringArray()
	for issue: Dictionary in issues.slice(0, limit):
		# Engine errors point at C++ sources, so the script frame is the useful location.
		var where: String = issue.location
		if not where.begins_with("res://") and not issue.trace.is_empty():
			where = issue.trace[0]
		lines.append("%s %s: %s" % [issue.level, where, issue.message])
		for frame: String in issue.trace:
			if not where in frame:
				lines.append("    from " + frame)
	if issues.size() > limit:
		lines.append("… and %d more" % (issues.size() - limit))
	return "\n".join(lines)


## Keeps the end of long output, where the relevant part usually is.
static func tail(text: String, max_lines: int, max_chars := 20_000) -> String:
	var lines := strip_ansi(text).strip_edges(false, true).split("\n")
	var out := "\n".join(lines.slice(maxi(lines.size() - max_lines, 0)))
	var cut := lines.size() > max_lines or out.length() > max_chars
	return ("[earlier output omitted]\n" if cut else "") + out.right(max_chars)


static func strip_ansi(text: String) -> String:
	return RegEx.create_from_string("\\x1b\\[[0-9;]*m").sub(text, "", true).replace("\r", "")
