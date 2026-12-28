extends RefCounted
## Renders a saved .tscn as an indented tree plus its signal connections.
##
## Scenes that inherit from another one are shown with the nodes they get from it. Everything is read
## as text, so no script of the project runs.

const GodotText := preload("godot_text.gd")
const MAX_LINES := 600
## Properties that say how big something is.
const DIMENSIONS: PackedStringArray = ["size", "radius", "height", "top_radius", "bottom_radius", "target_position"]

var _expand := false
var _layout := false
var _properties := false
## Scenes that were already read, by path.
var _files: Dictionary[String, Array] = {}


## Options: expand (show the inside of instances), layout (positions and sizes), properties, and
## node (the path of the only branch to show).
static func describe(path: String, options := {}) -> String:
	return new()._describe(path, options)


func _describe(path: String, options: Dictionary) -> String:
	_expand = options.get("expand", false)
	_layout = options.get("layout", false)
	_properties = options.get("properties", false)
	var scene := _load(path, [])
	if scene.has("error"):
		return "Error: " + scene.error

	var branch := str(options.get("node", "")).trim_prefix("./").trim_suffix("/")
	var top: Dictionary = scene.top
	if branch and branch != ".":
		if not scene.by_path.has(branch):
			var names: Array = top.children.map(func(child: Dictionary) -> String: return child.name)
			return "Error: There is no node \"%s\" in %s. Use its path from the root, without the root's name. The root has: %s%s" % [
					branch, path, ", ".join(names), "" if _expand else ". The inside of instances needs expand."]
		top = scene.by_path[branch]
	else:
		branch = ""

	var lines := PackedStringArray([path + (" > " + branch if branch else "")])
	if _layout:
		lines.append("at = position in the parent, scene = position from the root of this scene when it differs. Rotations in degrees.")
	_render(top, 0, _parent_space(scene, branch), top == scene.top, lines)
	if lines.size() > MAX_LINES:
		var hidden := lines.size() - MAX_LINES
		lines = lines.slice(0, MAX_LINES)
		lines.append("… and %d more lines. Use node to show one branch." % hidden)
	var connections: PackedStringArray = scene.connections.filter(func(c: Dictionary) -> bool:
		return branch.is_empty() or _is_inside(c.from, branch) or _is_inside(c.to, branch)).map(
			func(c: Dictionary) -> String: return "%s.%s -> %s.%s()" % [
					scene.top.name if c.from == "." else c.from, c.signal, scene.top.name if c.to == "." else c.to, c.method])
	if not connections.is_empty():
		lines.append("\nSignal connections:")
		lines.append_array(connections)
	return "\n".join(lines)


## Returns {top, by_path, connections}, or {error}. `parents` are the scenes being read, to stop at
## one that contains itself.
func _load(path: String, parents: Array) -> Dictionary:
	if path in parents:
		return {"error": "%s contains itself." % path}
	if not _files.has(path):
		_files[path] = GodotText.parse(FileAccess.get_file_as_string(path)) if path.get_extension() == "tscn" else []
	var sections: Array = _files[path]
	if sections.is_empty() or sections[0].name != "gd_scene":
		return {"error": "%s is not a text scene (.tscn)." % path}

	var resources := _read_resources(sections)
	var scene := {"top": {}, "by_path": {}, "connections": []}
	for s: Dictionary in sections:
		if s.name == "connection":
			var connection := {}
			for key in ["from", "signal", "to", "method"]:
				connection[key] = GodotText.unquote(s.attrs.get(key, "?"))
			scene.connections.append(connection)
		elif s.name == "node":
			_add_node(scene, s, resources, parents + [path])
	if scene.top.is_empty():
		return {"error": "%s has no nodes." % path}
	return scene


func _add_node(scene: Dictionary, section: Dictionary, resources: Dictionary, parents: Array) -> void:
	var attrs: Dictionary = section.attrs
	var props := {}
	for key: String in section.props:
		props[key] = _deref(section.props[key], resources)
	var name := GodotText.unquote(attrs.get("name", "?"))
	var instance := _deref(attrs.instance, resources) if attrs.has("instance") else ""
	var groups := GodotText.strings(attrs.get("groups", ""))
	var node := {
		"name": name, "type": GodotText.unquote(attrs.get("type", "")), "instance": instance, "is_base": false,
		"groups": groups, "props": props, "defaults": {}, "children": [], "mark": "", "outside": "",
	}

	if not attrs.has("parent"):
		scene.top = node
		scene.by_path["."] = node
		if instance:
			node.is_base = true
			_fill_from(scene, node, "", parents, true)
		return

	var parent := GodotText.unquote(attrs.parent)
	var path := name if parent == "." else parent + "/" + name
	if scene.by_path.has(path) and not attrs.has("type") and not attrs.has("instance"):
		# Changes a node that comes from the inherited or instanced scene.
		var changed: Dictionary = scene.by_path[path]
		changed.props.merge(props, true)
		for group in groups:
			if not group in changed.groups:
				changed.groups.append(group)
		changed.mark = "inherited, changed here" if changed.mark.begins_with("inherited") else "changed here"
		return
	scene.by_path[path] = node
	if scene.by_path.has(parent):
		scene.by_path[parent].children.append(node)
	elif not scene.top.is_empty():
		# The parent is inside an instance that is not shown.
		node.outside = parent + "/"
		scene.top.children.append(node)
	if instance:
		_fill_from(scene, node, path, parents, _expand)


