extends SceneTree
# Measures a 3D level: where a body can stand, walk, drop and jump. What to do comes in a JSON file.
#
# The level is divided into columns. Rays find every floor of each column, and a capsule tells on which
# ones the body fits. Places that touch are joined into a piece of ground, and then the edges of
# each piece are searched for drops and jumps to other pieces.

const MAX_COLUMNS := 600_000
const MAX_FLOORS := 16
const MAP_WIDTH := 100
const MAX_LISTED := 12
const MAX_BOXES := 2500
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const LETTERS := "ABCDEFGHIJKLMNOPQRTUVWXYZ"

var _job: Dictionary
var _scene: Node
var _space: PhysicsDirectSpaceState3D
var _ray := PhysicsRayQueryParameters3D.new()
var _body := PhysicsShapeQueryParameters3D.new()
var _cell: float
## The lowest corner of the grid, and its size in columns.
var _origin: Vector3
var _columns: Vector2i
var _top: float
var _region: AABB

# One entry for each column: its first place in the arrays below, how many it has, and its lowest floor.
var _first := PackedInt32Array()
var _count := PackedInt32Array()
var _lowest := PackedFloat32Array()
# One entry for each place where the body fits.
var _places := PackedVector3Array()
var _place_columns := PackedInt32Array()
var _is_flat := PackedByteArray()
var _owners: Array[Node] = []
var _pieces := PackedInt32Array()

var _graph := AStar3D.new()
var _members: Array[PackedInt32Array] = []
## For each piece of ground, the pieces that the body can go to from it.
var _ways: Dictionary[int, Dictionary] = {}
var _fits_cache: Dictionary[Vector3i, bool] = {}
var _falls: Array[Vector3] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_job = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	await process_frame
	var problem: String = await _measure()
	if problem:
		print("GODOT_BOOST_PROBLEM ", problem)
		quit(1)
		return
	print("GODOT_BOOST_LEVEL_DONE")
	quit()


## Returns what went wrong, or an empty text.
func _measure() -> String:
	var packed := load(_job.scene) as PackedScene
	_scene = packed.instantiate() if packed else null
	if _scene == null:
		return "The scene could not be loaded."
	root.add_child(_scene)
	current_scene = _scene
	for i in 3:
		await physics_frame
	if not is_instance_valid(_scene) or not _scene.is_inside_tree():
		return "The scene closed itself when it started."
	paused = true
	for path: String in _job.without:
		var node := _scene.get_node_or_null(NodePath(path))
		if node == null or node == _scene:
			return "There is no node %s to leave out." % path
		node.free()
	await physics_frame
	await physics_frame

	var region := _scene
	if _job.node:
		region = _scene.get_node_or_null(NodePath(_job.node))
		if region == null:
			return "There is no node %s." % _job.node
	var box := _get_bounds(region)
	if box.size == Vector3.ZERO:
		return "There are no collision shapes of scenery in %s." % (_job.node if _job.node else "the scene")
	_cell = _job.cell
	_origin = ((box.position - Vector3.ONE) / _cell).floor() * _cell
	_top = box.end.y + _job.body_height
	_columns = Vector2i(ceili((box.end.x + 1.0 - _origin.x) / _cell), ceili((box.end.z + 1.0 - _origin.z) / _cell))
	if _columns.x * _columns.y > MAX_COLUMNS:
		return "The level is too large for cells of %s m. Raise cell to %.2f, or choose a node." % [
			_cell, ceilf(_cell * sqrt(float(_columns.x * _columns.y) / MAX_COLUMNS) * 20.0) / 20.0]
	var start := _find_point(_job.start)
	if start == Vector3.INF:
		return "There is no node %s to start from, or it has no place in 3D." % _job.start
	_region = box.grow(1.0)
	var goals: Array[Vector3] = []
	# For a goal that groups a part of the level, the space that it takes.
	var areas: Array[AABB] = []
	for goal: String in _job.goals:
		goals.append(_find_point(goal))
		if goals[-1] == Vector3.INF:
			return "There is no node %s, or it has no place in 3D." % goal
		var group := _scene.get_node_or_null(NodePath(goal))
		areas.append(_get_bounds(group) if group and group.get_class() == "Node3D" and not group.scene_file_path else AABB())
		if areas[-1].size:
			goals[-1] = areas[-1].get_center()

	_prepare_queries()
	_find_places()
	_join_places()
	var first := _get_closest(start, 2.0 + _job.body_radius)
	if first == -1:
		return "The body does not fit at the start, %s, or there is no ground below it. Check body_radius, body_height and mask." % _show(start)
	var reached := _explore(_pieces[first])
	_report(first, reached, goals, areas)
	return ""


