---
name: godot-3d-models
description: Bring 3D models and skeletal animations into a Godot game, from the .glb file to the working scene. Use when adding or replacing a 3D model or character, exporting from Blender, importing .glb or .gltf files, playing or blending animations, AnimationTree, matching an attack or action to its animation, attaching items to bones, sharing animations between characters, or fixing wrong size, direction, sliding feet or stuck poses.
---

# 3D models and animations

The model is only how something looks. Keep the body, the collision shapes, the rules and their timing in the game's own scenes and scripts, and make the model follow them. Then a new version of the model never changes how the game plays.

## 1. Learn what the model has to fit

1. Call `get_rules` with the paths you will change, and read the design documents about art: style, size of textures, number of triangles.
2. If the model replaces something, run `scene_tree` with `layout` on that scene. Write down the size of its collision shape, and every node of the old visual that scripts use, such as `%Weapon` or a material they change. Each one needs a replacement.
3. Find the durations in the scripts and resources: how long each action prepares, acts and recovers.
4. Write the list of animations, and agree on it with the user before anyone makes them:

| Animation | Loops | What the game decides | What the animation decides |
|---|---|---|---|
| idle | Yes | When | |
| walk | Yes | Speed over the ground | The speed at which its feet do not slide |
| attack, open, cast... | No | Length of each phase | At which second each phase begins |

Skip this for a model that does not move: only steps 2, 3 and 4 apply.

## 2. Prepare the file

These apply to any 3D program. The names of the options are from Blender.

- One unit is one meter. Apply rotation and scale to the object and to its rig (Ctrl+A).
- The origin is where the game places the thing: between the feet, or in the middle of the base. The front faces -Y in Blender, which becomes +Z in Godot.
- Animations stay in place when a script moves the body. Otherwise, the body moves twice.
- Loops end in `-loop`, such as `walk-loop`. Godot turns looping on and removes the suffix, so the game plays `walk`.
- Characters that share animations need the same rig: the same bone names and rest pose, and the same name for the rig object, because the animations refer to it.
- Bones that hold an item, such as a hand, need a name that will not change. In Godot, the Y axis of a bone points along it.
- For pixel art, set the Interpolation of the Image Texture node to Closest. Godot keeps it.

Export the rig, what is attached to it, and each action as an animation. Save the `.blend` first. If your Blender tools can run code on a saved file in the background, export that way, so the selection and mode of the open file stay as the user left them:

```python
import bpy

rig = bpy.data.objects["Rig"]
if bpy.context.mode != "OBJECT":
    bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.select_all(action="DESELECT")
# Hidden objects cannot be selected, so they are left out.
for item in [rig, *rig.children_recursive]:
    item.select_set(True)
bpy.context.view_layer.objects.active = rig
# Every action that fits the rig is exported, including drafts.
bpy.ops.export_scene.gltf(
    filepath="/path/to/project/models/character.glb",
    export_format="GLB",
    use_selection=True,
    export_animation_mode="ACTIONS",
)
result = {
    "exported": [item.name for item in bpy.context.selected_objects],
    "actions": [action.name for action in bpy.data.actions],
}
```

Modifiers other than the armature are exported only with `export_apply=True`, which leaves out shape keys.

Third-party models: record where each one came from and its license, in the place that the project uses for that.

## 3. Import and measure

Run `import_project`, then this with `run_gdscript`, after changing the values at the top. It needs no window:

