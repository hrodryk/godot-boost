---
name: godot-saving
description: Save and load a Godot game safely, and keep the world as the player left it, for any kind of game. Use when adding or changing saves, checkpoints, save slots or settings files, when doors, items, enemies or other objects must stay changed after leaving a level or restarting, when changing what an existing save contains, or when progress is lost, reset, duplicated or does not load.
---

# Saving and a persistent world

A save outlives the version of the game that wrote it. Losing one costs the player hours, so three things matter more than the format: writing never destroys the last good save, old saves keep loading, and objects are found again by an id that never changes.

## 1. Learn what exists

1. Call `get_rules` with the paths, and read what the design documents say about saving: when it happens, and what the player loses by failing or quitting.
2. Search the scripts for `user://`, `FileAccess`, `ConfigFile` and `ResourceSaver`. If the project already saves, extend its pattern and format instead of adding a second one.
3. Find out whether anyone already has saves, such as players or testers. If so, their files must keep loading. Ask when you cannot tell.
4. Do not open, change or delete the files in `user://` that the user plays with. Work on a copy, or on another path.

## 2. Decide what to store

Store facts, not nodes: "this door is open", not the rotation of the door. Everything that can be worked out from other values stays out, because the two copies will disagree one day.

| Fact | Store | Do not store |
|---|---|---|
| Where the player continues | the id of the level and of the spawn point | a raw position, unless the player can save anywhere |
| Items, upgrades, quests | the id of each one, with its count or step | the `Resource`, its path, its name on screen |
| Changed objects | the id of the object, and what changed | objects that are still as the level made them |
| Objects made while playing | a kind from a table in the game, with position and values | the path of a scene |

- A stored position can end up inside a wall after the level changes. If it is needed, check it when loading, and fall back to the nearest spawn point.
- An id that the game no longer knows must not stop the load. Skip it with a warning, and use the start of the level for a missing spawn point.
- Decide with the design how long each change lasts: for good, until a reset such as a rest or a new day, or only while the level is loaded. Changes of the second kind also go in the save. Otherwise quitting becomes a way to reset them, or to keep them.
- Save the reward and the change that gave it together, in the same file. If they are apart, a crash between them duplicates the item or loses it.

## 3. Choose the format

Use JSON through `JSON.from_native` and `JSON.to_native`. Every value returns with its type. Plain JSON changes these without an error:

| Written | Read back from plain JSON |
|---|---|
| `int` | `float`, and inexact above 2^53 |
| `StringName`, and keys that are numbers | `String` |
| `Vector2`, `Vector3`, `Color`, packed arrays | text |

If the project already uses plain JSON, keep it, and convert each value explicitly when loading.

- Do not load saves with `load()` or `ResourceLoader`, and do not allow objects in `FileAccess.get_var` or `JSON.to_native`. A resource file can contain a script, so a save that a player downloads could run code.
- For the same reason, never pass a path from a save to `load()`. Look its id up in a table of the game.
- Encryption does not stop cheating, because the key is inside the game, and it makes damaged saves harder to examine. Use it only if the user asks.

## 4. Write and read one file safely

A crash or a full disk during a write leaves half a file. So write to a second file, read it back, and only then put it in place, keeping the previous save as a backup:

```gdscript
class_name SaveFile
extends RefCounted
## One save on disk. A failed write never destroys the last good save, and a
## save from a newer version of the game is never overwritten.

enum Status { OK, RESTORED_BACKUP, MISSING, DAMAGED, TOO_NEW }

## Raise it when the content changes, and add a step to _migrate().
const VERSION: int = 1

var status: Status = Status.MISSING
var data: Dictionary = {}


static func write(path: String, content: Dictionary) -> Error:
	var current: Status = _read_one(path).status
	if current == Status.TOO_NEW:
		return ERR_UNAVAILABLE
	var error: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return error
	var text: String = JSON.stringify({"version": VERSION, "data": JSON.from_native(content)}, "", true, true)
	var file: FileAccess = FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored: bool = file.store_string(text)
	file.close()
	if not stored or FileAccess.get_file_as_string(path + ".new") != text:
		return ERR_FILE_CANT_WRITE
	# Only a good save may replace the backup.
	if current == Status.OK:
		error = DirAccess.rename_absolute(path, path + ".old")
		if error != OK:
			return error
	return DirAccess.rename_absolute(path + ".new", path)


static func read(path: String) -> SaveFile:
	var save: SaveFile = _read_one(path)
	if save.status in [Status.MISSING, Status.DAMAGED]:
		var backup: SaveFile = _read_one(path + ".old")
		if backup.status == Status.OK:
			backup.status = Status.RESTORED_BACKUP
			return backup
	return save


## Removes the backup too, or the deleted save would come back from it.
static func delete(path: String) -> void:
	for file: String in [path, path + ".old", path + ".new"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


static func _read_one(path: String) -> SaveFile:
	var save: SaveFile = SaveFile.new()
	if not FileAccess.file_exists(path):
		return save
	save.status = Status.DAMAGED
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return save
	var root: Dictionary = json.data
	if not root.get("version") is float:
		return save
	var version: int = int(root["version"])
	if version > VERSION:
		save.status = Status.TOO_NEW
		return save
	var content: Variant = JSON.to_native(root.get("data"))
	if content is Dictionary:
		save.data = content
		_migrate(save.data, version)
		save.status = Status.OK
	return save


## Brings the content of an older version up to date, one step per version.
@warning_ignore("unused_parameter")
static func _migrate(content: Dictionary, from: int) -> void:
	pass
```

