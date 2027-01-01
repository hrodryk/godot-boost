---
name: godot-3d-environments
description: Give a 3D level in Godot its final look, from simple blocks to finished surfaces, scenery and objects, without changing how it plays, for any kind of game and style. Use when texturing or dressing a level, room, track or map, replacing greybox blocks or simple shapes with models, choosing texture size, palette or materials, making reusable pieces or a modular kit, scattering rocks, plants or debris, or when a place looks flat, repetitive, stretched, blurry or inconsistent.
---

# 3D environments

The blocks decide how the level plays, and the scenery only shows it. Keep the two apart, so that the look can change many times without testing the whole game again. Finish one small area first, learn what it costs, and only then repeat it in the others.

## 1. Learn what must stay the same

1. Call `get_rules` with the level's path. Read what the design documents say about style, palette, mood and the story of the place. If there is no direction, ask the user for a reference before you choose one.
2. Choose the first area with the user: small, typical of the level, and seen by every player.
3. List what the player has to notice there, such as ways out, goals, threats, objects to use and clues. Finished scenery hides these things more easily than blocks do.
4. Find what depends on the nodes that you will touch. Search the scripts and tests for their names and paths, and look for connections with `scene_tree`.
5. Record how it is now:
   - `take_pictures` with `save_as` "before", from where the player walks, and in the darkest and brightest states.
   - `measure_performance` with `save_as` "before", with the same views. Include the widest one.
   - The collision, with the script in step 6.

## 2. Decide the scale and the materials

**One texture scale.** Nothing looks more wrong than large pixels beside small ones. Choose how many pixels of texture cover a meter, and use it everywhere. A screen shows this many pixels for each meter at a distance:

`height of the picture in pixels / (2 × distance × tan(vertical field of view / 2))`

Work it out at the distance from which the player usually sees a wall. For a smooth look, use about that many pixels, or more if the player gets close. For visible pixels, use less. If the game draws the world at a low resolution, use the height of that image. Then choose the texture from the size that it covers: at 32 pixels for each meter, one of 64 covers 2 meters.

**Few materials.** Give each substance, such as stone, wood or metal, one material saved as a `.tres`, in one folder. Every surface loads the same file, so one change reaches the whole game.

- Choose the palette before the textures. Keep the strongest colors and contrast for what the player has to notice.
- Light and dark spots painted in a texture repeat with it. Keep large differences out of it, and put them in the scene, with lights or other pieces.
- Use the textures that the project has. Otherwise, ask the user where they should come from, and record the origin and license of each one. A texture drawn by a script is fine as a placeholder: say that it is one.
- For visible pixels, set `texture_filter` to nearest in the material. For a smooth look, distant surfaces flicker without mipmaps: ask the user to turn them on in the Import dock.

## 3. Put surfaces on the blocks

A box has its texture stretched over each side, so blocks of different sizes get different scales. A material that takes the texture from the position in the world avoids this, and continues from one block to the next:

```
[gd_resource type="StandardMaterial3D" format=3]

[ext_resource type="Texture2D" path="res://materials/stone.png" id="1_texture"]

[resource]
albedo_texture = ExtResource("1_texture")
roughness = 1.0
uv1_scale = Vector3(0.5, 0.5, 0.5)
uv1_triplanar = true
uv1_world_triplanar = true
texture_filter = 0
```

- `uv1_scale` is 1 divided by the meters that the texture covers: 0.5 is one repetition every 2 meters.
- On something that moves or turns, the texture would slide over it. There, turn `uv1_world_triplanar` off, and keep the scale of the node at 1. On models, use their own UV.
- It reads the texture three times for each map. On weak hardware, measure it.
- If the block of the project only has a color, add an exported `Material` to it that replaces the color when it is set. Blocks without one stay as they are, so the level can change one area at a time.
- Use a different material for what means something different: where one can walk, climb or fall.

## 4. Break the flat shapes

Textured boxes still look like boxes. Add pieces in this order, and look at the result after each step:

1. **Edges**, where two surfaces meet: a base along the walls, a frame around each opening, a beam under the ceiling, a border on steps and drops. They do the most for the least work.
2. **Large shapes**, which change the outline: pillars, arches, pipes, roots, rails.
3. **Groups of things** that tell what happened there. Leave empty space between them. An even spread looks like noise.
4. **Small things**, such as stones or grass, only where the camera gets close.

**Reusable pieces.** Make each piece a scene of its own, and instance it. A few pieces that fit together are worth more than many unique ones:

