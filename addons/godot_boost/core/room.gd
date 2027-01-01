extends RefCounted
## Writes the floor, walls and ceiling of a rectangular 3D room into a scene, with the openings in its walls.
##
## The scene is edited as text, so nothing of the project runs and the rest of the file stays as it was.

const GodotText := preload("godot_text.gd")
const SIDES: PackedStringArray = ["north", "south", "west", "east"]
const PIECE := "^(Floor|Ceiling|Wall(North|South|West|East)\\d+)$"
const TINY := 0.001


## `args` are the ones of the build_room tool, with the paths already as res://.
static func build(args: Dictionary) -> String:
	var problem := _check(args)
	if problem:
		return "Error: " + problem
	var pieces := plan(args)
	var result := _write(args, pieces)
	if result.has("error"):
		return "Error: " + result.error

	var lines := PackedStringArray()
	for piece in pieces:
		lines.append("- %s: center %s, size %s" % [piece.name, _show(piece.center), _show(piece.size)])
	var text := "%s %s in %s, with %d pieces:\n%s" % [
		"Updated" if result.existed else "Added", result.path, args.scene, pieces.size(), "\n".join(lines)]
	if result.removed:
		text += "\n\nRemoved, because the room no longer has them: " + ", ".join(result.removed)
	return text + "\n\nIf the scene is open in the editor, it has to be reloaded. Check the level with check_level."


## Returns the pieces as {name, center, size, is_floor}.
static func plan(args: Dictionary) -> Array[Dictionary]:
	var low := _vector(args.corner)
	var inner := _vector(args.size)
	var high := low + inner
	# The floor and the ceiling go below and above the walls that the room has.
	var outer_low := low - Vector3(args.wall if "west" in args.sides else 0.0, 0, args.wall if "north" in args.sides else 0.0)
	var outer_high := high + Vector3(args.wall if "east" in args.sides else 0.0, 0, args.wall if "south" in args.sides else 0.0)
	var pieces: Array[Dictionary] = []
	if args.floor > 0:
		pieces.append(_piece("Floor", Vector3(outer_low.x, low.y - args.floor, outer_low.z), Vector3(outer_high.x, low.y, outer_high.z), true))
	if args.ceiling > 0:
		pieces.append(_piece("Ceiling", Vector3(outer_low.x, high.y, outer_low.z), Vector3(outer_high.x, high.y + args.ceiling, outer_high.z)))
	for side in SIDES:
		if not side in args.sides:
			continue
		var along_x: bool = side in ["north", "south"]
		# The north and south walls have the corners, so that no two walls overlap.
		var from: float = outer_low.x if along_x else low.z
		var to: float = outer_high.x if along_x else high.z
		var openings: Array = args.openings.filter(func(o: Dictionary) -> bool: return o.side == side)
		openings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
		var parts: Array[Array] = []
		for opening: Dictionary in openings:
			var start: float = opening.at - opening.width * 0.5
			var end: float = opening.at + opening.width * 0.5
			var top: float = opening.bottom + opening.height if opening.height > 0 else inner.y
			parts.append([from, start, 0.0, inner.y])
			parts.append([start, end, 0.0, opening.bottom])
			parts.append([start, end, top, inner.y])
			from = end
		parts.append([from, to, 0.0, inner.y])
		var count := 0
		for part in parts:
			if part[1] - part[0] < TINY or part[3] - part[2] < TINY:
				continue
			count += 1
			var a := Vector3(part[0], low.y + part[2], part[0])
			var b := Vector3(part[1], low.y + part[3], part[1])
			match side:
				"north": a.z = low.z - args.wall; b.z = low.z
				"south": a.z = high.z; b.z = high.z + args.wall
				"west": a.x = low.x - args.wall; b.x = low.x
				"east": a.x = high.x; b.x = high.x + args.wall
			pieces.append(_piece("Wall%s%d" % [side.capitalize(), count], a, b))
	return pieces


static func _piece(name: String, low: Vector3, high: Vector3, is_floor := false) -> Dictionary:
	return {"name": name, "center": (low + high) * 0.5, "size": high - low, "is_floor": is_floor}


