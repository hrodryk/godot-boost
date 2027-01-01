extends RefCounted
## The MCP tools: their definitions and implementations. Results starting with "Error:" are reported as failures.

const Project := preload("project.gd")
const SceneTreeText := preload("scene_tree.gd")
const Output := preload("output.gd")
const Runner := preload("runner.gd")
const Docs := preload("docs.gd")
const Rules := preload("rules.gd")
const Gut := preload("gut.gd")
const Installer := preload("installer.gd")
const SceneCheck := preload("scene_check.gd")
const Importer := preload("importer.gd")
const Exporter := preload("exporter.gd")
const Health := preload("health.gd")
const Pictures := preload("pictures.gd")
const Performances := preload("performance.gd")
const Room := preload("room.gd")
const Level := preload("level.gd")
const RULE_TOOLS: PackedStringArray = ["get_rules", "record_rule"]

const READ_ONLY := {"readOnlyHint": true, "openWorldHint": false}
const EXECUTES := {"readOnlyHint": false, "destructiveHint": true, "openWorldHint": true}

## Shared by the tools that look at a scene.
const VIEWS := {"type": "array", "default": [], "description": "Where to look from. Omit to use the game's camera. A view with only a name uses it too", "items": {"type": "object", "properties": {
	"name": {"type": "string", "default": "", "description": "Used in the file name"},
	"node": {"type": "string", "default": "", "description": "Look at this node, by its path from the scene root. Without position, the camera is placed so that it fits in the picture. In a sequence, the camera goes along with it"},
	"side": {"type": "string", "enum": ["", "front", "back", "left", "right", "top"], "default": "", "description": "3D, with node: see it straight from its own front, back, left, right or top. Its front is +Z, as in imported models, so choose the model and not a body that faces -Z"},
	"position": {"type": "array", "items": {"type": "number"}, "default": [], "description": "3D: [x, y, z] of the camera. 2D: [x, y] of the center of the picture. With node, it is the distance from the node"},
	"look_at": {"type": "array", "items": {"type": "number"}, "default": [], "description": "3D: the [x, y, z] that the camera points at"},
	"zoom": {"type": "number", "default": 1.0, "description": "2 shows things twice as large, and 0.5 shows more around them. In 3D, only for a node without position"},
}}}
const STATES := {"type": "array", "default": [], "description": "Situations to show. Each one loads the scene again and is taken from every view", "items": {"type": "object", "properties": {
	"name": {"type": "string", "default": "", "description": "Used in the file name"},
	"code": {"type": "string", "default": "", "description": "GDScript statements that prepare it, after _ready(). The variable scene is the scene root, e.g. scene.get_node(\"Lamp\").visible = false. await works"},
}}}

