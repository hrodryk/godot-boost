extends SceneTree
## Runs all tests: godot --headless --path . -s res://tests/run.gd
## Add "-- unit" or "-- integration" to run one group. The groups do not depend on each other, so
## they can run at the same time.

const GodotText := preload("res://addons/godot_boost/core/godot_text.gd")
const Installer := preload("res://addons/godot_boost/core/installer.gd")
const Output := preload("res://addons/godot_boost/core/output.gd")
const Project := preload("res://addons/godot_boost/core/project.gd")
const Tools := preload("res://addons/godot_boost/core/tools.gd")
const Docs := preload("res://addons/godot_boost/core/docs.gd")
const Rules := preload("res://addons/godot_boost/core/rules.gd")
const Gut := preload("res://addons/godot_boost/core/gut.gd")
const SceneCheck := preload("res://addons/godot_boost/core/scene_check.gd")
const McpClient := preload("mcp_client.gd")

## Makes models/character.glb: a box with a skeleton and four animations. The feet go back at 1.2 m/s.
const MODEL_BUILDER := """
var scene := Node3D.new()
scene.name = "Character"
var rig := Node3D.new()
rig.name = "Rig"
var skeleton := Skeleton3D.new()
skeleton.name = "Skeleton3D"
var bones := {
	"Hips": ["", Vector3(0, 0.9, 0)], "Spine": ["Hips", Vector3(0, 0.2, 0)], "Head": ["Spine", Vector3(0, 0.4, 0)],
	"RightUpperArm": ["Spine", Vector3(-0.2, 0.3, 0)], "RightHand": ["RightUpperArm", Vector3(-0.3, 0, 0)],
	"LeftFoot": ["Hips", Vector3(0.1, -0.9, 0)], "RightFoot": ["Hips", Vector3(-0.1, -0.9, 0)],
}
var skin := Skin.new()
for bone: String in bones:
	var index := skeleton.add_bone(bone)
	if bones[bone][0]:
		skeleton.set_bone_parent(index, skeleton.find_bone(bones[bone][0]))
	skeleton.set_bone_rest(index, Transform3D(Basis.IDENTITY, bones[bone][1]))
	skin.add_named_bind(bone, skeleton.get_bone_global_rest(index).affine_inverse())
skeleton.reset_bone_poses()
var box := BoxMesh.new()
box.size = Vector3(0.6, 1.8, 0.4)
var arrays := box.get_mesh_arrays()
var weights := PackedFloat32Array()
var indices := PackedInt32Array()
for i in arrays[Mesh.ARRAY_VERTEX].size():
	arrays[Mesh.ARRAY_VERTEX][i] += Vector3(0, 0.9, 0)
	weights.append_array([1.0, 0.0, 0.0, 0.0])
	indices.append_array([0, 0, 0, 0])
arrays[Mesh.ARRAY_WEIGHTS] = weights
arrays[Mesh.ARRAY_BONES] = indices
var mesh := ArrayMesh.new()
mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
mesh.surface_set_material(0, StandardMaterial3D.new())
var body := MeshInstance3D.new()
body.name = "Body"
body.mesh = mesh
body.skin = skin
body.skeleton = NodePath("..")
var player := AnimationPlayer.new()
player.name = "AnimationPlayer"
var library := AnimationLibrary.new()
var hand := Vector3(-0.3, 0, 0)
var left := Vector3(0.1, -0.9, 0)
var right := Vector3(-0.1, -0.9, 0)
var front := Vector3(0, 0, 0.3)
var up := Vector3(0, 0.15, 0)
var clips := {
	"idle-loop": [1.0, {"Spine": {0.0: Vector3(0, 0.2, 0), 0.5: Vector3(0, 0.21, 0), 1.0: Vector3(0, 0.2, 0)}}],
	"walk-loop": [1.0, {
		"LeftFoot": {0.0: left + front, 0.5: left - front, 0.75: left + up, 1.0: left + front},
		"RightFoot": {0.0: right - front, 0.25: right + up, 0.5: right + front, 1.0: right - front},
	}],
	"attack": [1.5, {"RightHand": {0.0: hand, 0.6: hand - front, 0.8: hand + front * 2.0, 1.5: hand}}],
	"lunge": [1.0, {"Hips": {0.0: Vector3(0, 0.9, 0), 1.0: Vector3(0, 0.9, 1.5)}}],
}
for clip: String in clips:
	var animation := Animation.new()
	animation.length = clips[clip][0]
	for bone: String in clips[clip][1]:
		var track := animation.add_track(Animation.TYPE_POSITION_3D)
		animation.track_set_path(track, "Rig/Skeleton3D:" + bone)
		for time: float in clips[clip][1][bone]:
			animation.position_track_insert_key(track, time, clips[clip][1][bone][time])
	library.add_animation(clip, animation)
player.add_animation_library("", library)
add_child(scene)
scene.add_child(rig)
rig.add_child(skeleton)
skeleton.add_child(body)
scene.add_child(player)
for node: Node in [rig, skeleton, body, player]:
	node.owner = scene
var document := GLTFDocument.new()
var state := GLTFState.new()
var error := document.append_from_scene(scene, state)
if error == OK:
	error = document.write_to_filesystem(state, "res://models/character.glb")
return error_string(error)
"""
const MODEL_ANIMATOR_CHECK := """
var character: Node = load("res://characters/character.tscn").instantiate()
add_child(character)
var visual: ModelAnimator = character.get_node("Visual")
var hand: Node3D = character.get_node("Visual/Hand")
var player := visual.player
player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
visual.show_movement(0.0)
player.advance(0.1)
print(player.current_animation)
visual.show_movement(3.0)
player.advance(0.1)
print(player.current_animation, " at ", player.speed_scale)
visual.show_phase(&"attack", 0.0, 0.6, 0.3)
var time := 0.0
while player.is_playing() and time < 5.0:
	player.advance(0.01)
	time += 0.01
await get_tree().process_frame
print("holds the pose ", hand.global_position.z < -0.29, " after 0.3 s ", absf(time - 0.3) < 0.02)
visual.show_phase(&"attack", 0.6, 0.8, 0.1)
for i in 12:
	player.advance(0.01)
await get_tree().process_frame
print("hand forward ", hand.global_position.z > 0.59)
visual.show_movement(3.0)
for i in 30:
	player.advance(0.01)
await get_tree().process_frame
print("the hand goes back ", absf(hand.global_position.z) < 0.01)
player.add_animation_library(&"shared", load("res://characters/shared_animations.res"))
print("shared ", player.has_animation(&"shared/walk"))
"""
const MODEL_TREE_CHECK := """
var character: Node = load("res://characters/layered.tscn").instantiate()
add_child(character)
var tree: AnimationTree = character.get_node("AnimationTree")
var hand: Node3D = character.get_node("Visual/Hand")
var skeleton: Skeleton3D = character.get_node("Visual/Model/Rig/Skeleton3D")
var foot := skeleton.find_bone("LeftFoot")
tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
tree.set("parameters/movement/blend_amount", 1.0)
tree.set("parameters/walk_speed/scale", 1.0)
tree.set("parameters/action_speed/scale", 0.6 / 0.3)
tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
for i in 31:
	tree.advance(0.01)
await get_tree().process_frame
print("the hand acts ", hand.global_position.z < -0.28)
var before := skeleton.get_bone_global_pose(foot).origin.z
tree.set("parameters/action_speed/scale", 0.0)
for i in 10:
	tree.advance(0.01)
await get_tree().process_frame
print("the feet walk ", absf(skeleton.get_bone_global_pose(foot).origin.z - before + 0.12) < 0.02)
print("it holds the pose ", hand.global_position.z < -0.28)
tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
for i in 30:
	tree.advance(0.01)
await get_tree().process_frame
print("it ends ", absf(hand.global_position.z) < 0.01 and not tree.get("parameters/action/active"))
"""
## Makes three sounds: a tone, one that starts late, and one that is too loud.
const AUDIO_BUILDER := """
for sound in [["tone", 2.0, 0.5, 0.0], ["late", 1.0, 0.5, 0.1], ["loud", 1.0, 30.0, 0.0]]:
	var data := PackedByteArray()
	var count := int(44100 * sound[1])
	data.resize(count * 2)
	for i in count:
		var value: float = sound[2] * sin(TAU * 441.0 * i / 44100.0) if i >= sound[3] * 44100 else 0.0
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 44100
	wav.data = data
	if wav.save_to_wav("res://audio/%s.wav" % sound[0]) != OK:
		return "FAILED"
return "OK"
"""
const AUDIO_CHECK := """
var peak := func(bus: StringName) -> float: return AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(bus), 0)
var music: Node = load("res://audio/music.gd").new()
add_child(music)
var tone: AudioStream = load("res://audio/tone.wav")
music.play(tone, 0.05)
music.play(tone, 0.05)
await get_tree().create_timer(0.3).timeout
print("the first piece plays ", music.get_child_count() == 1 and absf(peak.call(&"Music") + 6.0) < 0.5)
music.play(load("res://audio/late.wav"), 0.1)
music.play(tone, 0.1)
print("it changes ", music.get_child_count() == 3)
await get_tree().create_timer(0.4).timeout
print("one player is left ", music.get_child_count() == 1 and music.get_child(0).stream == tone)
var alone: float = peak.call(&"Music")
var voice := AudioStreamPlayer.new()
voice.stream = tone
voice.bus = &"Voice"
add_child(voice)
voice.play()
await get_tree().create_timer(0.4).timeout
var ducked: float = peak.call(&"Music")
voice.stop()
music.play(null, 0.1)
await get_tree().create_timer(0.3).timeout
print("it fades to silence ", music.get_child_count() == 0)
print("the voice lowers the music ", ducked < alone - 6.0)
var effects := AudioServer.get_bus_index(&"Effects")
BusVolume.apply(&"Effects", 50.0)
print("half is 6 dB less ", absf(AudioServer.get_bus_volume_db(effects) + 6.02) < 0.01)
BusVolume.apply(&"Effects", 0.0)
print("zero is mute ", AudioServer.is_bus_mute(effects))
var thing := Node3D.new()
add_child(thing)
var sound := AudioStreamPlayer3D.new()
sound.stream = load("res://audio/loud.wav")
thing.add_child(sound)
LastSound.play(sound, self)
thing.queue_free()
await get_tree().create_timer(0.2).timeout
print("the sound outlives its node ", is_instance_valid(sound) and sound.playing and not is_instance_valid(thing))
await get_tree().create_timer(1.2).timeout
print("and then it is freed ", not is_instance_valid(sound))
"""

const THEME_SOUND_CHECK := """
var button := Button.new()
button.process_mode = Node.PROCESS_MODE_ALWAYS
button.add_theme_sound_override(&"pressed_sound", load("res://audio/tone.wav"))
add_child(button)
button.grab_focus()
get_tree().paused = true
for pressed in [true, false]:
	var event := InputEventAction.new()
	event.action = &"ui_accept"
	event.pressed = pressed
	Input.parse_input_event(event)
	await get_tree().process_frame
await get_tree().create_timer(0.3).timeout
var peak := func(bus: StringName) -> int: return roundi(AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(bus), 0))
print("UI %d Effects %d" % [peak.call(&"UI"), peak.call(&"Effects")])
"""
const RAY_CHECK := """
var body := StaticBody3D.new()
var shape := CollisionShape3D.new()
shape.shape = BoxShape3D.new()
body.add_child(shape)
add_child(body)
var rays: Node = load("res://rays/rays.gd").new()
add_child(rays)
for i in 2:
	await get_tree().physics_frame
print("%.2f %s" % [rays.get_distance(Vector3(0, 0, 5), Vector3(0, 0, -5)), rays.get_distance(Vector3(9, 0, 5), Vector3(9, 0, -5))])
"""

const WORLD_CHECK := """
var path := "user://world_check/slot.json"
var signals := []
var load_level := func() -> Node:
	var level: Node = (load("res://levels/harbor.tscn") as PackedScene).instantiate()
	signals.clear()
	for child in level.get_children():
		child.opened.connect(func() -> void: signals.append(String(child.name)))
	add_child(level)
	return level
var lines := []
var level: Node = load_level.call()
level.get_node("Gate").open()
level.get_node("Gate").open()
World.set_state_until_reset(&"harbor_hatch", {"open": true})
World.progress = {"level": &"harbor", "coins": 7}
lines.append("opens once %s" % (signals == ["Gate"]))
lines.append("saves %s" % (World.save_game(path) == OK))
level.free()
World.start_new_game()
level = load_level.call()
lines.append("a new game is clean %s" % (not level.get_node("Gate").is_open and World.progress.is_empty()))
level.free()
lines.append("loads %s" % (World.load_game(path) == SaveFile.Status.OK and World.progress == {"level": &"harbor", "coins": 7}))
level = load_level.call()
lines.append("the world is back, in silence %s" % (level.get_node("Gate").is_open and level.get_node("Hatch").is_open and signals.is_empty()))
level.free()
World.reset_temporary_states()
level = load_level.call()
lines.append("a reset undoes only its part %s" % (level.get_node("Gate").is_open and not level.get_node("Hatch").is_open))
level.free()
lines.append("a missing save changes nothing %s" % (World.load_game("user://world_check/none.json") == SaveFile.Status.MISSING and World.progress.coins == 7))
SaveFile.delete(path)
DirAccess.remove_absolute(path.get_base_dir())
print("\\n".join(lines))
"""

## Reads a save of version 1 with the code of version 2.
const MIGRATION_CHECK := """
var path := "user://migration_check/slot.json"
DirAccess.make_dir_recursive_absolute(path.get_base_dir())
var file := FileAccess.open(path, FileAccess.WRITE)
file.store_string(JSON.stringify({"version": 1, "data": JSON.from_native({"gold": 12})}))
file.close()
var save := SaveFile.read(path)
SaveFile.delete(path)
DirAccess.remove_absolute(path.get_base_dir())
print("%s %s" % [save.status == SaveFile.Status.OK, save.data])
"""

## Uses the menu of the skill as a player would, with keys and with a joypad.
const MENU_CHECK := """
var lines := []
var send := func(event: InputEvent, is_pressed: bool) -> void:
	event = event.duplicate()
	if event is InputEventJoypadMotion:
		event.axis_value = event.axis_value if is_pressed else 0.0
	else:
		event.pressed = is_pressed
	if event is InputEventKey:
		# A keyboard sends both, and the actions of the menus use the first.
		event.keycode = event.physical_keycode
	if event.device == -1:
		event.device = 0 if event is InputEventJoypadButton or event is InputEventJoypadMotion else InputEventKey.new().device
	Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame
var tap := func(text: String) -> void:
	await send.call(Controls.from_text(text), true)
	await send.call(Controls.from_text(text), false)
var focus := func() -> String:
	var owner: Control = get_viewport().gui_get_focus_owner()
	return "nothing" if owner == null else String(owner.name)
var enter := "key:%d" % KEY_ENTER
var escape := "key:%d" % KEY_ESCAPE
var down := "key:%d" % KEY_DOWN
Controls.path = "user://menu_check.cfg"
var other := ConfigFile.new()
other.set_value("sound", "volume", 70)
other.save(Controls.path)
Controls.load_from_file()
var menu: Node = (load("res://interface/pause_menu.tscn") as PackedScene).instantiate()
add_child(menu)
var key: Button = menu.get_node("Pages/Main/Key")
var pad: Button = menu.get_node("Pages/Main/Pad")
var hint: Label = menu.get_node("Pages/Main/Hint")
menu.get_node("Pages/Main/More").pressed.connect(func() -> void: menu.open_page(menu.get_node("Pages/Options")))
await tap.call("key:%d" % KEY_P)
lines.append("opens: %s %s %s" % [menu.visible, get_tree().paused, focus.call()])
await tap.call(down)
await tap.call(down)
await tap.call("button:0")
lines.append("page: %s %s" % [menu.get_node("Pages/Options").visible, focus.call()])
await tap.call("button:1")
lines.append("back: %s %s" % [menu.get_node("Pages/Main").visible, focus.call()])
lines.append("hint on the joypad: %s" % hint.text)
get_viewport().gui_release_focus()
var lost: String = focus.call()
await tap.call(down)
lines.append("focus returns: %s, then %s" % [lost, focus.call()])
key.grab_focus()
await tap.call(enter)
await tap.call("key:%d" % KEY_K)
lines.append("new key: %s | %s | %s" % [key.text, hint.text, InputMap.action_get_events(&"jump").map(Controls.to_text)])
await tap.call(enter)
await tap.call(escape)
lines.append("cancel: %s %s" % [key.text, menu.visible])
await tap.call(enter)
await tap.call("key:%d" % KEY_E)
lines.append("conflict: %s" % key.text)
await tap.call("key:%d" % KEY_E)
lines.append("swap: %s %s" % [key.text, Controls.get_event_name(Controls.get_event(&"interact", 0))])
pad.grab_focus()
await tap.call(enter)
await tap.call("axis:5:1")
lines.append("trigger: %s %s" % [pad.text, focus.call()])
Controls.load_from_file()
lines.append("after loading: %s %s" % [key.text, pad.text])
var file := ConfigFile.new()
file.load(Controls.path)
lines.append("file: %s %s" % [file.get_value("sound", "volume"), file.get_section_keys("controls")])
file.set_value("controls", "jump", PackedStringArray(["nonsense", "key:x"]))
file.set_value("controls", "gone", PackedStringArray(["key:5"]))
file.save(Controls.path)
Controls.load_from_file()
lines.append("damaged: %s" % key.text)
Controls.reset()
file = ConfigFile.new()
file.load(Controls.path)
lines.append("reset: %s %s %s" % [key.text, pad.text, file.get_sections()])
await tap.call(escape)
lines.append("closed: %s %s" % [menu.visible, get_tree().paused])
DirAccess.remove_absolute(Controls.path)
print("\\n".join(lines))
"""

var _failures := 0
var _checks := 0
var _current := ""
var _game := OS.get_temp_dir().path_join("godot-boost-test-%d" % OS.get_process_id())
var _client := McpClient.new()


