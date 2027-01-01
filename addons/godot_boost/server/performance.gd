extends "pictures.gd"
# Loads a scene once for each state and measures what each view costs to draw, and what the running game costs.
# The results go to a JSON file, by the names of the states and views.


## Takes the time of the scripts in each frame. It comes after all the other nodes.
class Stopwatch extends Node:
	const LAST := 0x7fffffff
	var process := 0
	var physics_process := 0
	var physics_engine := 0
	var _start := 0
	var _physics_end := 0


	func _init() -> void:
		process_mode = PROCESS_MODE_ALWAYS
		process_priority = LAST
		process_physics_priority = LAST


	func _enter_tree() -> void:
		get_tree().physics_frame.connect(_on_physics_frame)
		get_tree().process_frame.connect(_on_process_frame)


	func _on_physics_frame() -> void:
		_end_physics()
		_start = Time.get_ticks_usec()


	func _physics_process(_delta: float) -> void:
		_physics_end = Time.get_ticks_usec()
		physics_process += _physics_end - _start


	func _on_process_frame() -> void:
		_end_physics()
		_start = Time.get_ticks_usec()


	func _process(_delta: float) -> void:
		process += Time.get_ticks_usec() - _start


	## The simulation runs between the last _physics_process() and what comes next.
	func _end_physics() -> void:
		if _physics_end > 0:
			physics_engine += Time.get_ticks_usec() - _physics_end
			_physics_end = 0


const TO_MB := 1.0 / (1024 * 1024)

var _results := {}


func _run() -> void:
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	await super()


## What the current camera shows, while the game is paused.
func _record(scene: Node, file: String, settle_frames: int) -> String:
	var viewports: Array[RID] = [root.get_viewport_rid()]
	for viewport: SubViewport in scene.find_children("*", "SubViewport", true, false):
		viewports.append(viewport.get_viewport_rid())
	for viewport in viewports:
		RenderingServer.viewport_set_measure_render_time(viewport, true)
	for i in settle_frames:
		await RenderingServer.frame_post_draw
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var frame: Array[float] = []
	var last := Time.get_ticks_usec()
	for i: int in _job.samples:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frame.append((now - last) / 1000.0)
		last = now
		var gpu_time := 0.0
		var cpu_time := RenderingServer.get_frame_setup_time_cpu()
		for viewport in viewports:
			gpu_time += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			cpu_time += RenderingServer.viewport_get_measured_render_time_cpu(viewport)
		gpu.append(gpu_time)
		cpu.append(cpu_time)
	var shadows := 0
	for viewport in viewports:
		shadows += RenderingServer.viewport_get_render_info(viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		RenderingServer.viewport_set_measure_render_time(viewport, false)
	_results[file] = {
		"gpu_ms": _median(gpu), "cpu_ms": _median(cpu), "frame_ms": _median(frame),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"shadow_calls": shadows,
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	}
	return ""


## The running game, from its own camera.
func _finish_state(scene: Node, state: Dictionary) -> String:
	var result := _count(scene)
	result["video_mb"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) * TO_MB
	result["texture_mb"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) * TO_MB
	var stopwatch := Stopwatch.new()
	root.add_child(stopwatch)
	await _play(5)
	var times: Dictionary[String, Array] = {"process": [], "physics_process": [], "physics_engine": []}
	for i: int in _job.samples:
		for key in times:
			stopwatch.set(key, 0)
		await _play(1)
		for key in times:
			times[key].append(stopwatch.get(key) / 1000.0)
	stopwatch.free()
	for key in times:
		result[key + "_ms"] = _median(times[key])
		result[key + "_worst_ms"] = times[key].max()
	if current_scene == null:
		return "The game closed the scene while it was measured."
	if current_scene != scene:
		result["changed_scene"] = true
	_results[state.files[""]] = result
	return ""


func _finish() -> void:
	var file := FileAccess.open(_job.save_to, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"results": _results, "method": RenderingServer.get_current_rendering_method(),
		"card": RenderingServer.get_video_adapter_name(), "size": [root.size.x, root.size.y],
	}))
	file.close()


## What the scene is made of, to see why it costs what it does.
func _count(scene: Node) -> Dictionary:
	var meshes := {}
	var materials := {}
	var count := 0
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or not node.is_visible_in_tree():
			continue
		count += 1
		meshes[node.mesh] = true
		for surface in node.mesh.get_surface_count():
			materials[node.get_active_material(surface)] = true
	var lights := scene.find_children("*", "Light3D", true, false).filter(func(l: Light3D) -> bool: return l.is_visible_in_tree())
	return {
		"nodes": scene.find_children("*", "", true, false).size() + 1,
		"mesh_nodes": count, "meshes": meshes.size(), "materials": materials.size(),
		"lights": lights.size(), "shadow_lights": lights.filter(func(l: Light3D) -> bool: return l.shadow_enabled).size(),
	}


func _median(values: Array) -> float:
	values.sort()
	return values[values.size() / 2]