const DEFINITIONS: Array[Dictionary] = [
	{
		"name": "project_info",
		"description": "Describes this Godot project. 'overview': engine version, autoloads, input actions, layers, addons, scenes. 'input': actions with their bindings. 'classes': every class_name with its base class, file and signals.",
		"annotations": READ_ONLY,
		"inputSchema": {"type": "object", "properties": {
			"section": {"type": "string", "enum": ["overview", "input", "classes"], "default": "overview"},
			"filter": {"type": "string", "default": "", "description": "Only entries containing this text (input and classes)"},
		}},
	},
	{
		"name": "search_docs",
		"description": "Searches the class reference of the exact Godot version this project uses: classes, methods, properties, signals, enums, annotations. Use it before relying on an API from memory. For a task, pass two or three queries: the API name you expect, and the task in other words. Covers the API only, not the manual's tutorials.",
		"annotations": READ_ONLY,
		"inputSchema": {"type": "object", "properties": {
			"queries": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Names or English keywords, e.g. ['CharacterBody2D.move_and_slide', 'tween parallel']"},
			"class_name": {"type": "string", "default": "", "description": "Returns a full class overview with all member signatures"},
			"limit": {"type": "integer", "minimum": 1, "maximum": 20, "default": 5, "description": "Results per query"},
		}},
	},
	{
		"name": "scene_tree",
		"description": "Shows the node tree of a .tscn file: types, scripts, unique names (%), groups, instanced scenes, signal connections, and the nodes that come from an inherited scene. Use layout to understand or change a level. Reads the saved file, so nodes added by code do not appear.",
		"annotations": READ_ONLY,
		"inputSchema": {"type": "object", "required": ["path"], "properties": {
			"path": {"type": "string", "description": "e.g. res://scenes/player.tscn"},
			"properties": {"type": "boolean", "default": false, "description": "Include the properties saved on each node"},
			"layout": {"type": "boolean", "default": false, "description": "Include position, rotation, scale and size"},
			"expand": {"type": "boolean", "default": false, "description": "Show the nodes inside instanced scenes too. Use it with node in large scenes"},
			"node": {"type": "string", "default": "", "description": "Show only this node and what is below it, e.g. CrawlerRoom or Player/Visual"},
		}},
	},
	{
		"name": "build_room",
		"description": "Writes the floor, walls and ceiling of a rectangular 3D room made of blocks into a scene, and cuts the openings in its walls. Use it instead of calculating the position of each piece by hand. Call it again with the same room name to change the room: its pieces are replaced, and everything else in the scene stays.",
		"annotations": {"readOnlyHint": false, "destructiveHint": true, "openWorldHint": false},
		"inputSchema": {"type": "object", "required": ["scene", "room", "corner", "size"], "properties": {
			"scene": {"type": "string", "description": "The .tscn to change. It is created if it does not exist"},
			"room": {"type": "string", "description": "Name of the Node3D that holds the pieces, e.g. Library. It is created if it does not exist"},
			"parent": {"type": "string", "default": ".", "description": "Node of the scene that holds the room"},
			"corner": {"type": "array", "items": {"type": "number"}, "description": "[x, y, z] of the corner inside the room with the lowest numbers: its west and north side, on top of the floor. North is -z. Measured from the room's node, which is at 0 when the tool creates it"},
			"size": {"type": "array", "items": {"type": "number"}, "description": "[x, y, z] of the free space inside, where y is the height"},
			"openings": {"type": "array", "default": [], "description": "Doorways, windows and passages", "items": {"type": "object", "required": ["side", "at", "width"], "properties": {
				"side": {"type": "string", "enum": ["north", "south", "west", "east"]},
				"at": {"type": "number", "description": "Center of the opening, as a position: x in the north and south walls, z in the others"},
				"width": {"type": "number", "minimum": 0.01},
				"height": {"type": "number", "minimum": 0, "default": 0, "description": "0 goes up to the top of the wall"},
				"bottom": {"type": "number", "minimum": 0, "default": 0, "description": "Distance from the floor, for a window"},
			}}},
			"sides": {"type": "array", "items": {"type": "string"}, "default": ["north", "south", "west", "east"], "description": "Walls to make. Leave out the one that the room next to it already has"},
			"wall": {"type": "number", "minimum": 0.01, "default": 0.5, "description": "Thickness of the walls, which are outside of size"},
			"floor": {"type": "number", "minimum": 0, "default": 0.5, "description": "Thickness of the floor. 0 makes none"},
			"ceiling": {"type": "number", "minimum": 0, "default": 0, "description": "Thickness of the ceiling. 0 makes none"},
			"block": {"type": "string", "default": "", "description": "The project's scene for a block, with its origin in the center and an exported size: Vector3. Omit to use CSGBox3D"},
			"floor_properties": {"type": "string", "default": "", "description": "More properties for the floor, one on each line, written as in a .tscn, e.g. color = Color(0.5, 0.5, 0.5, 1)"},
			"wall_properties": {"type": "string", "default": "", "description": "The same, for the walls and the ceiling"},
		}},
	},
	{
		"name": "check_level",
		"description": "Measures a 3D level by its collision shapes: what a body of the given size can reach from the start by walking, dropping and jumping, how long and how tight the way to each goal is, places without a way back, ground that is not reached, edges with nothing below and blocks that flicker. Draws a map from above in text. Use it after building or changing a level, and to understand one that exists. The level starts for a moment without a window, with an empty user:// folder.",
		"annotations": EXECUTES,
		"inputSchema": {"type": "object", "required": ["scene", "start"], "properties": {
			"scene": {"type": "string"},
			"start": {"type": "string", "description": "Node where the body starts, by its path from the scene root, or a position such as 0, 0, 15"},
			"goals": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Nodes or positions that it has to get to, such as doors, items and exits"},
			"without": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Nodes to take out first, such as a door that the player can open"},
			"node": {"type": "string", "default": "", "description": "Measure only the space around this node, such as one room. The start has to be inside"},
			"body_radius": {"type": "number", "minimum": 0.05, "maximum": 50, "default": 0.5},
			"body_height": {"type": "number", "minimum": 0.1, "maximum": 100, "default": 1.8},
			"step_height": {"type": "number", "minimum": 0, "maximum": 20, "default": 0, "description": "The highest step that the body climbs without jumping. move_and_slide() alone climbs none"},
			"max_slope": {"type": "number", "minimum": 0, "maximum": 89, "default": 45, "description": "Degrees"},
			"jump_height": {"type": "number", "minimum": 0, "maximum": 100, "default": 0},
			"jump_distance": {"type": "number", "minimum": 0, "maximum": 200, "default": 0, "description": "The longest jump on flat ground, from edge to edge"},
			"min_width": {"type": "number", "minimum": 0, "default": 0, "description": "Reports the places narrower than this on the way to the goals"},
			"min_height": {"type": "number", "minimum": 0, "default": 0},
			"mask": {"type": "integer", "minimum": 1, "maximum": 4294967295, "default": 4294967295, "description": "Collision layers of the scenery, as a number. Characters and rigid bodies are always left out"},
			"cell": {"type": "number", "minimum": 0.05, "maximum": 10, "default": 0.25, "description": "Distance between measures, in meters. Smaller is more exact and slower"},
			"map": {"type": "boolean", "default": true},
			"seconds": {"type": "number", "minimum": 1, "maximum": 600, "default": 120, "description": "Time limit"},
		}},
	},
	{
		"name": "check_scripts",
		"description": "Compiles GDScript files with Godot and reports errors with file and line. Understands autoloads and class_name, unlike `godot --check-only`. Run it after editing scripts. Autoloads are started during the check.",
		"annotations": {"readOnlyHint": false, "destructiveHint": false, "openWorldHint": false},
		"inputSchema": {"type": "object", "properties": {
			"paths": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Files or folders. Omit to check the whole project except addons"},
		}},
	},
	{
		"name": "check_scenes",
		"description": "Loads and instantiates scenes with Godot and reports what is broken: missing files, repeated or undeclared IDs, scripts with errors, saved properties that do not exist, exported nodes whose path leads nowhere, and signal connections to a missing node or method. Godot ignores several of these in silence. Run it after editing a .tscn by hand, or after renaming files, nodes, exported variables or methods. _ready() does not run, but autoloads, _init() and setters do.",
		"annotations": {"readOnlyHint": false, "destructiveHint": false, "openWorldHint": false},
		"inputSchema": {"type": "object", "properties": {
			"paths": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Scenes or folders. Omit to check the whole project except addons"},
			"seconds": {"type": "number", "minimum": 1, "maximum": 600, "default": 180, "description": "Time limit"},
		}},
	},
	{
		"name": "import_project",
		"description": "Imports new and changed files, such as images, sounds and models, as the editor does when it gets focus. Lists what was imported and what failed, with the errors. Also registers new class_names and creates the .uid files of new scripts. Run it after adding or replacing files, before a scene or script uses them.",
		"annotations": {"readOnlyHint": false, "destructiveHint": false, "openWorldHint": false},
		"inputSchema": {"type": "object", "properties": {
			"seconds": {"type": "number", "minimum": 1, "maximum": 1800, "default": 300, "description": "Time limit"},
		}},
	},
	{
		"name": "export_project",
		"description": "Exports the game with one of the presets in export_presets.cfg, lists which files went in and which were left out, and starts the result for a few seconds with an empty user:// folder. The default mode only checks: it makes a temporary pack, needs no export templates and replaces nothing. The release and debug modes write to the export_path of the preset, and replace the build that is there.",
		"annotations": EXECUTES,
		"inputSchema": {"type": "object", "properties": {
			"preset": {"type": "string", "default": "", "description": "Name of the preset. Can be omitted when there is only one"},
			"mode": {"type": "string", "enum": ["check", "release", "debug"], "default": "check"},
			"seconds": {"type": "number", "minimum": 1, "maximum": 3600, "default": 600, "description": "Time limit for exporting"},
			"run_seconds": {"type": "number", "minimum": 0, "maximum": 60, "default": 5, "description": "How long to run the result. 0 does not start it"},
		}},
	},
	{
		"name": "project_health",
		"description": "Looks at the whole project for files that nothing uses, the largest textures and models, and the scenes that load the most with them, and through which files. Only reads: it changes nothing and runs no code of the project. Use it when the game loads slowly, uses much memory or is large, and for cleaning up. A file listed as unused can still be opened by a name that code builds, so confirm before deleting it.",
		"annotations": READ_ONLY,
		"inputSchema": {"type": "object", "properties": {
			"paths": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Folders to report on. Omit for the whole project except addons. Uses in other folders always count"},
			"max_texture": {"type": "integer", "minimum": 0, "default": 0, "description": "List every texture with a side above this many pixels, if the project has such a limit. 0 lists the largest ones"},
			"max_triangles": {"type": "integer", "minimum": 0, "default": 0, "description": "List every model with more triangles than this, if the project has such a limit. 0 lists the largest ones"},
			"limit": {"type": "integer", "minimum": 1, "maximum": 500, "default": 20, "description": "Most files to show in each list"},
		}},
	},
	{
		"name": "run_project",
		"description": "Runs the game, or one scene, for a few seconds and returns its output with runtime errors summarized. Headless by default, so nothing is rendered.",
		"annotations": EXECUTES,
		"inputSchema": {"type": "object", "properties": {
			"scene": {"type": "string", "default": "", "description": "Scene to run instead of the main scene"},
			"seconds": {"type": "number", "minimum": 1, "maximum": 300, "default": 10},
			"headless": {"type": "boolean", "default": true, "description": "Set to false to open a window the user can play in"},
		}},
	},
	{
		"name": "take_pictures",
		"description": "Takes pictures of a scene and returns them: from the game's camera or from views that you choose, in 2D or 3D, and in different states. Use it to see how a level, a model, a light or a screen looks, and to compare before and after a change: call it with save_as \"before\", make the change, then call it with save_as \"after\" and compare_to \"before\". With frames, each picture is a sequence that shows a movement, such as an animation or an effect. A window opens for a moment and closes by itself. The game starts with an empty user:// folder, so saves are not touched.",
		"annotations": EXECUTES,
		"inputSchema": {"type": "object", "properties": {
			"scene": {"type": "string", "default": "", "description": "Scene to load instead of the main scene"},
			"views": VIEWS,
			"states": STATES,
			"wait": {"type": "number", "minimum": 0, "maximum": 60, "default": 1, "description": "Seconds of the game between the code and the pictures. The game is paused while they are taken"},
			"frames": {"type": "integer", "minimum": 1, "maximum": 24, "default": 1, "description": "More than 1 takes a sequence: this many frames in each picture. The first is taken after wait, so use wait 0 to see an action that the code of the state starts"},
			"every": {"type": "number", "minimum": 0.016, "maximum": 10, "default": 0.1, "description": "Seconds of the game between the frames of a sequence. For a whole animation, its length divided by the number of frames"},
			"width": {"type": "integer", "minimum": 64, "maximum": 3840, "default": 1280},
			"height": {"type": "integer", "minimum": 64, "maximum": 2160, "default": 720},
			"save_as": {"type": "string", "default": "latest", "description": "Name of this set of pictures. Replaces an earlier set with the same name"},
			"compare_to": {"type": "string", "default": "", "description": "Name of an earlier set with the same views and states. Shows both side by side and says where they differ"},
			"seconds": {"type": "number", "minimum": 1, "maximum": 600, "default": 120, "description": "Time limit"},
		}},
	},
	{
		"name": "measure_performance",
		"description": "Measures how much a scene costs, from the game's camera or from views that you choose, and in different states: time of the graphics card, draw calls, triangles, video memory, and time of the scripts and physics. Use it before and after a change that adds models, materials, lights, effects or many objects: call it with save_as \"before\", make the change, then call it with save_as \"after\" and compare_to \"before\". A window opens for a moment and closes by itself. Do nothing else on the computer meanwhile, or the times change. The game starts with an empty user:// folder, so saves are not touched.",
		"annotations": EXECUTES,
		"inputSchema": {"type": "object", "properties": {
			"scene": {"type": "string", "default": "", "description": "Scene to load instead of the main scene"},
			"views": VIEWS,
			"states": STATES,
			"wait": {"type": "number", "minimum": 0, "maximum": 60, "default": 1, "description": "Seconds of the game between the code and the measures. The game is paused while the views are measured, and then runs to measure its scripts and physics"},
			"frames": {"type": "integer", "minimum": 30, "maximum": 1000, "default": 120, "description": "Frames to measure in each view, and again with the game running"},
			"width": {"type": "integer", "minimum": 64, "maximum": 3840, "default": 1280, "description": "Use the size in which the game is played: the cost of the pixels depends on it"},
			"height": {"type": "integer", "minimum": 64, "maximum": 2160, "default": 720},
			"save_as": {"type": "string", "default": "latest", "description": "Name of these measures. Replaces earlier ones with the same name"},
			"compare_to": {"type": "string", "default": "", "description": "Name of earlier measures with the same scene, size, views and states. Shows both"},
			"seconds": {"type": "number", "minimum": 1, "maximum": 600, "default": 120, "description": "Time limit"},
		}},
	},
	{
		"name": "run_tests",
		"description": "Runs the project's GUT tests headless and reports only what failed, with file and line. Also names the test scripts that did not run, which GUT skips without failing. Uses .gutconfig.json. Run it after changing code that has tests.",
		"annotations": EXECUTES,
		"inputSchema": {"type": "object", "properties": {
			"paths": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Test files or folders. Omit to run them all"},
			"filter": {"type": "string", "default": "", "description": "Only tests whose name contains this text"},
			"seconds": {"type": "number", "minimum": 1, "maximum": 600, "default": 120, "description": "Time limit, for all the runs together"},
			"repeat": {"type": "integer", "minimum": 1, "maximum": 50, "default": 1, "description": "Runs the tests this many times and counts the failures of each. Use it, with paths or filter, for a test that fails only sometimes"},
			"parallel": {"type": "integer", "minimum": 1, "maximum": 16, "default": 1, "description": "Divides the test scripts among this many processes, e.g. 4 to run the whole suite sooner. Each one has its own empty user:// folder, but they share res://"},
			"changed": {"type": "string", "enum": ["", "near", "all"], "default": "", "description": "Leaves out the scripts that passed before and whose files did not change since then. all: every other script. near: only those closest to the changed files, for a quick answer while you work. Run all before the work is done"},
			"output": {"type": "boolean", "default": false, "description": "Also show what the tests print, even when they pass. Use it to read values that tests measure"},
		}},
	},
	{
		"name": "read_logs",
		"description": "Reads the game's logs: runs the user started from the editor, and the last run_project. Use errors_only to find the last errors.",
		"annotations": READ_ONLY,
		"inputSchema": {"type": "object", "properties": {
			"lines": {"type": "integer", "minimum": 1, "maximum": 1000, "default": 100},
			"errors_only": {"type": "boolean", "default": false},
			"run": {"type": "integer", "minimum": 0, "default": 0, "description": "0 = latest run, 1 = the one before it"},
		}},
	},
	{
		"name": "run_gdscript",
		"description": "Runs GDScript inside the project, headless and with autoloads available. Pass plain statements (await works; `return value` prints the value) or a full script with a run() method. The code runs with full access to files, so avoid changing project data unless asked.",
		"annotations": EXECUTES,
		"inputSchema": {"type": "object", "required": ["code"], "properties": {
			"code": {"type": "string"},
			"seconds": {"type": "number", "minimum": 1, "maximum": 300, "default": 30, "description": "Time limit"},
		}},
	},
	{
		"name": "get_rules",
		"description": "Returns this project's own rules for the given files, from .ai/rules. Call it before editing files and follow the result. Without paths, lists every rule.",
		"annotations": READ_ONLY,
		"inputSchema": {"type": "object", "properties": {
			"paths": {"type": "array", "items": {"type": "string"}, "default": [], "description": "Files you are about to edit, e.g. ['scenes/player/player.gd']"},
		}},
	},
	{
		"name": "record_rule",
		"description": "Records a lasting convention of this project in .ai/rules, so future sessions follow it. Use it when the user corrects you or states how things are done here. Not for one-off requests or secrets.",
		"annotations": {"readOnlyHint": false, "destructiveHint": false, "openWorldHint": false},
		"inputSchema": {"type": "object", "required": ["glob", "title", "note"], "properties": {
			"glob": {"type": "string", "description": "Files the rule covers, relative to the project: * within a folder, ** across folders. E.g. scenes/enemies/**/*.gd"},
			"title": {"type": "string", "description": "Short name. Reusing a title adds the note to that rule"},
			"note": {"type": "string", "description": "The rule, in one or two sentences"},
		}},
	},
]