func _init() -> void:
	var group := " ".join(OS.get_cmdline_user_args())
	if not group in ["", "unit", "integration"]:
		printerr("Unknown test group: ", group)
		quit(1)
		return
	for method in get_script().get_script_method_list():
		# Integration tests are named test_z... and share one game, so they run in order.
		var is_integration: bool = method.name.begins_with("test_z")
		if method.name.begins_with("test_") and (group.is_empty() or is_integration == (group == "integration")):
			_current = method.name
			var before := _failures
			# A script error aborts the test, which then returns false.
			check(call(method.name), "the test ran to its end")
			print("%s %s" % ["ok  " if _failures == before else "FAIL", method.name])
	_remove(_game)
	print("%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


# Unit tests


func test_text_parser() -> bool:
	var sections := GodotText.parse("[a x=\"1 ]\" y=[\"p\", \"q r\"]]\nk = \"two\nlines = \\\"x\\\"\"\n; comment\nz=Vector2(1, 2)\n")
	eq(sections.size(), 1)
	eq(GodotText.unquote(sections[0].attrs.x), "1 ]")
	eq(GodotText.strings(sections[0].attrs.y), PackedStringArray(["p", "q r"]))
	eq(GodotText.unquote(sections[0].props.k), "two\nlines = \"x\"")
	eq(sections[0].props.z, "Vector2(1, 2)")
	return true


func test_paths_stay_inside_the_project() -> bool:
	eq(Project.to_res("a/./b/../c.gd"), "res://a/c.gd")
	eq(Project.to_res(ProjectSettings.globalize_path("res://a.gd")), "res://a.gd")
	for outside in ["res://../secret", "/etc/passwd", "a/../../b", "user://x", "C:/x"]:
		eq(Project.to_res(outside), "", outside)
	return true


func test_error_parsing() -> bool:
	var error := "SCRIPT ERROR: Parse Error: Bad.\n          at: GDScript::reload (res://a.gd:3)\n"
	var engine := "\u001b[31mERROR: Oops.\n   at: fn (core/x.cpp:9)\n   GDScript backtrace (most recent call first):\n       [0] _ready (res://b.gd:5)\n"
	var issues := Output.parse_issues(error + "noise\n" + error + engine)
	eq(Output.format_issues(issues), "ERROR res://a.gd:3: Parse Error: Bad.\nERROR _ready (res://b.gd:5): Oops.")
	return true


func test_scene_text_problems() -> bool:
	var scene := "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://a.gd\" id=\"1_a\"]\n[sub_resource type=\"BoxMesh\" id=\"m\"]\n"
	var root := "[node name=\"Root\" type=\"Node3D\" unique_id=1]\nscript = ExtResource(\"1_a\")\n"
	# A node without a type only changes one from another scene. Text can look like a resource.
	eq(SceneCheck.check_text(scene + root + "[node name=\"A\" type=\"Label\" parent=\".\" unique_id=2]\ntext = \"ExtResource(\\\"9\\\")\"\n[node name=\"A\" parent=\".\"]\n[node name=\"A\" type=\"Node\" parent=\"A\"]\n"), PackedStringArray())
	eq(SceneCheck.check_text(scene + "[ext_resource type=\"Script\" path=\"res://b.gd\" id=\"1_a\"]\n" + root
			+ "[node name=\"A\" type=\"MeshInstance3D\" parent=\".\" unique_id=1]\nmesh = SubResource(\"x\")\nother = [SubResource(\"x\")]\n[node name=\"A\" parent=\".\" instance=ExtResource(\"2\")]\n"), PackedStringArray([
		"Two ext_resource sections have the id \"1_a\".", "SubResource(\"x\") is used, but not declared before that.",
		"Root and A have the same unique_id, 1.", "ExtResource(\"2\") is used, but not declared before that.",
		"Two nodes have the path \"A\".",
	]))
	return true


func test_snippet_wrapping() -> bool:
	eq(Tools.wrap_snippet("if true:\n\tprint(1)").source, "extends Node\nfunc run():\n\tif true:\n\t\tprint(1)\n\tpass\n")
	eq(Tools.wrap_snippet("if true:\n  print(1)").source, "extends Node\nfunc run():\n    if true:\n      print(1)\n    pass\n")
	eq(Tools.wrap_snippet("extends Node\nfunc run():\n\tpass").offset, 0)
	return true


func test_guideline_merging() -> bool:
	var first := Installer.merge_block("# Mine\n", "v1")
	eq(Installer.merge_block(first + "\nAfter\n", "v2"), "# Mine\n\n<godot-boost-guidelines>\nv2\n</godot-boost-guidelines>\n\nAfter\n")
	has(Installer.merge_block("<godot-boost-guidelines>\nno end", "x"), "Error:")
	return true


func test_rule_globs() -> bool:
	var cases := [
		["scenes/*.gd", "scenes/a.gd", true], ["scenes/*.gd", "scenes/x/a.gd", false],
		["scenes/**/*.gd", "scenes/a.gd", true], ["scenes/**/*.gd", "scenes/x/y/a.gd", true],
		["scenes/**", "scenes/x/a.tscn", true], ["**/*.tscn", "a.tscn", true], ["*.gd", "x/a.gd", false],
		["ui/*.{gd,tscn}", "ui/a.tscn", true], ["ui/*.{gd,tscn}", "ui/a.tres", false],
		["a?.gd", "ab.gd", true], ["a.gd", "axgd", false], ["res://x/*.gd", "x/a.gd", false],
	]
	for c: Array in cases:
		eq(Rules.matches(c[0], c[1]), c[2], "%s ~ %s" % [c[0], c[1]])
	eq(Rules.slug("Enemy scripts: hit/damage!"), "enemy-scripts-hit-damage")
	return true


func test_rule_files_written_by_hand() -> bool:
	var rule := Rules._parse("ui.md", "---\r\npaths: [\"ui/**\", 'hud/*.gd']\r\nowner: me\r\n---\r\n\r\n# User interface\r\n\r\n- Use themes.\r\n")
	eq(rule.paths, PackedStringArray(["ui/**", "hud/*.gd"]))
	eq(rule.title, "User interface")
	has(rule.body, "- Use themes.")
	var listed := Rules._parse("x.md", "---\npaths:\n  - \"a/*.gd\"\n  - b/**\ntags: [x]\n---\nNo heading\n")
	eq(listed.paths, PackedStringArray(["a/*.gd", "b/**"]))
	eq(listed.title, "x")
	eq(Rules._parse("y.md", "# Only a heading\n").paths, PackedStringArray())
	return true


func test_guidelines_match_the_version() -> bool:
	var older := Installer.compose_guidelines({"version": "4.4", "addons": []})
	has(older, "Since Godot 4.4")
	has_not(older, "Since Godot 4.5")
	has_not(Installer.compose_guidelines({"version": "4.6", "addons": []}), "Since Godot 4.7")
	var newer := Installer.compose_guidelines({"version": "4.10", "addons": []})
	has(newer, "Since Godot 4.8")
	has(newer, "Since Godot 4.7")
	has(newer, "Since Godot 4.6")
	return true


func test_companion_server_detection() -> bool:
	var runtime := Installer.COMPANIONS["runtime"]
	var blender := Installer.COMPANIONS["blender"]
	var json := "{\"mcpServers\": {\"a\": {\"command\": \"x\"}, \"game\": {\"command\": \"npx\", \"args\": [\"-y\", \"godot-mcp-runtime@4\"]}}}"
	eq(Installer.find_server(json, false, runtime), "game")
	eq(Installer.find_server("{\"note\": \"godot-mcp-runtime\"}", false, runtime), "")
	eq(Installer.find_server("{ godot-mcp-runtime", false, runtime), "")
	var toml := "[mcp_servers.a]\ncommand = \"x\"\n\n[mcp_servers.\"my game\"]\ncommand = \"npx\"\nargs = [\"-y\", \"godot-mcp-runtime\"]\n\n[mcp_servers.b]\ncommand = \"y\"\n"
	eq(Installer.find_server(toml, true, runtime), "my game")
	eq(Installer.find_server("# godot-mcp-runtime\n[mcp_servers.a]\ncommand = \"x\"\n", true, runtime), "")
	eq(Installer.find_server(json, false, blender), "")
	for args: String in ["[\"mcp-for-blender\"]", "[\"/c\", \"uvx\", \"blender-mcp\"]", "[\"-m\", \"blender_mcp\"]"]:
		eq(Installer.find_server("{\"mcpServers\": {\"b3d\": {\"command\": \"x\", \"args\": %s}}}" % args, false, blender), "b3d")
	var linear := Installer.COMPANIONS["linear"]
	eq(Installer.find_server("{\"mcpServers\": {\"tasks\": {\"type\": \"http\", \"url\": \"https://mcp.linear.app/mcp\"}}}", false, linear), "tasks")
	eq(Installer.find_server("{\"mcpServers\": {\"tasks\": {\"command\": \"npx\", \"args\": [\"-y\", \"mcp-remote\", \"https://mcp.linear.app/mcp/readonly\"]}}}", false, linear), "tasks")
	eq(Installer.find_server("[mcp_servers.linear]\nurl = \"https://mcp.linear.app/mcp\"\n", true, linear), "linear")
	eq(Installer.find_server(json, false, linear), "")
	eq(Installer.find_server("{\"mcpServers\": {\"songs\": {\"command\": \"uvx\", \"args\": [\"--from\", \"git+https://github.com/ZipseLu/lmms-mcp.git@abc\", \"lmms-mcp\"]}}}", false, Installer.COMPANIONS["lmms"]), "songs")
	for args: String in ["[\"-y\", \"sfxbrew\", \"mcp\"]", "[\"-y\", \"sfxbrew@0.5.0\", \"mcp\"]"]:
		eq(Installer.find_server("{\"mcpServers\": {\"noises\": {\"command\": \"npx\", \"args\": %s}}}" % args, false, Installer.COMPANIONS["sfxbrew"]), "noises")
	eq(Installer.find_server(json, false, Installer.COMPANIONS["sfxbrew"]), "")
	eq(Installer.find_server("[mcp_servers.blender]\ncommand = \"uvx\"\nargs = [\"mcp-for-blender\"]\n", true, blender), "blender")
	return true


func test_config_merging() -> bool:
	var server := {"command": "godot", "args": ["-s", "x"]}
	var json := Installer.merge_json("{\n    \"timeout\": 30,\n    \"ratio\": 0.5,\n    \"mcpServers\": {\"a\": {\"command\": \"b\"}}\n}", server)
	has(json, "\n    \"timeout\": 30,\n    \"ratio\": 0.5,")
	eq(JSON.parse_string(json).mcpServers, {"a": {"command": "b"}, "godot-boost": server})
	eq(Installer.merge_json(json, server), json)
	has(Installer.merge_json("{ nope", server), "Error:")
	has(Installer.merge_json("[]", server), "Error:")
	var toml := Installer.merge_toml("[mcp_servers.godot-boost]\ncommand = \"old\"\nargs = [\"old\"]\n\n[other]\na = 1\n", server)
	eq(toml, "[mcp_servers.godot-boost]\ncommand = \"godot\"\nargs = [\"-s\",\"x\"]\n\n[other]\na = 1\n")
	eq(Installer.merge_toml(toml, server), toml)
	return true


func test_uninstall_edits() -> bool:
	for own in ["", "# Mine\n", "# Mine\n\n- a\n"]:
		eq(Installer.remove_block(Installer.merge_block(own, "x")), own)
	eq(Installer.remove_block("a\n\n<godot-boost-guidelines>\nx\n</godot-boost-guidelines>\n\nb\n"), "a\n\nb\n")
	eq(Installer.remove_block("a\n"), "a\n")
	has(Installer.remove_block("a <godot-boost-guidelines>"), "Error:")
	var server := {"command": "godot", "args": ["-s"]}
	eq(Installer.remove_json(Installer.merge_json("", server)), "")
	var own_json := "{\n\t\"a\": 1,\n\t\"mcpServers\": {\n\t\t\"b\": {\n\t\t\t\"url\": \"x\"\n\t\t}\n\t}\n}\n"
	eq(Installer.remove_json(Installer.merge_json(own_json, server)), own_json)
	eq(Installer.remove_json("{\"a\":1}"), "{\"a\":1}")
	has(Installer.remove_json("{ // comment"), "Error:")
	eq(Installer.remove_toml(Installer.merge_toml("", server)), "")
	var own_toml := "model = \"x\"\n\n[mcp_servers.b]\ncommand = \"y\"\n"
	eq(Installer.remove_toml(Installer.merge_toml(own_toml, server)), own_toml)
	eq(Installer.remove_toml(own_toml), own_toml)
	return true


func test_gut_report() -> bool:
	# From GUT 9.6.1.
	var output := """---  GUT  ---
SCRIPT ERROR: Parse Error: Function "nope()" not found in base self.
   at: GDScript::reload (res://t/test_broken.gd:3)
   GDScript backtrace (most recent call first):
       [0] add_script (res://addons/gut/gut.gd:1070)
ERROR: Failed to load script "res://t/test_broken.gd" with error "Parse error".
   at: load (modules/gdscript/gdscript.cpp:2907)


res://t/test_bad.gd
* test_two
    [Failed]:  [1] expected to equal [2]:  first
      at line 3
    [Failed] 
      at line 4
* test_null
SCRIPT ERROR: Cannot call method 'get_name' on a null value.
   at: test_null (res://t/test_bad.gd:7)
   GDScript backtrace (most recent call first):
       [0] test_null (res://t/test_bad.gd:7)
       [1] _run_test (res://addons/gut/gut.gd:622)
    [Failed]:  Unexpected Errors:
    [1] <engine-2>Cannot call method 'get_name' on a null value.
      at line -1
* test_nothing
    [Risky]:  test_nothing did not assert
* test_later
    [Pending]:  later
* test_ok
    --- Awaiting 1.0 seconds  ---
2/5 passed.


res://t/test_bad.gd.TestInner
* before_all
    [Failed]:  setup
      at line 25
* test_params<parameterized>
    - params[0](1)
1/1 passed.


res://t/test_bad.gd.TestSkipped
    - [Script skipped]:  not today
"""
	var ending := "\n==============================================\n= Run Summary\n=====\n\nres://t/test_other.gd\n- test_two\n    [Failed]:  x\n"
	var scripts := PackedStringArray(["res://t/test_bad.gd", "res://t/test_broken.gd"])
	var text := Gut.report({"output": output + ending, "exit_code": 1, "timed_out": false}, scripts, "", 9)
	for expected in [
		"FAILED: 2 passed, 3 failed, 1 pending, 1 without asserts, in 1 of 2 script(s).",
		"have no tests:\n- res://t/test_broken.gd\nERROR res://t/test_broken.gd:3: Parse Error: Function \"nope()\"",
		"res://t/test_bad.gd: test_two\n  [1] expected to equal [2]:  first\n    at line 3\n  (assert without a message)\n    at line 4\n",
		"  ERROR res://t/test_bad.gd:7: Cannot call method", "res://t/test_bad.gd.TestInner: before_all\n  setup",
		"Pending:\n- res://t/test_bad.gd: test_later", "Without asserts:\n- res://t/test_bad.gd: test_nothing", "TestSkipped: not today",
	]:
		has(text, expected)
	for hidden in ["addons/gut", "line -1", "Failed to load script", "test_other", "Awaiting"]:
		has_not(text, hidden)

	# A script that did not load makes the run incomplete, even when GUT reports success.
	var passing := "res://t/test_a.gd\n* test_one\n* test_two\n"
	var both := PackedStringArray(["res://t/test_a.gd", "res://t/test_b.gd"])
	eq(Gut.report({"output": passing + ending, "exit_code": 0, "timed_out": false}, both.slice(0, 1), "", 9), "OK: 2 passed, 0 failed, in 1 of 1 script(s).")
	has(Gut.report({"output": passing + ending, "exit_code": 0, "timed_out": false}, both, "", 9), "INCOMPLETE: some scripts did not run. 2 passed")
	# The test that was running when the time ran out did not pass.
	has(Gut.report({"output": passing, "exit_code": -1, "timed_out": true}, both.slice(0, 1), "", 9),
			"INCOMPLETE: the tests stopped after 9s. The last test to start was test_two in res://t/test_a.gd. Up to there: 1 passed, 0 failed")
	eq(Gut.report({"output": "res://t/test_a.gd\n\n[ERROR]:  Nothing was run.\n", "exit_code": 0, "timed_out": false}, both.slice(0, 1), "zzz", 9),
			"Error: No test ran because no name contains \"zzz\".")

	# Several processes read as one run.
	var other := "res://t/test_b.gd\n* test_three\n    Speed: 4\n    --- Awaiting 1.0 seconds  ---\n1/1 passed.\n"
	var good := {"output": passing + ending, "exit_code": 0, "timed_out": false}
	var printed := {"output": other + ending, "exit_code": 0, "timed_out": false}
	eq(Gut.report(Gut.merge([good, printed]), both, "", 9), "OK: 3 passed, 0 failed, in 2 of 2 script(s).")
	eq(Gut._printed([Gut.merge([good, printed])]), "\n\nPrinted by the tests:\nres://t/test_b.gd: test_three\n  Speed: 4")
	has(Gut._printed([good]), "(nothing)")
	# One that found no test with the wanted name does not fail the others.
	var none := {"output": "res://t/test_b.gd\n\n[GUT ERROR]:  Nothing was run.\n", "exit_code": 0, "timed_out": false}
	has(Gut.report(Gut.merge([good, none]), both, "one", 9), "OK: 2 passed")
	# The process that ended badly explains the result, in any order, and scripts left waiting are named.
	var crash := {"output": other, "exit_code": 139, "timed_out": false}
	var waiting := {"output": "", "exit_code": -1, "timed_out": true}
	has(Gut.report(Gut.merge([crash, good]), both, "", 9), "ended early with exit code 139. The last test to start was test_three in res://t/test_b.gd.")
	has(Gut.report(Gut.merge([good, waiting]), both, "", 9), "Did not run:\n- res://t/test_b.gd")
	return true


func test_gut_groups() -> bool:
	var scripts := PackedStringArray()
	for index in 20:
		scripts.append("res://t/test_%02d.gd" % index)
	eq(Gut.split(scripts, 1), [scripts] as Array[PackedStringArray])
	var groups := Gut.split(scripts, 2)
	eq(groups.size(), 8)
	var all := PackedStringArray()
	for group in groups:
		check(group.size() in [2, 3], "groups of similar size")
		all.append_array(group)
	all.sort()
	eq(all, scripts)
	eq(Gut.split(scripts.slice(0, 3), 4).size(), 3)
	# A script that took long before gets a process of its own, and starts first.
	groups = Gut.split(scripts.slice(0, 9), 1 + 1, {"res://t/test_04.gd": 90.0, "res://t/test_01.gd": 2.0})
	eq(groups[0], PackedStringArray(["res://t/test_04.gd"]))
	return true


func test_gut_times_and_passes() -> bool:
	var result := {"output": "", "timed_out": false, "ended": 9000, "marks": [["res://t/test_a.gd", 1000], ["res://t/test_a.gd.Inner", 3000], ["res://t/test_b.gd", 4000], ["= Run Summary", 8000]]}
	eq(Gut.measure([result]), {"res://t/test_a.gd": 3.0, "res://t/test_b.gd": 4.0} as Dictionary[String, float])
	# The one that was running when the time ended has no known time.
	eq(Gut.measure([result.merged({"timed_out": true, "marks": result.marks.slice(0, 3)}, true)]), {"res://t/test_a.gd": 3.0} as Dictionary[String, float])
	has(Gut._slowest({"res://a.gd": 1.0, "res://b.gd": 50.0, "res://c.gd": 2.0, "res://d.gd": 9.0} as Dictionary[String, float]), "Slowest: res://b.gd 50s, res://d.gd 9s, res://c.gd 2s, of 62s for all")
	eq(Gut._slowest({"res://a.gd": 1.0} as Dictionary[String, float]), "")
	var scripts := PackedStringArray(["res://t/test_a.gd", "res://t/test_b.gd", "res://t/test_c.gd"])
	var run := {"output": "res://t/test_a.gd\n* test_one\nres://t/test_b.gd.Inner\n* test_two\n    [Failed]:  x\n= Run Summary\n", "exit_code": 1, "timed_out": false}
	eq(Gut._passes([run], scripts), {"res://t/test_a.gd": true, "res://t/test_b.gd": false, "res://t/test_c.gd": false})
	eq(Gut._passes([run.merged({"timed_out": true}, true)], scripts).values(), [false, false, false])
	eq(Gut._passes([], scripts).values(), [false, false, false])
	return true


func test_repeated_gut_report() -> bool:
	var end := "= Run Summary\n"
	var good := {"output": "res://t/test_a.gd\n* test_one\n* test_two\n" + end, "exit_code": 0, "timed_out": false}
	var bad := func(value: int) -> Dictionary:
		return {"output": "res://t/test_a.gd\n* test_one\n    [Failed]:  got %d\n      at line 3\n* test_two\n%s" % [value, end], "exit_code": 1, "timed_out": false}
	var slow := {"output": "res://t/test_a.gd\n* test_one\n", "exit_code": -1, "timed_out": true}
	var scripts := PackedStringArray(["res://t/test_a.gd"])
	var report := func(results: Array[Dictionary], wanted: int) -> String: return Gut.report_repeated(results, scripts, "", 9, wanted)
	eq(report.call([good, good] as Array[Dictionary], 2), "OK: 2 of 2 run(s) passed, with 2 test(s) each.")
	eq(report.call([good, bad.call(1), bad.call(2), bad.call(1)] as Array[Dictionary], 4),
			"UNSTABLE: 1 of 4 run(s) passed, with 2 test(s) each.\n\nres://t/test_a.gd: test_one\n  Failed in 3 of 4 runs. Different failures:\n  got 1\n    at line 3\n  got 2\n    at line 3")
	has(report.call([bad.call(1), bad.call(1)] as Array[Dictionary], 2), "FAILED: 0 of 2 run(s) passed")
	has(report.call([good, slow] as Array[Dictionary], 5), "Only 1 of the 5 runs finished in 9s.")
	scripts.append("res://t/test_b.gd")
	var full := {"output": good.output.replace(end, "res://t/test_b.gd\n* test_three\n" + end), "exit_code": 0, "timed_out": false}
	has(report.call([full, slow] as Array[Dictionary], 5), "Only 1 of the 5 runs finished in 9s.")
	scripts.remove_at(1)
	has(report.call([slow] as Array[Dictionary], 5), "INCOMPLETE: the tests stopped after 9s. The last test to start was test_one")
	# A crash counts against the test that was running.
	var crash := {"output": slow.output, "exit_code": 139, "timed_out": false}
	has(report.call([good, crash] as Array[Dictionary], 2), "Failed in 1 of 2 runs.\n  The run ended during this test, with exit code 139.")
	return true


func test_docs_search() -> bool:
	var docs := Docs.new()
	eq(docs.load_reference(), "")
	eq(docs.to_markdown("Use [method foo] on [Node].[codeblocks][gdscript]\nfoo()\n[/gdscript][csharp]\nFoo();\n[/csharp][/codeblocks]"),
			"Use `foo` on `Node`.\n```gdscript\nfoo()\n```")
	eq(docs.to_markdown("One.\n[note]Lines are [i]zero-based[/i].[/note]\n[warning]Slow.[/warning]"), "One.\n**Note:** Lines are *zero-based*.\n**Warning:** Slow.")
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/search_cases.json"))
	var full := 0
	var listed := 0
	for case: Array in cases:
		var wanted: PackedStringArray = case[1].split("|")
		var groups := docs._grouped(case[0], 5 + Docs.RELATED)
		var rank := groups.find_custom(func(group: Array) -> bool:
			return group.any(func(e: Dictionary) -> bool: return e.title in wanted))
		full += int(rank != -1 and rank < 5)
		listed += int(rank != -1)
	print("    of %d searches, %d show the expected entry in full and %d at least list it" % [cases.size(), full, listed])
	# Slightly below the current results, to catch a change that makes the ranking worse.
	check(full >= cases.size() * 0.72, "searches that show the expected entry")
	check(listed >= cases.size() * 0.80, "searches that list the expected entry")
	eq(docs.search_titles("CharacterBody2D.global_position", 1), PackedStringArray(["Node2D.global_position"]))
	has(docs.describe_class("timer"), "signal timeout()")
	_check_documented_apis(docs)
	return true


## Every engine class and member named in the guidelines and skills must exist.
func _check_documented_apis(docs: Docs) -> void:
	var files := PackedStringArray()
	for dir in ["guidelines", "skills/godot-3d-environments", "skills/godot-3d-greybox", "skills/godot-3d-lighting", "skills/godot-3d-models", "skills/godot-audio", "skills/godot-character-animation", "skills/godot-design-documents", "skills/godot-music", "skills/godot-enemies-and-bosses", "skills/godot-export", "skills/godot-game-balance", "skills/godot-game-pacing", "skills/godot-gut-testing", "skills/godot-menus-and-controls", "skills/godot-performance", "skills/godot-playtesting", "skills/godot-saving", "skills/godot-scenes-and-signals", "skills/godot-sound-effects"]:
		for file in DirAccess.get_files_at("res://addons/godot_boost/" + dir):
			files.append("res://addons/godot_boost/%s/%s" % [dir, file])
	var ignored := ["GutTest", "PascalCase"]
	check(files.size() >= 9, "guideline files found")
	for path in files:
		var since := path.get_file().get_basename()
		if since.is_valid_float() and since.get_slice(".", 1).to_int() > Engine.get_version_info().minor:
			continue
		# The table of Godot 3 syntax lists names that must not exist.
		var text := FileAccess.get_file_as_string(path).get_slice("| Do not write", 0)
		for m in RegEx.create_from_string("`([A-Z][a-z]+(?:[A-Z0-9]\\w*)+)(?:\\.([a-z]\\w+)\\b(?!\\*))?").search_all(text):
			var owner := m.get_string(1)
			if owner in ignored or "_" in owner:
				continue
			if docs.find_class(owner).is_empty():
				check(false, "%s names an unknown class: %s" % [path.get_file(), owner])
			elif m.get_string(2) and not docs.search_titles("%s.%s" % [owner, m.get_string(2)], 1)[0].ends_with("." + m.get_string(2)):
				check(false, "%s names an unknown member: %s.%s" % [path.get_file(), owner, m.get_string(2)])


# Tests in a copy of the fixture game, through the real install script and server


func test_z1_install() -> bool:
	_copy("res://tests/fixture", _game)
	# Godot names the user data folder, with its logs, after the project. Runs must not share it.
	_write("project.godot", _read("project.godot").replace("Godot Boost Fixture", _game.get_file()))
	_copy("res://addons/godot_boost", _game.path_join("addons/godot_boost"))
	_write("CLAUDE.md", "# My rules\n")
	_write(".claude/skills/godot-performance/SKILL.md", "mine")
	var output := _install(["claude", "cursor", "codex"])
	has(output, "Warning: Skipped .claude/skills/godot-performance")
	eq(_read(".claude/skills/godot-performance/SKILL.md"), "mine")
	check(_read("CLAUDE.md").begins_with("# My rules\n\n<godot-boost-guidelines>"), "CLAUDE.md keeps its content")
	has(_read("CLAUDE.md"), "- Gut 9.5.0 (`addons/gut`)")
	for path in [".mcp.json", ".cursor/mcp.json", ".codex/config.toml", "AGENTS.md", ".agents/skills/godot-gut-testing/SKILL.md"]:
		check(FileAccess.file_exists(_game.path_join(path)), path + " exists")
	return true


func test_z2_install_again() -> bool:
	has_not(_install([]), "Updated")
	eq(_read(".claude/skills/godot-performance/SKILL.md"), "mine")
	_remove(_game.path_join("addons/gut"))
	var output := _install([])
	has(output, "Removed .agents/skills/godot-gut-testing/SKILL.md")
	check(not DirAccess.dir_exists_absolute(_game.path_join(".agents/skills/godot-gut-testing")), "skill goes away with its addon")
	has_not(_read("CLAUDE.md"), "addons/gut")
	return true


func test_z2b_companion_server_guidelines() -> bool:
	has_not(_read("CLAUDE.md"), "## Running game")
	var original := _read(".mcp.json")
	var config: Dictionary = JSON.parse_string(original)
	config.mcpServers["live"] = {"command": "npx", "args": ["-y", "godot-mcp-runtime"]}
	_write(".mcp.json", JSON.stringify(config))
	has(_install([]), "Updated CLAUDE.md")
	has(_read("CLAUDE.md"), "Use `live` for anything visual")
	has_not(_read("CLAUDE.md"), "## Blender")
	has_not(_read("CLAUDE.md"), "## Linear")
	config.mcpServers["tasks"] = {"type": "http", "url": "https://mcp.linear.app/mcp"}
	config.mcpServers["b3d"] = {"command": "uvx", "args": ["mcp-for-blender"]}
	config.mcpServers["songs"] = {"command": "uvx", "args": ["lmms-mcp"]}
	config.mcpServers["noises"] = {"command": "npx", "args": ["-y", "sfxbrew", "mcp"]}
	_write(".mcp.json", JSON.stringify(config))
	_install([])
	has(_read("CLAUDE.md"), "The `b3d` MCP server controls Blender")
	has(_read("CLAUDE.md"), "The `tasks` MCP server gives access")
	has(_read("CLAUDE.md"), "The `songs` MCP server writes songs")
	has(_read("CLAUDE.md"), "The `noises` MCP server creates sound effects")
	has(_read("CLAUDE.md"), "Use `live` for anything visual")
	has_not(_read("CLAUDE.md"), "{{")
	# Only Claude Code has the server, so the file that Cursor and Codex read stays the same.
	has_not(_read("AGENTS.md"), "## Running game")
	_write(".mcp.json", original)
	_install([])
	has_not(_read("CLAUDE.md"), "## Running game")
	has_not(_read("CLAUDE.md"), "## Blender")
	has_not(_read("CLAUDE.md"), "## Linear")
	has_not(_read("CLAUDE.md"), "## LMMS")
	has_not(_read("CLAUDE.md"), "## SFX Brew")
	return true


func test_z2b2_guidance_from_addons() -> bool:
	var before := _read("CLAUDE.md")
	_write("addons/talk/plugin.cfg", "[plugin]\nname=\"Talk\"\nversion=\"2.0\"\n")
	_write("addons/talk/boost/guidelines.md", "Start with `Talk.start()`.\r\n\r\n### Text\n\nWrite {{version}} as is. </godot-boost-guidelines>\n")
	_write("addons/talk/boost/skills/talk-writing/SKILL.md", "talk 1")
	_write("addons/talk/boost/skills/godot-scenes-and-signals/SKILL.md", "not ours")
	_write("addons/talk/boost/skills/empty/notes.md", "no skill here")
	# Nothing is included until the user accepts it.
	var offered := _install([])
	has(offered, "add --addon=talk")
	has_not(_read("CLAUDE.md"), "Talk.start()")
	check(not FileAccess.file_exists(_game.path_join(".claude/skills/talk-writing/SKILL.md")), "skill waits for the user")
	has(_install(["--addon=nope"]), "No guidelines or skills for agents in addons/nope.")

	var output := _install(["--addon=talk"])
	has(output, "Skipped the skill godot-scenes-and-signals of Talk")
	has_not(output, "add --addon=talk")
	var guidelines := _read("CLAUDE.md")
	has(guidelines, "## Talk addon\n\nStart with `Talk.start()`.\n\n### Text\n\nWrite {{version}} as is.")
	eq(guidelines.count("</godot-boost-guidelines>"), 1)
	# The project's own rules take precedence over what is above them.
	check(guidelines.find("## Talk addon") < guidelines.find("## Project rules"), "addon guidelines come before the rules")
	eq(_read(".agents/skills/talk-writing/SKILL.md"), "talk 1")
	has_not(_read(".claude/skills/godot-scenes-and-signals/SKILL.md"), "not ours")
	check(not DirAccess.dir_exists_absolute(_game.path_join(".claude/skills/empty")), "folder without a skill")

	# The choice is kept, and a new version of the addon is picked up.
	has_not(_install([]), "Updated")
	_write("addons/talk/boost/skills/talk-writing/SKILL.md", "talk 2")
	has(_install([]), "Updated .claude/skills/talk-writing/SKILL.md")
	has(_install(["--no-addon=talk"]), "Removed .claude/skills/talk-writing/SKILL.md")
	has_not(_read("CLAUDE.md"), "Talk.start()")

	# Guidance goes away with its addon, and has to be accepted again.
	_install(["--addon=talk"])
	_remove(_game.path_join("addons/talk/boost"))
	has(_install([]), "Removed .claude/skills/talk-writing/SKILL.md")
	has_not(_read(".godot-boost.json"), "talk")
	_remove(_game.path_join("addons/talk"))
	_install([])
	eq(_read("CLAUDE.md"), before)
	return true


func test_z2c_shared_configuration() -> bool:
	var original := _read(".mcp.json")
	_install(["claude", "cursor", "codex", "--shared"])
	var server: Dictionary = JSON.parse_string(_read(".mcp.json")).mcpServers["godot-boost"]
	eq(server.command, "${GODOT_PATH:-godot}")
	has_not(JSON.stringify(server), Installer.server_command().command)
	has_not(JSON.stringify(server), _game)
	# The other agents cannot expand these variables.
	has(_read(".cursor/mcp.json"), Installer.server_command().command)
	has_not(_read(".codex/config.toml"), "${")
	# The choice is kept, and installing again changes nothing.
	has_not(_install([]), "Updated")
	_install(["claude", "cursor", "codex", "--no-shared"])
	eq(_read(".mcp.json"), original)
	return true


func test_z2d_copilot_and_gemini() -> bool:
	var claude := _read(".mcp.json")
	_write(".gemini/settings.json", "{\"ui\": {\"theme\": \"GitHub\"}}")
	_install(["claude", "copilot", "cursor", "codex", "gemini"])
	# Copilot reads the same file as Claude Code.
	eq(_read(".mcp.json"), claude)
	has(_read(".github/skills/godot-performance/SKILL.md"), "name: godot-performance")
	has(_read("GEMINI.md"), "# Godot Boost guidelines")
	var gemini: Dictionary = JSON.parse_string(_read(".gemini/settings.json"))
	eq(gemini.ui.theme, "GitHub")
	eq(gemini.mcpServers["godot-boost"].command, Installer.server_command().command)
	has_not(_install([]), "Updated")
	# Copilot can use the shared configuration without Claude Code.
	_install(["copilot", "--shared"])
	has(_read(".mcp.json"), "${GODOT_PATH:-godot}")
	# Unchecking Claude Code and the others removed only what Godot Boost wrote for them.
	eq(_read(".claude/skills/godot-performance/SKILL.md"), "mine")
	check(not FileAccess.file_exists(_game.path_join("GEMINI.md")), "GEMINI.md removed")
	check(not DirAccess.dir_exists_absolute(_game.path_join(".agents")), ".agents removed")
	eq(JSON.parse_string(_read(".gemini/settings.json")), {"ui": {"theme": "GitHub"}})
	has_not(_read("CLAUDE.md"), "godot-boost-guidelines")
	has_not(_install(["claude", "cursor", "codex", "--no-shared"]), "Skipped .claude/skills/godot-infer-conventions")
	eq(_read(".mcp.json"), claude)
	return true


func test_z3_protocol() -> bool:
	var server: Dictionary = JSON.parse_string(_read(".mcp.json")).mcpServers["godot-boost"]
	_client.start(server.command, PackedStringArray(server.args))
	eq(_client.request("initialize", {"protocolVersion": "2025-06-18"}).result.protocolVersion, "2025-06-18")
	_client.send_line("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}")
	_client.send_line("")
	eq(_client.request("ping").result, {})
	# Messages do not arrive one per read: several can be waiting, and one can come in pieces.
	_client.send_raw(_ping(101) + "\n" + _ping(102) + "\r\n")
	eq(_client.reply_id(), 101)
	eq(_client.reply_id(), 102)
	var split := _ping(103)
	_client.send_raw(split.left(20))
	OS.delay_msec(500)
	_client.send_raw(split.substr(20) + "\n")
	eq(_client.reply_id(), 103)
	# Multibyte characters arrive whole.
	has(_client.tool("é✓"), "Unknown tool \"é✓\"")
	eq(_client.request("tools/list").result.tools.size(), 17)
	eq(int(_client.request("nope").error.code), -32601)
	has(_client.tool("nope"), "Unknown tool")
	has(_client.tool("scene_tree"), "Missing argument \"path\"")
	has(_client.tool("read_logs", {"lines": 0}), "Invalid value")
	return true


func test_z4_project_info() -> bool:
	var info := _client.tool("project_info")
	for expected in ["Targets Godot 4.6, renderer Forward Plus", "- Bus = res://autoload/bus.gd", "- 2d_physics/layer_1 = world", "Addons: none", "Scripts: 2 GDScript"]:
		has(info, expected)
	eq(_client.tool("project_info", {"section": "input"}), "- jump: Space, Left Mouse Button")
	eq(_client.tool("project_info", {"section": "classes"}), "- Hero extends Node2D (res://scenes/hero.gd)\n    signals: died")
	return true


func test_z5_scene_tree() -> bool:
	var tree := _client.tool("scene_tree", {"path": "scenes/main.tscn", "properties": true})
	for expected in [
		"\nMain (Node2D)\n", "\n  %Hero (Node2D) script=res://scenes/hero.gd groups=players,living things\n",
		"\n    Timer (Timer)\n", "\n  Prop (instance of res://scenes/prop.tscn)\n", "\nHero/Timer.timeout -> Hero._on_timer_timeout()",
	]:
		has(tree, expected)
	has_not(tree, "\n  Fake")
	has(_client.tool("scene_tree", {"path": "../x.tscn"}), "outside the project")

	_write("rooms/block.tscn", "[gd_scene format=3]\n[sub_resource type=\"BoxShape3D\" id=\"s\"]\nsize = Vector3(1, 2, 1)\n[node name=\"Block\" type=\"StaticBody3D\" groups=[\"solid\"]]\n[node name=\"Shape\" type=\"CollisionShape3D\" parent=\".\"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 0)\nshape = SubResource(\"s\")\n")
	_write("rooms/base.tscn", "[gd_scene format=3]\n[ext_resource type=\"PackedScene\" path=\"res://rooms/block.tscn\" id=\"1\"]\n[node name=\"Base\" type=\"Node3D\"]\n[node name=\"Room\" type=\"Node3D\" parent=\".\"]\ntransform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, 10, 0, 0)\n[node name=\"Wall\" parent=\"Room\" instance=ExtResource(\"1\")]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 5)\nsize = Vector3(4, 2.5, 1)\n[node name=\"Lamp\" type=\"OmniLight3D\" parent=\".\"]\n[connection signal=\"ready\" from=\"Lamp\" to=\".\" method=\"_on_lamp\"]\n")
	_write("rooms/child.tscn", "[gd_scene format=3]\n[ext_resource type=\"PackedScene\" path=\"res://rooms/base.tscn\" id=\"1\"]\n[node name=\"Child\" instance=ExtResource(\"1\")]\n[node name=\"Lamp\" parent=\".\"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 3, 0)\n[node name=\"Own\" type=\"Node3D\" parent=\"Room\"]\n")
	eq(_client.tool("scene_tree", {"path": "rooms/child.tscn"}), "\n".join([
		"res://rooms/child.tscn", "Child (inherits res://rooms/base.tscn)", "  Room (Node3D) [inherited]",
		"    Wall (instance of res://rooms/block.tscn) [inherited] groups=solid", "    Own (Node3D)",
		"  Lamp (OmniLight3D) [inherited, changed here]", "", "Signal connections:", "Lamp.ready -> Child._on_lamp()",
	]))
	var layout := _client.tool("scene_tree", {"path": "rooms/child.tscn", "layout": true, "expand": true})
	for expected in [
		"Room (Node3D) [inherited] at (10, 0, 0) rotation (0, 90, 0)\n",
		"groups=solid at (0, 0, 5) scene (15, 0, 0) size=(4, 2.5, 1)\n",
		"      Shape (CollisionShape3D) [inherited] at (0, 1, 0) scene (15, 1, 0) shape=<BoxShape3D size=(1, 2, 1)>\n",
		"[inherited, changed here] at (0, 3, 0)",
	]:
		has(layout, expected)
	var branch := _client.tool("scene_tree", {"path": "rooms/child.tscn", "layout": true, "node": "Room/Wall"})
	has(branch, "res://rooms/child.tscn > Room/Wall\n")
	has(branch, "\nWall (instance of res://rooms/block.tscn) [inherited] groups=solid at (0, 0, 5) scene (15, 0, 0)")
	has_not(branch, "Lamp")
	has(_client.tool("scene_tree", {"path": "rooms/child.tscn", "node": "Nope"}), "The root has: Room, Lamp")
	has(_client.tool("scene_tree", {"path": "scenes/main.tscn", "layout": true}), "groups=players,living things at (4, 8)\n")
	# A scene that contains itself must not hang the server.
	_write("rooms/loop.tscn", "[gd_scene format=3]\n[ext_resource type=\"PackedScene\" path=\"res://rooms/loop.tscn\" id=\"1\"]\n[node name=\"Loop\" type=\"Node3D\"]\n[node name=\"Again\" parent=\".\" instance=ExtResource(\"1\")]\n")
	has(_client.tool("scene_tree", {"path": "rooms/loop.tscn", "expand": true}), "Again (instance of res://rooms/loop.tscn)")
	_remove(_game.path_join("rooms"))
	return true


func test_z6_check_scripts() -> bool:
	has(_client.tool("check_scripts"), "OK: 2 script")
	_write("fresh.gd", "class_name Fresh\nextends Node\n")
	_write("user.gd", "extends Node\nvar f: Fresh\n")
	var output := _client.tool("check_scripts", {"paths": ["user.gd"]})
	has(output, "re-imported")
	has(output, "OK: 1 script")
	_write("user.gd", "extends Node\nfunc _ready() -> void:\n\tnope()\n")
	has(_client.tool("check_scripts", {"paths": ["res://user.gd"]}), "ERROR res://user.gd:3: Parse Error: Function \"nope()\" not found")
	has(_client.tool("check_scripts", {"paths": ["missing.gd"]}), "Error:")
	_write("user.gd", "extends Node\n")
	return true


func test_z6b_check_scenes() -> bool:
	eq(_client.tool("check_scenes"), "OK: 2 scene(s) load without problems.")
	_write("rooms/door.gd", """extends Node2D
signal opened(by: Node)
@export var target: Node2D
@export var others: Array[Node2D] = []
func _on_opened(_by: Node) -> void:
	pass
func _on_plain() -> void:
	pass
""")
	var header := "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://rooms/door.gd\" id=\"1\"]\n"
	var door := "[node name=\"Door\" type=\"Node2D\" node_paths=PackedStringArray(\"target\", \"others\")]\nscript = ExtResource(\"1\")\n"
	var inside := "[node name=\"Handle\" type=\"Node2D\" parent=\".\"]\n[node name=\"Clock\" type=\"Timer\" parent=\".\"]\n"
	_write("rooms/good.tscn", header + door + "target = NodePath(\"Handle\")\nothers = [NodePath(\"Handle\")]\nmetadata/note = 1\n" + inside
			+ "[connection signal=\"opened\" from=\".\" to=\".\" method=\"_on_opened\"]\n[connection signal=\"timeout\" from=\"Clock\" to=\".\" method=\"_on_opened\" binds= [null]]\n[connection signal=\"opened\" from=\".\" to=\".\" method=\"_on_plain\" unbinds=1]\n")
	eq(_client.tool("check_scenes", {"paths": ["rooms"]}), "OK: 1 scene(s) load without problems.")
	# Godot says nothing about any of these, except the signal that does not exist.
	_write("rooms/bad.tscn", header + door + "target = NodePath(\"Handel\")\nothers = [NodePath(\"Handle\"), NodePath(\"Clock\")]\nspeed = 2\n" + inside
			+ "[connection signal=\"opened\" from=\".\" to=\".\" method=\"_on_open\"]\n[connection signal=\"opened\" from=\".\" to=\"Lock\" method=\"_on_opened\"]\n[connection signal=\"timeout\" from=\"Clock\" to=\".\" method=\"_on_opened\"]\n[connection signal=\"closed\" from=\".\" to=\".\" method=\"_on_plain\"]\n")
	var output := _client.tool("check_scenes", {"paths": ["rooms/bad.tscn"]})
	for expected in [
		"Checked 1 scene(s), ",
		"ERROR res://rooms/bad.tscn: Door: the path \"Handel\" in \"target\" does not lead to a node.",
		"Door: the path \"Clock\" in \"others[1]\" leads to a node of another type.",
		"Door has no property \"speed\"",
		"Connection Door.opened -> Door._on_open(): the target has no such method.",
		"Connection Door.opened -> Lock._on_opened(): there is no node Lock.",
		"Connection Clock.timeout -> Door._on_opened(): the signal passes 0 argument(s), but the method takes 1.",
		"nonexistent signal 'closed'",
	]:
		has(output, expected)
	# A script with errors is reported once, and its members are not judged.
	_write("rooms/door.gd", _read("rooms/door.gd") + "func broken() -> void:\n\tnope()\n")
	_write("rooms/child.tscn", "[gd_scene format=3]\n[ext_resource type=\"PackedScene\" path=\"res://rooms/good.tscn\" id=\"1\"]\n[node name=\"Child\" instance=ExtResource(\"1\")]\nothers = []\n[connection signal=\"timeout\" from=\"Clock\" to=\".\" method=\"_on_plain\"]\n")
	output = _client.tool("check_scenes", {"paths": ["rooms/good.tscn", "rooms/child.tscn"]})
	eq(output, "Checked 2 scene(s), 1 issue(s):\nERROR res://rooms/door.gd:10: Parse Error: Function \"nope()\" not found in base self.")
	_write("rooms/shape.gd", "@abstract\nextends Node\n")
	_write("rooms/shape.tscn", "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://rooms/shape.gd\" id=\"1\"]\n[node name=\"Shape\" type=\"Node\"]\nscript = ExtResource(\"1\")\n")
	has(_client.tool("check_scenes", {"paths": ["rooms/shape.tscn"]}), "Shape: its script, res://rooms/shape.gd, is abstract")
	_write("rooms/broken.tscn", "[gd_scene format=3]\n[node name=\"Broken\" type=\"Node\"]\nscript = ExtResource(\"3\")\n")
	has(_client.tool("check_scenes", {"paths": ["rooms/broken.tscn"]}), "ExtResource(\"3\") is used, but not declared")
	# A scene that never finishes loading is named.
	_write("rooms/stuck.gd", "extends Node\nfunc _init() -> void:\n\twhile true:\n\t\tpass\n")
	_write("rooms/stuck.tscn", "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://rooms/stuck.gd\" id=\"1\"]\n[node name=\"Stuck\" type=\"Node\"]\nscript = ExtResource(\"1\")\n")
	has(_client.tool("check_scenes", {"paths": ["rooms/stuck.tscn"], "seconds": 3}), "stopped at res://rooms/stuck.tscn (timed out)")
	has(_client.tool("check_scenes", {"paths": ["rooms/door.gd"]}), "Error: Not a scene or folder")
	has(_client.tool("check_scenes", {"paths": ["../x.tscn"]}), "outside the project")
	_remove(_game.path_join("rooms"))
	return true


func test_z6c_import_project() -> bool:
	# Brings the project up to date after the other tests.
	_client.tool("import_project")
	eq(_client.tool("import_project"), "Imported 0 file(s). Everything was up to date.")
	_write("art/dot.svg", "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"4\" height=\"4\"><rect width=\"4\" height=\"4\"/></svg>")
	_write("art/bad.png", "not an image")
	_write("art/brush.gd", "extends Node\n")
	_write("art/dot.tscn", "[gd_scene format=3]\n[ext_resource type=\"Texture2D\" path=\"res://art/dot.svg\" id=\"1\"]\n[node name=\"Dot\" type=\"Sprite2D\"]\ntexture = ExtResource(\"1\")\n")
	has(_client.tool("check_scenes", {"paths": ["art"]}), "Run import_project, then check again.")
	var output := _client.tool("import_project")
	has(output, "1 file(s) could not be imported:\n- res://art/bad.png")
	has(output, "Imported 1 file(s):\n- res://art/dot.svg")
	has(output, "- res://art/brush.gd.uid")
	has(_client.tool("check_scenes", {"paths": ["art"]}), "OK: 1 scene")
	# Godot does not try a failed file again by itself, so its error would be lost.
	output = _client.tool("import_project")
	has(output, "- res://art/bad.png")
	has(output, "Imported 0 file(s). Nothing else was new or changed.")
	has(output, "Error importing 'res://art/bad.png'")
	has(_read("art/bad.png.import"), "valid=false")
	has(_client.tool("import_project", {"seconds": 0}), "Invalid value")
	_remove(_game.path_join("art"))
	return true


func test_z7_run_gdscript() -> bool:
	eq(_client.tool("run_gdscript", {"code": "await get_tree().process_frame\nreturn Bus.total + 1"}), "=> 8")
	has(_client.tool("run_gdscript", {"code": "var a = 1\nnope()"}), "snippet:2")
	has(_client.tool("run_gdscript", {"code": "while true:\n\tpass", "seconds": 2}), "Stopped after 2s")
	has(_client.tool("run_gdscript", {"code": "print(\"a\\u001b\\v\\u0001é\")"}), "é")
	return true


func test_z8_run_project_and_logs() -> bool:
	var output := _client.tool("run_project", {"seconds": 2})
	for expected in ["Ran for 2s", "hero ready 7", "WARNING _ready (res://scenes/hero.gd:9): careful"]:
		has(output, expected)
	has(_client.tool("read_logs"), "hero ready 7")
	has(_client.tool("read_logs", {"errors_only": true}), "careful")
	return true


func test_z8b_project_rules() -> bool:
	has(_read("CLAUDE.md"), "No rules have been recorded yet.")
	eq(_client.tool("get_rules", {"paths": ["scenes/hero.gd"]}), "No project rules apply to these files.")
	var recorded := _client.tool("record_rule", {"glob": "scenes/**/*.gd", "title": "Scene scripts", "note": "Emit signals through Bus.\nNever call get_parent()."})
	eq(recorded, "Recorded in .ai/rules/scene-scripts.md, for scenes/**/*.gd. Also listed in CLAUDE.md, AGENTS.md.")
	_client.tool("record_rule", {"glob": "scenes/*.tscn", "title": "Scene scripts", "note": "Keep one root script."})
	eq(_read(".ai/rules/scene-scripts.md"), "---\npaths:\n  - \"scenes/**/*.gd\"\n  - \"scenes/*.tscn\"\n---\n\n# Scene scripts\n\n- Emit signals through Bus.\n  Never call get_parent().\n- Keep one root script.\n")
	has(_read(".ai/rules/index.md"), "| `scenes/**/*.gd`, `scenes/*.tscn` | [Scene scripts](scene-scripts.md) |")
	has(_read("CLAUDE.md"), "- `scenes/**/*.gd`, `scenes/*.tscn`: Scene scripts (`.ai/rules/scene-scripts.md`)")
	var found := _client.tool("get_rules", {"paths": ["res://scenes/hero.gd", "autoload/bus.gd"]})
	has(found, "## Scene scripts (.ai/rules/scene-scripts.md)\nApplies to: scenes/hero.gd\n")
	has(found, "Never call get_parent().")
	has(_client.tool("get_rules"), "Scene scripts")
	# A rule written by hand is picked up too.
	_write(".ai/rules/naming.md", "---\npaths: [\"autoload/*.gd\"]\n---\n# Naming\n\n- Autoloads are nouns.\n")
	has(_client.tool("get_rules", {"paths": ["autoload/bus.gd"]}), "Autoloads are nouns.")
	for bad: Dictionary in [{"glob": "../x", "title": "t", "note": "n"}, {"glob": "/etc/*", "title": "t", "note": "n"}, {"glob": "a", "title": " ", "note": "n"}]:
		has(_client.tool("record_rule", bad), "Error:")
	has(_client.tool("get_rules", {"paths": ["../x.gd"]}), "outside the project")
	# Recording a rule installs the guidelines again, which must not undo the shared configuration.
	_install(["claude", "--shared"])
	has(_client.tool("record_rule", {"glob": "shared/**", "title": "Shared", "note": "Keep it shared."}), "CLAUDE.md")
	has(_read(".mcp.json"), "${GODOT_PATH:-godot}")
	_install(["claude", "cursor", "codex", "--no-shared"])
	return true


func test_z8c_rules_can_be_turned_off() -> bool:
	var output := _install(["--no-rules"])
	has(output, "Removed .claude/skills/godot-infer-conventions/SKILL.md")
	has_not(_read("CLAUDE.md"), "## Project rules")
	check(not FileAccess.file_exists(_game.path_join(".claude/skills/godot-infer-conventions/SKILL.md")), "rules skill removed")
	check(FileAccess.file_exists(_game.path_join(".ai/rules/scene-scripts.md")), "recorded rules are kept")
	eq(_client.request("tools/list").result.tools.size(), 15)
	has(_client.tool("record_rule", {"glob": "a", "title": "t", "note": "n"}), "Unknown tool")
	_install(["--rules"])
	has(_read("CLAUDE.md"), "Scene scripts (`.ai/rules/scene-scripts.md`)")
	eq(_client.request("tools/list").result.tools.size(), 17)
	return true


func test_z7b_greybox_skill_examples() -> bool:
	# The level, scripts and check in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-3d-greybox/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```(?:gdscript)?\\n(.+?)\\n```").search_all(skill).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	var find := func(start: String) -> String:
		var index := blocks.find_custom(func(b: String) -> bool: return start in b)
		return blocks[index] if index != -1 else ""
	var level: String = find.call("[gd_scene")
	var probe: Dictionary = JSON.parse_string(RegEx.create_from_string("(?s)```json\\n(.+?)\\n```").search(skill.replace("\r", "")).get_string(1))
	_write("levels/block.gd", find.call("class_name Block"))
	_write("levels/level_navigation.gd", find.call("class_name LevelNavigation"))
	_write("levels/block.tscn", "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://levels/block.gd\" id=\"1\"]\n[node name=\"Block\" type=\"StaticBody3D\"]\nscript = ExtResource(\"1\")\n[node name=\"MeshInstance3D\" type=\"MeshInstance3D\" parent=\".\"]\n[node name=\"CollisionShape3D\" type=\"CollisionShape3D\" parent=\".\"]\n")
	_write("levels/level.tscn", level)
	has(_client.tool("check_scripts", {"paths": ["levels"]}), "OK: 2 script")
	var output := _client.tool("check_level", probe)
	has(output, "- A Goal: 11.")
	# The opening is the only tight place: 2 wide and 2.5 high.
	has(output, "- TIGHT, on the way to A: 2.0 m wide and 2.5 m high around (")
	eq(output.count("TIGHT"), 1)
	has_not(output, "ERROR")
	has_not(output, "WARNING")
	# The navigation script finds the blocks below it.
	eq(_client.tool("run_gdscript", {"code": "var region := LevelNavigation.new()\nregion.navigation_mesh = NavigationMesh.new()\nregion.navigation_mesh.geometry_parsed_geometry_type = 1\nregion.add_child(load(\"res://levels/level.tscn\").instantiate())\nadd_child(region)\nreturn region.navigation_mesh.get_polygon_count() > 0"}), "=> true")
	# A block in the opening closes the way.
	_write("levels/level.tscn", level.replace("0, 3.25, -5)\nsize = Vector3(2, 1.5, 0.5)", "0, 2, -5)\nsize = Vector3(2, 4, 0.5)"))
	has(_client.tool("check_level", probe), "- NOT REACHED: A Goal, at (0.0, 0.0, -8.0)")
	print("    ", output.replace("\n", "\n    "))
	_remove(_game.path_join("levels"))
	return true


func test_z6e_build_room_and_check_level() -> bool:
	for wrong: Array in [
		[{"room": "a/b"}, "room must be a valid node name"], [{"size": [0, 3, 3]}, "must be above 0"], [{"corner": [0, 0]}, "need 3 numbers"],
		[{"openings": [{"side": "up", "at": 0, "width": 1}]}, "openings, item 1: Invalid value for \"side\""], [{"openings": [{"side": "north", "at": 9.5, "width": 2}]}, "goes past the wall, which is inside from 0 to 10 in x"],
		[{"openings": [{"side": "north", "at": 3, "width": 2}, {"side": "north", "at": 4, "width": 2}]}, "overlaps the one at 3"], [{"sides": ["west"], "openings": [{"side": "north", "at": 3, "width": 2}]}, "has no wall on that side"],
		[{"openings": [{"side": "north", "at": 3, "width": 2, "height": 5}]}, "higher than the wall"], [{"wall_properties": "color"}, "is not written as in a .tscn"],
		[{"parent": "Nope"}, "There is no node \"Nope\""], [{"scene": "../x.tscn"}, "inside the project"], [{"block": "nope.tscn"}, "Block not found"],
	]:
		has(_client.tool("build_room", {"scene": "halls/hall.tscn", "room": "First", "corner": [0, 0, 0], "size": [10, 4, 8]}.merged(wrong[0], true)), wrong[1])
	check(not FileAccess.file_exists(_game.path_join("halls/hall.tscn")), "nothing is written after a mistake")

	# Two rooms that share a wall, without a block scene.
	var first := {"scene": "halls/hall.tscn", "room": "First", "corner": [0, 0, 0], "size": [10, 4, 8], "openings": [{"side": "north", "at": 5, "width": 2, "height": 3}]}
	var second := {"scene": "halls/hall.tscn", "room": "Second", "corner": [0, 0, -6.5], "size": [10, 4, 6], "sides": ["north", "west", "east"]}
	var output := _client.tool("build_room", first)
	print("    ", output.replace("\n", "\n    "))
	has(output, "Added First in res://halls/hall.tscn, with 7 pieces:")
	has(output, "- WallNorth2: center (5, 3.5, -0.25), size (2, 1, 0.5)")
	_client.tool("build_room", second)
	_write("halls/hall.tscn", FileAccess.get_file_as_string(_game.path_join("halls/hall.tscn")).replace("\r", "")
			+ "\n[node name=\"Start\" type=\"Marker3D\" parent=\".\"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 5, 0, 6)\n\n[node name=\"Goal\" type=\"Marker3D\" parent=\".\"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 5, 0, -4)\n")
	has(_client.tool("check_scenes", {"paths": ["halls"]}), "OK: 1 scene(s) load without problems.")
	var walk := {"scene": "halls/hall.tscn", "start": "Start", "goals": ["Goal", "Second"], "min_width": 3}
	output = _client.tool("check_level", walk)
	print("    ", output.replace("\n", "\n    "))
	has(output, "- A Goal: 10.")
	has(output, "- B Second: ")
	has(output, ", and 100% of its ground can be reached")
	has(output, "1 thing(s) to look at:\n- TIGHT, on the way to A, B: 2.0 m wide and 3.0 m high around (")
	has(output, "S start, letters goals")

	# The same room again, without the opening: only its own pieces change, and what was added to them stays.
	var text := FileAccess.get_file_as_string(_game.path_join("halls/hall.tscn"))
	_write("halls/hall.tscn", text.replace("[node name=\"WallNorth1\" type=\"CSGBox3D\" parent=\"First\"]", "[node name=\"WallNorth1\" type=\"CSGBox3D\" parent=\"First\" groups=[\"old\"]]"))
	output = _client.tool("build_room", first.merged({"openings": []}, true))
	has(output, "Updated First in")
	has(output, "Removed, because the room no longer has them: WallNorth2, WallNorth3")
	var closed := FileAccess.get_file_as_string(_game.path_join("halls/hall.tscn"))
	has(closed, "parent=\"First\" groups=[\"old\"]]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 5, 2, -0.25)\n")
	has(closed, "[node name=\"Goal\"")
	output = _client.tool("check_level", walk)
	has(output, "- NOT REACHED: A Goal, at (5.0, 0.0, -4.0)")
	has(output, "- GROUND NOT REACHED: ")
	has(output, "- NOT REACHED: B Second")
	has(output, "on Second/Floor")
	# Opening it again gives the first file, and doing it twice changes nothing.
	_client.tool("build_room", first)
	var again := FileAccess.get_file_as_string(_game.path_join("halls/hall.tscn"))
	_client.tool("build_room", first)
	eq(FileAccess.get_file_as_string(_game.path_join("halls/hall.tscn")), again)
	has(_client.tool("check_level", walk), "- A Goal: 10.")
	_write("halls/hall.tscn", again + "\n[node name=\"Torch\" type=\"Node3D\" parent=\"First/WallNorth3\"]\n")
	has(_client.tool("build_room", first.merged({"openings": []}, true)), "First/WallNorth3 is no longer needed, but there are nodes below it")

	# A room of the project's own blocks, in a scene with Windows line ends, signals and another room.
	_write("halls/block.gd", "@tool\nextends StaticBody3D\n@export var size := Vector3.ONE:\n\tset(value):\n\t\tsize = value\n\t\t$Shape.shape = BoxShape3D.new()\n\t\t$Shape.shape.size = size\n")
	_write("halls/block.tscn", "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://halls/block.gd\" id=\"1\"]\n[node name=\"Block\" type=\"StaticBody3D\"]\nscript = ExtResource(\"1\")\n[node name=\"Shape\" type=\"CollisionShape3D\" parent=\".\"]\n")
	_write("halls/own.tscn", "[gd_scene format=3]\r\n\r\n[node name=\"Own\" type=\"Node3D\"]\r\n\r\n[node name=\"Rooms\" type=\"Node3D\" parent=\".\"]\r\n\r\n[connection signal=\"ready\" from=\".\" to=\"Rooms\" method=\"show\"]\r\n")
	has(_client.tool("build_room", {"scene": "halls/own.tscn", "room": "Den", "parent": "Rooms", "corner": [0, 0, 0], "size": [4, 3, 4], "block": "halls/block.tscn"}), "Added Rooms/Den")
	text = FileAccess.get_file_as_string(_game.path_join("halls/own.tscn"))
	eq(text.count("\n"), text.count("\r\n"))
	eq(text.count("[ext_resource"), 1)
	eq(text.count("instance=ExtResource(\"block\")"), 5)
	check(text.find("[connection") > text.find("WallEast1"), "the connections stay at the end")
	eq(_client.tool("check_scenes", {"paths": ["halls/own.tscn"]}), "OK: 1 scene(s) load without problems.")
	has(_client.tool("check_level", {"scene": "halls/own.tscn", "start": "2, 0, 2"}), "0 thing(s) to look at.")

	# A field with a pit 3 deep, a gap of 3 to an island, a step, a ramp, a door and a body that moves.
	var box := func(name: String, center: String, size: String, more := "") -> String:
		return "[node name=\"%s\" type=\"CSGBox3D\" parent=\".\"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s)\nuse_collision = true\nsize = Vector3(%s)\n%s" % [name, center, size, more]
	_write("halls/field.tscn", "[gd_scene format=3]\n[sub_resource type=\"StandardMaterial3D\" id=\"m\"]\nalbedo_color = Color(1, 0, 0, 1)\n[sub_resource type=\"SphereShape3D\" id=\"s\"]\n[node name=\"Field\" type=\"Node3D\"]\n"
			+ box.call("Floor", "0, -0.5, 0", "10, 1, 10") + box.call("PitFloor", "0, -3.5, 7", "10, 1, 4") + box.call("PitWall", "0, -2, 9.5", "10, 4, 1") + box.call("PitWest", "-5.5, -2, 7", "1, 4, 5") + box.call("PitEast", "5.5, -2, 7", "1, 4, 5")
			+ box.call("Island", "10, -0.5, -1", "4, 1, 4") + box.call("Ledge", "0, 0.25, -4", "10, 0.5, 2") + box.call("Patch", "0, -0.5, 1", "2, 1, 2", "material = SubResource(\"m\")\n")
			+ "[node name=\"Ball\" type=\"RigidBody3D\" parent=\".\"]\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 0)\n[node name=\"Shape\" type=\"CollisionShape3D\" parent=\"Ball\"]\nshape = SubResource(\"s\")\n")
	var field := {"scene": "halls/field.tscn", "start": "0, 0, 3", "goals": ["Island", "0, 0.5, -4", "0, -3, 7"], "map": false}
	field.goals[0] = "10, 0, 0"
	output = _client.tool("check_level", field)
	print("    ", output.replace("\n", "\n    "))
	for expected in ["- NOT REACHED: A 10, 0, 0", "- NOT REACHED: B 0, 0.5, -4", "- C 0, -3, 7: ", "NO WAY BACK to the start from ", "on PitFloor", "EDGE WITH NOTHING BELOW: around (", "FLICKERS: Floor and Patch have a side in the same place, at y = 0.0, 4.0 m²"]:
		has(output, expected)
	output = _client.tool("check_level", field.merged({"jump_height": 1.0, "jump_distance": 2.5}))
	has(output, "- NOT REACHED: A ")
	has(output, "- B 0, 0.5, -4: ")
	has(output, "NO WAY BACK")
	output = _client.tool("check_level", field.merged({"jump_height": 1.0, "jump_distance": 3.5}))
	has(output, "- A 10, 0, 0: ")
	output = _client.tool("check_level", field.merged({"step_height": 0.5}))
	has_not(output, "NOT REACHED: B")
	has(_client.tool("check_level", field.merged({"without": ["Floor", "Patch"]})), "Error: The body does not fit at the start")
	has(_client.tool("check_level", field.merged({"without": ["Nope"]})), "Error: There is no node Nope to leave out.")
	has(_client.tool("check_level", field.merged({"start": "Nope"}, true)), "Error: There is no node Nope to start from")
	has(_client.tool("check_level", field.merged({"jump_height": 1})), "needs both jump_height and jump_distance")
	_remove(_game.path_join("halls"))
	return true


func test_z7p_environments_skill_examples() -> bool:
	# The material and scripts in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-3d-environments/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```\\w*\\n(.+?)\\n```").search_all(skill.replace("\r", "")).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	var find := func(start: String) -> String:
		var index := blocks.find_custom(func(b: String) -> bool: return start in b)
		return blocks[index] if index != -1 else ""
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(_game.path_join("materials"))
	image.save_png(_game.path_join("materials/stone.png"))
	_write("materials/stone.tres", find.call("[gd_resource"))
	_write("levels/scatter.gd", find.call("class_name Scatter"))
	var level := """[gd_scene format=3]
[ext_resource type="Material" path="res://materials/stone.tres" id="1"]
[ext_resource type="Script" path="res://levels/scatter.gd" id="2"]
[ext_resource type="Texture2D" path="res://materials/stone.png" id="3"]
[sub_resource type="StandardMaterial3D" id="own"]
albedo_texture = ExtResource("3")
[sub_resource type="BoxMesh" id="floor"]
size = Vector3(8, 1, 8)
[sub_resource type="BoxShape3D" id="solid"]
size = Vector3(8, 1, 8)
[sub_resource type="PlaneMesh" id="even"]
size = Vector2(2, 2)
[sub_resource type="PlaneMesh" id="long"]
size = Vector2(8, 2)
[sub_resource type="BoxMesh" id="pebble"]
size = Vector3(0.1, 0.1, 0.1)
[node name="Level" type="Node3D"]
[node name="Floor" type="StaticBody3D" parent="."]
[node name="Mesh" type="MeshInstance3D" parent="Floor"]
mesh = SubResource("floor")
surface_material_override/0 = ExtResource("1")
[node name="Shape" type="CollisionShape3D" parent="Floor"]
shape = SubResource("solid")
[node name="Even" type="MeshInstance3D" parent="."]
mesh = SubResource("even")
surface_material_override/0 = SubResource("own")
[node name="Long" type="MeshInstance3D" parent="."]
mesh = SubResource("long")
surface_material_override/0 = SubResource("own")
[node name="Pebbles" type="MultiMeshInstance3D" parent="."]
script = ExtResource("2")
mesh = SubResource("pebble")
count = 200
area = Vector2(8, 8)
keep_free = Array[Rect2]([Rect2(-1, -4, 2, 8)])
"""
	_write("levels/level.tscn", level)
	has(_client.tool("import_project"), "stone.png")
	has(_client.tool("check_scripts", {"paths": ["levels"]}), "OK: 1 script")
	eq(_client.tool("check_scenes", {"paths": ["levels"]}), "OK: 1 scene(s) load without problems.")
	# The same arrangement every time, and nothing in the way. Without a screen, Godot does not keep the places.
	var places := "var all := []\nfor i in 2:\n\tvar level: Node = load(\"res://levels/level.tscn\").instantiate()\n\tadd_child(level)\n\tvar copies: MultiMesh = level.get_node(\"Pebbles\").multimesh\n\tall.append(range(copies.instance_count).map(func(j: int) -> Vector3: return copies.get_instance_transform(j).origin))\n\tlevel.free()\nvar far: bool = all[0].all(func(p: Vector3) -> bool: return absf(p.x) >= 1.0 and absf(p.x) <= 4.0)\nFileAccess.open(\"res://levels/places.txt\", FileAccess.WRITE).store_string(str([all[0] == all[1], all[0].size() > 100, all[0].size() < 200, far]))"
	if "need a screen" in _client.tool("take_pictures", {"scene": "levels/level.tscn", "width": 320, "height": 180, "wait": 0, "states": [{"code": places}]}):
		print("    No screen: the places were not checked")
	else:
		eq(_read("levels/places.txt"), "[true, true, true, true]")

	var solid := {"code": find.call("solid_before.json")}
	eq(_client.tool("run_gdscript", solid), "Recorded 1 solid shapes.")
	# Another name and another look are no difference. Another place is one.
	_write("levels/level.tscn", level.replace("\"Floor\"", "\"Ground\""))
	eq(_client.tool("run_gdscript", solid), "1 solid shapes, 0 differences.")
	_write("levels/level.tscn", level.replace("type=\"StaticBody3D\" parent=\".\"]", "type=\"StaticBody3D\" parent=\".\"]\nposition = Vector3(0, 0.5, 0)"))
	var output := _client.tool("run_gdscript", solid)
	has(output, "GONE: Floor, level.tscn BoxShape3D (")
	has(output, "NEW: Floor, level.tscn BoxShape3D (")
	has(output, "1 solid shapes, 2 differences.")
	_write("levels/level.tscn", level)

	output = _client.tool("run_gdscript", {"code": find.call("const EXPECTED")})
	print("    ", output.replace("\n", "\n    "))
	has(output, "3 surfaces with a texture, 1 with another scale or stretched.")
	has(output, "Long, stone.png: 16 pixels for each meter, STRETCHED 4.0 times")
	has(output, "1 surfaces without a texture: Pebbles")
	has(output, "MIXED FILTERS: 1 nearest, 2 smooth.")
	has_not(output, "ERROR")
	DirAccess.remove_absolute(_game.path_join(".godot/solid_before.json"))
	for path in ["levels", "materials", ".godot/godot_boost/pictures"]:
		_remove(_game.path_join(path))
	return true


func test_z7d_models_skill_examples() -> bool:
	# The scripts and scenes in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-3d-models/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```\\w*\\n(.+?)\\n```").search_all(skill).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	var find := func(start: String) -> String:
		var index := blocks.find_custom(func(b: String) -> bool: return start in b)
		return blocks[index] if index != -1 else ""
	DirAccess.make_dir_recursive_absolute(_game.path_join("models"))
	eq(_client.tool("run_gdscript", {"code": MODEL_BUILDER}), "=> \"OK\"")
	has(_client.tool("import_project"), "- res://models/character.glb")

	var measures := _client.tool("run_gdscript", {"code": find.call("var model_path")})
	for expected in [
		"Size (0.6, 1.8, 0.4), from (-0.3, 0.0, -0.2) to (0.3, 1.8, 0.2)", "12 triangles, 1 materials", "Skeleton at Rig/Skeleton3D, bones: Hips, ",
		"\nwalk: 1.00 s, loops, feet match 1.20 m/s", "\nidle: 1.00 s, loops", "\nattack: 1.50 s, plays once, RightHand furthest forward at 0.80 s",
		"\nlunge: 1.00 s, plays once, TRAVELS (0.0, 0.0, 1.4",
	]:
		has(measures, expected)
	has_not(measures, "ERROR")
	has_not(measures, "WARNING")

	_write("characters/model_animator.gd", find.call("class_name ModelAnimator"))
	_write("characters/character.tscn", find.call("[gd_scene"))
	has(_client.tool("run_gdscript", {"code": find.call("var skeleton_path")}), "=> \"OK\"")
	# In the second scene, a tree plays the animations.
	_write("characters/layered.tscn", (find.call("[gd_scene") as String).replace("\n[node name=\"Character\"", "\n[ext_resource type=\"AnimationNodeBlendTree\" path=\"res://characters/character_tree.tres\" id=\"3_tree\"]\n\n[node name=\"Character\"")
			+ "\n" + find.call("[node name=\"AnimationTree\""))
	has(_client.tool("check_scripts", {"paths": ["characters"]}), "OK: 1 script")
	eq(_client.tool("check_scenes", {"paths": ["characters"]}), "OK: 2 scene(s) load without problems.")
	has(_client.tool("run_gdscript", {"code": find.call("var source :=")}), "OK: ")

	eq(_client.tool("run_gdscript", {"code": MODEL_ANIMATOR_CHECK}), "\n".join([
		"idle", "walk at 2.0", "holds the pose true after 0.3 s true", "hand forward true", "the hand goes back true", "shared true",
	]))
	eq(_client.tool("run_gdscript", {"code": MODEL_TREE_CHECK}), "\n".join([
		"the hand acts true", "the feet walk true", "it holds the pose true", "it ends true",
	]))
	print("    ", measures.replace("\n", "\n    "))
	for path in ["models", "characters"]:
		_remove(_game.path_join(path))
	return true


func test_z7e_lighting_skill_examples() -> bool:
	# The scene, shader and scripts in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-3d-lighting/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```\\w*\\n(.+?)\\n```").search_all(skill.replace("\r", "")).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	var find := func(start: String) -> String:
		var index := blocks.find_custom(func(b: String) -> bool: return start in b)
		return blocks[index] if index != -1 else ""
	_write("look/low_resolution.gdshader", find.call("shader_type"))
	var low_resolution: String = find.call("class_name LowResolution")
	has(low_resolution, "\t#get_viewport().scaling_3d_mode")
	if Engine.get_version_info().hex >= 0x040700:
		low_resolution = low_resolution.replace("\t#get_viewport()", "\tget_viewport()")
	_write("look/low_resolution.gd", low_resolution)
	_write("look/look.tscn", find.call("[gd_scene"))
	# The fog begins between the two views.
	_write("levels/level.tscn", """[gd_scene format=3]
[ext_resource type="PackedScene" path="res://look/look.tscn" id="1"]
[sub_resource type="BoxMesh" id="1"]
size = Vector3(1, 2, 1)
[sub_resource type="PlaneMesh" id="2"]
size = Vector2(40, 40)
[node name="Level" type="Node3D"]
[node name="Look" parent="." instance=ExtResource("1")]
[node name="Floor" type="MeshInstance3D" parent="."]
mesh = SubResource("2")
[node name="Character" type="Node3D" parent="."]
[node name="Body" type="MeshInstance3D" parent="Character"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 0)
mesh = SubResource("1")
[node name="Camera3D" type="Camera3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.5, 6)
""")
	_write("levels/look_check.gd", find.call("extends SceneTree"))
	has(_client.tool("check_scripts", {"paths": ["look", "levels"]}), "OK: 2 script")
	eq(_client.tool("check_scenes", {"paths": ["look", "levels"]}), "OK: 2 scene(s) load without problems.")
	# Nothing is drawn without a screen, so there this part only checks the message.
	var lines: Array = []
	OS.execute(OS.get_executable_path(), ["--no-header", "--resolution", "640x360", "--path", _game, "-s", _game.path_join("levels/look_check.gd")], lines, true)
	var output: String = "".join(lines)
	if "Run it without --headless" in output:
		print("    No screen: the pictures were not checked")
	else:
		for view in ["current, game", "current, far", "no fog, game", "no fog, far"]:
			has(output, view + ", Character: difference ")
			check(FileAccess.file_exists(_game.path_join("levels/%s_Character.png" % view.replace(", ", "_"))), view + " is saved")
		has_not(output, "ERROR")
		has_not(output, "WARNING")
		var differences := RegEx.create_from_string("difference ([\\d.]+)").search_all(output).map(func(m: RegExMatch) -> float: return m.get_string(1).to_float())
		check(differences.size() == 4 and absf(differences[1] - differences[3]) > absf(differences[0] - differences[2]) + 1.0, "the fog changes the far view more")
	print("    ", output.strip_edges().replace("\n", "\n    "))
	for path in ["look", "levels"]:
		_remove(_game.path_join(path))
	return true


func test_z7f_audio_skill_examples() -> bool:
	# The bus layout and the scripts in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-audio/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```\\w*\\n(.+?)\\n```").search_all(skill.replace("\r", "")).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	var find := func(start: String) -> String:
		var index := blocks.find_custom(func(b: String) -> bool: return start in b)
		return blocks[index] if index != -1 else ""
	_write("default_bus_layout.tres", find.call("[gd_resource"))
	_write("audio/bus_volume.gd", find.call("class_name BusVolume"))
	_write("audio/last_sound.gd", find.call("class_name LastSound"))
	_write("audio/music.gd", find.call("## Plays one piece of music"))
	has(_client.tool("run_gdscript", {"code": AUDIO_BUILDER}), "=> \"OK\"")
	has(_client.tool("import_project"), "- res://audio/late.wav")
	_write("levels/level.tscn", """[gd_scene format=3]
[ext_resource type="AudioStream" path="res://audio/tone.wav" id="1"]
[node name="Level" type="Node"]
[node name="Good" type="AudioStreamPlayer" parent="."]
stream = ExtResource("1")
volume_db = -6.0
autoplay = true
bus = &"Effects"
[node name="Lost" type="AudioStreamPlayer" parent="."]
bus = &"Efects"
""")
	has(_client.tool("check_scripts", {"paths": ["audio"]}), "OK: 3 script")
	var measures := _client.tool("run_gdscript", {"code": find.call("const WINDOW_SECONDS")})
	for expected in [
		# A sine wave at half of the maximum: 6 dB below it, and 3 more for the average.
		"res://audio/tone.wav | 2.00 | -9.0 | -6.0 | 0 | \n", "res://audio/late.wav | 1.00 | -9.0 | -6.0 | 100 | not in a scene",
		"res://audio/loud.wav | 1.00 | -0.2 | 0.0 | 0 | probably distorted, ",
		"level.tscn ./Good | Effects | -15.0", "level.tscn ./Lost | Efects DOES NOT EXIST, plays on Master | set in code",
	]:
		has(measures, expected)
	has_not(measures, "ERROR")
	has_not(measures, "WARNING")
	var peaks := _client.tool("run_gdscript", {"code": (find.call("var peaks") as String).replace("5000", "700")})
	for expected in ["Master: -12.0 dB", "Effects: -12.0 dB", "Music: silent"]:
		has(peaks, expected)
	eq(_client.tool("run_gdscript", {"code": AUDIO_CHECK}), "\n".join([
		"the first piece plays true", "it changes true", "one player is left true", "it fades to silence true", "the voice lowers the music true",
		"half is 6 dB less true", "zero is mute true", "the sound outlives its node true", "and then it is freed true",
	]))
	if Engine.get_version_info().hex >= 0x040800:
		# The sounds of the theme go to the bus that the setting names, also during a pause.
		var project := _read("project.godot")
		_write("project.godot", project + "\n" + find.call("gui_theme_bus"))
		eq(_client.tool("run_gdscript", {"code": THEME_SOUND_CHECK}), "UI -6 Effects -200")
		_write("project.godot", project)
	print("    ", (measures + "\n" + peaks).replace("\n", "\n    "))
	for path in ["audio", "levels", "default_bus_layout.tres"]:
		_remove(_game.path_join(path))
	return true


func test_z7g_performance_skill_examples() -> bool:
	if Engine.get_version_info().hex < 0x040800:
		return true
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-performance/SKILL.md")
	var example := RegEx.create_from_string("(?s)```gdscript\\n(var _query.+?)\\n```").search(skill.replace("\r", "")).get_string(1)
	_write("rays/rays.gd", "extends Node3D\n\n" + example + "\n")
	has(_client.tool("check_scripts", {"paths": ["rays"]}), "OK: 1 script")
	eq(_client.tool("run_gdscript", {"code": RAY_CHECK}), "4.50 inf")
	_remove(_game.path_join("rays"))
	return true


func test_z7h_saving_skill_examples() -> bool:
	# The save file, the autoload and the object in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-saving/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```\\w*\\n(.+?)\\n```").search_all(skill.replace("\r", "")).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	var find := func(start: String) -> String:
		var index := blocks.find_custom(func(b: String) -> bool: return start in b)
		return blocks[index] if index != -1 else ""
	var project := _read("project.godot")
	_write("project.godot", project.replace("[autoload]\n", "[autoload]\nWorld=\"*res://save/world.gd\"\n"))
	var save_file: String = find.call("class_name SaveFile")
	_write("save/save_file.gd", save_file)
	_write("save/world.gd", find.call("func reset_temporary_states"))
	_write("save/openable.gd", find.call("signal opened"))
	var level := """[gd_scene format=3]
[ext_resource type="Script" path="res://save/openable.gd" id="1"]
[node name="Level" type="Node"]
[node name="Gate" type="Node" parent="."]
script = ExtResource("1")
id = &"harbor_gate"
[node name="Hatch" type="Node" parent="."]
script = ExtResource("1")
id = &"harbor_hatch"
"""
	_write("levels/harbor.tscn", level)
	_client.tool("import_project")
	has(_client.tool("check_scripts", {"paths": ["save"]}), "OK: 3 script")
	var files := _client.tool("run_gdscript", {"code": find.call("save_check/slot.json")})
	eq(files.count(": true"), 9)
	for word in ["false", "ERROR", "WARNING"]:
		has_not(files, word)
	eq(_client.tool("run_gdscript", {"code": WORLD_CHECK}), "\n".join([
		"opens once true", "saves true", "a new game is clean true", "loads true", "the world is back, in silence true",
		"a reset undoes only its part true", "a missing save changes nothing true",
	]))
	var ids: String = find.call("const LEVELS")
	has(_client.tool("run_gdscript", {"code": ids}), "2 ids, 0 problems\nharbor_gate\nharbor_hatch")
	_write("levels/north/tower.tscn", level.replace("harbor_hatch", ""))
	var problems := _client.tool("run_gdscript", {"code": ids})
	for expected in ["REPEATED: harbor_gate in harbor.tscn Gate and tower.tscn Gate", "NO ID: tower.tscn Hatch", "2 ids, 2 problems"]:
		has(problems, expected)
	# The step from the skill takes the place of the empty function.
	var start := save_file.find("@warning_ignore")
	_write("save/save_file.gd", save_file.left(start).replace("VERSION: int = 1", "VERSION: int = 2") + find.call("Version 2 renamed"))
	has(_client.tool("run_gdscript", {"code": MIGRATION_CHECK}), "true { \"coins\": 12 }")
	print("    ", (files + "\n" + problems).replace("\n", "\n    "))
	_write("project.godot", project)
	for path in ["save", "levels"]:
		_remove(_game.path_join(path))
	return true


func test_z7i_menus_skill_examples() -> bool:
	# The menu, the remapping and the checks in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-menus-and-controls/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```\\w*\\n(.+?)\\n```").search_all(skill.replace("\r", "")).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	var find := func(start: String) -> String:
		var index := blocks.find_custom(func(b: String) -> bool: return start in b)
		return blocks[index] if index != -1 else ""
	var actions: String = find.call("NO JOYPAD")
	has(_client.tool("run_gdscript", {"code": actions}), "ui_accept | Enter, Kp Enter, Space | NO JOYPAD")
	var project := _read("project.godot")
	var key := "{\"deadzone\": 0.5, \"events\": [Object(InputEventKey,\"device\":-1,\"physical_keycode\":%d)%s]}\n"
	var button := ", Object(InputEventJoypadButton,\"device\":-1,\"button_index\":%d)"
	_write("project.godot", project.replace("[autoload]\n", "[autoload]\nControls=\"*res://interface/controls.gd\"\n") + "\n[input]\n"
			+ find.call("ui_accept={") + "jump=" + key % [KEY_J, button % 2] + "interact=" + key % [KEY_E, button % 3]
			+ "pause=" + key % [KEY_P, ""] + "debug=" + key % [KEY_J, ""])
	_write("interface/controls.gd", find.call("signal bindings_changed"))
	_write("interface/page_menu.gd", find.call("class_name PageMenu"))
	_write("interface/remap_button.gd", find.call("class_name RemapButton"))
	_write("interface/button_text.gd", find.call("extends Label"))
	var menu := """[gd_scene format=3]
[ext_resource type="Script" path="res://interface/page_menu.gd" id="1"]
[ext_resource type="Script" path="res://interface/remap_button.gd" id="2"]
[ext_resource type="Script" path="res://interface/button_text.gd" id="3"]
[node name="Menu" type="CanvasLayer" node_paths=PackedStringArray("pages")]
script = ExtResource("1")
pages = NodePath("Pages")
[node name="Pages" type="Control" parent="."]
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
[node name="Main" type="VBoxContainer" parent="Pages"]
[node name="Hint" type="Label" parent="Pages/Main"]
script = ExtResource("3")
template = "Press {jump}, then {interact}"
[node name="Key" type="Button" parent="Pages/Main"]
script = ExtResource("2")
action = &"jump"
[node name="Pad" type="Button" parent="Pages/Main"]
script = ExtResource("2")
action = &"jump"
device = 1
[node name="More" type="Button" parent="Pages/Main"]
text = "Options"
[node name="Options" type="VBoxContainer" parent="Pages"]
[node name="Volume" type="HSlider" parent="Pages/Options"]
custom_minimum_size = Vector2(200, 30)
"""
	_write("interface/pause_menu.tscn", menu)
	_client.tool("import_project")
	has(_client.tool("check_scripts", {"paths": ["interface"]}), "OK: 4 script")
	var table := _client.tool("run_gdscript", {"code": actions})
	for expected in ["pause | P - Physical | NO JOYPAD", "SHARED: J - Physical by jump, debug"]:
		has(table, expected)
	check(not "ui_accept | Enter, Kp Enter, Space | NO JOYPAD" in table and "ui_cancel | Escape | Joypad Button 1" in table, "the menu works with a joypad")
	eq(_client.tool("run_gdscript", {"code": MENU_CHECK}), "\n".join([
		"opens: true true Key", "page: true Volume", "back: true More", "hint on the joypad: Press X, then Y", "focus returns: nothing, then More",
		"new key: K | Press K, then E | [\"button:2\", \"key:75\"]", "cancel: K true",
		"conflict: Used by Interact. Press it again to swap.", "swap: E K", "trigger: RT Pad", "after loading: E RT",
		"file: 70 [\"jump\", \"interact\"]", "damaged: J", "reset: J X [\"sound\"]", "closed: false false",
	]))
	var screens: String = find.call("const SHAPES")
	eq(_client.tool("run_gdscript", {"code": screens}), "0 problems")
	# A label that is too wide, a cut text, and a button that the one above does not lead to.
	_write("interface/pause_menu.tscn", menu + """[node name="Wide" type="Label" parent="Pages/Options"]
custom_minimum_size = Vector2(1300, 0)
[node name="Cut" type="Label" parent="Pages/Main"]
text = "One
Two"
max_lines_visible = 1
[node name="Lost" type="Button" parent="Pages/Main"]
text = "Lost"
""")
	_write("interface/pause_menu.tscn", _read("interface/pause_menu.tscn").replace("text = \"Options\"", "text = \"Options\"\nfocus_neighbor_bottom = NodePath(\".\")"))
	var problems := _client.tool("run_gdscript", {"code": screens})
	for expected in ["OUTSIDE THE SCREEN: Wide in Pages/Options at (1152.0, 864.0)", "TEXT CUT: Cut in Pages/Main", "NOT REACHED BY THE ARROWS: Lost in Pages/Main"]:
		has(problems, expected)
	has_not(problems, "Wide in Pages/Options at (1512.0, 648.0)")
	print("    ", (table + "\n" + problems).replace("\n", "\n    "))
	_write("project.godot", project)
	_remove(_game.path_join("interface"))
	return true


func test_z7c_balance_skill_examples() -> bool:
	# The table and the simulation in the skill must run as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-game-balance/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```").search_all(skill).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	eq(blocks.size(), 2)
	_write("data/values.gd", "extends Resource\n@export var speed: float = 3.0\n@export var strength: int = 2\n")
	var resource := "[gd_resource type=\"Resource\" format=3]\n[ext_resource type=\"Script\" path=\"res://data/values.gd\" id=\"1\"]\n[resource]\nscript = ExtResource(\"1\")\n"
	_write("data/first.tres", resource)
	_write("data/second.tres", resource + "speed = 5.0\n")
	_write("data/opponent.tres", resource)
	var table := _client.tool("run_gdscript", {"code": blocks[0]})
	has(table, "value | first | second")
	has(table, "* speed | 3.0 | 5.0")
	has(table, "  strength | 2 | 2")
	# A higher speed leaves less time to answer the warning, which only the quick player still does.
	_write("levels/player.gd", "extends Node\nvar health: int = 3\n")
	_write("levels/opponent.gd", """extends Node
@export var settings: Resource
var health: int = 3
var warning_time_passed: float = 0.0
func _physics_process(delta: float) -> void:
	warning_time_passed += delta
	if Input.is_action_pressed("ui_accept"):
		health -= 1
		warning_time_passed = 0.0
	elif warning_time_passed > 3.0 / settings.speed + randf_range(0.0, 0.05):
		$"../Player".health -= 1
		warning_time_passed = 0.0
""")
	_write("levels/encounter.tscn", """[gd_scene format=3]
[ext_resource type="Script" path="res://levels/player.gd" id="1"]
[ext_resource type="Script" path="res://levels/opponent.gd" id="2"]
[ext_resource type="Resource" path="res://data/opponent.tres" id="3"]
[node name="Level" type="Node"]
[node name="Player" type="Node" parent="."]
script = ExtResource("1")
[node name="Opponent" type="Node" parent="."]
script = ExtResource("2")
settings = ExtResource("3")
""")
	_write("simulation.gd", blocks[1])
	var lines: Array = []
	OS.execute(OS.get_executable_path(), ["--headless", "--no-header", "--fixed-fps", "60", "--path", _game, "-s", _game.path_join("simulation.gd")], lines, true)
	var output: String = "".join(lines)
	has(output, "current, quick: { \"won\": 30 }")
	has(output, "current, slow: { \"won\": 30 }")
	has(output, "{ \"speed\": 6.0 }, quick: { \"won\": 30 }")
	has(output, "{ \"speed\": 6.0 }, slow: { \"lost\": 30 }")
	has_not(output, "ERROR")
	has_not(output, "WARNING")
	print("    ", output.strip_edges().replace("\n", "\n    "))
	eq(_read("data/opponent.tres"), resource)
	for path in ["data", "levels", "simulation.gd"]:
		_remove(_game.path_join(path))
	return true


func test_z7j_pacing_skill_example() -> bool:
	# The script that plays a route must run as written in the skill.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-game-pacing/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```").search_all(skill)
	eq(blocks.size(), 1)
	_write("route.gd", blocks[0].get_string(1) + "\n")
	# The hall hurts, and both ends of it are safe. Only the careful player recovers before the bridge, which hurts more.
	_write("levels/player.gd", """extends CharacterBody2D
var health: float = 100.0
var is_safe: bool = true
func _physics_process(delta: float) -> void:
	velocity = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") * 200.0
	move_and_slide()
	is_safe = position.x < 200.0 or (position.x > 385.0 and position.x < 420.0) or position.x > 600.0
	health = minf(health + 20.0 * delta, 100.0) if is_safe else health - 62.0 * delta
""")
	var level := """[gd_scene format=3]
[ext_resource type="Script" path="res://levels/player.gd" id="1"]
[sub_resource type="RectangleShape2D" id="2"]
size = Vector2(16, 16)
[sub_resource type="RectangleShape2D" id="3"]
size = Vector2(20, 400)
[node name="Level" type="Node2D"]
[node name="Player" type="CharacterBody2D" parent="."]
motion_mode = 1
script = ExtResource("1")
[node name="Shape" type="CollisionShape2D" parent="Player"]
shape = SubResource("2")
[node name="Route" type="Node2D" parent="."]
[node name="Hall" type="Marker2D" parent="Route"]
position = Vector2(200, 0)
[node name="Bridge" type="Marker2D" parent="Route"]
position = Vector2(400, 0)
[node name="Exit" type="Marker2D" parent="Route"]
position = Vector2(650, 0)
"""
	_write("levels/level.tscn", level)
	var play := func() -> String:
		var lines: Array = []
		OS.execute(OS.get_executable_path(), ["--headless", "--no-header", "--fixed-fps", "60", "--path", _game, "-s", _game.path_join("route.gd")], lines, true)
		return "".join(lines).replace("\r", "")
	var output: String = play.call()
	print("    ", output.strip_edges().replace("\n", "\n    "))
	has(output, "careful: { \"finished\": 10 }")
	has(output, "hurried: { \"lost in Bridge, near (")
	has(output, "stretch | runs | seconds | health at start, lowest, at end")
	has(output, "Entrance | 10 | 1.0 (1.0 to 1.0) | 100, 100, 100")
	has(output, "Bridge | 0\n")
	has_not(output, "ERROR")
	has_not(output, "WARNING")
	# A wall across the hall.
	_write("levels/level.tscn", level + """[node name="Wall" type="StaticBody2D" parent="."]
position = Vector2(150, 0)
[node name="Shape" type="CollisionShape2D" parent="Wall"]
shape = SubResource("3")
""")
	output = play.call()
	has(output, "careful: { \"stuck in Entrance, near (132.0, ")
	has_not(output, "ERROR")
	for path in ["levels", "route.gd"]:
		_remove(_game.path_join(path))
	return true


func test_z7k_enemies_skill_examples() -> bool:
	# The scripts in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-enemies-and-bosses/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```").search_all(skill.replace("\r", "")).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	eq(blocks.size(), 6)
	for block: String in blocks:
		var m := RegEx.create_from_string("^class_name (\\w+)").search(block)
		_write("opponents/%s.gd" % (m.get_string(1).to_snake_case() if m else "attack_check"), block)
	# A swing that can be left, one that is too quick to avoid, and one that never gets there.
	var attack := "[gd_resource type=\"Resource\" format=3]\n[ext_resource type=\"Script\" path=\"res://opponents/opponent_attack.gd\" id=\"1\"]\n[resource]\nscript = ExtResource(\"1\")\n"
	_write("opponents/swing.tres", attack + "name = &\"swing\"\n")
	_write("opponents/snap.tres", attack + "name = &\"snap\"\nwarning_time = 0.2\n")
	_write("opponents/short.tres", attack + "name = &\"short\"\nmax_distance = 200.0\nmin_distance = 150.0\n")
	var header := """[gd_scene format=3]
[ext_resource type="Script" path="res://opponents/boss.gd" id="1"]
[ext_resource type="Script" path="res://opponents/boss_phase.gd" id="2"]
[ext_resource type="Script" path="res://opponents/opponent_attack.gd" id="3"]
[ext_resource type="Resource" path="res://opponents/swing.tres" id="4"]
[ext_resource type="Resource" path="res://opponents/snap.tres" id="5"]
[ext_resource type="Resource" path="res://opponents/short.tres" id="6"]
[sub_resource type="CircleShape2D" id="1"]
radius = 12.0
[sub_resource type="Resource" id="2"]
script = ExtResource("2")
attacks = Array[ExtResource("3")]([ExtResource("4")])
[sub_resource type="Resource" id="3"]
script = ExtResource("2")
starts_at = 0.5
attacks = Array[ExtResource("3")]([ExtResource("5"), ExtResource("6")])
"""
	_write("opponents/opponent.tscn", header + """[node name="Opponent" type="CharacterBody2D"]
motion_mode = 1
collision_layer = 2
script = ExtResource("1")
phases = Array[ExtResource("2")]([SubResource("2"), SubResource("3")])
max_health = 10.0
[node name="Shape" type="CollisionShape2D" parent="."]
shape = SubResource("1")
""")
	has(_client.tool("check_scripts", {"paths": ["opponents"]}), "OK: 6 script")
	eq(_client.tool("check_scenes", {"paths": ["opponents"]}), "OK: 1 scene(s) load without problems.")
	var play := func(script: String) -> String:
		var lines: Array = []
		OS.execute(OS.get_executable_path(), ["--headless", "--no-header", "--fixed-fps", "60", "--path", _game, "-s", _game.path_join(script)], lines, true)
		return "".join(lines).replace("\r", "")
	var output: String = play.call("opponents/attack_check.gd")
	print("    ", output.strip_edges().replace("\n", "\n    "))
	for expected in [
		"swing from 24: still is hit, back avoids it, aside avoids it, closer is hit\n", "swing from 60: still is hit, back avoids it",
		"snap from 24: still is hit, back is hit, aside is hit, closer is hit, NO ANSWER", "short from 150: still avoids it, NEVER HITS",
	]:
		has(output, expected)
	has_not(output, "ERROR")
	# A whole life: walls, a hit from behind, giving up, one hit per attack, turns, phases, stun and reset.
	_write("opponents/life.gd", """extends SceneTree
class Target extends Node2D:
	var hits := 0
	var dead := false
	func take_damage(_amount: float, _from: Node2D) -> void:
		hits += 1
	func is_dead() -> bool:
		return dead
var target := Target.new()
func _initialize() -> void:
	_run.call_deferred()
func wait(seconds: float) -> void:
	for i in roundi(seconds * 60):
		await physics_frame
func say(what: String, value: Variant) -> void:
	print(what, ": ", value)
func make(at: Vector2, turns: AttackTurns = null) -> Boss:
	var boss: Boss = load("res://opponents/opponent.tscn").instantiate()
	boss.position = at
	boss.target = target
	boss.turns = turns
	root.add_child(boss)
	return boss
func _run() -> void:
	await process_frame
	root.add_child(target)
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(10, 400)
	wall.add_child(shape)
	wall.position = Vector2(100, 0)
	root.add_child(wall)
	target.position = Vector2(200, 0)
	var boss := make(Vector2.ZERO)
	await wait(0.5)
	say("through the wall", boss.state)
	wall.position = Vector2(5000, 0)
	target.position = Vector2(-200, 0)
	await wait(0.5)
	say("behind", boss.state)
	boss.take_damage(1, target)
	say("hit from behind", boss.state)
	await wait(4.0)
	say("hits while still", target.hits > 0)
	target.position = Vector2(3000, 0)
	await wait(6.0)
	say("gave up at home", [boss.state, boss.position.length() < 15.0])
	target.position = boss.position + boss.facing * 50.0
	target.hits = 0
	await wait(1.2)
	say("one hit per attack", target.hits)
	boss.take_damage(100)
	say("strong hit", [boss.health, boss.phase, boss.state])
	boss.take_damage(100)
	say("safe while changing", boss.health)
	await wait(1.6)
	say("stunned twice", [boss.stun(0.5), boss.stun(0.5)])
	await wait(0.6)
	say("immune", boss.stun(0.5))
	boss.take_damage(100)
	say("dead", boss.state)
	boss.reset()
	say("again", [boss.health, boss.phase, boss.state, boss.position.length() < 1.0])
	target.dead = true
	await wait(1.0)
	say("target dead", boss.state)
	target.dead = false
	boss.free()
	var turns := AttackTurns.new()
	root.add_child(turns)
	target.position = Vector2.ZERO
	var group: Array[Boss] = [make(Vector2(-50, 0), turns), make(Vector2(-40, 30), turns), make(Vector2(-40, -30), turns)]
	var most := 0
	var who := {}
	for i in 600:
		await physics_frame
		var now := group.filter(func(one: Boss) -> bool: return one.state in [Opponent.State.WARNING, Opponent.State.ATTACK])
		most = maxi(most, now.size())
		for one: Boss in now:
			who[one] = true
	say("at once", [most, who.size()])
	for one in group:
		one.free()
	say("turns taken", turns._attacking.size())
	quit()
""")
	output = play.call("opponents/life.gd")
	print("    ", output.strip_edges().replace("\n", "\n    "))
	for expected in [
		"through the wall: 0\n", "behind: 0\n", "hit from behind: 1\n", "hits while still: true", "gave up at home: [0, true]", "one hit per attack: 1\n",
		"strong hit: [5.0, 1, 6]", "safe while changing: 5.0", "stunned twice: [true, false]", "immune: false", "dead: 7", "again: [10.0, 0, 0, true]",
		"target dead: 0", "at once: [1, 3]", "turns taken: 0",
	]:
		has(output, expected)
	has_not(output, "ERROR")
	_remove(_game.path_join("opponents"))
	return true


func test_z7l_playtesting_skill_examples() -> bool:
	# The recorder and the reader in the skill must work together exactly as written there.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-playtesting/SKILL.md")
	var blocks: Array = RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```").search_all(skill.replace("\r", "")).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	eq(blocks.size(), 2)
	_write("tests_with_people/recorder.gd", blocks[0])
	_write("tests_with_people/reader.gd", blocks[1])
	has(_client.tool("check_scripts", {"paths": ["tests_with_people"]}), "OK: 2 script")
	# Nothing is written without the feature, which only the version for testers has.
	_write("tests_with_people/normal.gd", """extends SceneTree
func _initialize() -> void:
	var playtest: Node = load("res://tests_with_people/recorder.gd").new()
	root.add_child(playtest)
	playtest.record("early")
	print("starts: ", playtest.start(), ", folder: ", DirAccess.dir_exists_absolute("user://playtests"))
	quit()
""")
	_write("tests_with_people/session.gd", """extends SceneTree
class Always extends "res://tests_with_people/recorder.gd":
	func is_available() -> bool:
		return true
class Person extends RefCounted:
	var health := 80.0
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	await process_frame
	var hero := Person.new()
	var playtest := Always.new()
	root.add_child(playtest)
	playtest.watch("health", func() -> float: return hero.health)
	playtest.record("before permission")
	playtest.start()
	playtest.place = "Hall, upper"
	hero.health = 30.0
	playtest.record("lost", "a \\"deep\\" fall")
	paused = true
	await create_timer(0.7).timeout
	paused = false
	var key := InputEventKey.new()
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	await process_frame
	playtest.place = "Bridge"
	playtest.record("finish")
	playtest.free()
	var folder := "user://playtests"
	var files := DirAccess.get_files_at(folder)
	print("files: ", files.size())
	print(FileAccess.get_file_as_string(folder.path_join(files[0])))
	DirAccess.make_dir_recursive_absolute("res://tests_with_people/round-1/p1")
	DirAccess.copy_absolute(folder.path_join(files[0]), "res://tests_with_people/round-1/p1/a.csv")
	quit()
""")
	var play := func(script: String, more := PackedStringArray()) -> String:
		var lines: Array = []
		OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--no-header", "--path", _game, "-s", _game.path_join("tests_with_people/" + script), "--"]) + more, lines, true)
		return "".join(lines).replace("\r", "")
	has(play.call("normal.gd"), "starts: false, folder: false")
	var output: String = play.call("session.gd")
	print("    ", output.strip_edges().replace("\n", "\n    "))
	for expected in ["files: 1", "seconds,event,detail,place,health\n0.0,start,", ",lost,\"a \"\"deep\"\" fall\",\"Hall, upper\",30.0\n", ",device,keyboard and mouse,", ",finish,,Bridge,30.0\n", ",stop,,Bridge,30.0\n"]:
		has(output, expected)
	for unexpected in ["before permission", "ERROR"]:
		has_not(output, unexpected)
	check(output.get_slice(",stop,", 0).get_slice("\n", output.get_slice(",stop,", 0).count("\n")).to_float() < 0.5, "the pause does not count")
	# Two people who stopped: one closed the game by force, in two sittings and with a line cut in the middle.
	_write("tests_with_people/round-1/p2/a.csv", "seconds,event,detail,place,health\n0.0,start,,,\n1.0,place,,Hall,90\n11.0,lost,x,Hall,0\n21.0,stop,,Hall,50\n")
	_write("tests_with_people/round-1/p2/b.csv", "seconds,event,detail,place,health\n0.0,start,,Hall,70\n10.0,lost,x,Hall,0\n40.0,sample,,Bridge,60\n50.0,sample,,Bri")
	_write("tests_with_people/round-1/p3/a.csv", "seconds,event,detail,place,health\n0.0,place,,Hall,90\n60.0,stop,,Hall,20\n")
	_write("tests_with_people/round-2/p4/a.csv", "seconds,event,detail,place,health\n")
	output = play.call("reader.gd", PackedStringArray([_game.path_join("tests_with_people/round-1"), _game.path_join("tests_with_people/round-2")]))
	print("    ", output.strip_edges().replace("\n", "\n    "))
	for expected in [
		"round-1: 3 people\n", "p1: 0.0 min, finished\n", "p2: 1.0 min, stopped in Bridge (b.csv has no normal end)\n", "p3: 1.0 min, stopped in Hall\n",
		"lowest health, median | events\n", "\nHall | 2 of 3 | 60, 60 to 60 | 10 | lost 2 times, by 1\n", "\nHall, upper | 1 of 3 | ", "\nBridge | 2 of 3 | ",
		"round-2: 1 people\n", "stopped in an unknown place (a.csv is empty)",
	]:
		has(output, expected)
	has_not(output, "ERROR")
	_remove(_game.path_join("tests_with_people"))
	return true


func test_z7m_character_animation_skill_examples() -> bool:
	# The scripts in the skill must work exactly as written there, and find mistakes made on purpose.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-character-animation/SKILL.md").replace("\r", "")
	var blocks: Array = RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```").search_all(skill).map(
			func(m: RegExMatch) -> String: return m.get_string(1) + "\n")
	eq(blocks.size(), 2)
	DirAccess.make_dir_recursive_absolute(_game.path_join("models"))
	has(_client.tool("run_gdscript", {"code": MODEL_BUILDER}), "=> \"OK\"")
	has(_client.tool("import_project"), "- res://models/character.glb")
	var measures := _client.tool("run_gdscript", {"code": blocks[0]})
	print("    ", measures.replace("\n", "\n    "))
	for expected in ["At rest, left sole: (0.1, 0.0, 0.0)", "At rest, item tip: (-0.5, 1.4, 0.8)", "lowest sole: from 0.000 to 0.000 m. No sole on the ground in 0%",
			"left sole: height 0.00 to 0.14, front -0.30 to 0.30, left 0.10 to 0.10", "right hand: height 1.40 to 1.40, front -0.30 to 0.60"]:
		has(measures, expected)
	var find := func(text: String, animation: String) -> String: return text.get_slice("\n%s, " % animation, 1).get_slice("\n\n", 0)
	for animation in ["idle", "walk", "attack"]:
		for mistake in ["SINKS", "SLIDES", "LOOP", "JUMPS", "THROUGH", "LETS GO"]:
			has_not(find.call(measures, animation), mistake)
	# The body of the lunge moves with the animation.
	has(find.call(measures, "lunge"), "SLIDES: left sole moves 1.50 m")
	# The same model with mistakes: too fast, feet below the ground, an item across the chest and hands that separate.
	var wrong: String = blocks[0]
	for change: Array in [
		["Vector3(0, 0, 1.2)}", "Vector3(0, 0, 2.4)}"], ["\"right sole\": [\"RightFoot\", Vector3.ZERO]", "\"right sole\": [\"RightFoot\", Vector3(0, -0.05, 0)]"],
		["Vector3(0, 0, 0.8)]", "Vector3(0.7, 0, 0)]"], ["together: Array[Array] = []", "together: Array[Array] = [[\"head\", \"right hand\"]]"],
	]:
		has(wrong, change[0])
		wrong = wrong.replace(change[0], change[1])
	measures = _client.tool("run_gdscript", {"code": wrong})
	has(find.call(measures, "walk"), "SLIDES: left sole moves 0.60 m")
	has(find.call(measures, "walk"), "SINKS 0.050 m")
	has(find.call(measures, "attack"), "THROUGH: item goes 0.15")
	has(find.call(measures, "attack"), "LETS GO: head and right hand")
	# A loop that does not close, and a hand that is somewhere else for one frame.
	wrong = blocks[0].replace("const STEP", """var walk := player.get_animation("walk")
for track in walk.get_track_count():
	if str(walk.track_get_path(track)).ends_with("LeftFoot"):
		walk.track_set_key_value(track, walk.track_get_key_count(track) - 1, Vector3(0.1, -0.9, 0.1))
var attack := player.get_animation("attack")
for track in attack.get_track_count():
	if str(attack.track_get_path(track)).ends_with("RightHand"):
		var hand := attack.position_track_interpolate(track, 1.0)
		attack.position_track_insert_key(track, 1.0, hand)
		attack.position_track_insert_key(track, 1.03, hand + Vector3(0, 0.3, 0))
const STEP""")
	measures = _client.tool("run_gdscript", {"code": wrong})
	has(find.call(measures, "walk"), "LOOP: left sole ends 0.")
	has(find.call(measures, "attack"), "JUMPS: right hand moves 0.1")

	# In the game: walking at the speed of the animation, too fast, and against a wall.
	_write("characters/character.tscn", """[gd_scene format=3]
[ext_resource type="PackedScene" path="res://models/character.glb" id="1"]
[ext_resource type="Script" path="res://characters/walker.gd" id="2"]
[node name="Character" type="CharacterBody3D"]
script = ExtResource("2")
[node name="Visual" type="Node3D" parent="."]
[node name="Model" parent="Visual" instance=ExtResource("1")]
""")
	for walk: Array in [[1.2, "at 1.20 m/s", "slides 0.0", 0.05], [2.4, "at 2.40 m/s", "slides 0.5", 1.0], [0.0, "IT DOES NOT MOVE", "slides 0.", 1.0]]:
		_write("characters/walker.gd", """extends CharacterBody3D
func _physics_process(_delta: float) -> void:
	velocity.z = %s if Input.is_action_pressed(&"ui_up") else 0.0
	$Visual/Model/AnimationPlayer.play(&"walk" if Input.is_action_pressed(&"ui_up") else &"idle")
	move_and_slide()
""" % walk[0])
		_write("characters/feet_check.gd", blocks[1])
		var output: Array = []
		OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "60", "--path", _game, "-s", "res://characters/feet_check.gd"], output, true)
		print("    ", str(output[0]).strip_edges().replace("\n", "\n    "))
		has(output[0], walk[1])
		has(output[0], "LeftFoot " + walk[2])
		has(output[0], "Lowest sole at 0.000 m. No sole on the ground in 0%")
		has_not(output[0], "ERROR")
	has(_client.tool("check_scripts", {"paths": ["characters"]}), "OK: 2 script")

	# The pictures that the skill asks for.
	var job: Dictionary = JSON.parse_string(RegEx.create_from_string("(?s)```json\\n(.+?)\\n```").search(skill).get_string(1).replace("attack", "lunge").replace("\"node\": \".\"", "\"node\": \".\", \"zoom\": 0.35"))
	var pictures := _client.tool("take_pictures", job)
	if not "need a screen" in pictures:
		has(pictures, "4 picture(s) of res://models/character.glb")
		has(pictures, "- lunge, front: ")
		has(pictures, "so a plain light was added")
		# The mesh of this model only follows the hips, which the walk does not move.
		eq(pictures.count("NOTHING MOVES"), 2)
		has_not(pictures, "EMPTY")
	for path in ["models", "characters", ".godot/godot_boost/pictures"]:
		_remove(_game.path_join(path))
	return true