## A node path, or "x, y, z".
func _find_point(text: String) -> Vector3:
	var numbers := text.split_floats(",")
	if numbers.size() == 3 and text.get_slice(",", 0).strip_edges().is_valid_float():
		return Vector3(numbers[0], numbers[1], numbers[2])
	var node := _scene.get_node_or_null(NodePath(text)) as Node3D
	return node.global_position if node else Vector3.INF


func _get_bounds(region: Node) -> AABB:
	var boxes: Array[AABB] = []
	var nodes := region.find_children("*", "Node3D", true, false)
	nodes.append(region)
	for node in nodes:
		if node is CollisionShape3D:
			var body := (node as CollisionShape3D).get_parent()
			if node.shape and not node.disabled and body is StaticBody3D and not node.shape is WorldBoundaryShape3D:
				boxes.append(node.global_transform * (node.shape as Shape3D).get_debug_mesh().get_aabb())
		elif node is CollisionPolygon3D and node.get_parent() is StaticBody3D:
			for point: Vector2 in node.polygon:
				boxes.append(AABB(node.global_transform * Vector3(point.x, point.y, 0), Vector3.ZERO))
		elif node is CSGShape3D and node.is_root_shape() and node.use_collision:
			boxes.append(node.global_transform * node.get_aabb())
		elif node is GridMap:
			for used: Vector3i in node.get_used_cells():
				boxes.append(node.global_transform * AABB(node.map_to_local(used) - node.cell_size * 0.5, node.cell_size))
	var all := AABB()
	for index in boxes.size():
		all = boxes[index] if index == 0 else all.merge(boxes[index])
	return all


func _prepare_queries() -> void:
	_space = root.world_3d.direct_space_state
	# Whatever moves by itself is not scenery.
	var moving: Array[RID] = []
	for body: PhysicsBody3D in root.find_children("*", "PhysicsBody3D", true, false):
		if not body is StaticBody3D:
			moving.append(body.get_rid())
	var capsule := CapsuleShape3D.new()
	capsule.radius = _job.body_radius - 0.01
	# What is lower than a step does not stop the body.
	capsule.height = maxf(_job.body_height - _job.step_height - 0.04, capsule.radius * 2.0)
	_body.shape = capsule
	_body.collision_mask = _job.mask
	_body.exclude = moving
	_ray.collision_mask = _job.mask
	_ray.exclude = moving


func _find_places() -> void:
	_first.resize(_columns.x * _columns.y)
	_count.resize(_first.size())
	_lowest.resize(_first.size())
	_lowest.fill(INF)
	var steepest := cos(deg_to_rad(_job.max_slope)) - 0.001
	for z in _columns.y:
		for x in _columns.x:
			var column := z * _columns.x + x
			_first[column] = _places.size()
			var from := Vector3(_origin.x + (x + 0.5) * _cell, _top, _origin.z + (z + 0.5) * _cell)
			for i in MAX_FLOORS:
				_ray.from = from
				_ray.to = Vector3(from.x, _origin.y, from.z)
				var hit := _space.intersect_ray(_ray)
				if hit.is_empty():
					break
				var place: Vector3 = hit.position
				_lowest[column] = place.y
				if hit.normal.y >= steepest and _fits(place, _job.body_radius * (1.0 / hit.normal.y - 1.0)):
					_places.append(place)
					_place_columns.append(column)
					_is_flat.append(int(hit.normal.y > 0.999))
					_owners.append(hit.collider)
				from.y = place.y - 0.01
			_count[column] = _places.size() - _first[column]