var _docs: Docs


## The tools to offer. The rule tools are left out when the user turned project rules off, and
## run_tests when the project does not have GUT.
static func definitions() -> Array[Dictionary]:
	var rules := Installer.rules_enabled()
	var gut := Gut.is_installed()
	return DEFINITIONS.filter(func(d: Dictionary) -> bool:
		return (rules or not d.name in RULE_TOOLS) and (gut or d.name != "run_tests"))


## Returns {text, is_error}, and images when the tool has pictures to show.
func call_tool(name: String, arguments: Dictionary) -> Dictionary:
	for definition in definitions():
		if definition.name == name:
			var args := arguments.duplicate()
			var problem := _validate(definition.inputSchema, args)
			var result: Variant = "Error: " + problem if problem else call("_" + name, args)
			var text: String = result.text if result is Dictionary else result
			return {"text": text, "is_error": text.begins_with("Error:"), "images": result.images if result is Dictionary else []}
	return {"text": "Error: Unknown tool \"%s\"." % name, "is_error": true}


## Fills in defaults and returns a message for the first invalid argument.
func _validate(schema: Dictionary, args: Dictionary) -> String:
	for key: String in args:
		if not schema.properties.has(key):
			return "Unknown argument \"%s\". Available: %s" % [key, ", ".join(schema.properties.keys())]
	for key: String in schema.properties:
		var rule: Dictionary = schema.properties[key]
		if args.get(key) == null:
			if key in schema.get("required", []):
				return "Missing argument \"%s\"." % key
			args[key] = rule.default
			continue
		var value: Variant = args[key]
		var valid := true
		match rule.type:
			"string":
				valid = value is String and (not rule.has("enum") or value in rule.enum)
			"boolean":
				valid = value is bool
			"array":
				valid = value is Array
				if valid and rule.items.type == "object":
					for index: int in value.size():
						var problem := _validate(rule.items, value[index]) if value[index] is Dictionary else "Expected an object."
						if problem:
							return "%s, item %d: %s" % [key, index + 1, problem]
				elif valid:
					valid = value.all(func(item: Variant) -> bool:
						return item is String if rule.items.type == "string" else item is float or item is int)
			"number", "integer":
				valid = (value is float or value is int) and value >= rule.get("minimum", -INF) and value <= rule.get("maximum", INF)
				if valid and rule.type == "integer":
					args[key] = int(value)
		if not valid:
			return "Invalid value for \"%s\". Expected %s" % [key, JSON.stringify(rule)]
	return ""