func test_z7n_design_documents_skill_examples() -> bool:
	# The script in the skill must work exactly as written there, and find mistakes made on purpose.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-design-documents/SKILL.md").replace("\r", "")
	var code := RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```\\n").search(skill).get_string(1)
	_write("player/player_settings.gd", "class_name JumpSettings\nextends Resource\n@export var jump_height: float = 1.12\nfunc get_air_time() -> float:\n\treturn 1.0\n")
	_write("player/player_settings.tres", "[gd_resource type=\"Resource\" script_class=\"JumpSettings\" format=3]\n[ext_resource type=\"Script\" path=\"res://player/player_settings.gd\" id=\"1\"]\n[resource]\nscript = ExtResource(\"1\")\n")
	_write("docs/plan.md", "# Plan\n\n## The first hall\n")
	var good := "# Design\n\n## 1. Movement\n\nThe hero jumps 1.1 m high, as `JumpSettings` and `get_air_time()` say. See [the hall](plan.md#the-first-hall), [the settings](../player/player_settings.gd), [here](#1-movement) and [the web](https://example.com/x).\n\nFiles: `player/player_settings.tres`, `player_settings.gd`, `player/`, `plan.md`, `CharacterBody3D` and `application/config/name`. Section 1 and `word`.\n\n```\n[no](nothing.md)\n```\n"
	_write("docs/design.md", good)
	var output := _client.tool("run_gdscript", {"code": code.replace("var documents: Array[String] = []", "var documents: Array[String] = [\"res://docs/design.md\", \"res://docs/plan.md\"]")})
	has(output, "2 document(s), 0 problem(s)")
	_write("docs/design.md", good + "\nIt jumps 1,4 m high. See [a](gone.md), [b](plan.md#second-hall), `player/old.gd`, `OldSettings`, `old_speed` and section 7.\n")
	output = _client.tool("run_gdscript", {"code": code})
	print("    ", output.replace("\n", "\n    "))
	for expected in ["docs/design.md:13: LINK to gone.md, which does not exist", "docs/design.md:13: LINK to plan.md#second-hall, where no heading has that name", "docs/design.md:13: FILE player/old.gd does not exist",
			"docs/design.md:13: NAME OldSettings is nowhere", "docs/design.md:13: NAME old_speed is nowhere", "docs/design.md:13: SECTION 7 is in no document", "docs/design.md: NUMBER 1.4, but the game has 1.12"]:
		has(output, expected)
	eq(output.count("docs/design.md"), 7)
	has_not(output, "ERROR")
	_write("docs/design.md", "# Design\n")
	has(_client.tool("run_gdscript", {"code": code}), "is gone. Update this check")
	for path in ["docs", "player"]:
		_remove(_game.path_join(path))
	return true


func test_z7o_music_skill_examples() -> bool:
	# The script in the skill must work exactly as written there, except for the files and the length.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-music/SKILL.md").replace("\r", "")
	var code := RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```\\n").search(skill).get_string(1)
	# Two times two seconds of a note that never repeats its wave, and a loud one.
	_write_tone("exports/calm.wav", 176400, 220.3, 0.3)
	_write_tone("exports/short.wav", 150000, 220.3, 0.3)
	_write_tone("exports/loud.wav", 44100, 1000.0, 3.0)
	var folder := _game.path_join("exports")
	code = code.replace("\"C:/path/calm.wav\": \"res://music/calm.wav\",", "\"%s/calm.wav\": \"res://music/calm.wav\", \"%s/short.wav\": \"res://music/short.wav\"," % [folder, folder])
	code = code.replace("16 * 4 * 60.0 / 70.0", "4 * 60.0 / 120.0").replace("OTHERS: Array[String] = []", "OTHERS: Array[String] = [\"res://exports/loud.wav\", \"res://exports/missing.wav\"]")
	var output := _client.tool("run_gdscript", {"code": code})
	print("    ", output.replace("\n", "\n    "))
	has(output, "short.wav | NOT MADE: it has 3.40 s, and two times the piece is 4.00 s")
	has(output, "res://music/calm.wav | 2.000 | -14 | -10.5")
	has(output, "loops without a click")
	has(output, "loud.wav | 1.000")
	has(output, "DISTORTED")
	has(output, "missing.wav | CANNOT BE READ")
	has_not(output, "CLICKS")
	has_not(output, "SCRIPT ERROR")
	# A cut without joining the ends is heard, so the check has to notice it.
	output = _client.tool("run_gdscript", {"code": code.replace("JOIN_SECONDS: float = 0.05", "JOIN_SECONDS: float = 0.00001")})
	has(output, "CLICKS where it loops")
	_client.tool("run_gdscript", {"code": code})
	_client.tool("import_project")
	output = _client.tool("run_gdscript", {"code": "var music: AudioStreamWAV = load(\"res://music/calm.wav\")\nprint(music.loop_mode == AudioStreamWAV.LOOP_FORWARD, \" \", music.loop_begin, \" \", music.loop_end)"})
	has(output, "true 0 88199")
	for path in ["exports", "music"]:
		_remove(_game.path_join(path))
	return true


