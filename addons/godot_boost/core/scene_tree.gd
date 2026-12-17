extends RefCounted
## Renders a saved .tscn as an indented tree plus its signal connections.

const GodotText := preload("godot_text.gd")


static func describe(path: String, with_properties := false) -> String:
	var sections := GodotText.parse(FileAccess.get_file_as_string(path))
	if sections.is_empty() or sections[0].name != "gd_scene":
		return "Error: %s is not a text scene (.tscn)." % path

	var resources := {}
	for s in sections:
		var id := GodotText.unquote(s.attrs.get("id", ""))
		if s.name == "ext_resource":
			resources["Ext" + id] = GodotText.unquote(s.attrs.get("path", "?"))
		elif s.name == "sub_resource":
			resources["Sub" + id] = "<%s>" % GodotText.unquote(s.attrs.get("type", "?"))

	var by_path := {}
	var top := {}
	var connections := PackedStringArray()
	for s in sections:
		var attrs: Dictionary = s.attrs
		if s.name == "connection":
			connections.append("%s.%s -> %s.%s()" % ["from", "signal", "to", "method"].map(
					func(key: String) -> String: return GodotText.unquote(attrs.get(key, "?"))))
		if s.name != "node":
			continue
		var name := GodotText.unquote(attrs.get("name", "?"))
		var node := {"label": _label(s, name, resources), "props": s.props, "children": []}
		if not attrs.has("parent"):
			top = node
			by_path["."] = node
			continue
		var parent := GodotText.unquote(attrs.parent)
		by_path[name if parent == "." else parent + "/" + name] = node
		if by_path.has(parent):
			by_path[parent].children.append(node)
		elif not top.is_empty():
			# The parent lives inside an instanced scene, so this file does not declare it.
			node.label = parent + "/" + node.label
			top.children.append(node)
	if top.is_empty():
		return "Error: %s has no nodes." % path

	var lines := PackedStringArray([path])
	_render(top, 0, with_properties, resources, lines)
	if not connections.is_empty():
		lines.append("\nSignal connections:")
		lines.append_array(connections)
	return "\n".join(lines)


static func _label(section: Dictionary, name: String, resources: Dictionary) -> String:
	var attrs: Dictionary = section.attrs
	var props: Dictionary = section.props
	var label := ("%" if props.get("unique_name_in_owner") == "true" else "") + name
	if attrs.has("instance"):
		label += " (%s %s)" % ["instance of" if attrs.has("parent") else "inherits", _deref(attrs.instance, resources)]
	elif attrs.has("type"):
		label += " (%s)" % GodotText.unquote(attrs.type)
	else:
		label += " (override of inherited node)"
	if props.has("script"):
		label += " script=" + _deref(props.script, resources)
	if attrs.has("groups"):
		label += " groups=" + ",".join(GodotText.strings(attrs.groups))
	return label


static func _render(node: Dictionary, depth: int, with_properties: bool, resources: Dictionary, lines: PackedStringArray) -> void:
	var indent := "  ".repeat(depth)
	lines.append(indent + node.label)
	if with_properties:
		for key: String in node.props:
			if key in ["script", "unique_name_in_owner"]:
				continue
			var value := " ".join(_deref(node.props[key], resources).split("\n"))
			lines.append("%s  . %s = %s" % [indent, key, value if value.length() <= 160 else value.left(160) + "…"])
	for child: Dictionary in node.children:
		_render(child, depth + 1, with_properties, resources, lines)


static func _deref(raw: String, resources: Dictionary) -> String:
	var out := raw
	for m in RegEx.create_from_string("(Ext|Sub)Resource\\(\\s*\"?([^\")\\s]+)\"?\\s*\\)").search_all(raw):
		out = out.replace(m.get_string(), resources.get(m.get_string(1) + m.get_string(2), m.get_string()))
	return out