## Whether the body fits with its feet here.
func _fits(place: Vector3, lift := 0.0) -> bool:
	_body.transform.origin = place + Vector3.UP * (lift + _job.step_height + 0.03 + (_body.shape as CapsuleShape3D).height * 0.5)
	return _space.intersect_shape(_body, 1).is_empty()


func _join_places() -> void:
	_graph.reserve_space(maxi(_places.size(), 1))
	for index in _places.size():
		_graph.add_point(index, _places[index])
	var climb := tan(deg_to_rad(_job.max_slope)) * _cell
	for index in _places.size():
		var column := _get_column(index)
		for direction: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
			var next := column + direction
			if not _is_inside(next):
				continue
			var id := next.y * _columns.x + next.x
			for other in range(_first[id], _first[id] + _count[id]):
				var allowed: float = _job.step_height + 0.02
				if not (_is_flat[index] and _is_flat[other]):
					allowed += climb * direction.length()
				if absf(_places[index].y - _places[other].y) <= allowed:
					_graph.connect_points(index, other)
	_pieces.resize(_places.size())
	_pieces.fill(-1)
	for index in _places.size():
		if _pieces[index] != -1:
			continue
		var members := PackedInt32Array([index])
		_pieces[index] = _members.size()
		var at := 0
		while at < members.size():
			for next in _graph.get_point_connections(members[at]):
				if _pieces[next] == -1:
					_pieces[next] = _members.size()
					members.append(next)
			at += 1
		_members.append(members)


## Returns the pieces of ground that the body can get to, in the order in which it finds them.
func _explore(first: int) -> Array[int]:
	var reached: Array[int] = [first]
	var at := 0
	while at < reached.size():
		var piece := reached[at]
		_ways[piece] = {}
		var borders := PackedInt32Array()
		for index in _members[piece]:
			if _graph.get_point_connections(index).size() < 8:
				borders.append(index)
		for index in borders:
			for direction in DIRECTIONS:
				_leave(index, direction)
		for next: int in _ways[piece]:
			if not next in reached:
				reached.append(next)
		at += 1
	for piece in reached:
		for next: int in _ways[piece]:
			_graph.connect_points(_ways[piece][next].x, _ways[piece][next].y, false)
	return reached


## Looks for ground past an edge: first as if the body just walked off it, then jumping.
func _leave(index: int, direction: Vector2i) -> void:
	var from := _places[index]
	var column := _get_column(index)
	var length := direction.length() * _cell
	# The body only comes down when its whole width is past the edge.
	var walk_off: float = _job.body_radius * 2.0 + _cell * 2.0
	var lifts: Array[float] = [0.02]
	if _job.jump_height > 0:
		lifts.append_array([_job.jump_height * 0.5, _job.jump_height])
	for lift in lifts:
		if lift > 0.02 and not _is_free(column, from.y + lift):
			break
		var steps := 1
		while true:
			var next := column + direction * steps
			var distance := steps * length
			var is_inside := _is_inside(next)
			var id := next.y * _columns.x + next.x
			if distance > maxf(walk_off, _get_jump_distance(from.y - (_lowest[id] if is_inside and _lowest[id] < INF else from.y))):
				break
			if is_inside and not _is_free(next, from.y + lift):
				break
			if not is_inside:
				break
			if _lowest[id] == INF:
				if distance <= walk_off and lift <= 0.02:
					_falls.append(from)
			else:
				for other in range(_first[id], _first[id] + _count[id]):
					var rise := _places[other].y - from.y
					if rise > lift:
						continue
					# Only the first ground below counts: the body does not go through it.
					var can_land: bool = distance <= _get_jump_distance(-rise) or (distance <= walk_off and rise <= _job.step_height)
					if can_land and _pieces[other] != _pieces[index] and not _ways[_pieces[index]].has(_pieces[other]):
						_ways[_pieces[index]][_pieces[other]] = Vector2i(index, other)
					break
			steps += 1