## Takes what a node gets from the scene that it instances, or inherits when it is the root.
func _fill_from(scene: Dictionary, node: Dictionary, path: String, parents: Array, with_children: bool) -> void:
	var source := _load(node.instance, parents)
	if source.has("error"):
		return
	node.type = source.top.type
	node.defaults = source.top.defaults.merged(source.top.props, true)
	for group: String in source.top.groups:
		if not group in node.groups:
			node.groups.append(group)
	if not with_children:
		return
	node.children = source.top.children
	for inner: String in source.by_path:
		if inner == ".":
			continue
		var child: Dictionary = source.by_path[inner]
		if node.is_base:
			child.mark = "inherited"
		scene.by_path[path + "/" + inner if path else inner] = child
	for connection: Dictionary in source.connections:
		for end in ["from", "to"]:
			if path:
				connection[end] = path if connection[end] == "." else path + "/" + connection[end]
		scene.connections.append(connection)


func _render(node: Dictionary, depth: int, parent_space: Variant, is_root: bool, lines: PackedStringArray) -> void:
	var indent := "  ".repeat(depth)
	var line := indent + _label(node)
	# The scene is described from its own root, wherever that is.
	var space: Variant = _space_of(node, parent_space, is_root)
	if _layout:
		line += _describe_layout(node, parent_space, space, is_root)
	lines.append(line)
	if _properties:
		for key: String in node.props:
			if key in ["script", "unique_name_in_owner"]:
				continue
			var value := " ".join(node.props[key].split("\n"))
			lines.append("%s  . %s = %s" % [indent, key, value if value.length() <= 160 else value.left(160) + "…"])
	for child: Dictionary in node.children:
		_render(child, depth + 1, space, false, lines)


func _label(node: Dictionary) -> String:
	var all: Dictionary = node.defaults.merged(node.props, true)
	# What the instanced scene already has is left out, unless its inside is shown.
	var shown: Dictionary = all if _expand or node.is_base else node.props
	var label: String = ("%" if shown.get("unique_name_in_owner") == "true" else "") + node.outside + node.name
	if node.instance:
		label += " (%s %s)" % ["inherits" if node.is_base else "instance of", node.instance]
	elif node.type:
		label += " (%s)" % node.type
	else:
		label += " (override of inherited node)"
	if node.mark:
		label += " [%s]" % node.mark
	if shown.has("script"):
		label += " script=" + shown.script
	if not node.groups.is_empty():
		label += " groups=" + ",".join(node.groups)
	return label


# Layout


static func _describe_layout(node: Dictionary, parent_space: Variant, space: Variant, is_root: bool) -> String:
	var props: Dictionary = node.defaults.merged(node.props, true)
	var out := ""
	var own: Variant = _local(props)
	if own is Transform3D and not is_root:
		out += " at " + _vector(own.origin)
		if parent_space is Transform3D and not parent_space.is_equal_approx(Transform3D.IDENTITY):
			out += " scene " + _vector(space.origin)
		var degrees: Vector3 = own.basis.get_euler() * 180.0 / PI
		if not (degrees / 100.0).is_zero_approx():
			out += " rotation " + _vector(degrees)
		if not own.basis.get_scale().is_equal_approx(Vector3.ONE):
			out += " scale " + _vector(own.basis.get_scale())
	elif own is Transform2D and not is_root:
		out += " at " + _vector(own.origin)
		if parent_space is Transform2D and not parent_space.is_equal_approx(Transform2D.IDENTITY):
			out += " scene " + _vector(space.origin)
		if props.has("rotation"):
			out += " rotation " + _number(rad_to_deg(props.rotation.to_float()))
		if props.has("scale"):
			out += " scale " + _short(props.scale)
	elif props.has("offset_right") or props.has("offset_left"):
		# A Control. Its place also depends on the anchors and on its container.
		out += " offsets (%s)" % ", ".join(["left", "top", "right", "bottom"].map(
				func(side: String) -> String: return _short(props.get("offset_" + side, "0.0"))))
	for key: String in props:
		var value: String = props[key]
		var is_place := key in ["position", "rotation", "scale", "transform"]
		# Vectors set on an instance are usually measures that its script exports.
		if key in DIMENSIONS or (node.instance and not is_place and node.props.has(key) and value.begins_with("Vector")):
			out += " %s=%s" % [key, _short(value)]
		elif key in ["shape", "mesh"] and value.begins_with("<"):
			out += " %s=%s" % [key, value]
	return out


