---
name: godot-3d-lighting
description: Light a 3D scene in Godot and give it a visual style, for any kind of game. Use when setting up or changing lights, shadows, WorldEnvironment, sky, fog, glow, tonemapping, global illumination or baked light, when making a scene brighter, darker or moodier, when creating a low-resolution, retro or other screen effect, or when something is too dark, washed out or hard to see.
---

# 3D lighting and visual style

Decide what the player must see before deciding what looks good. Change one thing at a time, and compare pictures from the game's own camera. A headless run draws nothing, so the checks here open a window.

## 1. Learn what the look has to do

1. Call `get_rules` with the scene's path, and read what the design documents say about style, mood and light. Ask the user for a reference if there is none and the look is a new decision.
2. Run `project_info` for the rendering method, and read the `[rendering]` section of `project.godot`. The method decides what is available:

| | Forward+ | Mobile | Compatibility |
|---|---|---|---|
| Fog by distance or height, glow, baked light | Yes | Yes | Yes |
| `Environment.ssao_enabled` | Yes | No | Since 4.6 |
| Volumetric fog, `VoxelGI`, SDFGI | Yes | No | No |
| `OmniLight3D` and `SpotLight3D` per mesh | Many | 8 of each | 8 of each, can be raised |

3. Find every `WorldEnvironment`, `Camera3D` with its own environment, and light. Only one `WorldEnvironment` works at a time. Search the scripts for code that changes them, because it replaces what you save in the scene.
4. List what must be readable, such as the player, threats, goals, edges and text, and the worst case for each: the farthest distance, the darkest place, the lowest quality setting.
5. Check whether light is also a rule of the game, such as being seen or solving a puzzle. If it is, keep the rule in its own values, and do not change a range or energy that the rule reads just for the look.

## 2. Build it in order

Give each light one job. Start with everything off and add one layer at a time:

1. **Ambient light**, the darkest that a shadow may be. Without it, shadows are pure black.
2. **Key light**, the one that shows shapes and gives direction: the sun, a window, a lamp that the player carries.
3. **Local lights**, which lead the eye to what matters. If everything is bright, nothing is.
4. **Separation**, what keeps a subject apart from what is behind it: a brighter background, fog, or a weak light from behind.
5. **Effects** such as glow and color adjustments. They cannot repair weak lighting.

Keep the environment and the light that is common to the levels in one scene, and instance it in each level. The numbers here are only a start:

```
[gd_scene format=3]

[ext_resource type="Script" path="res://look/low_resolution.gd" id="1_script"]
[ext_resource type="Shader" path="res://look/low_resolution.gdshader" id="2_shader"]

[sub_resource type="Environment" id="Environment_look"]
background_mode = 1
background_color = Color(0.2, 0.25, 0.35, 1)
ambient_light_source = 2
ambient_light_color = Color(0.6, 0.7, 0.9, 1)
ambient_light_energy = 0.3
tonemap_mode = 2
fog_enabled = true
fog_mode = 1
fog_light_color = Color(0.2, 0.25, 0.35, 1)
fog_density = 1.0
fog_depth_begin = 15.0
fog_depth_end = 60.0

[sub_resource type="ShaderMaterial" id="ShaderMaterial_look"]
shader = ExtResource("2_shader")

[node name="Look" type="Node3D"]

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("Environment_look")

[node name="Key" type="DirectionalLight3D" parent="."]
transform = Transform3D(0.8, 0.36, -0.48, 0, 0.8, 0.6, 0.6, -0.48, 0.64, 0, 10, 0)
light_color = Color(1, 0.9, 0.75, 1)
shadow_enabled = true
directional_shadow_max_distance = 60.0

[node name="LowResolution" type="CanvasLayer" parent="."]
layer = -1
script = ExtResource("1_script")

[node name="Screen" type="ColorRect" parent="LowResolution"]
unique_name_in_owner = true
material = SubResource("ShaderMaterial_look")
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
mouse_filter = 2
```

The low-resolution layer is an optional style, explained in step 5. If the game does not use it, leave out its two nodes, its material and the two files it loads.

- Choose a few colors, such as one for light and one for shadow, and keep the strongest contrast for what matters. Do not tell things apart by hue alone.
- Choose the tonemapper first. Changing it later changes every color and brightness.
- `Environment` is a resource. Every scene that loads the same file shares it, so duplicate it before one place changes it at run time.
- For outdoor scenes, use a `Sky` as background and as the source of the ambient light. A closed interior should not get light from the sky: give it a color.
- Metal and smooth materials show the surroundings. Without a sky or a `ReflectionProbe`, they look black.

