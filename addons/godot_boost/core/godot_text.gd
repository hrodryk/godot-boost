extends RefCounted
## Parser for Godot's scene text format (.tscn).
##
## Each section is {name, attrs, props, start}, where start is its place in the text, with \n as line end. Values are kept as raw text, so reading a scene
## never loads its resources or runs its scripts.


static func parse(text: String) -> Array[Dictionary]:
	var src := text.replace("\r\n", "\n")
	var sections: Array[Dictionary] = []
	var current := {"name": "", "attrs": {}, "props": {}}
	var i := 0
	while i < src.length():
		var c := src[i]
		if c in " \t\n":
			i += 1
		elif c == ";":
			i = _line_end(src, i) + 1
		elif c == "[":
			var end := _value_end(src, i + 1, "]")
			current = _parse_header(src.substr(i + 1, end - i - 1))
			current.start = i
			sections.append(current)
			i = end + 1
		else:
			var eol := _line_end(src, i)
			var eq := src.find("=", i)
			if eq == -1 or eq > eol:
				i = eol + 1
				continue
			var end := _value_end(src, eq + 1, "\n")
			current.props[src.substr(i, eq - i).strip_edges()] = src.substr(eq + 1, end - eq - 1).strip_edges()
			i = end + 1
	return sections


## Decodes a raw "string" or &"StringName". Other values are returned unchanged.
static func unquote(raw: String) -> String:
	var text := raw.trim_prefix("&")
	if text.length() >= 2 and text.begins_with("\"") and text.ends_with("\""):
		return text.substr(1, text.length() - 2).replace("\\\"", "\"").replace("\\\\", "\\")
	return raw


## Every quoted string in a raw value, such as the items of an array.
static func strings(raw: String) -> PackedStringArray:
	var found := PackedStringArray()
	for m in RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"").search_all(raw):
		found.append(m.get_string(1))
	return found


static func _line_end(src: String, from: int) -> int:
	var eol := src.find("\n", from)
	return src.length() if eol == -1 else eol


## Finds `delimiter` outside of strings and brackets.
static func _value_end(src: String, from: int, delimiter: String) -> int:
	var depth := 0
	var i := from
	while i < src.length():
		var c := src[i]
		if c == "\"":
			i += 1
			while i < src.length() and src[i] != "\"":
				i += 2 if src[i] == "\\" else 1
		elif depth == 0 and c == delimiter:
			return i
		elif c in "([{":
			depth += 1
		elif c in ")]}":
			depth -= 1
		i += 1
	return src.length()


static func _parse_header(header: String) -> Dictionary:
	var name := header.strip_edges().get_slice(" ", 0)
	var attrs := {}
	var i := header.find(name) + name.length()
	while i < header.length():
		var eq := header.find("=", i)
		if eq == -1:
			break
		var end := _value_end(header, eq + 1, " ")
		attrs[header.substr(i, eq - i).strip_edges()] = header.substr(eq + 1, end - eq - 1)
		i = end + 1
	return {"name": name, "attrs": attrs, "props": {}}