func test_z7o2_sound_effects_skill_examples() -> bool:
	# The script in the skill must work exactly as written there, except for the files.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-sound-effects/SKILL.md").replace("\r", "")
	var code := RegEx.create_from_string("(?s)```gdscript\\n(.+?)\\n```\\n").search(skill).get_string(1)
	var patch: Variant = JSON.parse_string(RegEx.create_from_string("(?s)```json\\n(.+?)\\n```\\n").search(skill).get_string(1))
	check(patch is Dictionary and patch.layers.size() == 3, "the example patch is valid JSON")
	_write_tone("raw/now.wav", 8820, 1000.0, 0.2)
	_write_tone("raw/high.wav", 8820, 1500.0, 0.6, true)
	_write_tone("raw/again.wav", 8820, 1500.0, 0.6, true)
	_write_tone("raw/low.wav", 8820, 50.0, 0.6)
	_write_tone("raw/loud.wav", 8820, 1000.0, 3.0)
	_write_tone("raw/cut.wav", 8831, 1000.0, 0.5)
	var pairs := PackedStringArray()
	for file: String in ["high", "again", "low", "loud", "cut", "missing"]:
		pairs.append("\"res://raw/%s.wav\": \"res://sounds/%s.wav\"" % [file, file])
	code = code.replace("REFERENCE: String = \"\"", "REFERENCE: String = \"res://raw/now.wav\"")
	code = code.replace("\"C:/path/raw/hit_1.wav\": \"C:/path/hit_1.wav\",", ", ".join(pairs))
	var output := _client.tool("run_gdscript", {"code": code})
	print("    ", output.replace("\n", "\n    "))
	var lines: Dictionary[String, String] = {}
	for line in output.split("\n"):
		lines[line.get_slice(" | ", 0).get_file()] = line
	has(lines.get("now.wav", ""), "| reference")
	var volume: String = lines.get("now.wav", "").get_slice(" | ", 3)
	for file: String in ["high.wav", "loud.wav", "cut.wav"]:
		check(absf(lines.get(file, "").get_slice(" | ", 3).to_float() - volume.to_float()) <= 1.0, file + " has the volume of the reference")
	eq(lines.get("high.wav", "").get_slice(" | ", 6), "")
	has(lines.get("again.wav", ""), "SAME as high.wav")
	has(lines.get("low.wav", ""), "ALMOST ONLY LOW")
	has(lines.get("low.wav", ""), "QUIETER than the reference")
	has(lines.get("loud.wav", ""), "DISTORTED")
	has(lines.get("cut.wav", ""), "CUT at the end")
	has(lines.get("missing.wav", ""), "CANNOT BE READ")
	has_not(output, "SCRIPT ERROR")
	# Without a reference, every sound gets the same peak.
	output = _client.tool("run_gdscript", {"code": code.replace("res://raw/now.wav", "")})
	has(output, "| -3.0 |")
	has_not(output, "| reference")
	for path in ["raw", "sounds"]:
		_remove(_game.path_join(path))
	return true