## 3. Lights and shadows

- A light without shadows goes through walls and floors. Turn shadows on where it would show, or keep the range inside the room.
- Shadows are the expensive part, above all those of `OmniLight3D`. Give them to the key light and to lights near the player, and set `distance_fade_enabled` with `distance_fade_shadow` on the others.
- Fit `DirectionalLight3D.directional_shadow_max_distance` to how far the camera sees. A larger one makes every shadow blurrier.
- Stripes on lit surfaces: raise `shadow_normal_bias` a little, then `shadow_bias`. A shadow that is separated from its object: lower them.
- Blocky or missing shadows of local lights: too many share `Viewport.positional_shadow_atlas_size`. Remove some before enlarging it.
- Light through the corners of a room: make the walls thicker, or let them overlap.
- Lights that flicker on and off as the camera moves: more lights on one mesh than the rendering method allows. Split large meshes, or use fewer lights.
- `Light3D.light_cull_mask` with `VisualInstance3D.layers` makes a light reach only some objects, such as a weak light that only touches the player. Baked and global illumination ignore it.
- A light that a character carries can be blocked by the character's own body. Leave the body out with `shadow_caster_mask`.
- When a light flickers or sways for effect, change only what is seen, around the value that the game sets.

**Indirect light.** Choose by how the level is made, and only if ambient light is not enough:

| Level | Use |
|---|---|
| Fixed, any hardware | `LightmapGI`. It can only be baked in the editor, so ask the user to do it. Meshes need a second UV, which the import can create. Primitive meshes and CSG cannot be baked |
| Fixed and small, with moving lights, Forward+ | `VoxelGI` |
| Large or built during the game, Forward+ | `Environment.sdfgi_enabled` |

## 4. Fog

- For fog that hides the distance, make the background the same color as the fog, or far objects end as cutouts against it.
- Start the fog behind what the player has to react to. Work it out from the longest distance at which that happens, plus the distance from the camera to the player.
- Subjects vanish in fog of their own brightness. Make the fog clearly lighter or darker than they are.
- Fog hides the end of the level and what is not drawn. `Camera3D.far` can come just after the fog ends.
- Use volumetric fog when beams of light should be visible, and only if the project can require Forward+.

## 5. Style on the whole image

Get the style from the models, textures and lights first. An effect on the whole image also changes what is meant to be readable.

For large pixels and few colors, draw the 3D world at a low resolution and finish it with a shader. The UI keeps the full resolution, in a layer above. Save the shader as `low_resolution.gdshader`:

```glsl
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float pixel_size = 1.0;
// Shades of red, green and blue. Fewer make bands more visible.
uniform float color_levels : hint_range(2.0, 256.0) = 32.0;
// How much neighbor pixels mix two shades to look like one between them.
uniform float dither : hint_range(0.0, 1.0) = 1.0;

const float BAYER[16] = {
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
};

void fragment() {
	vec2 pixel = floor(FRAGCOORD.xy / pixel_size);
	vec3 color = textureLod(screen, (pixel + 0.5) * pixel_size * SCREEN_PIXEL_SIZE, 0.0).rgb;
	ivec2 cell = ivec2(pixel) % 4;
	float threshold = (BAYER[cell.y * 4 + cell.x] + 0.5) / 16.0;
	float steps = color_levels - 1.0;
	COLOR = vec4(floor(color * steps + mix(0.5, threshold, dither)) / steps, 1.0);
}
```

```gdscript
class_name LowResolution
extends CanvasLayer
## Draws the 3D world in large pixels. Put the UI in a layer above this one.

## Height of the world in pixels. The real one is the closest that keeps the pixels square and equal.
@export_range(120, 1080, 1, "suffix:px") var lines: int = 360

@onready var _screen: ColorRect = %Screen
@onready var _original_scale: float = get_viewport().scaling_3d_scale
@onready var _original_mode: Viewport.Scaling3DMode = get_viewport().scaling_3d_mode


func _ready() -> void:
	# Remove the # if the project uses Godot 4.7 or later. The mode does not exist before.
	#get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST
	get_viewport().size_changed.connect(_apply)
	_apply()


func _exit_tree() -> void:
	get_viewport().size_changed.disconnect(_apply)
	get_viewport().scaling_3d_scale = _original_scale
	get_viewport().scaling_3d_mode = _original_mode


func _apply() -> void:
	var height: int = get_viewport().get_texture().get_height()
	var pixel_size: int = maxi(roundi(height / float(lines)), 1)
	get_viewport().scaling_3d_scale = 1.0 / pixel_size
	(_screen.material as ShaderMaterial).set_shader_parameter(&"pixel_size", float(pixel_size))
```

