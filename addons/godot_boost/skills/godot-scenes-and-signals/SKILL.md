---
name: godot-scenes-and-signals
description: Structure Godot scenes and connect nodes with signals. Use when creating or editing .tscn files, adding nodes, wiring signals, instancing scenes, choosing between signals, groups and autoloads, or fixing null node references.
---

# Scenes and signals

## Before you start

1. Run `scene_tree` on the scene. Add `expand` to see inside the scenes it instances, `layout` for positions and sizes, and `node` to show one branch of a large scene.
2. Run `project_info` with section `classes` to find existing base classes and signals.

## Choose how nodes communicate

| Situation | Use |
|---|---|
| A parent controls its child | Call the method directly |
| A child reports to its parent or siblings | A signal, connected by the parent |
| One node affects many of the same kind | A group and `get_tree().call_group()` |
| Distant systems share an event | A signal on an autoload, if the project already has an event bus |

A scene should run on its own with F6. If it needs something from outside, expose it with `@export`, and report a missing value with `_get_configuration_warnings()` in a `@tool` script.

## Signals

```gdscript
class_name Health
extends Node

signal health_changed(current: int, maximum: int)
signal died

@export var maximum: int = 100
var current: int


func _ready() -> void:
	current = maximum


func damage(amount: int) -> void:
	if current == 0:
		return
	current = maxi(current - amount, 0)
	health_changed.emit(current, maximum)
	if current == 0:
		died.emit()
```

```gdscript
@onready var health: Health = %Health


func _ready() -> void:
	health.died.connect(_on_died)
	health.health_changed.connect(_on_health_changed.bind("player"))
```

- `bind()` adds its values **after** the signal's own arguments.
- Use `CONNECT_ONE_SHOT` for a connection that should fire once.
- Connecting the same method twice is an error. Check whether the scene file already has the connection.
- A connection ends when either object is freed. A connection from an autoload to a lambda that captures a freed node still fails, so connect a method instead.

## Order of callbacks

- `_enter_tree()` runs from parent to child. `_ready()` runs from child to parent, so a parent can use its children in `_ready()`.
- A child that needs its parent to be ready can `await owner.ready`, but only if the owner is not ready yet. Check `owner.is_node_ready()` first, or the wait never ends.
- Set properties on an instance **before** `add_child()` when its `_ready()` reads them. Set `global_position` **after** it.

## Creating instances

```gdscript
@export var bullet_scene: PackedScene


func shoot() -> void:
	var bullet := bullet_scene.instantiate() as Bullet
	bullet.direction = facing
	get_tree().current_scene.add_child(bullet)
	bullet.global_position = %Muzzle.global_position
```

Inside a physics callback such as `body_entered`, change the tree or collision shapes with `call_deferred()` or `set_deferred()`.

## Editing a .tscn by hand

```
[gd_scene format=3]

[ext_resource type="Script" path="res://player/player.gd" id="1_player"]

[sub_resource type="CircleShape2D" id="CircleShape2D_body"]
radius = 8.0

[node name="Player" type="CharacterBody2D"]
script = ExtResource("1_player")

[node name="Shape" type="CollisionShape2D" parent="."]
shape = SubResource("CircleShape2D_body")

[node name="Muzzle" type="Marker2D" parent="Shape"]
unique_name_in_owner = true

[node name="Sensor" type="Area2D" parent="."]

[node name="Shape" type="CollisionShape2D" parent="Sensor"]
shape = SubResource("CircleShape2D_body")

[connection signal="area_entered" from="Sensor" to="." method="_on_sensor_area_entered"]
```

- The root has no `parent`. Its children use `parent="."`, and deeper nodes use a path without the root's name.
- Order the file: `ext_resource`, `sub_resource`, `node`, `connection`.
- A `connection` needs a `from` node that exists in the scene and a method that exists in the script. Godot opens a scene with a wrong `from` without an error, and the signal is never connected.
- Leave out `uid` on an `ext_resource` you add. Never invent one.

## Verify

Run `scene_tree` to confirm the structure, `check_scripts` on the scripts and `check_scenes` on the scenes, then `run_project` with the scene's path.

## "Null instance" errors

1. Compare the path in the code with `scene_tree`.
2. Check whether the code runs before `_ready()`, for example in a setter called while the scene loads.
3. Check whether the node was already freed.
4. Check whether the script was created with `.new()`, which creates no child nodes. Use the scene's `instantiate()`.
