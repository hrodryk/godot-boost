---
name: godot-performance
description: Find and fix performance problems in Godot games. Use for low FPS, stutter, slow loading, high memory or node counts, many objects at once, draw calls, or when optimizing _process and physics code.
---

# Performance

Measure first. Do not rewrite code for speed without a number that shows it is the problem.

## 1. Find the bottleneck

If a server that controls the running game is available, profile the game with it while the problem happens. Otherwise, ask the user to check the editor's Debugger > Profiler and Monitors. A headless run renders nothing, so it can only measure script and physics time.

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

## 5. Rendering

- 3D: use `visibility_range_end`, mesh LOD, occlusion culling, baked lighting, and few lights with shadows.
- 2D: put sprites in an atlas so they batch, and avoid large overlapping transparent areas.
- Share materials. For a different value per object, use an `instance uniform` in the shader instead of duplicating the material.

## 6. Loading

Load large scenes with `ResourceLoader.load_threaded_request()`, poll `load_threaded_get_status()`, then call `load_threaded_get()`.

## 7. Confirm

Measure again under the same conditions, and report both numbers. Revert a change that did not help.