- `layer = -1` draws it below the UI of the default layer. A `Control` in a layer below it becomes pixelated too.
- Since Godot 4.7, the nearest mode of `scaling_3d_mode` keeps every pixel exact. If you want large pixels and no change of colors, it is enough by itself, without the shader and its node. Before 4.7, use bilinear: the shader makes the pixels square, but neighbors mix a little when their size is an even number.
- Do not use FSR here, and turn off TAA and screen-space antialiasing. They blur the pixels.
- For hard texture pixels, set `texture_filter` of the material to nearest with mipmaps. Use the same number of texture pixels per meter everywhere, so that no object looks more detailed than the rest.
- For another effect, keep this structure and replace what `fragment()` does with `color`.
- Let the player turn off shake, flashes and strong effects, and change the brightness.

## 6. Keep dark places readable

Dark is a mood, not missing information. Even in the worst case, the player should see where the floor ends and that something is there.

- Do not raise the ambient light until everything is grey. A weak light from straight above makes floors brighter than walls, which shows edges and drops.
- A dark subject needs something lighter behind it, and a bright one something darker. A weak light from behind, or on the subject alone, does the same.
- A light held in front of a character leaves the side that the camera sees in the dark. Check it from the game's camera.
- Give what is dangerous a sign that does not depend on the light, such as glowing eyes or a sound.
- Screens differ. If the game is dark, offer a brightness setting that changes this minimum light, and check at its lowest value.

## 7. Measure what can be seen

To only look at the scene, or compare it before and after a change, use `take_pictures`. To know how much something stands out, measure it. This script takes pictures with the subject, without it, and with it in plain white and black, which gives its outline. It then compares the subject with what is behind it. Save it in a temporary folder outside the project, and change the constants:

