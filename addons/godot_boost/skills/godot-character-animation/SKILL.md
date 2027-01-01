---
name: godot-character-animation
description: Make and check the movements of a character in a Godot game, so that they look right before the user has to say what is wrong, for any kind of body and game. Use when creating, changing or reviewing an animation such as a walk, run, jump, attack or idle, in Blender or by code, when feet slide, sink or float, when an arm or item goes through the body, a hand does not hold its item, a run looks like a fast walk, a movement looks stiff, weak or strange, or before showing an animation to the user.
---

# Character animation

An animation can have the right name, length and speed, and still look wrong. Code that runs without errors says nothing about it. Plan what the movement has to show, measure what can be measured, then look at it frame by frame. Show it to the user only after all three.

This is for 3D models with a skeleton. To bring the file into the game, play it and fit it to the rules, use the `godot-3d-models` skill. Sections 1, 4 and 5 also help with 2D characters.

## 1. Plan the movement

1. Call `get_rules` with the paths you will change, and read what the project says about the character: age, weight, mood, what it carries, and from where the camera sees it.
2. Look for earlier comments of the user about animations, in the rules, documents and issues. What was wrong once is the first thing to check now.
3. Ask for a reference, such as a video or another game, if the user has one in mind. Describe back what you see in it: the poses, not the feeling.
4. Write the key poses before making them, with the time of each one and what every part does:

| Time | Pose | Legs | Hips and chest | Arms and item | Head |
|---|---|---|---|---|---|
| 0.00 | Contact | ... | ... | ... | ... |

Fill every column. A part that is left out stays stiff, or keeps the pose of another animation.

What tends to be missing:

| Movement | What it has to show |
|---|---|
| Idle | Weight on the legs, breathing that reaches the shoulders, arms that hang or hold something for a reason |
| Walk | One foot always on the ground. The feet go as far behind the hips as ahead of them. The body is lowest just after a foot lands. Arms against the legs |
| Run | Not a walk played faster: a moment with no foot on the ground, longer steps, knees that bend more, a body that leans forward, and arms that bend at the elbow and swing from the shoulder, close to the body |
| Start, stop, turn | The weight moves first, and the feet follow |
| Jump | Bends before it leaves the ground, stretches, and bends again to land |
| Attack, throw, push | Goes back before it goes forward, the opposite way of the blow. The force starts in the legs and hips, then chest, shoulder and hand. Then it recovers its balance |
| Hit, fall | Starts where the blow lands, and the rest of the body follows |
| Carrying something | The other arm, the back and the steps answer to its weight |

These are for a body with two legs. For another one, such as an animal, a machine or a creature, find out which feet are on the ground at each moment, and what carries the weight.

- **The hand moves the item, not the other way around.** Animate the shoulder, elbow and wrist, and attach the item to the hand. If you move the item and solve the arm afterwards, the elbow goes to strange places.
- With inverse kinematics, decide where each elbow and knee points, in every key pose. Without that, the solver chooses.
- Two hands on one item: one hand carries it, and the other one is solved to a point on it.
- Parts do not arrive together. The hand, the head and what hangs from the body come a little later than what pulls them.
- The pose must be readable from the camera of the game, in the size it has there. An arm in front of the body disappears in the silhouette.

## 2. Measure the poses

Godot does not deform the mesh without a window, but the bones move, and most mistakes show in them. Define points on the bones, such as the soles, the hands and the tip of the item. Run this with `run_gdscript` after `import_project`, with the values at the top changed for the model:

```gdscript
var model_path := "res://models/character.glb"
# Each point belongs to a bone. The distance from the bone is in meters, along the axes of the model in its rest pose.
var points := {
	"left sole": ["LeftFoot", Vector3.ZERO],
	"right sole": ["RightFoot", Vector3.ZERO],
	"hips": ["Hips", Vector3.ZERO],
	"head": ["Head", Vector3.ZERO],
	"right hand": ["RightHand", Vector3.ZERO],
	"item tip": ["RightHand", Vector3(0, 0, 0.8)],
}
# The points that touch the ground, which is at height 0. For feet that roll, use a heel and a toe point in each one.
var soles: Array[String] = ["left sole", "right sole"]
# The speed of the body in the game, for the animations in which it moves. The others stand still.
var velocities := {"walk": Vector3(0, 0, 1.2)}
# Parts of the body and items as thick lines: from a point, to a point, radius.
var parts := {"torso": ["hips", "head", 0.12], "item": ["right hand", "item tip", 0.03]}
# Parts that must not go into each other. Leave out neighbors, such as the upper arm and the torso.
var apart: Array[Array] = [["torso", "item"]]
# Points that must keep their distance, such as two hands on one item.
var together: Array[Array] = []
# The point from which the others are measured, to the side and to the front.
var center := "hips"

var model: Node3D = load(model_path).instantiate()
add_child(model)
var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
var to_model: Transform3D = model.global_transform.affine_inverse() * skeleton.global_transform
var bones := {}
var offsets := {}
var height := 0.0
for point: String in points:
	bones[point] = skeleton.find_bone(points[point][0])
	if bones[point] == -1:
		return "There is no bone %s. Bones: %s" % [points[point][0], ", ".join(range(skeleton.get_bone_count()).map(skeleton.get_bone_name))]
	var rest := to_model * skeleton.get_bone_global_rest(bones[point])
	offsets[point] = rest.affine_inverse() * (rest.origin + points[point][1])
	height = maxf(height, rest.origin.y)
	print("At rest, %s: %s" % [point, (rest.origin + points[point][1]).snappedf(0.001)])
# What counts as touching the ground, and as standing still in one frame.
var touch := height * 0.01
var still := height * 0.001
const STEP := 1.0 / 60.0
for animation_name in player.get_animation_list():
	var animation := player.get_animation(animation_name)
	var velocity: Vector3 = velocities.get(animation_name, Vector3.ZERO)
	var count := maxi(roundi(animation.length / STEP), 1)
	var frames: Array[Dictionary] = []
	player.play(animation_name)
	for index in count + 1:
		player.seek(animation.length * index / count, true)
		# At the very end, a loop would show its first pose again.
		if index == count and animation.loop_mode:
			player.seek(animation.length - 0.0001, true)
		var frame := {}
		for point: String in points:
			frame[point] = to_model * skeleton.get_bone_global_pose(bones[point]) * offsets[point]
		frames.append(frame)
	print("\n%s, %.2f s" % [animation_name, animation.length])

	var deepest := INF
	var highest := -INF
	var in_air := 0
	for frame in frames:
		var lowest: float = soles.map(func(sole: String) -> float: return frame[sole].y).min()
		deepest = minf(deepest, lowest)
		highest = maxf(highest, lowest)
		in_air += int(lowest > touch)
	print("  lowest sole: from %.3f to %.3f m. No sole on the ground in %d%% of the time" % [deepest, highest, roundi(100.0 * in_air / frames.size())])
	if deepest < -touch:
		print("  SINKS %.3f m into the ground" % -deepest)
	for sole in soles:
		var landed := Vector3.INF
		var slide := 0.0
		for index in frames.size():
			var place: Vector3 = frames[index][sole] + velocity * index * animation.length / count
			if frames[index][sole].y > touch or absf(frames[index][sole].y - frames[maxi(index - 1, 0)][sole].y) > still:
				landed = Vector3.INF
			elif landed == Vector3.INF:
				landed = place
			else:
				slide = maxf(slide, Vector2(place.x - landed.x, place.z - landed.z).length())
		if slide > height * 0.02:
			print("  SLIDES: %s moves %.2f m while it is on the ground" % [sole, slide])

	for point: String in points:
		var box := AABB(frames[0][point] - frames[0][center], Vector3.ZERO)
		var heights: Array = frames.map(func(frame: Dictionary) -> float: return frame[point].y)
		for frame in frames:
			box = box.expand(frame[point] - frame[center])
		print("  %s: height %.2f to %.2f, front %.2f to %.2f, left %.2f to %.2f" % [
			point, heights.min(), heights.max(), box.position.z, box.end.z, box.position.x, box.end.x])
		if animation.loop_mode and frames[0][point].distance_to(frames[-1][point]) > height * 0.01:
			print("  LOOP: %s ends %.3f m away from where it starts" % [point, frames[0][point].distance_to(frames[-1][point])])
		# Much faster than a moment before and after. The files often have half of these frames, so one key covers several.
		var steps: Array = range(1, frames.size()).map(func(index: int) -> float: return frames[index - 1][point].distance_to(frames[index][point]))
		var jump := 0
		for index in steps.size():
			var around := maxf(steps[maxi(index - 4, 0)], steps[mini(index + 4, steps.size() - 1)])
			if steps[index] > height * 0.05 and steps[index] > around * 3.0 and steps[index] > steps[jump]:
				jump = index
		if jump:
			print("  JUMPS: %s moves %.2f m in 1/60 s, at %.2f s" % [point, steps[jump], animation.length * jump / count])

	for pair in apart:
		var a: Array = parts[pair[0]]
		var b: Array = parts[pair[1]]
		var depth := 0.0
		var time := 0.0
		for index in frames.size():
			var frame := frames[index]
			var closest := Geometry3D.get_closest_points_between_segments(frame[a[0]], frame[a[1]], frame[b[0]], frame[b[1]])
			var inside: float = a[2] + b[2] - closest[0].distance_to(closest[1])
			if inside > depth:
				depth = inside
				time = animation.length * index / count
		if depth > 0.0:
			print("  THROUGH: %s goes %.3f m into %s, most at %.2f s" % [pair[1], depth, pair[0], time])
	for pair in together:
		var distances: Array = frames.map(func(frame: Dictionary) -> float: return frame[pair[0]].distance_to(frame[pair[1]]))
		if distances.max() - distances.min() > height * 0.01:
			print("  LETS GO: %s and %s are from %.3f to %.3f m apart" % [pair[0], pair[1], distances.min(), distances.max()])
```