func _get_jump_distance(drop: float) -> float:
	if _job.jump_height <= 0 or -drop > _job.jump_height:
		return 0.0
	# On flat ground, half of the time goes up and the other half comes down.
	return _job.jump_distance * (1.0 + sqrt(1.0 + drop / _job.jump_height)) * 0.5


func _is_free(column: Vector2i, height: float) -> bool:
	var key := Vector3i(column.x, roundi(height * 20.0), column.y)
	if not _fits_cache.has(key):
		_fits_cache[key] = _fits(Vector3(_origin.x + (column.x + 0.5) * _cell, height, _origin.z + (column.y + 0.5) * _cell))
	return _fits_cache[key]


func _report(first: int, reached: Array[int], goals: Array[Vector3], areas: Array[AABB]) -> void:
	var is_reached := {}
	for piece in reached:
		is_reached[piece] = true
	# Going against the ways, from the start: these pieces can come back to it.
	var can_return := {reached[0]: true}
	var is_changing := true
	while is_changing:
		is_changing = false
		for piece in reached:
			if not can_return.has(piece) and _ways[piece].keys().any(func(next: int) -> bool: return can_return.has(next)):
				can_return[piece] = true
				is_changing = true

	print("GODOT_BOOST_LEVEL")
	var problems := PackedStringArray()
	var hidden := {}
	var closed: Array[PackedInt32Array] = []
	var roofs := 0
	for piece in _members.size():
		if is_reached.has(piece):
			continue
		var ground := _get_ground(piece, is_reached)
		if _is_roof(_members[piece]):
			roofs += 1
			continue
		if ground.size() * _cell * _cell >= 1.0:
			closed.append(ground)
			hidden[piece] = true
	closed.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return a.size() > b.size())
	var routes := PackedStringArray()
	var letters := {}
	# The width and height at each tight point, and the goals behind it.
	var tight: Dictionary[Vector3, Dictionary] = {}
	for index in goals.size():
		var title := "%s %s" % [LETTERS[index % LETTERS.length()], _job.goals[index]]
		letters[_get_cell_of(goals[index])] = LETTERS[index % LETTERS.length()]
		var near := _get_near(goals[index], is_reached)
		var share := ""
		if areas[index].size:
			var group := _scene.get_node(NodePath(_job.goals[index]))
			near = -1
			var all := 0
			var mine := 0
			for place in _places.size():
				if not (is_reached.has(_pieces[place]) or hidden.has(_pieces[place])) or not group.is_ancestor_of(_owners[place]):
					continue
				all += 1
				if is_reached.has(_pieces[place]):
					mine += 1
					if near == -1 or _places[place].distance_squared_to(goals[index]) < _places[near].distance_squared_to(goals[index]):
						near = place
			share = ", and %d%% of its ground can be reached" % (100 * mine / maxi(all, 1))
		if near == -1:
			problems.append("NOT REACHED: %s, at %s" % [title, _show(goals[index])])
		else:
			routes.append("- %s: %s" % [title, _describe_route(first, near, tight, title.left(1)) + share])
	letters[_get_cell_of(_places[first])] = "S"
	var tight_points: Array[Vector3] = []
	tight_points.assign(tight.keys())
	for group in _group_points(tight_points, 1.0).slice(0, MAX_LISTED):
		var width := INF
		var height := INF
		var behind := {}
		for point: Vector3 in group:
			width = minf(width, tight[point].width)
			height = minf(height, tight[point].height)
			behind.merge(tight[point].goals)
		problems.append("TIGHT, on the way to %s: %s wide and %s high around %s" % [
			", ".join(behind.keys()), _measure_text(width), _measure_text(height), _show(group[group.size() / 2])])

	var traps: Array[int] = []
	for piece in reached:
		if not can_return.has(piece) and _members[piece].size() * _cell * _cell >= 0.5:
			traps.append(piece)
	traps.sort_custom(func(a: int, b: int) -> bool: return _members[a].size() > _members[b].size())
	for piece in traps.slice(0, MAX_LISTED):
		problems.append("NO WAY BACK to the start from %s" % _describe_piece(_members[piece]))

	for ground in closed.slice(0, MAX_LISTED):
		problems.append("GROUND NOT REACHED: %s" % _describe_piece(ground))
	if closed.size() > MAX_LISTED:
		problems.append("… and %d smaller pieces of ground that are not reached" % (closed.size() - MAX_LISTED))

	for group in _group_points(_falls, 2.0).slice(0, MAX_LISTED):
		problems.append("EDGE WITH NOTHING BELOW: around %s, %d m long or more" % [_show(group[0]), ceili(_get_length(group))])
	problems.append_array(_find_flicker())

	var area := 0
	for piece in reached:
		area += _members[piece].size()
	print("From %s, a body %s m wide and %s m high reaches %d m² of ground%s." % [
		_job.start, String.num(_job.body_radius * 2.0, 2), String.num(_job.body_height, 2), roundi(area * _cell * _cell),
		", walking, dropping and jumping" if _job.jump_height > 0 else ", walking and dropping. It does not jump"])
	if routes:
		print("\nRoutes from the start:\n" + "\n".join(routes))
	print("\n%d thing(s) to look at%s" % [problems.size(), ":" if problems else "."])
	for problem in problems:
		print("- " + problem)
	if roofs:
		print("\n%d piece(s) of ground that are not reached were taken for roofs: they have nothing above, and room for the body below." % roofs)
	if _job.map:
		_print_map(is_reached, can_return, hidden, letters)