func _project_info(args: Dictionary) -> String:
	var info := Project.load_info()
	var filter: String = args.filter
	if args.section == "input":
		var bindings := PackedStringArray()
		for input: Dictionary in info.inputs:
			if filter.is_empty() or input.action.containsn(filter):
				bindings.append("- %s: %s" % [input.action, ", ".join(input.events) if input.events else "(no events)"])
		return "\n".join(bindings) if bindings else "No matching custom input actions. The built-in ui_* actions are always available."
	if args.section == "classes":
		var found := PackedStringArray()
		for c in Project.list_classes(true):
			if filter.is_empty() or ("%s %s %s" % [c.name, c.extends, c.path]).containsn(filter):
				var line := "- %s extends %s (%s)" % [c.name, c.extends, c.path]
				found.append(line + ("\n    signals: " + "; ".join(c.signals) if c.signals else ""))
		if found.size() > 150:
			found = found.slice(0, 150) + PackedStringArray(["… and %d more. Use filter to narrow the list." % (found.size() - 150)])
		return "\n".join(found) if found else "No matching classes."

	var engine: String = Engine.get_version_info().string
	if not engine.begins_with(info.version):
		engine += " WARNING: the project targets " + info.version
	var autoloads: Array = info.autoloads.map(func(a: Dictionary) -> String:
		return "%s = %s%s" % [a.name, a.path, "" if a.singleton else " (no global name)"])
	var addons: Array = info.addons.map(func(a: Dictionary) -> String:
		return "%s %s in addons/%s%s" % [a.name, a.version, a.dir, "" if a.enabled else " (not enabled)"])
	var layers: Array = info.layers.map(func(l: Dictionary) -> String: return "%s = %s" % [l.key, l.name])
	var actions: Array = info.inputs.map(func(i: Dictionary) -> String: return i.action)
	var scenes := Project.list_files(["tscn"])
	return "\n".join([
		"Project: %s (%s)" % [info.name, ProjectSettings.globalize_path("res://")],
		"Targets Godot %s, renderer %s, 3D physics %s" % [info.version, info.renderer, info.physics_3d],
		"Running Godot: %s (%s)" % [engine, OS.get_executable_path()],
		"Main scene: %s" % (info.main_scene if info.main_scene else "not set"),
		"Scripts: %d GDScript, %d C#" % [Project.list_files(["gd"]).size(), Project.list_files(["cs"]).size()],
		"Autoloads:" + _bullets(autoloads),
		"Input actions: " + (", ".join(actions) if actions else "none"),
		"Layer names:" + _bullets(layers),
		"Addons:" + _bullets(addons),
		"Scenes (%d):" % scenes.size() + _bullets(Array(scenes.slice(0, 100))),
	])


