# Godot Boost guidelines

This project uses **Godot {{version}}**. Godot 3 code and many older Godot 4 examples do not work here.

## Tools

The `godot-boost` MCP server runs the project's own Godot. Prefer its tools over guessing:

- `project_info`: start here in a new session. Check it before inventing an autoload, input action, layer or class.
- `search_docs`: the class reference for the installed version. Look up any method, property or signal you are not sure about.
- `scene_tree`: read a scene's structure before writing code that uses its nodes.
- `check_scripts`: run it on the scripts you edited, before saying the work is done.
- `check_scenes`: run it on the scenes you edited, and on the whole project after renaming a file, node, exported variable or method that scenes use.
- `build_room` and `check_level`: for 3D levels. The first one writes a room made of blocks with its openings. The second one says what can be reached and draws a map. Run it after changing a level, and to understand one that exists.
- `import_project`: run it after adding or replacing images, sounds, models or other files, before using them.
- `export_project`: check a build before anyone receives it. It finds files that the exported game misses and the editor does not.
- `project_health`: use it when the game is large, loads slowly or needs a cleanup. Confirm with the user before deleting what it lists as unused.
- `take_pictures`: look at a scene, from the views and in the states that matter. Take them before and after a visible change, and compare. Use it instead of writing a script for pictures. With `frames`, it shows a movement frame by frame.
- `measure_performance`: what a scene costs to draw and to run. Measure before and after you add models, lights, effects or many objects, and compare.
- `run_project`: confirm that the change works at run time. Compiling is not enough.
- `read_logs`: read it first when the user reports a crash or error.
- `run_gdscript`: try a small piece of code in the project.

## Skills

This project has skills with detailed instructions for specific kinds of work. Before you start a task, compare it with the descriptions of the available skills, and load each one that fits, even if you think you already know how to do it. Do not wait until you are stuck. When the work moves into another area, check again.

## Project files

- Never edit `.godot/` or `*.import`. Godot generates them, and `.godot/` stays out of version control.
- When a change makes a document of the project wrong, such as the design document or the README, correct it in the same task. Ask before you change what it says the game should be.
- Follow the project's existing folder structure, naming and patterns before applying a general rule.
- Use `res://` for project files and `user://` for saves and settings. `res://` is read-only in exported games.
- The editor can overwrite scenes and `project.godot` that are open. After editing them, tell the user to reload.
- Change a `.tscn` by hand only for small edits, or when a skill explains how to write it. Keep IDs unique, and declare each `ext_resource` before it is used.

## Design

- Build with small scenes and composition. Call down to children, and emit signals up to parents.
- Use an autoload only for state or services that the whole game needs.
- Use a custom `Resource` for data such as items, stats and levels. Loaded resources are shared, so duplicate one before changing it for a single instance.
- Put movement and physics queries in `_physics_process()`, and visuals in `_process()`. Multiply by `delta` where the API expects an amount per frame.
- `move_and_slide()` takes no arguments and already applies `delta` to `velocity`.
- Read input through Input Map actions, not key codes. Use `_unhandled_input()` for gameplay so the UI can consume events first.
- Free nodes with `queue_free()`. Check `is_instance_valid()` before using a node that may be gone.