## Measures the length of a route and the free width and height along it.
func _describe_route(from: int, to: int, tight: Dictionary[Vector3, Dictionary], letter: String) -> String:
	var path := _graph.get_point_path(from, to)
	var length := 0.0
	var jumps := 0
	var narrowest := INF
	var narrowest_at := Vector3.ZERO
	var lowest := INF
	var lowest_at := Vector3.ZERO
	for index in path.size():
		if index > 0:
			length += path[index].distance_to(path[index - 1])
			if Vector2(path[index].x - path[index - 1].x, path[index].z - path[index - 1].z).length() > _cell * 1.5:
				jumps += 1
				continue
		var ahead := path[mini(index + 3, path.size() - 1)] - path[maxi(index - 3, 0)]
		var side := Vector3(ahead.x, 0, ahead.z).normalized().cross(Vector3.UP)
		if side == Vector3.ZERO:
			continue
		var middle: Vector3 = path[index] + Vector3.UP * _job.body_height * 0.5
		var width := _get_free(middle, side) + _get_free(middle, -side)
		var height: float = _get_free(middle, Vector3.UP) + _job.body_height * 0.5
		if width < narrowest:
			narrowest = width
			narrowest_at = path[index]
		if height < lowest:
			lowest = height
			lowest_at = path[index]
		if width < _job.min_width - 0.02 or height < _job.min_height - 0.02:
			if not tight.has(path[index]):
				tight[path[index]] = {"width": width, "height": height, "goals": {}}
			tight[path[index]].goals[letter] = true
	return "%.1f m%s. Narrowest: %s, lowest: %s" % [
		length, ", with %d drop(s) or jump(s)" % jumps if jumps else "",
		_measure_text(narrowest) + (" at " + _show(narrowest_at) if narrowest < 100.0 else ""),
		_measure_text(lowest) + (" at " + _show(lowest_at) if lowest < 100.0 else "")]


func _get_free(from: Vector3, direction: Vector3) -> float:
	_ray.from = from
	_ray.to = from + direction * 100.0
	var hit := _space.intersect_ray(_ray)
	return from.distance_to(hit.position) if hit else INF