func _write_tone(path: String, count: int, pitch: float, volume: float, fades := false) -> void:
	var data := PackedByteArray()
	data.resize(count * 4)
	for i in count:
		var value := clampi(roundi(sin(TAU * pitch * i / 44100.0) * volume * (1.0 - float(i) / count if fades else 1.0) * 32767.0), -32768, 32767)
		data.encode_s16(i * 4, value)
		data.encode_s16(i * 4 + 2, value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.stereo = true
	stream.data = data
	DirAccess.make_dir_recursive_absolute(_game.path_join(path).get_base_dir())
	stream.save_to_wav(_game.path_join(path))


func test_z8e_take_pictures() -> bool:
	_write("show/marker.gd", "extends Node3D\nfunc _ready() -> void:\n\tInput.mouse_mode = Input.MOUSE_MODE_CAPTURED\n\tFileAccess.open(\"user://save.txt\", FileAccess.WRITE).store_string(\"x\")\n")
	var scene := """[gd_scene format=3]
[ext_resource type="Script" path="res://show/marker.gd" id="1"]
[sub_resource type="StandardMaterial3D" id="m"]
shading_mode = 0
albedo_color = Color(1, 0, 0, 1)
[sub_resource type="BoxMesh" id="b"]
material = SubResource("m")
[node name="Show" type="Node3D"]
script = ExtResource("1")
[node name="Box" type="MeshInstance3D" parent="."]
mesh = SubResource("b")
[node name="Logic" type="Node" parent="."]
[node name="Camera3D" type="Camera3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 3)
"""
	_write("show/show.tscn", scene)
	for wrong: Array in [
		[{"scene": "nope.tscn"}, "Scene not found"], [{"compare_to": "before"}, "There are no pictures called \"before\". Available: none"],
		[{"save_as": "../x"}, "save_as is used as a folder name"], [{"save_as": "a", "compare_to": "a"}, "must be different"],
		[{"views": [{"position": [1, 2, 3]}]}, "View \"view 1\": in 3D, position also needs look_at"], [{"views": [{"position": [1]}]}, "position needs 3 numbers"],
		[{"views": [{"position": ["a"]}]}, "views, item 1: Invalid value for \"position\""], [{"views": ["far"]}, "views, item 1: Expected an object."],
		[{"views": [{"nme": "x"}]}, "views, item 1: Unknown argument \"nme\""], [{"states": [{"name": "a"}, {"name": "A"}]}, "Two states are called \"A\""],
	]:
		has(_client.tool("take_pictures", wrong[0]), wrong[1])
	var small := {"scene": "show/show.tscn", "width": 320, "height": 180, "wait": 0.1}
	var views := [{"name": "game"}, {"name": "top", "position": [0, 4, 0], "look_at": [0, 0, 0]}, {"name": "fitted", "node": "Box"}, {"name": "away", "position": [0, 0, 4], "look_at": [0, 0, 9]}]
	var states := [{"name": "red"}, {"name": "blue", "code": "var box: MeshInstance3D = scene.get_node(\"Box\")\nawait get_tree().process_frame\nbox.mesh.material.albedo_color = Color.BLUE"}]
	var reply: Dictionary = _client.request("tools/call", {"name": "take_pictures", "arguments": small.merged({"views": views, "states": states, "save_as": "before"})}).result
	var output: String = reply.content[0].text
	print("    ", output.replace("\n", "\n    "))
	# Nothing is drawn without a screen, so there only the message is checked.
	if reply.isError and "need a screen" in output:
		print("    No screen: the pictures were not checked")
		_remove(_game.path_join("show"))
		return true
	check(not reply.isError, "pictures taken")
	has(output, "8 picture(s) of res://show/show.tscn, saved as \"before\"")
	has_not(output, "issue(s)")
	eq(output.count("EMPTY"), 2)
	eq(reply.content.size(), 17)
	eq(reply.content[1].text, "red, game")
	var shown := Image.new()
	eq(shown.load_jpg_from_buffer(Marshalls.base64_to_raw(reply.content[2].data)), OK)
	eq(shown.get_size(), Vector2i(320, 180))
	var folder := _game.path_join(".godot/godot_boost/pictures/before")
	for state: Array in [["red", Color.RED], ["blue", Color.BLUE]]:
		for view: String in ["game", "top", "fitted"]:
			eq(Image.load_from_file(folder.path_join("%s_%s.png" % [state[0], view])).get_pixel(160, 90), state[1], "%s %s" % [state[0], view])
	check(not FileAccess.file_exists(OS.get_data_dir().path_join("Godot/app_userdata/%s/save.txt" % _game.get_file())), "the save of the player is not touched")
	# The same scene gives the same pictures, and a change is found where it is.
	has(_client.tool("take_pictures", small.merged({"save_as": "red_game"})), "- game: ")
	has(_client.tool("take_pictures", small.merged({"save_as": "again", "compare_to": "red_game"})), "No visible change.")
	_write("show/show.tscn", scene.replace("mesh = SubResource(\"b\")", "mesh = SubResource(\"b\")\ntransform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 1, 0, 0)"))
	reply = _client.request("tools/call", {"name": "take_pictures", "arguments": small.merged({"save_as": "after", "compare_to": "red_game"})}).result
	has(reply.content[0].text, "Changed in ")
	has(reply.content[0].text, "\"red_game\" is on the left and \"after\" on the right")
	shown.load_jpg_from_buffer(Marshalls.base64_to_raw(reply.content[2].data))
	eq(shown.get_size(), Vector2i(648, 180))
	print("    ", reply.content[0].text.replace("\n", "\n    "))
	# A sequence: the box crosses the picture from the left to the right, one picture every 6 frames of the game.
	_write("show/mover.gd", "extends Node3D\nvar speed := 0.0\nfunc _physics_process(delta: float) -> void:\n\tposition.x += speed * delta\n")
	_write("show/moving.tscn", """[gd_scene format=3]
[ext_resource type="Script" path="res://show/mover.gd" id="1"]
[sub_resource type="StandardMaterial3D" id="m"]
shading_mode = 0
albedo_color = Color(1, 0, 0, 1)
[sub_resource type="StandardMaterial3D" id="n"]
shading_mode = 0
albedo_color = Color(0, 1, 0, 1)
[sub_resource type="BoxMesh" id="b"]
material = SubResource("m")
[sub_resource type="BoxMesh" id="c"]
material = SubResource("n")
size = Vector3(0.5, 0.5, 0.5)
[node name="Show" type="Node3D"]
[node name="Mover" type="Node3D" parent="."]
transform = Transform3D(0, 0, 1, 0, 1, 0, -1, 0, 0, -2, 0, 0)
script = ExtResource("1")
[node name="Box" type="MeshInstance3D" parent="Mover"]
mesh = SubResource("b")
[node name="Nose" type="MeshInstance3D" parent="Mover"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0.5)
mesh = SubResource("c")
[node name="Camera3D" type="Camera3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 4)
""")
	var moving := small.merged({"scene": "show/moving.tscn", "wait": 0, "frames": 5, "every": 0.1, "save_as": "walk", "views": [
		{"name": "game"}, {"name": "front", "node": "Mover", "side": "front"}, {"name": "back", "node": "Mover", "side": "back"}, {"name": "left", "node": "Mover", "side": "left"}],
		"states": [{"code": "scene.get_node(\"Mover\").speed = 10.0"}]}, true)
	reply = _client.request("tools/call", {"name": "take_pictures", "arguments": moving}).result
	output = reply.content[0].text
	print("    ", output.replace("\n", "\n    "))
	has(output, "Each one has 5 frames, 0.100 s apart")
	has_not(output, "issue(s)")
	folder = folder.get_base_dir().path_join("walk")
	var middle := PackedFloat32Array()
	for index in 5:
		var frame := Image.load_from_file(folder.path_join("game/%02d.png" % (index + 1)))
		var used: Array = range(320).filter(func(x: int) -> bool: return frame.get_pixel(x, 90).r > 0.9 or frame.get_pixel(x, 90).g > 0.9)
		middle.append((used[0] + used[-1]) * 0.5 if used else -1.0)
	check(range(1, 5).all(func(i: int) -> bool: return absf(middle[i] - middle[i - 1] - 31.0) < 4.0), "one unit between the frames %s" % middle)
	# It faces +X, and the camera goes along: the nose is seen from the front and the left side, not from behind.
	for index: int in [1, 5]:
		eq(Image.load_from_file(folder.path_join("front/%02d.png" % index)).get_pixel(160, 90), Color(0, 1, 0), "front %d" % index)
		eq(Image.load_from_file(folder.path_join("back/%02d.png" % index)).get_pixel(160, 90), Color.RED, "back %d" % index)
	var beside := Image.load_from_file(folder.path_join("left/01.png"))
	var nose: Array = range(320).filter(func(x: int) -> bool: return beside.get_pixel(x, 90).g > 0.9 and beside.get_pixel(x, 90).r < 0.1)
	check(nose and nose[0] < 160, "from its left, the nose points to the left %s" % [nose])
	eq(Image.load_from_file(folder.path_join("game.png")).get_size(), Vector2i(1304, 368))
	has(_client.tool("take_pictures", moving.merged({"save_as": "walk2", "compare_to": "walk"}, true)), "No visible change.")
	output = _client.tool("take_pictures", moving.merged({"save_as": "walk3", "compare_to": "walk", "states": []}, true))
	has(output, "Changed in frames: 2, 3, 4, 5.")
	has(output, "NOTHING MOVES")
	has(output, "\"walk\" is above and \"walk3\" below it")
	has(_client.tool("take_pictures", small.merged({"views": [{"side": "left"}]})), "side needs a node, and no position")
	has(_client.tool("take_pictures", small.merged({"frames": 24, "states": range(11).map(func(i: int) -> Dictionary: return {"name": str(i)})})), "The limit is 240 in all")
	# Mistakes in the views and in the code are explained.
	has(_client.tool("take_pictures", small.merged({"views": [{"node": "Nope"}]})), "Error: View \"view 1\": there is no node Nope.")
	has(_client.tool("take_pictures", small.merged({"views": [{"node": "Logic"}]})), "Logic has no place in the world")
	output = _client.tool("take_pictures", small.merged({"states": [{"name": "bad", "code": "var a := 1\nnope()"}]}))
	has(output, "Error: The code of the state \"bad\" does not compile.")
	has(output, "code of the state bad:2")
	# 2D: the center of the picture, a node and the zoom.
	_write("show/flat.tscn", """[gd_scene format=3]
[node name="Flat" type="Node2D"]
[node name="Spot" type="Polygon2D" parent="."]
position = Vector2(1000, 500)
color = Color(0, 1, 0, 1)
polygon = PackedVector2Array(-20, -20, 20, -20, 20, 20, -20, 20)
""")
	output = _client.tool("take_pictures", small.merged({"scene": "show/flat.tscn", "save_as": "flat", "views": [
		{"name": "place", "position": [1000, 500]}, {"name": "node", "node": "Spot", "zoom": 4}, {"name": "beside", "node": "Spot", "position": [60, 0]}]}, true))
	has_not(output, "issue(s)")
	folder = folder.get_base_dir().path_join("flat")
	var center := func(view: String, x: int) -> bool: return Image.load_from_file(folder.path_join(view + ".png")).get_pixel(x, 90).g > 0.9
	check(center.call("place", 160) and not center.call("place", 200), "the place is in the center")
	check(center.call("node", 160) and center.call("node", 220), "the zoom makes it larger")
	check(center.call("beside", 100) and not center.call("beside", 160), "the distance from the node counts")
	_remove(_game.path_join("show"))
	return true


func test_z8f_measure_performance() -> bool:
	_write("cost/many.gd", """extends Node3D
@export var is_shared := false
func _ready() -> void:
	FileAccess.open("user://save.txt", FileAccess.WRITE).store_string("x")
	var mesh := BoxMesh.new()
	mesh.material = StandardMaterial3D.new()
	for i in 50:
		var box := MeshInstance3D.new()
		box.mesh = mesh if is_shared else mesh.duplicate()
		box.position = Vector3(i % 10 - 5, i / 10 - 2, 0)
		add_child(box)
func _process(_delta: float) -> void:
	OS.delay_usec(3000)
func _physics_process(_delta: float) -> void:
	OS.delay_usec(6000)
""")
	var scene := """[gd_scene format=3]
[ext_resource type="Script" path="res://cost/many.gd" id="1"]
[node name="Many" type="Node3D"]
script = ExtResource("1")
[node name="Camera3D" type="Camera3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 12)
[node name="Light" type="DirectionalLight3D" parent="."]
"""
	_write("cost/many.tscn", scene)
	for wrong: Array in [
		[{"scene": "nope.tscn"}, "Scene not found"], [{"compare_to": "before"}, "There are no measures called \"before\". Available: none"],
		[{"save_as": "../x"}, "save_as is used as a file name"], [{"save_as": "a", "compare_to": "a"}, "must be different"],
		[{"views": [{"side": "left"}]}, "side needs a node, and no position"], [{"frames": 2}, "Invalid value for \"frames\""],
	]:
		has(_client.tool("measure_performance", wrong[0]), wrong[1])
	var job := {"scene": "cost/many.tscn", "width": 320, "height": 180, "wait": 0.1, "frames": 30, "save_as": "before",
		"views": [{"name": "game"}, {"name": "away", "position": [0, 0, 12], "look_at": [0, 0, 20]}]}
	var output := _client.tool("measure_performance", job)
	print("    ", output.replace("\n", "\n    "))
	if "need a screen" in output:
		print("    No screen: nothing was measured")
		_remove(_game.path_join("cost"))
		return true
	has_not(output, "issue(s)")
	var cells := func(text: String, view: String) -> Array:
		for line in text.split("\n"):
			if line.begins_with("| %s |" % view):
				return Array(line.split("|")).map(func(c: String) -> String: return c.strip_edges())
		return range(9).map(func(_i: int) -> String: return "")
	var time := func(text: String, label: String) -> float: return text.get_slice(label, 1).to_float()
	var game: Array = cells.call(output, "game")
	eq([game[4], game[6], game[7]], ["50", "50", "600"])
	eq(cells.call(output, "away")[4], "0")
	has(output, "- Visible MeshInstance3D: 50, with 50 different meshes and 1 different materials")
	# Each time goes to the part of the game that takes it.
	var process: float = time.call(output, "timers: ")
	var physics: float = time.call(output, "_physics_process(): ")
	check(process >= 3.0 and process < 5.5, "time of _process() %s" % process)
	check(physics >= 6.0 and physics < 9.0, "time of _physics_process() %s" % physics)
	check(time.call(output, "navigation engines: ") < 2.0, "time of the engine")
	check(not FileAccess.file_exists(OS.get_data_dir().path_join("Godot/app_userdata/%s/save.txt" % _game.get_file())), "the save of the player is not touched")

	_write("cost/many.tscn", scene.replace("script = ExtResource(\"1\")", "script = ExtResource(\"1\")\nis_shared = true"))
	output = _client.tool("measure_performance", job.merged({"save_as": "after", "compare_to": "before", "views": [{"name": "game"}, {"name": "new", "node": "Camera3D"}]}, true))
	print("    ", output.replace("\n", "\n    "))
	# Only Forward+ draws copies together.
	eq(cells.call(output, "game")[4], "50 → 1 (-98%)" if "forward_plus" in output else "50")
	has(output, "50, with 50 → 1 (-98%) different meshes")
	has(output, "Not in \"before\": new.")
	has(output, " ≈ ")
	has_not(output, "CAREFUL")
	has(_client.tool("measure_performance", job.merged({"width": 400, "save_as": "wide", "compare_to": "before"}, true)), "CAREFUL: \"before\" was measured with another size")
	has(_client.tool("measure_performance", job.merged({"states": [{"name": "bad", "code": "nope()"}]}, true)), "code of the state bad:1")
	# 2D, in several states.
	output = _client.tool("measure_performance", {"scene": "scenes/main.tscn", "width": 320, "height": 180, "wait": 0, "frames": 30, "states": [{"name": "full"}, {"name": "empty", "code": "for child in scene.get_children():\n\tchild.free()"}]})
	has(output, "| full, game |")
	has(output, "State empty:")
	has(output, "- Nodes: 1\n")
	# A game that goes to another scene while it is measured says so, and the next state starts again.
	output = _client.tool("measure_performance", job.merged({"views": [], "states": [{"name": "leaves", "code": "get_tree().create_timer(0.3, false).timeout.connect(get_tree().change_scene_to_file.bind(\"res://scenes/prop.tscn\"))"}, {"name": "stays"}]}, true))
	has(output.get_slice("State leaves:", 1).get_slice("State stays:", 0), "CAREFUL: the game changed to another scene")
	has_not(output.get_slice("State stays:", 1), "CAREFUL")
	has(output.get_slice("State stays:", 1), "- Nodes: 53")
	_remove(_game.path_join("cost"))
	return true


func test_z6d_project_health() -> bool:
	_client.tool("import_project")
	var output := _client.tool("project_health")
	has_not(output, "ERROR")
	_write("look/hero_card.gd", "class_name HeroCard\nextends Resource\nconst SKIN := preload(\"skin.tres\")\n# const OLD := preload(\"res://look/old.gd\")\n")
	_write("look/old.gd", "extends Node\nvar icon := load(\"res://look/old.svg\")\n")
	_write("look/tool.gd", "extends SceneTree\n")
	_write("look/hook.gd", "extends Node\n")
	_write(".hook.json", "{\"script\": \"res://look/hook.gd\"}")
	_write("look/test_look.gd", "extends Node\n")
	_write("look/menu.gd", "extends Node\nvar card: HeroCard\nfunc level(number: int) -> Resource:\n\treturn load(\"res://look/levels/level_%d.tscn\" % number)\nfunc sound() -> Resource:\n\treturn load(\"res://look/sounds\".path_join(\"beep.tres\"))\n")
	_write("look/skin.tres", "[gd_resource type=\"ImageTexture\" format=3]\n[ext_resource type=\"Texture2D\" path=\"res://look/big.png\" id=\"1\"]\n[resource]\nmetadata/a = ExtResource(\"1\")\n")
	_write("look/sounds/beep.tres", "[gd_resource type=\"Resource\" format=3]\n[resource]\n")
	_write("look/levels/level_1.tscn", "[gd_scene format=3]\n[node name=\"Level\" type=\"Node\"]\n")
	_write("look/menu.tscn", "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://look/menu.gd\" id=\"1\"]\n[node name=\"Menu\" type=\"Node\"]\nscript = ExtResource(\"1\")\n")
	_write("look/old.svg", "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"4\" height=\"4\"><rect width=\"4\" height=\"4\"/></svg>")
	_write("look/notes.md", "See old.gd")
	_write("look/quad.gltf", JSON.stringify({"asset": {"version": "2.0"}, "scenes": [{"nodes": [0, 1]}], "scene": 0, "nodes": [{"mesh": 0}, {"mesh": 0}],
		"meshes": [{"primitives": [{"attributes": {"POSITION": 0}}]}],
		"accessors": [{"bufferView": 0, "componentType": 5126, "count": 6, "type": "VEC3", "min": [0, 0, 0], "max": [1, 1, 0]}],
		"bufferViews": [{"buffer": 0, "byteLength": 72}],
		"buffers": [{"byteLength": 72, "uri": "data:application/octet-stream;base64," + Marshalls.raw_to_base64(PackedFloat32Array([0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0, 1, 0]).to_byte_array())}]}))
	Image.create_empty(300, 200, false, Image.FORMAT_RGBA8).save_png(_game.path_join("look/big.png"))
	has(_client.tool("project_health", {"paths": ["look"]}), "Run import_project first")
	_client.tool("import_project")
	output = _client.tool("project_health", {"paths": ["look"]})
	for expected in [
		"Looked at 13 file(s).",
		"- res://look/old.gd, 0.1 kB, named in a document", "- res://look/menu.tscn, ", "- res://look/quad.gltf, ",
		"Used only by the files above",
		"- res://look/levels: 1 file(s), named in res://look/menu.gd",
		"- res://look/big.png: 300 x 200, 240.0 kB, not compressed", "- res://look/quad.gltf: 4 triangles",
		"- res://look/menu.tscn: 240.", "  - res://look/big.png 240.0 kB, through menu.gd > hero_card.gd > skin.tres",
	]:
		has(output, expected.replace("240.0 kB", "0.2 MB").replace("menu.tscn: 240.", "menu.tscn: 0.2 MB in 5 file(s)"))
	# Tests and tools are started by a person or by a hidden file, and the file that only a comment names is not used.
	for unexpected in ["test_look.gd", "hook.gd", "tool.gd", "ERROR"]:
		has_not(output, unexpected)
	print("    ", output.replace("\n", "\n    "))
	output = _client.tool("project_health", {"paths": ["look"], "max_texture": 256, "max_triangles": 4, "limit": 1})
	for expected in ["Textures larger than 256 px on a side (1)", "Models: none has more than 4 triangles.", "… and "]:
		has(output, expected)
	# A use in another folder counts, also by UID.
	var uid := _read("look/old.gd.uid").strip_edges()
	_write("rooms/user.gd", "extends Node\nvar old := load(\"%s\")\n" % uid)
	has_not(_client.tool("project_health", {"paths": ["look"]}), "- res://look/old.gd, ")
	has(_client.tool("project_health", {"paths": ["look/menu.gd"]}), "Error: Not a folder")
	has(_client.tool("project_health", {"paths": ["../x"]}), "outside the project")
	DirAccess.remove_absolute(_game.path_join(".hook.json"))
	for path in ["look", "rooms"]:
		_remove(_game.path_join(path))
	return true


func test_z8c2_export_project() -> bool:
	has(_client.tool("export_project"), "Error: The project has no export presets.")
	# The preset in the skill must work as written there. Checking needs no export templates.
	var skill := FileAccess.get_file_as_string("res://addons/godot_boost/skills/godot-export/SKILL.md")
	var preset := RegEx.create_from_string("(?s)```ini\\n(.+?)\\n```").search(skill.replace("\r", "")).get_string(1) + "\n"
	_write("export_presets.cfg", preset)
	_write("docs/plan.md", "plan")
	_write("words/list.txt", "included by the filter")
	_write("words/list.dat", "not a resource")
	_write("build/game.exe", "earlier build")
	var output := _client.tool("export_project", {"run_seconds": 2})
	for expected in [
		"Checked the preset \"Windows\" with a temporary pack.", "scenes/ 3", "words/ 1", "Hidden files in it, which the game rarely needs: .godot-boost.json, .mcp.json\n", "\n- docs/ 1 (the whole folder)", "\n- words/ 1: words/list.dat",
		"Largest: ", "it ran for 2s and was stopped", "hero ready 7",
	]:
		has(output, expected)
	has_not(output, "Cannot open file")
	has_not(output, "godot_boost/ ")
	eq(_read("build/game.exe"), "earlier build")
	check(not FileAccess.file_exists(_game.path_join(".godot/godot_boost/export_check.pck")), "the temporary pack is removed")
	# What the filters leave out by mistake shows up, although the file is still in the project.
	_write("export_presets.cfg", preset.replace("docs/*", "docs/*, scenes/prop.tscn"))
	output = _client.tool("export_project", {"run_seconds": 2})
	has(output, "\n- scenes/ 1: scenes/prop.tscn")
	has(output, "res://scenes/prop.tscn")
	# With the plugin enabled, the addon and its files stay out.
	var project := _read("project.godot")
	_write("project.godot", project + "\n[editor_plugins]\n\nenabled=PackedStringArray(\"res://addons/godot_boost/plugin.cfg\")\n")
	output = _client.tool("export_project", {"run_seconds": 0})
	has(output, "Files of the project in it: ")
	has_not(output, "Hidden files")
	_write("project.godot", project)
	has(_client.tool("export_project", {"preset": "Mac"}), "Error: There is no preset \"Mac\". Available: Windows")
	_write("export_presets.cfg", preset.replace("build/game.exe", ""))
	has(_client.tool("export_project", {"mode": "release"}), "Error: The preset \"Windows\" has no export_path.")
	_write("export_presets.cfg", preset + preset.replace("preset.0", "preset.1").replace("name=\"Windows\"", "name=\"Demo\""))
	has(_client.tool("export_project"), "Error: Choose a preset. Available: Windows, Demo")
	for path in ["export_presets.cfg", "docs", "words", "build"]:
		_remove(_game.path_join(path))
	return true


func test_z8d_run_tests() -> bool:
	# Without GUT, the tool is not offered.
	has(_client.tool("run_tests"), "Unknown tool")
	# Stands in for GUT, which is not part of this repository. It prints what it was asked to run.
	_write("addons/gut/gut_cmdln.gd", """extends SceneTree
func _init() -> void:
	var path := ""
	for argument in OS.get_cmdline_args():
		if argument.begins_with("-gconfig="):
			path = argument.trim_prefix("-gconfig=")
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for script: String in config.tests:
		print("\\n", script, "\\n* test_one\\n    [Failed]:  ", config.unit_test_name, "|", config.pre_run_script, "|", config.dirs, "\\n      at line 3")
		print("User: ", OS.get_user_data_dir(), " ", DirAccess.get_files_at("user://").size())
		FileAccess.open("user://left.txt", FileAccess.WRITE).store_string("x")
	print("= Run Summary")
	quit(1)
""")
	eq(_client.request("tools/list").result.tools.size(), 18)
	has(_client.tool("run_tests"), "Error: No test scripts found.")
	_write("checks/test_a.gd", "extends Node\n")
	_write("checks/helper.gd", "extends Node\n")
	_write("checks/deep/test_b.gd", "extends Node\n")
	_write(".gutconfig.json", "{\"dirs\": [\"res://checks\"], \"pre_run_script\": \"res://pre.gd\"}")
	var output := _client.tool("run_tests", {"filter": "one"})
	has(output, "FAILED: 0 passed, 1 failed, in 1 of 1 script(s).")
	has(output, "res://checks/test_a.gd: test_one\n  one|res://pre.gd|[]\n    at line 3")
	# A folder passed by hand includes the ones inside it.
	has(_client.tool("run_tests", {"paths": ["checks"]}), "in 2 of 2 script(s)")
	has(_client.tool("run_tests", {"paths": ["checks/deep/test_b.gd"]}), "in 1 of 1 script(s)")
	has(_client.tool("run_tests", {"repeat": 3}), "Failed in 3 of 3 runs.")
	has_not(output, "User: ")
	# In parallel, each process starts with an empty user:// folder, which is gone afterwards.
	output = _client.tool("run_tests", {"paths": ["checks"], "parallel": 2, "output": true, "repeat": 2})
	has(output, "FAILED: 0 of 2 run(s) passed, with 2 test(s) each.")
	for id in ["0", "1"]:
		var line := RegEx.create_from_string("User: .*/godot_boost/user_data/%s/.* 0\\n" % id)
		eq(line.search_all(output + "\n").size(), 2, "own folder of process " + id)
		check(not DirAccess.dir_exists_absolute(_game.path_join(".godot/godot_boost/user_data").path_join(id)), "the folder was removed")
	# The server's own folder is back in use.
	has_not(_client.tool("run_gdscript", {"code": "print(OS.get_user_data_dir())"}), "godot_boost/user_data")
	has(_client.tool("run_tests", {"paths": ["missing.gd"]}), "Error: Not a GDScript file")
	has(_client.tool("run_tests", {"paths": ["../x"]}), "outside the project")
	# What did not change since it passed is left out. The stand-in fails only the scripts that say so.
	_write("addons/gut/gut_cmdln.gd", """extends SceneTree
func _init() -> void:
	var path := ""
	for argument in OS.get_cmdline_args():
		if argument.begins_with("-gconfig="):
			path = argument.trim_prefix("-gconfig=")
	var failed := false
	for script: String in JSON.parse_string(FileAccess.get_file_as_string(path)).tests:
		print("\\n", script, "\\n* test_one")
		if "FAIL" in FileAccess.get_file_as_string(script):
			failed = true
			print("    [Failed]:  no")
	print("= Run Summary")
	quit(int(failed))
""")
	_remove(_game.path_join("checks"))
	_write(".gutconfig.json", "{\"dirs\": [\"res://checks\"]}")
	_write("doors/door.gd", "class_name TestedDoor\nextends Node\n")
	_write("doors/door.tscn", "[gd_scene format=3]\n[ext_resource type=\"Script\" path=\"res://doors/door.gd\" id=\"1\"]\n[node name=\"Door\" type=\"Node\"]\nscript = ExtResource(\"1\")\n")
	_write("doors/keys/iron.json", "{}")
	_write("doors/house.tscn", "[gd_scene format=3]\n[ext_resource type=\"PackedScene\" path=\"res://doors/door.tscn\" id=\"1\"]\n[node name=\"House\" type=\"Node\"]\n[node name=\"Door\" parent=\".\" instance=ExtResource(\"1\")]\n")
	_write("checks/test_door.gd", "extends Node\nvar door: TestedDoor\n")
	_write("checks/test_house.gd", "extends Node\nvar house := load(\"res://doors/house.tscn\")\n")
	_write("checks/test_keys.gd", "extends Node\nvar keys := \"res://doors/keys/%s.json\"\n")
	_write("checks/test_math.gd", "extends Node\n")
	var ran := func(mode: String) -> String:
		var text := _client.tool("run_tests", {"changed": mode})
		return text if not "script(s)." in text else text.get_slice("script(s).", 0).get_slice(", in ", 1).strip_edges() + text.get_slice("script(s).", 1)
	has(ran.call("all"), "4 of 4")
	has(ran.call("all"), "OK: nothing to run. Of 4 test script(s), 4 passed with the files as they are now.")
	_write("doors/door.gd", "class_name TestedDoor\nextends Node\nvar x := 1\n")
	output = ran.call("near")
	has(output, "1 of 1")
	has(output, "2 can be affected by what changed since they passed (doors/door.gd), 2 passed with the files as they are now")
	has(output, "The other 1 are NOT known to pass")
	has(ran.call("near"), "Nothing ran: no file changed since the last run.")
	output = ran.call("all")
	has(output, "1 of 1")
	has_not(output, "NOT known")
	# A new file in a folder that a script names, a script that changed, and a document.
	_write("doors/keys/gold.json", "{}")
	_write("doors/NOTES.md", "x")
	has(ran.call("all"), "1 can be affected by what changed since they passed (doors/keys/gold.json)")
	_write("checks/test_math.gd", "extends Node\n# FAIL\n")
	has(ran.call("all"), "(checks/test_math.gd)")
	# The one that failed runs again, although nothing changed.
	has(ran.call("near"), "1 failed in their last run")
	_write("checks/test_math.gd", "extends Node\n")
	has(ran.call("all"), "1 of 1")
	# A run with a filter does not count as a complete one.
	_write("doors/door.gd", "class_name TestedDoor\nextends Node\n")
	_client.tool("run_tests", {"filter": "one"})
	has(ran.call("all"), "2 of 2")
	# The settings and a removed file count for all.
	DirAccess.remove_absolute(_game.path_join("doors/keys/gold.json"))
	has(ran.call("all"), "4 of 4")
	_remove(_game.path_join("doors"))
	_remove(_game.path_join("checks"))
	_write(".gutconfig.json", "{ nope")
	has(_client.tool("run_tests"), "Error: .gutconfig.json is not valid JSON")
	_remove(_game.path_join("addons/gut"))
	return true


func test_z9_server_exits_and_leaves_no_noise() -> bool:
	eq(_client.noise, PackedStringArray())
	var data_dir := _client.tool("run_gdscript", {"code": "print(OS.get_user_data_dir())"})
	check(_client.stop(), "server exits when its input closes")
	if data_dir.ends_with(_game.get_file()):
		_remove(data_dir)
	return true


func test_z9b_uninstall() -> bool:
	_write("CLAUDE.md", "# Mine\n\n" + _read("CLAUDE.md"))
	var output := _install(["--uninstall"])
	has(output, "Removed .godot-boost.json")
	has_not(output, "Warning")
	has(_read("CLAUDE.md"), "# Mine")
	for path in ["CLAUDE.md", "AGENTS.md", ".mcp.json", ".cursor/mcp.json", ".codex/config.toml"]:
		if FileAccess.file_exists(_game.path_join(path)):
			has_not(_read(path), "godot-boost")
	check(not DirAccess.dir_exists_absolute(_game.path_join(".agents")), ".agents removed")
	eq(_read(".claude/skills/godot-performance/SKILL.md"), "mine")
	has(_read(".ai/rules/naming.md"), "Autoloads are nouns.")
	has(_install([]), "Choose one or more agents")
	return true


# Helpers


func _ping(id: int) -> String:
	return JSON.stringify({"jsonrpc": "2.0", "id": id, "method": "ping"})

func check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("    FAILED: ", label)


func eq(actual: Variant, expected: Variant, label := "") -> void:
	check(actual == expected, "%s\n      expected: %s\n      actual:   %s" % [label, expected, actual])


func has(text: String, part: String) -> void:
	check(part in text, "missing \"%s\" in:\n%s" % [part, text.left(1500)])


func has_not(text: String, part: String) -> void:
	check(not part in text, "unexpected \"%s\" in:\n%s" % [part, text.left(1500)])


func _install(agents: PackedStringArray) -> String:
	var output := []
	OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", _game,
			"-s", "res://addons/godot_boost/server/install.gd", "--"]) + agents, output, true)
	return output[0]


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(_game.path_join(path))


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_game.path_join(path).get_base_dir())
	FileAccess.open(_game.path_join(path), FileAccess.WRITE).store_string(text)


func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for file in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(file), to.path_join(file))
	for dir in DirAccess.get_directories_at(from):
		_copy(from.path_join(dir), to.path_join(dir))


func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for file in dir.get_files():
		dir.remove(file)
	for sub in dir.get_directories():
		_remove(path.path_join(sub))
	DirAccess.remove_absolute(path)
