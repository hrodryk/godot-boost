@tool
extends EditorExportPlugin
## Keeps this addon out of exported games, with the files that it writes.

## Godot exports every .json file, even hidden ones. These have paths of the developer's computer.
const OWN_FILES: PackedStringArray = ["res://.mcp.json", "res://.godot-boost.json"]


## Godot runs export plugins in alphabetical order. This name must come before "GDScript",
## which would otherwise add the compiled scripts before they can be skipped.
func _get_name() -> String:
	return "BoostExportFilter"


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if path.begins_with("res://addons/godot_boost/") or path in OWN_FILES:
		skip()
