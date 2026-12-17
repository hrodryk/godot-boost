## GDScript

- Type everything: `var speed: float = 200.0`, `func hit(amount: int) -> void:`, `Array[Enemy]`. Use `:=` only when the type is obvious on that line.
- Order a script: `@tool`, `class_name`, `extends`, signals, enums, constants, `@export` variables, other variables, `@onready` variables, built-in callbacks, public methods, private methods.
- Use `snake_case` for files, functions and variables, `PascalCase` for classes and nodes, `CONSTANT_CASE` for constants, and a leading `_` for private members. Indent with tabs.
- Name signals in the past tense, as in `health_changed`.
- Reference nodes with `@export var target: Node2D` or `@onready var label: Label = %Label`. Avoid long paths such as `$"../../UI/Label"`.

Godot 3 syntax to avoid:

| Do not write | Write |
|---|---|
| `yield(obj, "done")` | `await obj.done` |
| `obj.connect("done", self, "_on_done")` | `obj.done.connect(_on_done)` |
| `emit_signal("done", x)` | `done.emit(x)` |
| `export var`, `onready var` | `@export var`, `@onready var` |
| `setget` | `var x: int: set = _set_x` |
| `scene.instance()` | `scene.instantiate()` |
| `KinematicBody2D`, `Spatial` | `CharacterBody2D`, `Node3D` |
| `Tween.new()` as a node | `create_tween()` |
| `File.new()`, `Directory.new()` | `FileAccess.open()`, `DirAccess.open()` |
| `rand_range()` | `randf_range()`, `randi_range()` |
| `OS.get_ticks_msec()` | `Time.get_ticks_msec()` |
