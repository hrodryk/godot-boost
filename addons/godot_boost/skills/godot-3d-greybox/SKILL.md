---
name: godot-3d-greybox
description: Build, change and check 3D levels made of simple blocks (greybox, blockout) in Godot, for any kind of game. Use when creating or editing a 3D level, map, track or test area, placing floors, walls, openings, ramps or platforms, setting up navigation, or checking measures and whether a place can be reached.
---

# 3D greybox levels

Work with numbers, not by eye: read the measures, write down a plan, place the blocks, then measure the result. If you can take screenshots of the running game, use them at the end, to check what numbers do not show.

## 1. Learn the measures

1. Call `get_rules` with the level's path, and look for level rules in the design documents. The project's own numbers come first.
2. Run `scene_tree` with `layout` on an existing level, one branch at a time with `node`. Copy its building block, thicknesses, node names and grouping.
3. Find out what moves through the level: a character, a vehicle, a ball, a group of units. Run `scene_tree` with `layout` and `expand` on the largest one, to get the size of its collision shape.
4. Find how it moves in the scripts and resources: speed, jump, gravity, turning, climbing, flying.
5. Find what the camera needs. It changes the measures more than the body does.

Work out only the limits that this game has:

| Measure | How to get it |
|---|---|
| Opening | Wider than the widest body that uses it, with room to spare. Twice the width is a comfortable start |
| Passage | What happens there: passing, turning around, or several bodies side by side |
| Ceiling, first person | Above the eyes and the jump |
| Ceiling and width, camera behind the body | Room for the camera at its full distance, or it keeps moving closer |
| Ceiling, view from above | None, or one that hides itself. Tall walls hide what is behind them |
| Jump height | `jump_velocity² / (2 × gravity)` |
| Jump distance on flat ground | `speed × 2 × jump_velocity / gravity` |
| Curve for a vehicle | At least its turning radius at the speed expected there |
| Ramp for a `CharacterBody3D` | Below `CharacterBody3D.floor_max_angle`, 45 degrees by default |

- Keep required jumps under 80% of the limit. Make a gap that must stop the player at least 20% wider than the limit, counting every ability they can have at that point.
- `move_and_slide()` does not climb steps. Use ramps, unless the project has its own code for steps.

## 2. Plan before editing

Write a table with the name, center and size of each area, and where they connect. Check the sums: areas that share an edge must agree on where it is. Show the plan to the user when the layout is their decision, such as a new area.

## 3. Place the blocks

Use the project's building block. If there is none, create one like this, with a `StaticBody3D` root and two empty children, `MeshInstance3D` and `CollisionShape3D`:

```gdscript
@tool
class_name Block
extends StaticBody3D
## A solid box. Change size and color in the Inspector.

@export var size: Vector3 = Vector3.ONE: set = _set_size
@export var color: Color = Color(0.6, 0.6, 0.62): set = _set_color


func _ready() -> void:
	_rebuild()


func _set_size(value: Vector3) -> void:
	size = value.max(Vector3.ONE * 0.01)
	if is_node_ready():
		_rebuild()


func _set_color(value: Color) -> void:
	color = value
	if is_node_ready():
		_rebuild()


## Makes new resources, because instances would share the ones saved in the scene.
func _rebuild() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh.material = material
	($MeshInstance3D as MeshInstance3D).mesh = mesh
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	($CollisionShape3D as CollisionShape3D).shape = shape
```

Each block has its own material, which is fine for a greybox. In the final level, or if draw calls become a problem, share materials between blocks.

`CSGBox3D` with `use_collision` also works for a quick sketch, but costs more when there are many.

- A box is placed by its **center**. A floor 0.5 thick with its top at 0 has `y = -0.25`. A wall 4 high that stands on it has `y = 2`.
- Resize with `size`. Do not scale a physics body or a collision shape.
- An opening in a wall is made of pieces: one on each side, and one above it if needed. For an opening 2 wide in a wall 10 wide, each side is 4 wide and its center is 3 from the middle.
- Let pieces touch at the edges, or overlap by going into each other. Two faces of different colors on the same plane flicker.
- Give floors and walls some thickness, at least 0.2 and more for fast bodies, so that nothing goes through them.
- Group each area under its own `Node3D`, and name the pieces by what they are: Floor, WallNorth, Ramp.
- In a `.tscn`, the last three numbers of `Transform3D` are the position. North is usually -Z. For a rotated object, set the rotation in a scratch node with `run_gdscript` and print `var_to_str(node.transform)` instead of writing the numbers yourself.

A small level, with one area and a way out through an opening:

```
[gd_scene format=3]

[ext_resource type="PackedScene" path="res://levels/block.tscn" id="1_block"]

[node name="Level" type="Node3D"]

[node name="Start" type="Marker3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 3)

[node name="Goal" type="Marker3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, -8)

[node name="Area" type="Node3D" parent="."]

[node name="Floor" parent="Area" instance=ExtResource("1_block")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.25, -2)
size = Vector3(10, 0.5, 16)

[node name="WallNorthLeft" parent="Area" instance=ExtResource("1_block")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -3, 2, -5)
size = Vector3(4, 4, 0.5)

[node name="WallNorthRight" parent="Area" instance=ExtResource("1_block")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 3, 2, -5)
size = Vector3(4, 4, 0.5)

[node name="WallNorthTop" parent="Area" instance=ExtResource("1_block")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 3.25, -5)
size = Vector3(2, 1.5, 0.5)
```

## 4. Navigation, if something finds its own way

Skip this when nothing in the game moves by itself along the level. Otherwise, put the blocks under a `NavigationRegion3D` with a `NavigationMesh`, and bake when the level starts, so the mesh always matches the blocks:

```gdscript
class_name LevelNavigation
extends NavigationRegion3D


func _ready() -> void:
	bake_navigation_mesh(false)


## Call it after something solid appears, moves or goes away.
func update() -> void:
	if is_baking():
		await bake_finished
	bake_navigation_mesh()
```

- By default, only the children of the region are read. To read nodes from elsewhere, change `geometry_source_geometry_mode` to use a group.
- Read collision shapes (`geometry_parsed_geometry_type = 1`), not meshes. It is faster, and it matches what bodies hit. Set `geometry_collision_mask` to leave out what does not block the way.
- `agent_radius` must be at least the radius of the body that follows the path. The mesh ends that far from each wall, so an opening narrower than twice the radius closes. Bodies of very different sizes need a mesh and a map each. The value is rounded up to a multiple of `cell_size`.
- `agent_max_climb` is rounded down to a multiple of `cell_height`. When you change the cell size or height, change `navigation/3d/default_cell_size` or `default_cell_height` in the project settings to match.
- A path does not cross gaps on its own. A `NavigationLink3D` can mark a jump, a ladder or a gate, and the script of the body has to do the movement.

## 5. Check the level

For bodies that move on the ground, run this with `run_gdscript`, after changing the values at the top. It says whether a place can be reached, and where the way is tight. It bakes its own temporary mesh, so the game does not need navigation:

```gdscript
var level_path := "res://levels/level.tscn"
var from_node := "Start"
var to_node := "Goal"
# The body that moves, and the minimums from step 1.
var body_radius := 0.5
var body_height := 1.8
var step_height := 0.0
var min_width := 3.0
var min_height := 3.0
var collision_mask := 0xFFFFFFFF

var level: Node3D = load(level_path).instantiate()
add_child(level)
level.add_to_group(&"measured_level")
await get_tree().physics_frame
var region := NavigationRegion3D.new()
var mesh := NavigationMesh.new()
mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
mesh.geometry_source_group_name = &"measured_level"
mesh.geometry_collision_mask = collision_mask
mesh.cell_size = 0.1
mesh.cell_height = 0.05
mesh.agent_radius = body_radius
mesh.agent_height = body_height
mesh.agent_max_climb = step_height
region.navigation_mesh = mesh
var map: RID = NavigationServer3D.map_create()
NavigationServer3D.map_set_cell_size(map, mesh.cell_size)
NavigationServer3D.map_set_cell_height(map, mesh.cell_height)
NavigationServer3D.map_set_active(map, true)
add_child(region)
region.set_navigation_map(map)
region.bake_navigation_mesh(false)
for frame in 5:
	await get_tree().physics_frame

var from: Vector3 = level.get_node(from_node).global_position
var to: Vector3 = level.get_node(to_node).global_position
var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
# Not queue_free(): the region has to be gone before its map.
region.free()
NavigationServer3D.free_rid(map)
if path.is_empty():
	return "There is no ground to move on. Check the collision shapes and the mask."
if path[0].distance_to(from) > 1.0 + body_radius:
	return "The start is not on ground that the body fits on. The closest is %s" % path[0]
if path[-1].distance_to(to) > 1.0 + body_radius:
	return "NOT REACHABLE on the ground. The way ends at %s" % path[-1]

var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
var free := func(origin: Vector3, direction: Vector3) -> float:
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + direction * 100.0, collision_mask))
	return origin.distance_to(hit.position) if hit else INF
var length := 0.0
var tight := PackedStringArray()
var middle := body_height * 0.5
for index in range(1, path.size()):
	var step: Vector3 = path[index] - path[index - 1]
	var side: Vector3 = Vector3(step.x, 0, step.z).normalized().cross(Vector3.UP)
	length += step.length()
	for part in ceili(step.length() / 0.25):
		var center: Vector3 = path[index - 1] + step.normalized() * part * 0.25 + Vector3.UP * middle
		# The mesh is not exactly at the height of the floor.
		center.y += middle - minf(free.call(center, Vector3.DOWN), body_height)
		var width: float = free.call(center, side) + free.call(center, -side)
		var height: float = free.call(center, Vector3.UP) + middle
		if width < min_width - 0.01 or height < min_height - 0.01:
			tight.append("%s: %.1f wide, %.1f high" % [center.snappedf(0.1), width, height])
print("Reachable, %.1f m on the ground." % length)
print("Below the minimum at %d points:\n%s" % [tight.size(), "\n".join(tight.slice(0, 20))])
```

- In "NOT REACHABLE", the position is where the ground route stops. Look for what is right after it: a step, a gap, something closed or a missing floor.
- It knows only movement on the ground. A place that needs a jump, a ladder, a lift or something to be opened is reported as not reachable. Check each stretch between those points, and compare the jumps with the limits from step 1.
- Openings show up as tight points. Check that each one in the list is meant to be there.
- Rays also hit bodies that are not scenery, such as the player. Set `collision_mask` to the layers of the scenery.
- In a very large level, raise `cell_size` to keep the bake short.
- For flying, swimming or free movement in space, compare the openings in `scene_tree` with `layout` to the size of the body instead.

Then:

1. Run `scene_tree` with `layout` on the areas you changed, and compare it with the plan.
2. Run `run_project` with the level's scene, and look for errors.
3. If the project has tests, turn the rules that must stay true into a test, such as what can be reached and the smallest passage.
4. Look at the areas you changed with `take_pictures`, from where the player sees them. Then ask the user to play it, or play it with a server that controls the running game if there is one. Numbers do not show whether a place is readable, well lit or fun.