func _bullets(items: Array) -> String:
	return "\n- " + "\n- ".join(items) if items else " none"


func _search_docs(args: Dictionary) -> String:
	if args.queries.is_empty() and args.class_name.is_empty():
		return "Error: Provide queries or class_name."
	if _docs == null:
		var docs := Docs.new()
		var problem := docs.load_reference()
		if problem:
			return "Error: " + problem
		_docs = docs
	var parts := PackedStringArray(["Godot %s class reference" % Engine.get_version_info().string])
	if args.class_name:
		parts.append(_docs.describe_class(args.class_name))
	for query: String in args.queries.slice(0, 5):
		parts.append("## %s\n\n%s" % [query, _docs.search(query, args.limit)])
	return "\n\n".join(parts)


func _scene_tree(args: Dictionary) -> String:
	var path := Project.to_res(args.path)
	if path.is_empty():
		return "Error: Path is outside the project: " + args.path
	if not FileAccess.file_exists(path):
		return "Error: Scene not found: " + args.path
	return SceneTreeText.describe(path, args)


func _check_scripts(args: Dictionary) -> String:
	var found := _find_files(args.paths, ["gd"], "GDScript file")
	if found.error:
		return found.error
	var scripts: PackedStringArray = found.files
	if scripts.is_empty():
		return "No scripts to check."

	var note := Runner.ensure_class_cache()
	var list := Runner.work_dir().path_join("scripts.txt")
	_write(list, "\n".join(scripts))
	var result := Runner.run_helper("check.gd", [list], 180)
	if not "GODOT_BOOST_CHECK_DONE" in result.output:
		return "Error: %sThe check did not finish%s. Output:\n%s" % [note, " (timed out)" if result.timed_out else "", Output.tail(result.output, 40)]
	# Godot repeats each failure as a generic "Failed to load script".
	var issues := Output.parse_issues(result.output).filter(
			func(i: Dictionary) -> bool: return not i.message.begins_with("Failed to load script"))
	if issues.is_empty():
		return "%sOK: %d script(s) compile without errors." % [note, scripts.size()]
	return "%sChecked %d script(s), %d issue(s):\n%s" % [note, scripts.size(), issues.size(), Output.format_issues(issues)]


