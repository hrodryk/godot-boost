---
name: godot-performance
description: Find and fix performance problems in Godot games. Use for low FPS, stutter, slow loading, high memory or node counts, many objects at once, draw calls, or when optimizing _process and physics code.
---

# Performance

Measure first. Do not rewrite code for speed without a number that shows it is the problem.

## 1. Find the bottleneck

Start with `measure_performance`, from the views and in the states where the problem happens. It separates the graphics card, the drawing, the scripts and the physics, and counts what is drawn.

If the problem needs someone to play, and a server that controls the running game is available, profile the game with it while the problem happens. Otherwise, ask the user to check the editor's Debugger > Profiler and Monitors. A headless run renders nothing, so it can only measure script and physics time.

| Symptom | Likely cause |
|---|---|
| FPS improves at a lower resolution | GPU: shaders, lights, overdraw, post-processing |
| High draw calls | Too many separate materials, meshes or lights |
| High process time | Scripts in `_process()` |
| High physics time | Too many bodies, complex shapes, queries every frame |
| Single spikes | Loading, instancing or shader compilation |
| Memory or node count keeps growing | Nodes that are never freed |

Time a piece of code with `run_gdscript`, and compare before and after:

```gdscript
var start := Time.get_ticks_usec()
for i in 10_000:
	function_to_measure()
print((Time.get_ticks_usec() - start) / 1000.0, " ms")
```

Read live counters with `Performance.get_monitor(Performance.OBJECT_NODE_COUNT)`, `OBJECT_ORPHAN_NODE_COUNT`, `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `TIME_PROCESS` or `TIME_PHYSICS_PROCESS`.

## 2. Scripts

- Stop work that is not needed: `set_process(false)`, `VisibleOnScreenEnabler2D` or `3D`, a `Timer` instead of checking every frame, or signals instead of polling.
- Cache nodes with `@onready`. Do not call `get_node()`, `find_child()` or `get_nodes_in_group()` every frame.
- Use static types. Typed GDScript runs faster.
- Compare distances with `distance_squared_to()` in hot loops.
- Use packed arrays such as `PackedVector2Array` for large amounts of data.
- Spread heavy work over several frames, or use `WorkerThreadPool`. Do not touch the scene tree from a thread.

## 3. Many objects

- Draw many copies of one mesh with `MultiMeshInstance2D` or `MultiMeshInstance3D`.
- Pool objects only if a measurement shows that creating them is slow.
- For thousands of simple moving objects, use one manager that moves them in an array and draws them together, instead of one node each.

## 4. Physics

- Set collision layers and masks so that only relevant pairs are tested.
- Prefer primitive shapes. Use concave shapes only for static bodies.
- Reuse a `RayCast2D` or `RayCast3D` node, and disable it when it is not needed.
- For many queries per frame from code, create the parameters once and change only what is different. Since Godot 4.8, reuse the result too, with the `_into` methods, which also exist in 2D and for shapes and points. In a simple scene, that made a ray about ten times faster than `intersect_ray()`, because no dictionary is created:

```gdscript
var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _hit: PhysicsIntersectRayResult3D = PhysicsIntersectRayResult3D.new()


## Call it from _physics_process(). INF when nothing is in the way.
func get_distance(from: Vector3, to: Vector3) -> float:
	_query.from = from
	_query.to = to
	# When nothing is hit, _hit keeps the values of the last hit.
	if not get_world_3d().direct_space_state.intersect_ray_into(_query, _hit):
		return INF
	return from.distance_to(_hit.position)
```

## 5. Rendering

- 3D: use `visibility_range_end`, mesh LOD, occlusion culling, baked lighting, and few lights with shadows.
- 2D: put sprites in an atlas so they batch, and avoid large overlapping transparent areas.
- Share meshes and materials. Forward+ draws copies together when both are the same resource. Mobile and Compatibility only do it for a `MultiMesh`. For a different value per object, use an `instance uniform` in the shader instead of duplicating the material.

## 6. Loading

Load large scenes with `ResourceLoader.load_threaded_request()`, poll `load_threaded_get_status()`, then call `load_threaded_get()`.

## 7. Confirm

Measure again under the same conditions, with `compare_to` in `measure_performance`, and report both numbers. Revert a change that did not help.