```gdscript
extends SceneTree

const LEVEL: String = "res://levels/level.tscn"
const SUBJECTS: Array[NodePath] = [^"Character"]
## Where the camera is and what it looks at. An empty one uses the camera of the game.
const VIEWS: Dictionary[String, Array] = {"game": [], "far": [Vector3(0, 3, 25), Vector3(0, 1, 0)]}
## What to compare: node, property and value. An empty one keeps what is saved.
const VARIANTS: Dictionary[String, Array] = {
	"current": [],
	"no fog": [[^"Look/WorldEnvironment", ^"environment:fog_enabled", false]],
}
## Time for the level to start, before everything stops for the pictures.
const START_SECONDS: float = 1.0
## Some effects need several frames to settle.
const SETTLE_FRAMES: int = 20
## Below this difference, from 0 to 255, a pixel counts as blending in.
const BLENDS_BELOW: int = 8

var _level: Node


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Run it without --headless: nothing is drawn.")
		quit(1)
		return
	await process_frame
	_level = (load(LEVEL) as PackedScene).instantiate()
	root.add_child(_level)
	current_scene = _level
	await create_timer(START_SECONDS).timeout
	paused = true
	var game_camera: Camera3D = root.get_camera_3d()
	for variant in VARIANTS:
		var original: Array = []
		for change: Array in VARIANTS[variant]:
			var node: Node = _level.get_node_or_null(change[0])
			if node == null or node.get_indexed(change[1]) == null:
				printerr("Not found: %s %s" % [change[0], change[1]])
				quit(1)
				return
			original.append([node, change[1], node.get_indexed(change[1])])
			node.set_indexed(change[1], change[2])
		for view in VIEWS:
			var camera: Camera3D = game_camera
			if VIEWS[view]:
				camera = game_camera.duplicate(0) if game_camera else Camera3D.new()
				camera.top_level = true
				_level.add_child(camera)
				camera.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
			camera.make_current()
			for subject in SUBJECTS:
				await _measure(variant, view, _level.get_node(subject))
			if camera != game_camera:
				camera.free()
		for change: Array in original:
			change[0].set_indexed(change[1], change[2])
	quit()


func _measure(variant: String, view: String, subject: Node3D) -> void:
	var title: String = "%s, %s, %s" % [variant, view, subject.name]
	var picture: Image = await _take_picture()
	var file: String = title.replace(", ", "_").validate_filename() + ".png"
	picture.save_png((get_script() as Script).resource_path.get_base_dir().path_join(file))
	var with: PackedByteArray = picture.get_data()
	var again: PackedByteArray = (await _take_picture()).get_data()
	var white: PackedByteArray = await _take_outline(subject, Color.WHITE)
	var black: PackedByteArray = await _take_outline(subject, Color.BLACK)
	subject.hide()
	var without: PackedByteArray = (await _take_picture()).get_data()
	subject.show()
	var pixels: int = 0
	var blending: int = 0
	var sums: PackedFloat64Array = [0.0, 0.0, 0.0, 0.0]
	for i in range(0, with.size(), 3):
		if white[i + 1] - black[i + 1] < 64:
			continue
		var difference: float = _difference(with, without, i)
		pixels += 1
		blending += int(difference < BLENDS_BELOW)
		sums[0] += difference
		sums[1] += _difference(with, again, i)
		sums[2] += (with[i] + with[i + 1] + with[i + 2]) / 3.0
		sums[3] += (without[i] + without[i + 1] + without[i + 2]) / 3.0
	if pixels == 0:
		print("%s: NOT IN THE PICTURE" % title)
		return
	print("%s: difference %.1f (noise %.1f), %d%% blends in, brightness %.0f on %.0f, %d pixels" % [
		title, sums[0] / pixels, sums[1] / pixels, roundi(100.0 * blending / pixels), sums[2] / pixels, sums[3] / pixels, pixels])


func _difference(a: PackedByteArray, b: PackedByteArray, i: int) -> float:
	return (absi(a[i] - b[i]) + absi(a[i + 1] - b[i + 1]) + absi(a[i + 2] - b[i + 2])) / 3.0


func _take_outline(subject: Node3D, color: Color) -> PackedByteArray:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.disable_fog = true
	var original: Dictionary[GeometryInstance3D, Material] = {}
	var nodes: Array[Node] = subject.find_children("*", "GeometryInstance3D", true, false)
	nodes.append(subject)
	for node in nodes:
		var geometry: GeometryInstance3D = node as GeometryInstance3D
		if geometry:
			original[geometry] = geometry.material_override
			geometry.material_override = material
	var data: PackedByteArray = (await _take_picture()).get_data()
	for geometry in original:
		geometry.material_override = original[geometry]
	return data


func _take_picture() -> Image:
	for i in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image
```

```sh
godot --path . --resolution 1920x1080 -s /path/to/look_check.gd
```

- Tell the user that a window will open and close by itself. The pictures are saved beside the script. Look at them: the numbers do not say whether the scene is beautiful.
- Run `check_scripts` first, and ignore the numbers if the output has a `SCRIPT ERROR`. The script cannot name autoloads: get them with `root.get_node("Name")`.
- Check that the level does not write the player's save when it starts. If it does, use a scene that does not.
- Compare the difference with the noise. If they are close, the subject cannot be seen, or something in the picture moves.
- There is no difference that is right for every game. Ask the user for a case that is just readable enough, measure it, and use it as the minimum for the others.
- A low average with few pixels that blend in is a faint but complete shape. A high average with many of them is a shape seen only in part, which can be enough if that part tells what it is.
- "NOT IN THE PICTURE" means that something covers the subject, or that the view does not point at it.
- Measure the worst cases from step 1, not only the nicest view. To set up a state of the game, such as a lamp that is out, change it as a variant.

## 8. Confirm

1. Run `check_scenes` on the scenes you changed, and `run_project` with one of them.
2. Measure again with the same views, and report the numbers before and after with the pictures.
3. If a server that controls the running game is available, take screenshots while playing, also while the camera and the lights move. Flicker, light through walls and late shadows do not show in a still picture.
4. If you added lights with shadows, fog or effects, compare `measure_performance` before and after. Ask the user to try it on the weakest hardware the game should run on. Follow the `godot-performance` skill if it is too high.
5. Ask the user to judge the result on their screen, in the game. Style is their decision.
