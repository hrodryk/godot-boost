extends SceneTree
# Loads a scene once for each state and saves a picture of it from each view. What to do comes in a JSON file.

## Some effects, such as global illumination and fog, need several frames to settle.
const SETTLE_FRAMES := 20
const FPS := 60

var _job: Dictionary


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
	print("GODOT_BOOST_PICTURES_DONE")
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
	await _wait(roundi(_job.wait * FPS))
	# The game can have changed to another scene.
	scene = current_scene
	if scene == null:
		return "The game closed the scene before the pictures."
	paused = true
	var size := Vector2i(_job.width, _job.height)
	if root.size != size:
		root.mode = Window.MODE_WINDOWED
		root.size = size
	for view: Dictionary in _job.views:
		var problem: String = await _take_view(scene, view, state.files[view.name])
		if problem:
			return "View \"%s\": %s" % [view.name, problem]
	scene.free()
	paused = false
	await process_frame
	return ""


func _take_view(scene: Node, view: Dictionary, file: String) -> String:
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
		if target is Node3D or (target == null and view.position.size() == 3):
			camera = _make_camera_3d(game_camera as Camera3D)
		else:
			camera = _make_camera_2d(view, target)
		(game_camera.get_viewport() if game_camera else scene).add_child(camera)
		if camera is Camera3D:
			_place_camera_3d(camera, view, target)
		camera.make_current()
	for i in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if camera:
		camera.free()
		if game_camera:
			game_camera.make_current()
	image.convert(Image.FORMAT_RGB8)
	var error := image.save_png(file)
	return "" if error == OK else "the picture could not be saved: " + error_string(error)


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
	if target:
		var box := _get_bounds(target)
		look_at = box.get_center()
		if view.position:
			position += look_at
		else:
			# From the front, which is +Z in models, a little to the side and above, with everything in view.
			var length := maxf(box.size.length(), 0.1)
			var angle := deg_to_rad(camera.fov) * 0.5
			position = look_at + Vector3(0.5, 0.4, 1.0).normalized() * length * 0.55 / sin(angle)
			camera.size = length * 1.1
	var direction := position.direction_to(look_at)
	camera.look_at_from_position(position, look_at, Vector3.FORWARD if absf(direction.y) > 0.999 else Vector3.UP)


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
		# A game that captures the mouse would take it from the user.
		if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