## The space that the children of a node are in: null when it is not known.
static func _space_of(node: Dictionary, parent_space: Variant, is_root: bool) -> Variant:
	var type: String = node.type
	if is_root:
		if type == "" or not ClassDB.class_exists(type):
			return null
		return Transform2D.IDENTITY if ClassDB.is_parent_class(type, "CanvasItem") else Transform3D.IDENTITY
	if type and ClassDB.class_exists(type):
		if ClassDB.is_parent_class(type, "Control"):
			return null
		if ClassDB.is_parent_class(type, "CanvasLayer"):
			return Transform2D.IDENTITY
		if not ClassDB.is_parent_class(type, "Node3D") and not ClassDB.is_parent_class(type, "Node2D"):
			# A plain Node does not pass on the place of its parent.
			return Transform3D.IDENTITY
	var own: Variant = _local(node.defaults.merged(node.props, true))
	if own == null:
		if ClassDB.is_parent_class(type, "Node2D") and parent_space is Transform3D:
			return Transform2D.IDENTITY
		return parent_space
	if own is Transform3D:
		return parent_space * own if parent_space is Transform3D else own
	if parent_space == null:
		return null
	return parent_space * own if parent_space is Transform2D else own


## The transform saved on a node, or null when it has none.
static func _local(props: Dictionary) -> Variant:
	if str(props.get("transform", "")).begins_with("Transform3D("):
		return str_to_var(props.transform)
	var position: String = props.get("position", "")
	var scale: String = props.get("scale", "")
	if position.begins_with("Vector3("):
		return Transform3D(Basis.IDENTITY, str_to_var(position))
	if position.begins_with("Vector2(") or scale.begins_with("Vector2(") or (props.has("rotation") and not props.rotation.begins_with("Vector3")):
		return Transform2D(str(props.get("rotation", "0")).to_float(),
				str_to_var(scale) if scale.begins_with("Vector2(") else Vector2.ONE, 0.0,
				str_to_var(position) if position.begins_with("Vector2(") else Vector2.ZERO)
	return null


## The space around a branch, following its parents from the root.
func _parent_space(scene: Dictionary, branch: String) -> Variant:
	if branch.is_empty():
		return null
	var space: Variant = _space_of(scene.top, null, true)
	var path := ""
	for part in branch.split("/").slice(0, -1):
		path = path.path_join(part)
		if not scene.by_path.has(path):
			return null
		space = _space_of(scene.by_path[path], space, false)
	return space


static func _vector(value: Variant) -> String:
	var numbers := PackedStringArray()
	for axis in 3 if value is Vector3 else 2:
		numbers.append(_number(value[axis]))
	return "(%s)" % ", ".join(numbers)


static func _number(value: float) -> String:
	# Adding zero turns -0 into 0.
	return String.num(snappedf(value, 0.001) + 0.0, 3).trim_suffix(".0")


static func _short(raw: String) -> String:
	if raw.begins_with("Vector2(") or raw.begins_with("Vector3("):
		return _vector(str_to_var(raw))
	return _number(raw.to_float()) if raw.is_valid_float() else raw


# Resources


## Text to show for each resource of a scene file: the path, or the type and its measures.
static func _read_resources(sections: Array) -> Dictionary:
	var resources := {}
	for s: Dictionary in sections:
		var id := GodotText.unquote(s.attrs.get("id", ""))
		if s.name == "ext_resource":
			resources["Ext" + id] = GodotText.unquote(s.attrs.get("path", "?"))
		elif s.name == "sub_resource":
			var text := GodotText.unquote(s.attrs.get("type", "?"))
			for key: String in s.props:
				if key in DIMENSIONS:
					text += " %s=%s" % [key, _short(s.props[key])]
			resources["Sub" + id] = "<%s>" % text
	return resources


static func _deref(raw: String, resources: Dictionary) -> String:
	if not "Resource(" in raw:
		return raw
	var out := raw
	for m in RegEx.create_from_string("(Ext|Sub)Resource\\(\\s*\"?([^\")\\s]+)\"?\\s*\\)").search_all(raw):
		out = out.replace(m.get_string(), resources.get(m.get_string(1) + m.get_string(2), m.get_string()))
	return out


static func _is_inside(path: String, branch: String) -> bool:
	return path == branch or path.begins_with(branch + "/")