First check the lines "At rest": the soles must be at the height where the mesh really ends, and the item tip where the item ends. Without that, the rest means nothing. With a single point in a foot that rolls, a walk seems to leave the ground when the heel rises. The thickness of a part comes from the mesh, with clothes and armor.

| Result | What it means |
|---|---|
| No sole on the ground in a part of a walk | It floats or became a run, or a toe point is missing |
| SINKS, or a lowest sole that stays above 0 | The hips are too low or too high for the legs, or the sole point is wrong |
| SLIDES | In a walk, the speed or the length of the steps does not match the game. In a pose that stands, the foot is not held in place |
| No sole on the ground in 0% of a run | It is a walk played faster |
| Soles that go far ahead of the hips and little behind, or the opposite | The steps do not push the body. In a steady gait, both are similar |
| A hand or elbow whose "left" value is far from the body, or differs from the other side for no reason | The arms open like wings. Add the elbows as points, and compare their height with the shoulders |
| THROUGH | The movement crosses the body. Change the path of the shoulder and elbow, not only of the hand |
| LETS GO | One hand leaves the item |
| LOOP, JUMPS | The first and last poses differ, or a key is missing or repeated. Some fast blows jump on purpose |

- Compare the animations with each other too. If the walk and the run have the same ranges, they have the same poses.
- Fast rotations can also make a limb turn the long way around. The numbers of a point do not always show it, the frames do.
- Shorten the output to the animations you changed, when there are many.

## 3. Measure it in the game

The game mixes animations, changes their speed, and adds inverse kinematics and movement by code. None of that is in the file. Save this outside the game's folders, change the values, and make the character do it with the game's own scene and controls:

```gdscript
extends SceneTree
## Watches the feet of a character while the game moves it.

const SCENE := "res://characters/character.tscn"
## The node that moves, which has its origin at the ground, and the skeleton below it. Paths from the scene root.
const BODY := "."
const SKELETON := "Visual/Model/Rig/Skeleton3D"
## Bones, and how far the sole is from each one, along the axes of the bone.
const SOLES: Dictionary[String, Vector3] = {"LeftFoot": Vector3.ZERO, "RightFoot": Vector3.ZERO}
const SETTLE_SECONDS: float = 0.5
const SECONDS: float = 2.0
const TOUCH: float = 0.02
## Less than this, in meters per frame, is a foot that does not go up or down.
const STILL: float = 0.002


func _initialize() -> void:
	_run.call_deferred()


## Starts the movement, in the same way as the player or the enemy does.
func _act(_scene: Node) -> void:
	Input.action_press(&"ui_up")


func _run() -> void:
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	current_scene = scene
	var body: Node3D = scene.get_node(BODY)
	var skeleton: Skeleton3D = scene.get_node(SKELETON)
	var markers: Dictionary[String, Marker3D] = {}
	for bone in SOLES:
		# An attachment has the final pose, after inverse kinematics.
		var attachment := BoneAttachment3D.new()
		attachment.bone_name = bone
		skeleton.add_child(attachment)
		markers[bone] = Marker3D.new()
		markers[bone].position = SOLES[bone]
		attachment.add_child(markers[bone])
	_act(scene)
	await create_timer(SETTLE_SECONDS).timeout

	var start: Vector3 = body.global_position
	var last: Dictionary[String, float] = {}
	var landed: Dictionary[String, Vector3] = {}
	var slides: Dictionary[String, float] = {}
	var deepest: float = INF
	var in_air: int = 0
	var frames: int = roundi(SECONDS * 60.0)
	for index in frames:
		await process_frame
		var lowest: float = INF
		for bone in markers:
			var place: Vector3 = markers[bone].global_position
			var height: float = place.y - body.global_position.y
			lowest = minf(lowest, height)
			if height > TOUCH or absf(height - last.get(bone, INF)) > STILL:
				landed.erase(bone)
			elif not landed.has(bone):
				landed[bone] = place
			else:
				var moved: Vector3 = place - landed[bone]
				slides[bone] = maxf(slides.get(bone, 0.0), Vector2(moved.x, moved.z).length())
			last[bone] = height
		deepest = minf(deepest, lowest)
		in_air += int(lowest > TOUCH)
	var distance: float = body.global_position.distance_to(start)
	print("The body moved %.2f m, at %.2f m/s%s" % [distance, distance / SECONDS, "" if distance > 0.1 else ". IT DOES NOT MOVE"])
	print("Lowest sole at %.3f m. No sole on the ground in %d%% of the time" % [deepest, roundi(100.0 * in_air / frames)])
	for bone in markers:
		print("%s slides %.2f m in its worst step" % [bone, slides.get(bone, 0.0)])
	quit()
```

