extends SceneTree
# Loads a scene once for each state and saves a picture of it from each view. What to do comes in a JSON file.

## Some effects, such as global illumination and fog, need several frames to settle.
const SETTLE_FRAMES := 20
## For the next pictures of a sequence, in which little changed.
const NEXT_SETTLE_FRAMES := 4
const FPS := 60
## From where each side is seen, in a node that faces +Z, as imported models do.
const SIDES: Dictionary[String, Vector3] = {
	"front": Vector3.BACK, "back": Vector3.FORWARD, "left": Vector3.RIGHT, "right": Vector3.LEFT, "top": Vector3.UP,
}

var _job: Dictionary
## Where the camera of each view stands, seen from its node, in the current state.
var _places: Dictionary[String, Transform3D]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("GODOT_BOOST_NO_SCREEN")
		quit(1)
		return
	_job = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	# The mouse and keyboard of the user, who is doing something else, must not play the game.
	root.set_disable_input(true)
	await process_frame
	for state: Dictionary in _job.states:
		var problem: String = await _take_state(state)
		if problem:
			print("GODOT_BOOST_PROBLEM ", problem)
			quit(1)
			return
	_finish()
	print("GODOT_BOOST_VIEWS_DONE")
	quit()


## Returns what went wrong, or an empty text.
func _take_state(state: Dictionary) -> String:
	# The same chance in every run, so that pictures from before and after a change can be compared.
	seed(0)
	var packed := load(_job.scene) as PackedScene
	var scene := packed.instantiate() if packed else null
	if scene == null:
		return "The scene could not be loaded."
	root.add_child(scene)
	current_scene = scene
	await _wait(2)
	if state.script:
		var script := load(state.script) as GDScript
		if script == null or not script.can_instantiate():
			return "The code of the state \"%s\" does not compile." % state.name
		var node: Node = script.new()
		if "scene" in node:
			node.set("scene", current_scene)
		root.add_child(node)
		await node.call("run")
		node.queue_free()
	# At least one frame, so that what the code started, such as an animation, already shows.
	await _play(maxi(1, roundi(_job.wait * FPS)))
	# The game can have changed to another scene.
	scene = current_scene
	if scene == null:
		return "The game closed the scene before the pictures."
	# A game that paused itself, such as in a menu, stays paused between the pictures.
	var was_paused := paused
	paused = true
	_places.clear()
	var studio := _make_studio() if _is_bare_model(scene) else null
	if studio:
		root.add_child(studio)
		print("GODOT_BOOST_STUDIO")
	var size := Vector2i(_job.width, _job.height)
	if root.size != size:
		root.mode = Window.MODE_WINDOWED
		root.size = size
	for index: int in _job.frames:
		if index > 0:
			paused = was_paused
			await _play(_job.step)
			was_paused = paused
			paused = true
			scene = current_scene
			if scene == null:
				return "The game closed the scene after %d of %d frames." % [index, _job.frames]
		for view: Dictionary in _job.views:
			var problem: String = await _take_view(scene, view, state.files[view.name][index], SETTLE_FRAMES if index == 0 else NEXT_SETTLE_FRAMES)
			if problem:
				return "View \"%s\": %s" % [view.name, problem]
	paused = was_paused
	var state_problem: String = await _finish_state(scene, state)
	if state_problem:
		return state_problem
	if is_instance_valid(scene):
		scene.free()
	# The one that the game changed to meanwhile.
	if current_scene:
		current_scene.free()
	if studio:
		studio.free()
	paused = false
	await process_frame
	return ""


## For scripts that do more than pictures with each state, after its views. The scene is running again.
func _finish_state(_scene: Node, _state: Dictionary) -> String:
	return ""


func _finish() -> void:
	pass


func _take_view(scene: Node, view: Dictionary, file: String, settle_frames: int) -> String:
	var game_camera := _find_camera(scene)
	var camera: Node = null
	if view.node or view.position:
		var target: Node = null
		if view.node:
			target = scene.get_node_or_null(NodePath(view.node))
			if target == null:
				return "there is no node %s." % view.node
			if not (target is Node3D or target is CanvasItem):
				return "%s has no place in the world." % view.node
			if view.side and not target is Node3D:
				return "side only works with nodes of a 3D scene."
		if target is Node3D or (target == null and view.position.size() == 3):
			camera = _make_camera_3d(game_camera as Camera3D)
		else:
			camera = _make_camera_2d(view, target)
		(game_camera.get_viewport() if game_camera else scene).add_child(camera)
		if camera is Camera3D:
			_place_camera_3d(camera, view, target)
			if target:
				# In a sequence, the camera goes along with the node, but does not follow the movement of its parts.
				if not _places.has(view.name):
					_places[view.name] = Transform3D(camera.global_basis, camera.global_position - target.global_position)
				var place := _places[view.name]
				camera.global_transform = Transform3D(place.basis, place.origin + target.global_position)
		camera.make_current()
	var problem: String = await _record(scene, file, settle_frames)
	if camera:
		camera.free()
		if game_camera:
			game_camera.make_current()
	return problem


## Saves what the current camera shows.
func _record(_scene: Node, file: String, settle_frames: int) -> String:
	for i in settle_frames:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var error := image.save_png(file)
	return "" if error == OK else "the picture could not be saved: " + error_string(error)