- Choose lengths that divide the measures of the rooms. Cover what is left with a piece that hides the joint, such as a pillar.
- Put the origin where the piece touches the level: at the bottom for what stands, at the back for what hangs on a wall.
- Repetition shows when the same piece appears twice in one view. Turn it, mirror its parts in the model, or make two or three versions.
- Do not scale pieces to make them fit. The scale of the texture changes with them.
- For models made in Blender, follow the `godot-3d-models` skill.

**What is seen and what is solid must agree.** Put the scenery of each area under its own node, such as `Scenery`, without collision, and apart from the blocks:

- Anything that sticks out far enough for the player to walk into needs to be solid, and then it changes the level: run `check_level` again. Otherwise, keep it close to the wall or above the reach of the bodies.
- Do not leave something solid without anything to see, or a visible floor that does not hold.
- An imported model can bring its own collision. Check for a `StaticBody3D` inside it.
- If the camera avoids walls by their collision, it goes through scenery that has none. Look at the area with the camera pressed against it.
- A navigation mesh that reads meshes also sees the scenery. Make it read collision shapes.

**Many small things.** One `MultiMeshInstance3D` draws all the copies together. This one spreads them in the same way every time, and leaves the ways free:

```gdscript
@tool
class_name Scatter
extends MultiMeshInstance3D
## Spreads copies of a mesh over a flat area around this node. They are only for looks.

@export var mesh: Mesh: set = _set_mesh
@export_range(0, 5000) var count: int = 50: set = _set_count
@export var area: Vector2 = Vector2(4.0, 4.0): set = _set_area
## Places without copies, such as paths, doors and objects to use. In meters from this node, on X and Z.
@export var keep_free: Array[Rect2] = []: set = _set_keep_free
## The smallest and the largest size.
@export var sizes: Vector2 = Vector2(0.8, 1.2): set = _set_sizes
## Another number gives another arrangement.
@export var arrangement: int = 1: set = _set_arrangement


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_node_ready():
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = arrangement
	var places: Array[Transform3D] = []
	for index: int in count:
		var place: Vector2 = Vector2(random.randf() - 0.5, random.randf() - 0.5) * area
		var turn: Basis = Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(sizes.x, sizes.y))
		if not keep_free.any(func(free: Rect2) -> bool: return free.has_point(place)):
			places.append(Transform3D(turn, Vector3(place.x, 0.0, place.y)))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = places.size()
	for index: int in places.size():
		multimesh.set_instance_transform(index, places[index])


func _set_mesh(value: Mesh) -> void:
	mesh = value
	_rebuild()


func _set_count(value: int) -> void:
	count = value
	_rebuild()


func _set_area(value: Vector2) -> void:
	area = value
	_rebuild()


func _set_keep_free(value: Array[Rect2]) -> void:
	keep_free = value
	_rebuild()


func _set_sizes(value: Vector2) -> void:
	sizes = value
	_rebuild()


func _set_arrangement(value: int) -> void:
	arrangement = value
	_rebuild()
```

Use one for each area. All its copies are drawn when any of them is in view, and a light that reaches one counts for all.

## 5. Replace the objects of the game

For doors, lamps, levers, items and the like, change the scene of the object, and not each place where it is used:

- Keep the root, its script, the names that other nodes use, the collision, the lights and the signals. Replace only the nodes that are seen.
- Keep the size and the origin. If the model needs another size, fix it in the model.
- Each state has to look different: open and closed, on and off, used and available. Show it with the shape or with something that belongs to the object, and not with color alone. Take a picture of every state.
- An animation shows what the script decided, in the time that the script gives it. It does not decide when the door is open.
- Objects that can be used must stand out from scenery that looks alike. If the player cannot open a door, do not make it look like those that open.

## 6. Check

**Nothing solid changed.** Run this with `run_gdscript` before the work, with the scenes of the level. It records the collision. Run it again after each step, and it says what differs. Delete the file when a difference is wanted, to record it again:

```gdscript
extends Node

const SCENES: Array[String] = ["res://levels/level.tscn"]
const FILE: String = "res://.godot/solid_before.json"


func run() -> void:
	var now: Dictionary = {}
	for path: String in SCENES:
		var scene: Node = (load(path) as PackedScene).instantiate()
		add_child(scene)
		_collect(scene, path.get_file(), now)
		scene.free()
	if not FileAccess.file_exists(FILE):
		FileAccess.open(FILE, FileAccess.WRITE).store_string(JSON.stringify(now))
		print("Recorded %d solid shapes." % now.size())
		return
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var changes: int = 0
	for list: Array in [[before, now, "GONE"], [now, before, "NEW"]]:
		for shape: String in list[0]:
			if not list[1].has(shape):
				print("%s: %s, %s" % [list[2], list[0][shape], shape])
				changes += 1
	print("%d solid shapes, %d differences." % [now.size(), changes])


## By place and form, and not by name, so that nodes can be renamed and moved to another parent.
func _collect(scene: Node, file: String, found: Dictionary) -> void:
	for body: CollisionObject3D in scene.find_children("*", "CollisionObject3D", true, false):
		for owner_id: int in body.get_shape_owners():
			var place: Transform3D = body.global_transform * body.shape_owner_get_transform(owner_id)
			for index: int in body.shape_owner_get_shape_count(owner_id):
				var text: String = "%s %s at %s, turned %s, layer %d, mask %d%s" % [
					file, _describe(body.shape_owner_get_shape(owner_id, index)), place.origin.snappedf(0.001),
					(place.basis.get_euler() * 180.0 / PI).snappedf(0.1), body.collision_layer, body.collision_mask,
					", disabled" if body.is_shape_owner_disabled(owner_id) else ""]
				var copy: int = 1
				while found.has("%s #%d" % [text, copy]):
					copy += 1
				found["%s #%d" % [text, copy]] = str(scene.get_path_to(body))


func _describe(shape: Shape3D) -> String:
	var values: PackedStringArray = []
	for property: Dictionary in shape.get_property_list():
		if property.usage & PROPERTY_USAGE_STORAGE and not property.name.begins_with("resource_") and property.name != "script":
			var value: String = var_to_str(shape.get(property.name))
			values.append("%s %s" % [property.name, value if value.length() < 60 else str(value.hash())])
	return "%s (%s)" % [shape.get_class(), ", ".join(values)]
```

It does not read CSG shapes or a `GridMap`. For those, compare `check_level` before and after.

**The surfaces agree.** Run this with `run_gdscript`. It measures the scale of each texture as it appears in the level:

```gdscript
extends Node

const SCENE: String = "res://levels/level.tscn"
## Only what is below this node. Empty for the whole scene.
const PART: String = ""
## Pixels of texture for each meter, from step 2.
const EXPECTED: float = 32.0
## Large meshes are measured only up to here.
const MAX_TRIANGLES: int = 3000

const NEAREST: Array[int] = [BaseMaterial3D.TEXTURE_FILTER_NEAREST, BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS, BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC]


func run() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	add_child(scene)
	var part: Node = scene.get_node(PART) if PART else scene
	var plain: PackedStringArray = []
	var shaders: Dictionary = {}
	var materials: Dictionary = {}
	var filters: Dictionary = {"nearest": 0, "smooth": 0}
	var wrong: int = 0
	var nodes: Array[Node] = part.find_children("*", "GeometryInstance3D", true, false)
	nodes.append(part)
	for node: Node in nodes:
		var place: Transform3D = (node as Node3D).global_transform if node is Node3D else Transform3D()
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		if mesh == null or not (node as Node3D).is_visible_in_tree():
			continue
		for surface: int in mesh.get_surface_count():
			var used: Material = (node as GeometryInstance3D).material_override
			if used == null and node is MeshInstance3D:
				used = (node as MeshInstance3D).get_active_material(surface)
			elif used == null:
				used = mesh.surface_get_material(surface)
			materials[used] = true
			if used is ShaderMaterial:
				shaders[used] = true
				continue
			var material: BaseMaterial3D = used as BaseMaterial3D
			if material == null or material.albedo_texture == null:
				plain.append(str(scene.get_path_to(node)))
				continue
			filters["nearest" if material.texture_filter in NEAREST else "smooth"] += 1
			var measure: Vector2 = _measure(mesh, surface, material, place)
			var problems: PackedStringArray = []
			if measure.x < EXPECTED * 0.75 or measure.x > EXPECTED * 1.33:
				problems.append("%.0f pixels for each meter" % measure.x)
			if measure.y > 1.5:
				problems.append("STRETCHED %.1f times" % measure.y)
			if problems:
				wrong += 1
				print("%s, %s: %s" % [scene.get_path_to(node), material.albedo_texture.resource_path.get_file(), ", ".join(problems)])
	print("%d surfaces with a texture, %d with another scale or stretched." % [filters.nearest + filters.smooth, wrong])
	print("%d surfaces without a texture: %s" % [plain.size(), ", ".join(plain.slice(0, 20))])
	print("%d materials, %d with a shader, which were not measured." % [materials.size(), shaders.size()])
	if filters.nearest and filters.smooth:
		print("MIXED FILTERS: %d nearest, %d smooth." % [filters.nearest, filters.smooth])
	scene.free()


## The pixels for each meter, and how many times more in one direction than in the other.
func _measure(mesh: Mesh, surface: int, material: BaseMaterial3D, place: Transform3D) -> Vector2:
	var pixels: Vector2 = material.albedo_texture.get_size()
	var repeat: Vector3 = material.uv1_scale.abs()
	if material.uv1_triplanar and material.uv1_world_triplanar:
		return Vector2(pixels.x * repeat.x, 1.0)
	if material.uv1_triplanar:
		var scale: Vector3 = repeat / place.basis.get_scale().abs()
		return Vector2(pixels.x * (scale.x + scale.y + scale.z) / 3.0, scale[scale.max_axis_index()] / scale[scale.min_axis_index()])
	var arrays: Array = mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if arrays[Mesh.ARRAY_TEX_UV] == null:
		return Vector2.ZERO
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var total: float = 0.0
	var sum: Vector2 = Vector2.ZERO
	for index: int in range(0, mini(order.size() - 2, MAX_TRIANGLES * 3), 3):
		var side_a: Vector3 = place.basis * (points[order[index + 1]] - points[order[index]])
		var side_b: Vector3 = place.basis * (points[order[index + 2]] - points[order[index]])
		var size: float = side_a.cross(side_b).length() * 0.5
		if size < 0.000001:
			continue
		# The triangle laid flat, and how the texture is pulled over it.
		var along: Vector3 = side_a.normalized()
		var flat: Transform2D = Transform2D(Vector2(side_a.length(), 0.0), Vector2(along.dot(side_b), along.cross(side_b).length()), Vector2.ZERO)
		var scale_uv: Vector2 = pixels * Vector2(repeat.x, repeat.y)
		var drawn: Transform2D = Transform2D((uvs[order[index + 1]] - uvs[order[index]]) * scale_uv, (uvs[order[index + 2]] - uvs[order[index]]) * scale_uv, Vector2.ZERO)
		var pull: Transform2D = drawn * flat.affine_inverse()
		var squares: float = pull.x.length_squared() + pull.y.length_squared()
		var area: float = absf(pull.determinant())
		# Painted with a single point of the texture, which has no scale.
		if area < EXPECTED * EXPECTED * 0.01:
			continue
		var difference: float = sqrt(maxf(squares * squares - 4.0 * area * area, 0.0))
		var shortest: float = sqrt(maxf((squares - difference) * 0.5, 0.0))
		sum += Vector2(sqrt(area), minf(sqrt((squares + difference) * 0.5) / maxf(shortest, 0.001), 100.0)) * size
		total += size
	return sum / total if total > 0.0 else Vector2.ZERO
```

Surfaces without a texture can be right, such as a flame or a model with painted colors. Judge a model that is painted with a small palette image by eye: its scale means nothing.

**The cost.** Run `measure_performance` with `compare_to` "before", in the same views:

| Result | What to do |
|---|---|
| Draw calls went up | Forward+ draws copies together when they share both the mesh and the material, so load the same files instead of creating new ones in each object. Mobile and Compatibility do not: use a `MultiMeshInstance3D` |
| As many different materials as objects | A script creates one for each. Share one, and give each object its own color with an `instance uniform` in a shader |
| Shadows are most of the draw calls | Turn `cast_shadow` off in small things, or shadows off in the lights that matter least |
| Triangles went up a lot | Check whether the small things cost more than the large ones. Use `visibility_range_end` on them |
| Time of the graphics card went up, and the draw calls did not | Transparent surfaces over each other, large textures, or shaders. Follow the `godot-performance` skill |
| Textures take much more memory | Smaller textures. `project_health` lists the largest ones |

**The rest.**

1. Run `check_scenes` on the scenes you changed, and the tests of the project.
2. Take the same pictures with `compare_to` "before". Check each item on the list of step 1: it must be as easy to notice as it was. If it is not, change the scenery around it first, before you add a light or a color.
3. Play through the area, or ask the user to, and look at it while moving. Flicker, repetition and a camera inside the scenery do not show in a still picture.
4. Write down for the project what will be repeated: the scale, the materials, the lengths of the pieces and how long the area took. Record the lasting decisions with `record_rule`.
5. Show the pictures to the user before you go on to the next area. Style is their decision.