```gdscript
var model_path := "res://models/character.glb"
# Bones that touch the ground when it walks, and one whose movement matters, such as a hand. Can be empty.
var foot_bones: Array[String] = ["LeftFoot", "RightFoot"]
var reach_bone := "RightHand"

var model: Node3D = load(model_path).instantiate()
add_child(model)
var bounds := AABB()
var triangles := 0
var materials := {}
for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
	var box: AABB = model.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
	bounds = bounds.merge(box) if triangles else box
	triangles += mesh.mesh.get_faces().size() / 3
	for surface in mesh.mesh.get_surface_count():
		materials[mesh.get_active_material(surface)] = true
	if not mesh.global_basis.get_scale().is_equal_approx(Vector3.ONE):
		print("WARNING: %s has scale %s. Apply it before exporting." % [mesh.name, mesh.global_basis.get_scale()])
print("Size %s, from %s to %s" % [bounds.size.snappedf(0.01), bounds.position.snappedf(0.01), bounds.end.snappedf(0.01)])
print("%d triangles, %d materials" % [triangles, materials.size()])

var skeletons := model.find_children("*", "Skeleton3D", true, false)
var players := model.find_children("*", "AnimationPlayer", true, false)
if skeletons.is_empty() or players.is_empty():
	return "No skeleton or no animations."
var skeleton: Skeleton3D = skeletons[0]
var player: AnimationPlayer = players[0]
var bones := PackedStringArray()
for bone in skeleton.get_bone_count():
	bones.append(skeleton.get_bone_name(bone))
print("Skeleton at %s, bones: %s" % [model.get_path_to(skeleton), ", ".join(bones)])
var place := func(bone: String) -> Vector3:
	return model.global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
var feet := foot_bones.filter(func(bone: String) -> bool: return bone in bones)
const STEP := 1.0 / 60.0
for animation_name in player.get_animation_list():
	var animation := player.get_animation(animation_name)
	var line := "%s: %.2f s, %s" % [animation_name, animation.length, "loops" if animation.loop_mode else "plays once"]
	var root_start := Vector3.ZERO
	var root_end := Vector3.ZERO
	var last := {}
	var ground_speeds: Array[float] = []
	var furthest := -INF
	var furthest_time := 0.0
	player.play(animation_name)
	for index in floori(animation.length / STEP):
		player.seek(index * STEP, true)
		root_end = place.call(bones[0])
		if index == 0:
			root_start = root_end
		if reach_bone in bones and place.call(reach_bone).z > furthest + 0.001:
			furthest = place.call(reach_bone).z
			furthest_time = index * STEP
		# The lowest feet are on the ground. They go back as fast as the body should go forward.
		var places := {}
		var lowest := INF
		for foot: String in feet:
			places[foot] = place.call(foot)
			lowest = minf(lowest, places[foot].y)
		var ground_speed := -INF
		for foot: String in last:
			if places[foot].y < lowest + bounds.size.y * 0.02:
				ground_speed = maxf(ground_speed, (last[foot].z - places[foot].z) / STEP)
		if last:
			ground_speeds.append(ground_speed)
		last = places
	if root_start.distance_to(root_end) > 0.1:
		line += ", TRAVELS %s" % (root_end - root_start).snappedf(0.01)
	ground_speeds.sort()
	if ground_speeds and ground_speeds[ground_speeds.size() / 2] > 0.1:
		line += ", feet match %.2f m/s" % ground_speeds[ground_speeds.size() / 2]
	if furthest > -INF and not animation.loop_mode:
		line += ", %s furthest forward at %.2f s" % [reach_bone, furthest_time]
	print(line)
```

| Result | What to do |
|---|---|
| Size far from the collision shape | Fix it in the file, not with a scale in the scene. 100 times off means the units are wrong |
| Bottom not at 0 | The origin is not at the base, or the scene has to place the model higher |
| Longer side or front on the wrong axis | Turn it in the file and apply the rotation |
| TRAVELS | Make the animation stay in place, or use root motion on purpose (step 6) |
| A walk that plays once | The name has no `-loop` |
| Bones or animations missing | The export left them out: check the selection and the names of the actions |

"Feet match" is an estimate from the bones, good for a steady walk. A gait in which all feet leave the ground needs a look at the running game.

## 4. Build the scene

Instance the model inside the game's scene, under the node that already turns or holds the visual. Do not open the `.glb` to change it, and do not save its nodes in your scene: exporting again would lose the work, or leave an old copy.