## An imported model brings no light, so it would have the color of the background.
func _is_bare_model(scene: Node) -> bool:
	if _find_camera(scene) or scene.find_children("*", "GeometryInstance3D", true, false).is_empty():
		return false
	return scene.find_children("*", "Light3D", true, false).is_empty() and scene.find_children("*", "WorldEnvironment", true, false).is_empty() \
			and root.world_3d.fallback_environment == null


func _make_studio() -> Node3D:
	var studio := Node3D.new()
	var surroundings := WorldEnvironment.new()
	surroundings.environment = Environment.new()
	surroundings.environment.background_mode = Environment.BG_COLOR
	surroundings.environment.background_color = Color(0.3, 0.33, 0.38)
	surroundings.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	surroundings.environment.ambient_light_color = Color.WHITE
	surroundings.environment.ambient_light_energy = 0.5
	studio.add_child(surroundings)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 35, 0)
	studio.add_child(light)
	return studio


## The camera in use, which can be inside a SubViewport.
func _find_camera(scene: Node) -> Node:
	if root.get_camera_3d():
		return root.get_camera_3d()
	if root.get_camera_2d():
		return root.get_camera_2d()
	for viewport: SubViewport in scene.find_children("*", "SubViewport", true, false):
		if viewport.get_camera_3d():
			return viewport.get_camera_3d()
		if viewport.get_camera_2d():
			return viewport.get_camera_2d()
	return null


## Keeps the lens, the environment and the effects of the game's camera, but not its script.
func _make_camera_3d(game_camera: Camera3D) -> Camera3D:
	var camera: Camera3D = game_camera.duplicate(0) if game_camera else Camera3D.new()
	camera.top_level = true
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return camera


func _place_camera_3d(camera: Camera3D, view: Dictionary, target: Node3D) -> void:
	var look_at := _to_vector3(view.look_at)
	var position := _to_vector3(view.position)
	var up := Vector3.UP
	if target:
		var box := _get_bounds(target)
		look_at = box.get_center()
		if view.position:
			position += look_at
		else:
			# From the front, which is +Z in models, a little to the side and above, with everything in view.
			var length: float = maxf(box.size.length(), 0.1) / view.zoom
			var angle := deg_to_rad(camera.fov) * 0.5
			position = look_at + Vector3(0.5, 0.4, 1.0).normalized() * length * 0.55 / sin(angle)
			camera.size = length * 1.1
			if view.side:
				var turn := target.global_basis.orthonormalized()
				if view.side == "top":
					up = turn.z
				position = look_at + turn * SIDES[view.side] * _get_side_distance(camera, box, turn * SIDES[view.side], up, view.zoom)
	var direction := position.direction_to(look_at)
	if absf(direction.dot(up)) > 0.999:
		up = Vector3.FORWARD
	camera.look_at_from_position(position, look_at, up)


## The distance at which the box fits, with room for what moves. In an orthogonal camera, it also sets the size.
func _get_side_distance(camera: Camera3D, box: AABB, direction: Vector3, up: Vector3, zoom: float) -> float:
	var right := up.cross(direction)
	var half := Vector3(right.abs().dot(box.size), up.abs().dot(box.size), direction.abs().dot(box.size)) * 0.5
	var picture := camera.get_viewport().get_visible_rect().size
	var aspect := picture.x / picture.y
	# The lens and the size of a camera measure the height of the picture, or the width.
	var reach := maxf(half.y, half.x / aspect)
	if camera.keep_aspect == Camera3D.KEEP_WIDTH:
		reach = maxf(half.x, half.y * aspect)
	reach = maxf(reach, 0.05) * 1.3 / zoom
	camera.size = reach * 2.0
	return half.z + reach / tan(deg_to_rad(camera.fov) * 0.5)


func _make_camera_2d(view: Dictionary, target: CanvasItem) -> Camera2D:
	var camera := Camera2D.new()
	camera.top_level = true
	camera.process_mode = Node.PROCESS_MODE_ALWAYS
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.zoom = Vector2.ONE * view.zoom
	if target is Control:
		camera.position = (target as Control).get_global_rect().get_center()
	elif target:
		camera.position = target.get_global_transform().origin
	if view.position:
		camera.position += Vector2(view.position[0], view.position[1])
	return camera


func _get_bounds(node: Node3D) -> AABB:
	var parts := node.find_children("*", "GeometryInstance3D", true, false)
	parts.append(node)
	var box := AABB(node.global_position, Vector3.ZERO)
	var is_empty := true
	for part in parts:
		var geometry := part as GeometryInstance3D
		if geometry and geometry.is_visible_in_tree():
			var part_box := geometry.global_transform * geometry.get_aabb()
			box = part_box if is_empty else box.merge(part_box)
			is_empty = false
	return box


func _to_vector3(numbers: Array) -> Vector3:
	return Vector3(numbers[0], numbers[1], numbers[2]) if numbers.size() == 3 else Vector3.ZERO


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame
		_free_mouse()


## Like _wait(), but between two pictures. It stops after the game drew, so that the physics and the rest
## of the game advance by the same number of frames.
func _play(frames: int) -> void:
	for i in frames:
		await RenderingServer.frame_post_draw
		_free_mouse()


## A game that captures the mouse would take it from the user.
func _free_mouse() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