func _check_scenes(args: Dictionary) -> String:
	var found := _find_files(args.paths, ["tscn", "scn"], "scene")
	if found.error:
		return found.error
	return SceneCheck.run(found.files, args.seconds) if found.files else "No scenes to check."


func _import_project(args: Dictionary) -> String:
	return Importer.run(args.seconds)


func _export_project(args: Dictionary) -> String:
	return Exporter.run(args.preset, args.mode, args.seconds, args.run_seconds)


func _project_health(args: Dictionary) -> String:
	var folders := PackedStringArray()
	for requested: String in args.paths:
		var path := Project.to_res(requested)
		if path.is_empty():
			return "Error: Path is outside the project: " + requested
		if not DirAccess.dir_exists_absolute(path):
			return "Error: Not a folder: " + requested
		folders.append(path)
	return Health.run(folders, args.max_texture, args.max_triangles, args.limit)


## The files with one of the extensions in the requested files and folders, or in the whole project
## except addons. Returns {files, error}.
func _find_files(requested_paths: Array, extensions: PackedStringArray, kind: String) -> Dictionary:
	var files := PackedStringArray()
	for requested: String in requested_paths:
		var path := Project.to_res(requested)
		if path.is_empty():
			return {"files": files, "error": "Error: Path is outside the project: " + requested}
		if DirAccess.dir_exists_absolute(path):
			files.append_array(Project.list_files(extensions, true, path))
		elif FileAccess.file_exists(path) and path.get_extension() in extensions:
			files.append(path)
		else:
			return {"files": files, "error": "Error: Not a %s or folder: %s" % [kind, requested]}
	return {"files": files if requested_paths else Project.list_files(extensions), "error": ""}