```
[gd_scene format=3]

[ext_resource type="PackedScene" path="res://models/character.glb" id="1_model"]
[ext_resource type="Script" path="res://characters/model_animator.gd" id="2_animator"]

[node name="Character" type="CharacterBody3D"]

[node name="Visual" type="Node3D" parent="." node_paths=PackedStringArray("player")]
script = ExtResource("2_animator")
player = NodePath("Model/AnimationPlayer")

[node name="Model" parent="Visual" instance=ExtResource("1_model")]

[node name="Hand" type="BoneAttachment3D" parent="Visual"]
bone_name = "RightHand"
use_external_skeleton = true
external_skeleton = NodePath("../Model/Rig/Skeleton3D")
```

- `Hand` follows a bone from outside the model. Put items below it, and place them with their own transform. The path to the skeleton is in the output of step 3.
- Hits, sight and movement keep using the simple shapes of the body, not the mesh.
- Every instance of a model shares its materials. Before a script changes one, such as to flash when hit, give that instance its own with `set_surface_override_material(0, material.duplicate())`.
- A model that is not animated can carry its own collision, with the `-col` and `-convcol` suffixes in the names of its objects. Use the convex one for things that move.
- Options of the Import dock, such as compression or retargeting, belong to the user: say which one to change and why, instead of editing the `.import` file.

## 5. Play the animations

Start with the `AnimationPlayer` of the model. It is enough while one animation plays at a time, with a short blend between them. This goes on `Visual`:

```gdscript
class_name ModelAnimator
extends Node3D
## Shows what the game decided. It never decides when something happens.

const BLEND_TIME: float = 0.15
const MIN_SPEED: float = 0.1

@export var player: AnimationPlayer
## The speed over the ground at which the feet of the walk do not slide.
@export var walk_speed: float = 1.5


func _ready() -> void:
	# Bones that an animation does not move go back to rest, instead of keeping the last pose.
	player.deterministic = true


## Call it every frame while nothing else is being shown.
func show_movement(speed: float) -> void:
	var is_moving: bool = speed > MIN_SPEED
	var animation: StringName = &"walk" if is_moving else &"idle"
	if player.current_animation != animation or player.has_section():
		player.play(animation, BLEND_TIME)
	player.speed_scale = speed / walk_speed if is_moving else 1.0


## Plays a part of an animation in the time that the game gives it, then holds its last pose.
func show_phase(animation: StringName, from: float, to: float, seconds: float) -> void:
	player.speed_scale = 1.0
	var blend: float = minf(BLEND_TIME, seconds * 0.5) if is_zero_approx(from) else 0.0
	player.play_section(animation, from, to, blend, (to - from) / seconds)
```

An action has phases, such as prepare, act and recover. The game owns how long each one lasts, because that is what the player learns and what balance changes. The animation only says at which second each phase begins:

- Keep those seconds next to the other settings of the action, in its `Resource`. `reach_bone` in step 3 finds the moment of a blow: the furthest point is the end of the "act" phase.
- Call `show_phase()` where the game enters each state: `show_phase(&"attack", 0.0, 0.6, settings.warning_time)`. If the state is interrupted, just show the next thing.
- Test for hits, and make sounds and effects, from the state of the game. Do not wait for `animation_finished` to end a state: an interrupted or missing animation would leave it stuck.
- A phase played at more than twice or less than half its speed looks wrong. Ask for a new animation instead of changing the rule.
- Do not add method calls or events to an imported animation. Importing again removes them.

## 6. When one animation at a time is not enough

Use an `AnimationTree` to mix them, such as walking with the legs while the arms act. Do not write its resource by hand. Build it with `run_gdscript`, and save it:

```gdscript
var skeleton_path := "Rig/Skeleton3D"
# Every bone that the action takes over. The others keep walking.
var action_bones: Array[String] = ["Spine", "Head", "RightUpperArm", "RightHand"]

var clip := func(animation: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = animation
	return node
var tree := AnimationNodeBlendTree.new()
tree.add_node(&"idle", clip.call(&"idle"), Vector2(0, 0))
tree.add_node(&"walk", clip.call(&"walk"), Vector2(0, 150))
tree.add_node(&"walk_speed", AnimationNodeTimeScale.new(), Vector2(200, 150))
tree.add_node(&"movement", AnimationNodeBlend2.new(), Vector2(400, 0))
tree.add_node(&"attack", clip.call(&"attack"), Vector2(200, 300))
tree.add_node(&"action_speed", AnimationNodeTimeScale.new(), Vector2(400, 300))
var action := AnimationNodeOneShot.new()
action.fadein_time = 0.1
action.fadeout_time = 0.15
action.filter_enabled = true
for bone in action_bones:
	action.set_filter_path(NodePath("%s:%s" % [skeleton_path, bone]), true)
tree.add_node(&"action", action, Vector2(600, 0))
tree.connect_node(&"walk_speed", 0, &"walk")
tree.connect_node(&"movement", 0, &"idle")
tree.connect_node(&"movement", 1, &"walk_speed")
tree.connect_node(&"action_speed", 0, &"attack")
tree.connect_node(&"action", 0, &"movement")
tree.connect_node(&"action", 1, &"action_speed")
tree.connect_node(&"output", 0, &"action")
return error_string(ResourceSaver.save(tree, "res://characters/character_tree.tres"))
```

Add the node to the scene, with the paths from its own place:

```
[node name="AnimationTree" type="AnimationTree" parent="."]
tree_root = ExtResource("3_tree")
anim_player = NodePath("../Visual/Model/AnimationPlayer")
```

The tree takes over the `AnimationPlayer`, so stop calling `play()`. Set its parameters instead:

| To do this | Set |
|---|---|
| Walk, from 0 to 1 | `parameters/movement/blend_amount` |
| Match the feet | `parameters/walk_speed/scale`, to `speed / walk_speed` |
| Start the action | `parameters/action/request`, to `AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE` |
| Fit a phase | `parameters/action_speed/scale`, to `(to - from) / seconds`, each time the state changes. 0 holds the pose |
| Interrupt it | `parameters/action/request`, to `AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT` |

- Change the blend amount little by little with `move_toward()`, or the pose jumps.
- An `AnimationNodeStateMachine` is for states that belong only to the looks. If the game already has a state machine, a second one has to be kept in step with it.
- When the animation has to move the body, set `root_motion_track` and move the body with `get_root_motion_position()`. The speed then comes from the file, and changes when the file does.
- When a script reads the place of a bone for the rules of the game, set `callback_mode_process` to physics.

## 7. Share animations between models

Characters with the same rig can use one set of animations. Save them once, again after each export, and add them where they are used:

```gdscript
var source := "res://models/character.glb"
var target := "res://characters/shared_animations.res"

var model: Node = load(source).instantiate()
var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
var library: AnimationLibrary = player.get_animation_library(&"").duplicate(true)
model.free()
return "%s: %s" % [error_string(ResourceSaver.save(library, target)), ", ".join(library.get_animation_list())]
```

Then `player.add_animation_library(&"shared", library)` in `_ready()`, and play `shared/walk`.

- The proportions have to match too. The hips are saved as a position, so a shorter character floats and a taller one sinks. For the same proportions in another size, scale the `Model` node evenly.
- For different proportions or bone names, ask the user to retarget: in the advanced import settings of each model, select the skeleton and give it a `BoneMap` with the `SkeletonProfileHumanoid` profile. The skeleton is then called GeneralSkeleton, so update the paths that use the old name.

## 8. Check

1. Run `check_scenes` on the scene. It finds paths that stopped leading to the model, such as after the rig was renamed. It does not know bones: search the scenes and scripts for `bone_name` and the filters above, and compare them with the list from step 3.
2. Run `run_project` with the scene, and the tests if there are any. The rules must give the same results as before the model.
3. Look at it moving. A server that controls the game can render some frames of a small scene with the model, a camera and a light, or take screenshots while playing. Otherwise, ask the user. Check the front, the feet on the ground, the feet while walking, the item in the hand, and the pose at the moment of the blow. Numbers do not show whether a movement looks right.
4. After a new export, run `import_project` and repeat step 3. Compare the lengths and the seconds of each phase with the saved ones.