What the game does with each result:

- **Missing**: a new game.
- **Backup restored**: continue, and tell the player that the last save was damaged.
- **Damaged, too new**: say so, and do not start a new game by itself, because its first save would replace the file. Let the player choose.
- **An error from writing**: show it. A game that silently stops saving is the worst case.

### When the content changes

Adding a value needs no new version if loading uses `data.get("name", default)` and the default is right for an old save. Renaming, removing or changing the meaning of a value does. Raise the version and add a step:

```gdscript
static func _migrate(content: Dictionary, from: int) -> void:
	if from < 2:
		# Version 2 renamed "gold".
		content["coins"] = content.get("gold", 0)
		content.erase("gold")
```

Never edit or remove a step that has been released, because a player can skip versions. Before changing the content, keep a save of the current version as a test file (step 8).

## 5. Keep the world as the player left it

Levels come and go, so their changes live in an autoload that stays. Objects ask it for their state, and do not know about files. Register this script as `World` in the project settings, or add the same functions to the autoload that the project already has for this:

```gdscript
extends Node
## What the player changed, in every level, loaded or not.

## Where the player continues, what they carry, and other facts about the game.
var progress: Dictionary = {}

var _lasting: Dictionary[StringName, Dictionary] = {}
var _until_reset: Dictionary[StringName, Dictionary] = {}


## Empty if the object is still as the level made it.
func get_state(id: StringName) -> Dictionary:
	return _until_reset.get(id, _lasting.get(id, {}))


func set_state(id: StringName, state: Dictionary) -> void:
	if id.is_empty():
		push_error("An object without an id cannot be saved.")
		return
	_lasting[id] = state


## For changes that a rest, a new day or a similar event undoes.
func set_state_until_reset(id: StringName, state: Dictionary) -> void:
	if id.is_empty():
		push_error("An object without an id cannot be saved.")
		return
	_until_reset[id] = state


## Load the level again after this, so that its objects read their state.
func reset_temporary_states() -> void:
	_until_reset.clear()


func start_new_game() -> void:
	progress = {}
	_lasting.clear()
	_until_reset.clear()


func save_game(path: String) -> Error:
	return SaveFile.write(path, {"progress": progress, "lasting": _lasting, "until_reset": _until_reset})


## Changes nothing if there is no save that can be used.
func load_game(path: String) -> SaveFile.Status:
	var save: SaveFile = SaveFile.read(path)
	if save.status in [SaveFile.Status.OK, SaveFile.Status.RESTORED_BACKUP]:
		progress = save.data.get("progress", {})
		_lasting.assign(save.data.get("lasting", {}))
		_until_reset.assign(save.data.get("until_reset", {}))
	return save.status
```

Load the game first and the level afterwards, because objects read their state when they enter the tree. When the player fails and returns to the last save, do the same: load, then load the level again. Otherwise the world keeps changes that the save does not have.

An object that changes:

```gdscript
extends Node
## Something that the player opens once.

## The player opened it now. Connect the sound, the animation and the reward here.
signal opened

## Unique in the whole game. Never change it after a release, because saves refer to it.
@export var id: StringName

var is_open: bool = false


func _init() -> void:
	add_to_group(&"persistent")


func _ready() -> void:
	if World.get_state(id).get("open", false):
		_show_open()


func open() -> void:
	if is_open:
		return
	_show_open()
	World.set_state(id, {"open": true})
	opened.emit()


## At once, without sound, animation or reward: it also runs when loading.
func _show_open() -> void:
	is_open = true
```

- Restoring and changing are two paths. Most bugs come from mixing them: rewards given again at each load, or all the doors of a level sounding when it starts.
- Restore everything that the change affects: the collision, the navigation, the light, and the object that the door was hiding. For an animation, jump to its end.
- Something that was picked up or destroyed calls `queue_free()` in `_ready()`.
- Do not use the node path or name as the id. Both change when someone reorganizes the scene.
- Set the id on each instance in the level, and leave it empty in the scene of the object. Start it with the name of the level, such as `harbor_gate`.
- For objects created while playing, one node in the level keeps the list under its own id, and creates them again when it loads. In generated levels, save the seed, and build ids from the place in the generation, not from a random number.

## 6. Find missing and repeated ids

Copying an object in the editor copies its id, and then opening one door opens two. Run this with `run_gdscript` after editing levels, with the folder of the levels, not of the objects:

```gdscript
extends Node

const LEVELS: String = "res://levels"
const GROUP: StringName = &"persistent"
const ID: StringName = &"id"

var _places: Dictionary[StringName, String] = {}
var _problems: int = 0


func run() -> void:
	_check_folder(LEVELS)
	var ids: Array = _places.keys().map(func(id: StringName) -> String: return String(id))
	ids.sort()
	print("%d ids, %d problems\n%s" % [ids.size(), _problems, "\n".join(ids)])


func _check_folder(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() in ["tscn", "scn"]:
			# Outside the tree, so that the level does not start.
			var level: Node = (load(folder.path_join(file)) as PackedScene).instantiate()
			_check_node(level, level, file)
			level.free()
	for child in DirAccess.get_directories_at(folder):
		_check_folder(folder.path_join(child))


func _check_node(node: Node, level: Node, file: String) -> void:
	if node.is_in_group(GROUP):
		var place: String = "%s %s" % [file, level.get_path_to(node)]
		var id: StringName = node.get(ID)
		if id.is_empty():
			_problems += 1
			print("NO ID: ", place)
		elif id in _places:
			_problems += 1
			print("REPEATED: %s in %s and %s" % [id, _places[id], place])
		else:
			_places[id] = place
	for child in node.get_children():
		_check_node(child, level, file)
```

Put everything that a save refers to in the group, also spawn points and checkpoints, or the script does not see it. Change the group and the property if the project has its own names. Compare the list with the one from before your change: an id that disappeared was renamed or removed, and old saves still have it. A renamed one needs a step in the migration.

## 7. When to save, slots and settings

- Save at moments when the state is simple: a checkpoint, a change of level, after a reward that matters. Avoid saving during a fall, a fight or a cutscene, unless the design wants it.
- `NOTIFICATION_WM_CLOSE_REQUEST` arrives when the player closes the window, but not when the game calls `get_tree().quit()`, so save before calling it. On phones the system can end the game without a warning, so save at `NOTIFICATION_APPLICATION_PAUSED`. Neither arrives in a crash, so do not depend only on them.
- Give each slot its own file, such as `user://saves/slot_1.json`. Put what the menu shows, such as the level and the play time, in the progress. Ask the player before replacing or deleting a slot.
- Keep settings such as volume and controls in their own `ConfigFile`, not in the save. They belong to the computer, and must survive a new game.
- The folder of `user://` comes from the name of the project, or from `application/config/custom_user_dir_name` when `use_custom_user_dir` is on. Changing any of these makes every save disappear for the player. Warn the user before that.
- On the web, `OS.is_userfs_persistent()` tells whether the browser keeps the files. If not, tell the player.
- If saving causes a visible pause, measure it first. Usually too much is being stored.

## 8. Check

1. Check the file handling with `run_gdscript`. It writes to its own folder, not over the player's saves:

```gdscript
var path: String = "user://save_check/slot.json"
var first: Dictionary = {"count": 3, "id": &"gate", "place": Vector3(1.5, 0.0, -2.0), "seed": 9007199254740993}
var second: Dictionary = {"count": 4}
var put: Callable = func(text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
SaveFile.delete(path)
print("no save: ", SaveFile.read(path).status == SaveFile.Status.MISSING)
print("writes: ", SaveFile.write(path, first) == OK)
print("same values and types: ", var_to_str(SaveFile.read(path).data) == var_to_str(first))
print("writes again: ", SaveFile.write(path, second) == OK and SaveFile.read(path).data == second)
var text: String = FileAccess.get_file_as_string(path)
put.call(text.left(text.length() / 2))
var restored: SaveFile = SaveFile.read(path)
print("half a file uses the backup: ", restored.status == SaveFile.Status.RESTORED_BACKUP and restored.data == first)
print("the backup survives the next save: ", SaveFile.write(path, second) == OK and SaveFile.read(path + ".old").data == first)
put.call('{"version": 9999, "data": {}}')
print("a newer save is refused: ", SaveFile.read(path).status == SaveFile.Status.TOO_NEW)
print("and not overwritten: ", SaveFile.write(path, first) != OK and "9999" in FileAccess.get_file_as_string(path))
SaveFile.delete(path)
print("deleted: ", SaveFile.read(path).status == SaveFile.Status.MISSING)
DirAccess.remove_absolute(path.get_base_dir())
```

2. Keep one save of each released version in the folder of the tests, and load all of them in a test. This is the only proof that old saves work.
3. Test each kind of object: change it, save, start a new game, load, and create the level again. It must be changed, and must not have sent its signal. Then load twice, and check that nothing was given twice.
4. Only the running game may use the real path. Let the main scene or the menu pass it, so that tests, tools and a level opened by itself save nothing or use another folder.
5. Run the script of step 6.
6. Tell the user what to try: change something, leave the level and return. Then save, close the game, and continue. Last, close the window in the middle of an action. Say where the save is, and whether saves from before your change still load.