static func _check(args: Dictionary) -> String:
	if args.room.is_empty() or args.room != args.room.validate_node_name():
		return "room must be a valid node name."
	if args.corner.size() != 3 or args.size.size() != 3:
		return "corner and size need 3 numbers, [x, y, z]."
	if _vector(args.size)[_vector(args.size).min_axis_index()] <= 0:
		return "Every number in size must be above 0."
	for side: String in args.sides:
		if not side in SIDES:
			return "There is no side \"%s\". Use %s." % [side, ", ".join(SIDES)]
	var low := _vector(args.corner)
	var high := low + _vector(args.size)
	for index: int in args.openings.size():
		var opening: Dictionary = args.openings[index]
		var label := "Opening %d, %s at %s" % [index + 1, opening.side, _number(opening.at)]
		if not opening.side in args.sides:
			return label + ": the room has no wall on that side."
		var axis := Vector3.AXIS_X if opening.side in ["north", "south"] else Vector3.AXIS_Z
		if opening.at - opening.width * 0.5 < low[axis] - TINY or opening.at + opening.width * 0.5 > high[axis] + TINY:
			return "%s: it goes past the wall, which is inside from %s to %s in %s. at is a position, not a distance from the corner." % [
				label, _number(low[axis]), _number(high[axis]), "x" if axis == Vector3.AXIS_X else "z"]
		if opening.bottom + opening.height > args.size[1] + TINY or opening.bottom >= args.size[1]:
			return "%s: it is higher than the wall, which has %s." % [label, _number(args.size[1])]
		for other: Dictionary in args.openings.slice(0, index):
			if other.side == opening.side and absf(other.at - opening.at) < (other.width + opening.width) * 0.5 - TINY:
				return "%s: it overlaps the one at %s." % [label, _number(other.at)]
	for key: String in ["floor_properties", "wall_properties"]:
		for line: String in args[key].split("\n", false):
			if RegEx.create_from_string("^[\\w/]+ = \\S").search(line) == null:
				return "%s: \"%s\" is not written as in a .tscn, such as: color = Color(0.5, 0.5, 0.5, 1)" % [key, line]
	return ""