func _run_project(args: Dictionary) -> String:
	var seconds: float = args.seconds
	var command := Runner.project_args()
	if not args.headless:
		command.remove_at(0)
	if args.scene:
		var scene := Project.to_res(args.scene)
		if scene.is_empty() or not FileAccess.file_exists(scene):
			return "Error: Scene not found: " + args.scene
		command.append(scene)
	elif Project.load_info().main_scene.is_empty():
		return "Error: The project has no main scene. Pass a scene path."
	# A frame limit far above the time limit, so the game still ends if this server is killed first.
	command.append_array(["--quit-after", str(int(seconds * 1000))])

	var note := Runner.ensure_class_cache()
	var result := Runner.run(command, seconds, "run.log")
	var status := "The game ended with exit code %d." % result.exit_code
	if result.timed_out:
		status = "Ran for %ds and was stopped." % seconds
	elif result.exit_code == 0:
		status = "The game quit by itself with exit code 0."
	var issues := Output.parse_issues(result.output)
	return "%s%s\n\n%s\n\nOutput:\n%s" % [
		note, status,
		"%d distinct issue(s):\n%s" % [issues.size(), Output.format_issues(issues)] if issues else "No errors or warnings.",
		Output.tail(result.output, 60, 8_000),
	]


func _build_room(args: Dictionary) -> String:
	var scene := Project.to_res(args.scene)
	if scene.is_empty() or scene.get_extension() != "tscn":
		return "Error: scene must be a .tscn inside the project."
	args.scene = scene
	if args.block:
		var block := Project.to_res(args.block)
		if block.is_empty() or not FileAccess.file_exists(block):
			return "Error: Block not found: " + args.block
		args.block = block
	return Room.build(args)


func _check_level(args: Dictionary) -> String:
	var scene := Project.to_res(args.scene)
	if scene.is_empty() or not FileAccess.file_exists(scene):
		return "Error: Scene not found: " + args.scene
	args.scene = scene
	return Level.check(args)


func _take_pictures(args: Dictionary) -> Dictionary:
	var problem := _find_scene(args)
	if problem:
		return {"text": problem, "images": []}
	return Pictures.run(args, _wrap_states(args.states))


func _measure_performance(args: Dictionary) -> String:
	var problem := _find_scene(args)
	return problem if problem else Performances.run(args, _wrap_states(args.states))


## Puts the path of the scene in the arguments, or of the main scene if there is none. Returns what went wrong.
func _find_scene(args: Dictionary) -> String:
	if args.scene.is_empty():
		args.scene = Project.load_info().main_scene
		return "" if args.scene else "Error: The project has no main scene. Pass a scene path."
	var scene := Project.to_res(args.scene)
	if scene.is_empty() or not FileAccess.file_exists(scene):
		return "Error: Scene not found: " + args.scene
	args.scene = scene
	return ""