```sh
godot --headless --fixed-fps 60 --path . -s /path/to/feet_check.gd
```

- Read the first line before the others. A character that pushes against a wall, or has no ground below it, gives numbers that mean nothing. Give it room, and a floor.
- Repeat it at each speed of the game, on a slope if there are any, and with what the character can do at the same time, such as attacking while it walks.
- Ignore the numbers if the output has a `SCRIPT ERROR`.

## 4. Look at it frame by frame

Use `take_pictures` with `frames`. Start with the model alone, so that nothing hides it. Every state plays one animation:

```json
{
	"scene": "res://models/character.glb",
	"states": [
		{"name": "walk", "code": "scene.get_node(\"AnimationPlayer\").play(\"walk\")"},
		{"name": "attack", "code": "scene.get_node(\"AnimationPlayer\").play(\"attack\")"}
	],
	"views": [
		{"name": "side", "node": ".", "side": "left"},
		{"name": "front", "node": ".", "side": "front"}
	],
	"wait": 0, "frames": 8, "every": 0.125,
	"width": 480, "height": 640, "save_as": "before"
}
```

- `every` is the length of the animation divided by the number of frames. For a fast blow, take more frames only around it, with `wait` at its start.
- From the side, check the steps, the lean, and how far the arms go. From the front, the elbows, the knees and the balance. From behind and from above, what the other two hide.
- If a limb leaves the picture, use a `zoom` below 1.
- Then take the same movement in the game's scene, from the game's camera, doing it for real. That is what the player sees.
- After a correction, take it again with another `save_as` and `compare_to`, to see that it changed what it should and nothing else.

Look at each frame by itself, and answer with what you see, not with what you meant to make:

1. Which foot carries the weight, and are the hips above it?
2. Is there a pose that a real body could not hold, or that looks like another animal or a puppet?
3. Where does each elbow and knee point? Does any of them flip between two frames?
4. Does the hand close around the item, at the same point of it, in every frame?
5. Does anything go through the body, clothes or the ground? Zoom in where section 2 gave small distances.
6. Covering the name of the animation, would someone say what it is?
7. Does it fit this character, or could it be anyone?

Frames do not show rhythm. Watch it in motion too, if a server that controls the game can record it. Otherwise, tell the user that the rhythm is for them to judge.

## 5. Before you show it to the user

1. Correct what you found, and repeat sections 2 to 4 from the start. A change in the hips moves the feet and hands, so the old numbers no longer count.
2. Play the animations that come before and after it. Look at the frames in the middle of each blend.
3. Say what you measured, what you looked at and from where, and what you did not check. Show the sheet of frames. Do not say that it looks natural: say what it does.
4. Ask about one thing at a time, such as the steps first and the arms later, when the movement is new.

When the user says that something is wrong:

- Find it in the frames before you change anything, and say in which one you see it. If you do not see it, ask from which angle and at which moment.
- Look for the cause, not the symptom. A hand in the wrong place can come from the shoulder, and a foot that floats from the hips.
- Check the same problem in the other animations, and in the other characters that share them.
- Turn it into a number in the project's tests, if it can be one: soles on the ground, the hand on its item, the distance between the arm and the body. Use the bones, so that the test runs without a window.
- When it is about taste, and should last, record it with `record_rule`, such as how wide the arms of this character are.