func _measure_text(value: float) -> String:
	return "%.1f m" % value if value < 100.0 else "open"


## What is left of a piece without the tops of walls and the roofs, which are not places to go to.
func _get_ground(piece: int, is_reached: Dictionary) -> PackedInt32Array:
	var ground := PackedInt32Array()
	var has_room := false
	for index in _members[piece]:
		var column := _place_columns[index]
		var is_roof := false
		for other in range(_first[column], _first[column] + _count[column]):
			if _places[other].y < _places[index].y - 0.1 and is_reached.has(_pieces[other]):
				is_roof = true
		if not is_roof:
			ground.append(index)
			has_room = has_room or _graph.get_point_connections(index).size() >= 8
	return ground if has_room else PackedInt32Array()


func _is_roof(ground: PackedInt32Array) -> bool:
	var covering := 0
	for index in ground:
		var column := _place_columns[index]
		# The places of a column go from the highest to the lowest.
		_ray.from = _places[index] + Vector3.UP * 0.05
		_ray.to = Vector3(_places[index].x, _top + 1.0, _places[index].z)
		if index < _first[column] + _count[column] - 1 and _space.intersect_ray(_ray).is_empty():
			covering += 1
	# Over a narrow passage, most of the roof is above its walls.
	return covering * 4 > ground.size()


func _describe_piece(members: PackedInt32Array) -> String:
	var box := AABB(_places[members[0]], Vector3.ZERO)
	var owners := {}
	for index in members:
		box = box.expand(_places[index])
		owners[_owners[index]] = owners.get(_owners[index], 0) + 1
	var names: Array = owners.keys()
	names.sort_custom(func(a: Node, b: Node) -> bool: return owners[a] > owners[b])
	var nodes := PackedStringArray()
	for node: Node in names.slice(0, 3):
		nodes.append(str(_scene.get_path_to(node)) if _scene.is_ancestor_of(node) else str(node.name))
	return "%.0f m² from %s to %s, on %s" % [maxf(members.size() * _cell * _cell, 1.0), _show(box.position), _show(box.end), ", ".join(nodes)]


## Joins points that are closer than `distance` to another one of their group.
func _group_points(points: Array[Vector3], distance: float) -> Array[Array]:
	var groups: Array[Array] = []
	var buckets: Dictionary[Vector3i, Array] = {}
	for point in points:
		var bucket := Vector3i((point / distance).floor())
		if not buckets.has(bucket):
			buckets[bucket] = []
		if not point in buckets[bucket]:
			buckets[bucket].append(point)
	while buckets:
		var group: Array[Vector3] = []
		var open: Array[Vector3i] = [buckets.keys()[0]]
		while open:
			var bucket: Vector3i = open.pop_back()
			if not buckets.has(bucket):
				continue
			group.append_array(buckets[bucket])
			buckets.erase(bucket)
			for x in range(-1, 2):
				for y in range(-1, 2):
					for z in range(-1, 2):
						open.append(bucket + Vector3i(x, y, z))
		groups.append(group)
	groups.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	return groups


func _get_length(points: Array) -> float:
	var box := AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		box = box.expand(point)
	return box.get_longest_axis_size()