func _wrap_states(given: Array) -> Array[Dictionary]:
	var states: Array[Dictionary] = []
	for state: Dictionary in given if given else [{"name": "", "code": ""}]:
		var wrapped := wrap_snippet(state.code, "var scene: Node\n")
		states.append({"name": state.name, "source": wrapped.source if state.code else "", "offset": wrapped.offset})
	return states


func _run_tests(args: Dictionary) -> String:
	return Gut.run(args.paths, args.filter, args.seconds, args.repeat, args.parallel, args.output, args.changed)


func _read_logs(args: Dictionary) -> String:
	var logs: Array[Dictionary] = []
	var dir := OS.get_user_data_dir().path_join("logs")
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == "log":
			logs.append({"path": dir.path_join(file), "source": "started by the user"})
	var last_run := Runner.work_dir().path_join("run.log")
	if FileAccess.file_exists(last_run):
		logs.append({"path": last_run, "source": "started by run_project"})
	logs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return FileAccess.get_modified_time(a.path) > FileAccess.get_modified_time(b.path))
	if args.run >= logs.size():
		return "No such log (%d available, in %s). Run the game first; file logging may also be disabled." % [logs.size(), dir]

	var path: String = logs[args.run].path
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "Error: Could not open " + path
	file.seek(maxi(file.get_length() - 2_000_000, 0))
	var text := file.get_buffer(2_000_000).get_string_from_utf8()
	var time := Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(path), true)
	var header := "%s (%s, %s UTC, run %d of %d, 0 = latest)\n" % [path, logs[args.run].source, time, args.run, logs.size()]
	if args.errors_only:
		var issues := Output.parse_issues(text)
		return header + (Output.format_issues(issues) if issues else "No errors or warnings.")
	return header + Output.tail(text, args.lines)


func _run_gdscript(args: Dictionary) -> String:
	var note := Runner.ensure_class_cache()
	var wrapped := wrap_snippet(args.code)
	var path := Runner.work_dir().path_join("snippet.gd")
	_write(path, wrapped.source)
	var result := Runner.run_helper("run.gd", [path], args.seconds)
	DirAccess.remove_absolute(path)

	var lines := PackedStringArray()
	for line in Output.strip_ansi(result.output).split("\n"):
		if line != "GODOT_BOOST_RUN_DONE" and not "godot_boost/server/run.gd" in line:
			lines.append(line)
	var output := "\n".join(lines).strip_edges()
	# Points errors at the lines the agent wrote, not at the wrapped file.
	for m in RegEx.create_from_string("[^\\s(]*snippet\\.gd:(\\d+)").search_all(output):
		output = output.replace(m.get_string(), "snippet:%d" % maxi(1, m.get_string(1).to_int() - wrapped.offset))
	if result.timed_out:
		output = "Stopped after %ds.\n%s" % [args.seconds, output]
	return note + (Output.tail(output, 200) if output else "(no output)")


func _get_rules(args: Dictionary) -> String:
	if args.paths.is_empty():
		var all := Rules.summary()
		return "Project rules (.ai/rules):\n" + "\n".join(all) if all else "No project rules have been recorded yet."
	var paths := PackedStringArray()
	for requested: String in args.paths:
		var path := Project.to_res(requested)
		if path.is_empty():
			return "Error: Path is outside the project: " + requested
		paths.append(path.trim_prefix("res://"))
	var found := Rules.for_paths(paths)
	return found if found else "No project rules apply to these files."


func _record_rule(args: Dictionary) -> String:
	var result := Rules.record(args.glob, args.title, args.note)
	if result.begins_with("Error:"):
		return result
	# Lists the new rule in the guidelines too, so the next session knows about it from the start.
	var agents := Installer.installed_agents()
	if not agents.is_empty():
		var installer := Installer.new()
		installer.install(agents, true, Installer.is_shared(), Installer.accepted_addons())
		var guidelines := Array(installer.written).filter(func(p: String) -> bool: return p.ends_with(".md") and not p.contains("/"))
		if not guidelines.is_empty():
			result += " Also listed in " + ", ".join(guidelines) + "."
	return result


## Wraps loose statements in a run() method. The offset is how many lines were added above them.
## The members are lines to put before the method.
static func wrap_snippet(code: String, members := "") -> Dictionary:
	if RegEx.create_from_string("(?m)^(?:static )?func run\\s*\\(").search(code):
		return {"source": code, "offset": 0}
	# GDScript rejects mixed indentation, so follow the style the snippet already uses.
	var indent := "    " if RegEx.create_from_string("(?m)^ +\\S").search(code) else "\t"
	return {
		"source": "extends Node\n%sfunc run():\n%s\n%spass\n" % [members, code.replace("\r", "").indent(indent), indent],
		"offset": 2 + members.count("\n"),
	}


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
