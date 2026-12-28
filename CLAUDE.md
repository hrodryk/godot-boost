# Godot Boost

This repository is the Godot Boost addon itself. The code is in `addons/godot_boost`, and the tests are in `tests`.

- The addon must need nothing besides Godot: no Node, Python or other runtime. It supports Godot 4.5 and later.
- The Godot Boost tools leave this addon out of project-wide results. Pass the folder explicitly: `check_scripts` with `["addons/godot_boost", "tests"]`.
- Run the tests after every change. The two groups can run at the same time, each in its own copy of the project:

  ```sh
  godot --headless --path . -s res://tests/run.gd -- unit
  godot --headless --path . -s res://tests/run.gd -- integration
  ```

- The guidelines block below and `.claude/skills` are generated. Edit their sources in `addons/godot_boost/guidelines` and `addons/godot_boost/skills`, then install again.
- Add user-visible changes to `CHANGELOG.md`. Copy README changes that matter to users into `addons/godot_boost/README.md`.

<godot-boost-guidelines>
# Godot Boost guidelines

This project uses **Godot 4.6**. Godot 3 code and many older Godot 4 examples do not work here.

## Tools

The `godot-boost` MCP server runs the project's own Godot. Prefer its tools over guessing:

- `project_info`: start here in a new session. Check it before inventing an autoload, input action, layer or class.
- `search_docs`: the class reference for the installed version. Look up any method, property or signal you are not sure about.
- `scene_tree`: read a scene's structure before writing code that uses its nodes.
- `check_scripts`: run it on the scripts you edited, before saying the work is done.
- `run_project`: confirm that the change works at run time. Compiling is not enough.
- `read_logs`: read it first when the user reports a crash or error.
- `run_gdscript`: try a small piece of code in the project.

## Project files

- Never edit `.godot/` or `*.import`. Godot generates them, and `.godot/` stays out of version control.
- Follow the project's existing folder structure, naming and patterns before applying a general rule.
- Use `res://` for project files and `user://` for saves and settings. `res://` is read-only in exported games.
- The editor can overwrite scenes and `project.godot` that are open. After editing them, tell the user to reload.
- Change a `.tscn` by hand only for small edits. Keep IDs unique, and declare each `ext_resource` before it is used.

## Design

- Build with small scenes and composition. Call down to children, and emit signals up to parents.
- Use an autoload only for state or services that the whole game needs.
- Use a custom `Resource` for data such as items, stats and levels. Loaded resources are shared, so duplicate one before changing it for a single instance.
- Put movement and physics queries in `_physics_process()`, and visuals in `_process()`. Multiply by `delta` where the API expects an amount per frame.
- `move_and_slide()` takes no arguments and already applies `delta` to `velocity`.
- Read input through Input Map actions, not key codes. Use `_unhandled_input()` for gameplay so the UI can consume events first.
- Free nodes with `queue_free()`. Check `is_instance_valid()` before using a node that may be gone.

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

## Since Godot 4.6

- For 3D inverse kinematics, use an `IKModifier3D` node such as `TwoBoneIK3D`, `FABRIK3D` or `CCDIK3D`, not the deprecated `SkeletonIK3D`.
- `Control.grab_focus(true)` takes focus without showing the focus outline. Use it when focusing after a mouse click.
- Nodes in `.tscn` files can have a `unique_id`. Keep the existing ones, and never copy one to another node.
- `load_steps` is no longer written in scene files. Its absence is not an error.
- New 3D projects use Jolt Physics. Existing ones keep their setting, so check `project_info` before tuning physics.

## Since Godot 4.5

- Use `@abstract` on base classes and on methods that subclasses must implement. Abstract methods have no body.
- Functions can take a variable number of arguments: `func log_all(...args: Array) -> void:`.
- `Resource.duplicate_deep()` gives control over how nested resources are copied.
- `Control.mouse_behavior_recursive` and `Control.focus_behavior_recursive` disable input for a whole UI branch.
- `FoldableContainer` is a built-in collapsible container.

## Since Godot 4.4

- Dictionaries can be typed: `var prices: Dictionary[StringName, int] = {}`.
- Scripts and shaders have a `.uid` file beside them. Commit it, and move or rename it together with its script. Do not write one by hand.
- `FileAccess.store_*` methods return a `bool`. Check it when saving.
- `@export_tool_button("Label")` adds an Inspector button to a `@tool` script.

## Since Godot 4.3

- `TileMap` is deprecated. Use one `TileMapLayer` node per layer; its methods take no layer argument.
- `Parallax2D` replaces `ParallaxBackground` and `ParallaxLayer`.

## Project rules

This project records its own conventions in `.ai/rules`. They take precedence over the general guidelines above.

- Before editing files, call `get_rules` with their paths and follow what it returns.
- When the user corrects you, or states a convention that should last, record it with `record_rule`: a glob for the files it covers, a short title, and the rule in one or two sentences. Do not record one-off requests, secrets, or anything these guidelines already say.
- To propose rules from the existing code, use the `godot-infer-conventions` skill.

Recorded rules:

- `addons/godot_boost/{guidelines,skills}/**`: Generic guidance (`.ai/rules/generic-guidance.md`)
</godot-boost-guidelines>