## Boxes of different colors with a face in the same place, which flicker.
func _find_flicker() -> PackedStringArray:
	var boxes: Array[AABB] = []
	var nodes: Array[Node3D] = []
	var colors: Array[String] = []
	for node: GeometryInstance3D in _scene.find_children("*", "GeometryInstance3D", true, false):
		var is_box: bool = (node is MeshInstance3D and node.mesh is BoxMesh) or (node is CSGBox3D and node.is_root_shape())
		if not is_box or not node.is_visible_in_tree() or boxes.size() >= MAX_BOXES:
			continue
		if not _region.intersects(node.global_transform * node.get_aabb()):
			continue
		# Only boxes that are not turned, or are turned by a right angle.
		var axes := node.global_basis.orthonormalized()
		if absf(absf(axes.x[axes.x.abs().max_axis_index()]) - 1.0) > 0.0001 or absf(absf(axes.y[axes.y.abs().max_axis_index()]) - 1.0) > 0.0001:
			continue
		var material: Material = node.get_active_material(0) if node is MeshInstance3D else node.material
		boxes.append(node.global_transform * node.get_aabb())
		nodes.append(node)
		colors.append(str(material.albedo_color if material is StandardMaterial3D and material.albedo_texture == null else material))
	var found: Array[Dictionary] = []
	for a in boxes.size():
		var close := boxes[a].grow(0.001)
		for b in range(a + 1, boxes.size()):
			if not close.intersects(boxes[b]) or colors[a] == colors[b]:
				continue
			var shared := boxes[a].intersection(boxes[b])
			for axis in 3:
				for is_end: bool in [false, true]:
					var place := boxes[a].end[axis] if is_end else boxes[a].position[axis]
					if absf(place - (boxes[b].end[axis] if is_end else boxes[b].position[axis])) > 0.0005:
						continue
					var size := shared.size[(axis + 1) % 3] * shared.size[(axis + 2) % 3]
					# The side of both that looks down is seen only when it is a ceiling.
					if size > 0.01 and _is_seen(shared, axis, is_end):
						found.append({"size": size, "text": "FLICKERS: %s and %s have a side in the same place, at %s = %s, %.1f m²" % [
							_get_name(nodes[a]), _get_name(nodes[b]), "xyz"[axis], String.num(place, 2), size]})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.size > b.size)
	var lines := PackedStringArray()
	for entry in found.slice(0, MAX_LISTED):
		lines.append(entry.text)
	if found.size() > MAX_LISTED:
		lines.append("… and %d more that flicker" % (found.size() - MAX_LISTED))
	return lines


## Whether there is air in front of the middle of this face.
func _is_seen(shared: AABB, axis: int, is_end: bool) -> bool:
	var point := shared.get_center()
	point[axis] = (shared.end[axis] + 0.05) if is_end else (shared.position[axis] - 0.05)
	var query := PhysicsPointQueryParameters3D.new()
	query.position = point
	query.collision_mask = _job.mask
	if not _space.intersect_point(query, 1).is_empty():
		return false
	# A face that looks down with nothing below it is under the level.
	if axis == Vector3.AXIS_Y and not is_end:
		_ray.from = point
		_ray.to = Vector3(point.x, _origin.y - 1.0, point.z)
		return not _space.intersect_ray(_ray).is_empty()
	return true


## The name of the block, and not of the mesh inside it.
func _get_name(node: Node) -> String:
	while node.owner != _scene and node != _scene and node.owner:
		node = node.owner
	return str(_scene.get_path_to(node))


func _print_map(is_reached: Dictionary, can_return: Dictionary, hidden: Dictionary, letters: Dictionary) -> void:
	# Characters smaller than the body would only make the map longer.
	var scale := maxi(ceili(float(_columns.x) / MAP_WIDTH), ceili(_job.body_radius / _cell))
	var size := Vector2i(ceili(float(_columns.x) / scale), ceili(float(_columns.y) / scale))
	var marks := {}
	for cell: Vector2i in letters:
		marks[cell / scale] = letters[cell]
	print("\nMap from above, with north (-z) up. Each character is %s m. The number is the z of the row, and | marks every 10 characters from x = %s." % [
		String.num(_cell * scale, 2), String.num(_origin.x, 2)])
	print("S start, letters goals, . ground that is reached, ! without a way back, ? ground that is not reached, # wall or too tight for the body")
	var ruler := ""
	for x in size.x:
		ruler += "|" if x % 10 == 0 else " "
	print("         " + ruler.strip_edges(false))
	for row in size.y:
		var line := ""
		for column in size.x:
			if marks.has(Vector2i(column, row)):
				line += marks[Vector2i(column, row)]
				continue
			var counts := {".": 0, "!": 0, "?": 0, "#": 0}
			for z in range(row * scale, mini((row + 1) * scale, _columns.y)):
				for x in range(column * scale, mini((column + 1) * scale, _columns.x)):
					var id := z * _columns.x + x
					if _lowest[id] == INF:
						continue
					var kind := "#"
					for index in range(_first[id], _first[id] + _count[id]):
						var piece := _pieces[index]
						if is_reached.has(piece):
							kind = "." if can_return.has(piece) else "!"
							break
						if hidden.has(piece):
							kind = "?"
					counts[kind] += 1
			var character := " "
			for kind: String in ["!", ".", "?", "#"]:
				if counts[kind] * 4 >= scale * scale:
					character = kind
					break
			line += character
		if line.strip_edges():
			print("%8s %s" % [String.num(_origin.z + row * scale * _cell, 2), line.strip_edges(false)])