## Returns {path, existed, removed}, or {error}.
static func _write(args: Dictionary, pieces: Array[Dictionary]) -> Dictionary:
	var original := FileAccess.get_file_as_string(args.scene)
	if not FileAccess.file_exists(args.scene):
		original = "[gd_scene format=3]\n\n[node name=\"%s\" type=\"Node3D\"]\n" % args.scene.get_file().get_basename().to_pascal_case()
	var text := original.replace("\r\n", "\n")
	var sections := GodotText.parse(text)
	if sections.is_empty() or sections[0].name != "gd_scene":
		return {"error": args.scene + " is not a scene in text format."}
	var chunks: Array[String] = []
	for index in sections.size():
		var end: int = sections[index + 1].start if index + 1 < sections.size() else text.length()
		chunks.append(text.substr(sections[index].start, end - sections[index].start).strip_edges(false) + "\n")

	var room: String = args.room if args.parent in ["", "."] else args.parent.path_join(args.room)
	var has_parent: bool = args.parent in ["", "."]
	var instance := ""
	var ids := {}
	var last_resource := 0
	# By name, the index of the pieces that the room has now.
	var old := {}
	var last_node := 0
	var last_in_room := -1
	var paths: Array[String] = []
	for index in sections.size():
		var attrs: Dictionary = sections[index].attrs
		paths.append("")
		if sections[index].name == "ext_resource":
			last_resource = index
			ids[GodotText.unquote(attrs.get("id", ""))] = true
			if GodotText.unquote(attrs.get("path", "")) == args.block:
				instance = "ExtResource(%s)" % attrs.id
		if sections[index].name != "node":
			continue
		last_node = index
		if not attrs.has("parent"):
			continue
		var parent := GodotText.unquote(attrs.parent)
		paths[index] = GodotText.unquote(attrs.name) if parent == "." else parent.path_join(GodotText.unquote(attrs.name))
		has_parent = has_parent or paths[index] == args.parent
		if paths[index] == room or paths[index].begins_with(room + "/"):
			last_in_room = index
		if parent == room and RegEx.create_from_string(PIECE).search(GodotText.unquote(attrs.name)):
			old[GodotText.unquote(attrs.name)] = index
	if last_node == 0:
		return {"error": args.scene + " has no nodes."}
	if not has_parent:
		return {"error": "There is no node \"%s\" in %s." % [args.parent, args.scene]}

	var resource := ""
	var type := " type=\"CSGBox3D\""
	if args.block:
		if instance.is_empty():
			var id: String = args.block.get_file().get_basename()
			while ids.has(id):
				id += "_"
			instance = "ExtResource(\"%s\")" % id
			resource = "[ext_resource type=\"PackedScene\" path=\"%s\" id=\"%s\"]\n" % [args.block, id]
		type = " instance=" + instance
	for name: String in old:
		var attrs: Dictionary = sections[old[name]].attrs
		if attrs.get("instance", "") != instance if args.block else attrs.get("type", "") != "\"CSGBox3D\"":
			return {"error": "%s/%s already exists and is not a piece of this kind. Rename it, or pass the block that the room uses." % [room, name]}

	var added := PackedStringArray()
	for piece in pieces:
		var props := {}
		var header := "[node name=\"%s\"%s parent=\"%s\"%s]" % [piece.name, type if not args.block else "", room, type if args.block else ""]
		var index: int = old.get(piece.name, -1)
		if index != -1:
			# What someone added to a piece stays, such as a group, a color or its unique_id.
			props = sections[index].props
			header = chunks[index].substr(0, GodotText._value_end(chunks[index], 1, "]") + 1)
			old.erase(piece.name)
		elif not args.block:
			props.use_collision = "true"
		props.erase("transform")
		props.size = "Vector3(%s)" % _show(piece.size).trim_prefix("(").trim_suffix(")")
		for line: String in (args.floor_properties if piece.is_floor else args.wall_properties).split("\n", false):
			props[line.get_slice(" = ", 0)] = line.substr(line.find(" = ") + 3)
		var chunk := header + "\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s)\n" % _show(piece.center).trim_prefix("(").trim_suffix(")")
		for key: String in props:
			chunk += "%s = %s\n" % [key, props[key]]
		if index == -1:
			added.append(chunk)
		else:
			chunks[index] = chunk
	for name: String in old:
		for path in paths:
			if path.begins_with(room.path_join(name) + "/"):
				return {"error": "%s/%s is no longer needed, but there are nodes below it. Move them first." % [room, name]}
		chunks[old[name]] = ""

	if last_in_room == -1:
		added.insert(0, "[node name=\"%s\" type=\"Node3D\" parent=\"%s\"]\n" % [args.room, args.parent if args.parent else "."])
	var place := last_node if last_in_room == -1 else last_in_room
	if added:
		chunks[place] += ("\n" if chunks[place] else "") + "\n".join(added)
	if resource:
		chunks[last_resource] += ("" if last_resource else "\n") + resource
	# Resources stay in a block, without empty lines between them.
	var result := ""
	for index in chunks.size():
		if chunks[index].is_empty():
			continue
		if result and not (sections[index].name == "ext_resource" and sections[index - 1].name == "ext_resource") and sections[index].name != "connection":
			result += "\n"
		elif sections[index].name == "connection" and sections[index - 1].name != "connection":
			result += "\n"
		result += chunks[index]
	if "\r\n" in original:
		result = result.replace("\n", "\r\n")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(args.scene.get_base_dir()))
	var file := FileAccess.open(args.scene, FileAccess.WRITE)
	if file == null or not file.store_string(result):
		return {"error": "%s could not be written." % args.scene}
	return {"path": room, "existed": last_in_room != -1, "removed": old.keys()}


static func _vector(numbers: Array) -> Vector3:
	return Vector3(numbers[0], numbers[1], numbers[2])


static func _show(value: Vector3) -> String:
	return "(%s, %s, %s)" % [_number(value.x), _number(value.y), _number(value.z)]


static func _number(value: float) -> String:
	# Adding 0 turns -0 into 0.
	return String.num(snappedf(value, 0.0001) + 0.0, 4).trim_suffix(".0")