## The place from which the body is at a goal, or -1 if it cannot be reached.
func _get_near(goal: Vector3, is_reached: Dictionary) -> int:
	# The ground below the goal decides, so that the other side of a wall or the foot of a ledge does not count.
	var center := _get_cell_of(goal)
	var distance: float = _job.body_radius + _cell * 1.5
	var reach := ceili(distance / _cell)
	var best := -1
	var best_distance := INF
	for z in range(maxi(center.y - reach, 0), mini(center.y + reach + 1, _columns.y)):
		for x in range(maxi(center.x - reach, 0), mini(center.x + reach + 1, _columns.x)):
			var id := z * _columns.x + x
			for index in range(_first[id], _first[id] + _count[id]):
				var away := goal - _places[index]
				var aside := Vector2(away.x, away.z).length()
				if aside <= distance and away.y > -0.3 and aside + absf(away.y) < best_distance:
					best = index
					best_distance = aside + absf(away.y)
	if best != -1:
		return best if is_reached.has(_pieces[best]) else -1
	# There is no such ground for something inside a wall, such as a lever. It has to be seen from a place close to it.
	best = _get_closest(goal, 1.5 + _job.body_radius, is_reached)
	if best == -1:
		return -1
	_ray.from = _places[best] + Vector3.UP * _job.body_height * 0.5
	_ray.to = goal
	var hit := _space.intersect_ray(_ray)
	return best if hit.is_empty() or hit.position.distance_to(goal) < 0.6 else -1


## The closest place, among the pieces given or all of them. -1 if none is near.
func _get_closest(point: Vector3, distance: float, pieces := {}) -> int:
	var center := _get_cell_of(point)
	var reach := ceili(distance / _cell)
	var best := -1
	var best_distance := distance
	for z in range(maxi(center.y - reach, 0), mini(center.y + reach + 1, _columns.y)):
		for x in range(maxi(center.x - reach, 0), mini(center.x + reach + 1, _columns.x)):
			var id := z * _columns.x + x
			for index in range(_first[id], _first[id] + _count[id]):
				if pieces and not pieces.has(_pieces[index]):
					continue
				var away := _places[index].distance_to(point)
				if away < best_distance:
					best = index
					best_distance = away
	return best


func _get_cell_of(point: Vector3) -> Vector2i:
	return Vector2i(floori((point.x - _origin.x) / _cell), floori((point.z - _origin.z) / _cell))


func _get_column(index: int) -> Vector2i:
	return Vector2i(_place_columns[index] % _columns.x, _place_columns[index] / _columns.x)


func _is_inside(column: Vector2i) -> bool:
	return column.x >= 0 and column.y >= 0 and column.x < _columns.x and column.y < _columns.y


func _show(point: Vector3) -> String:
	return "(%s, %s, %s)" % [String.num(snappedf(point.x, 0.1) + 0.0, 1), String.num(snappedf(point.y, 0.1) + 0.0, 1), String.num(snappedf(point.z, 0.1) + 0.0, 1)]
