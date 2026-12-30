extends RefCounted
## Reads facts about the project from its files, so they are current even in a long-running server.

const ADDON_DIR := "res://addons/godot_boost"


## Normalizes a project path. Returns "" for paths outside the project.
static func to_res(path: String) -> String:
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var relative := path.replace("\\", "/")
	if relative.begins_with(root + "/"):
		relative = relative.substr(root.length() + 1)
	relative = relative.trim_prefix("res://")
	if relative.is_absolute_path() or ":" in relative:
		return ""
	var parts := PackedStringArray()
	for part in relative.split("/", false):
		if part == "..":
			if parts.is_empty():
				return ""
			parts.remove_at(parts.size() - 1)
		elif part != ".":
			parts.append(part)
	return "res://" + "/".join(parts)


static func load_info() -> Dictionary:
	var config := ConfigFile.new()
	config.load("res://project.godot")
	var features: PackedStringArray = config.get_value("application", "config/features", PackedStringArray())
	var info := {
		"name": config.get_value("application", "config/name", "(unnamed)"),
		"version": "",
		"renderer": "unknown",
		"main_scene": config.get_value("application", "run/main_scene", ""),
		"physics_3d": config.get_value("physics", "3d/physics_engine", "DEFAULT"),
		"autoloads": [],
		"inputs": [],
		"layers": [],
		"addons": _find_addons(config.get_value("editor_plugins", "enabled", PackedStringArray())),
	}
	for feature in features:
		if RegEx.create_from_string("^\\d+\\.\\d+").search(feature):
			info.version = feature
		elif feature in ["Forward Plus", "Mobile", "GL Compatibility"]:
			info.renderer = feature
	if info.version.is_empty():
		var engine := Engine.get_version_info()
		info.version = "%d.%d" % [engine.major, engine.minor]
	for key in _keys(config, "autoload"):
		var path := str(config.get_value("autoload", key))
		info.autoloads.append({"name": key, "path": _resolve_uid(path.trim_prefix("*")), "singleton": path.begins_with("*")})
	for key in _keys(config, "input"):
		var events := PackedStringArray()
		for event: Variant in config.get_value("input", key).get("events", []):
			events.append(_describe_event(event))
		info.inputs.append({"action": key, "events": events})
	for key in _keys(config, "layer_names"):
		info.layers.append({"key": key, "name": config.get_value("layer_names", key)})
	info.main_scene = _resolve_uid(info.main_scene)
	return info


## Project files with one of the extensions, or all of them when there are none. Skips what Godot itself ignores.
static func list_files(extensions: PackedStringArray, include_addons := false, dir := "res://") -> PackedStringArray:
	var found := PackedStringArray()
	if dir != "res://" and (FileAccess.file_exists(dir.path_join(".gdignore")) or FileAccess.file_exists(dir.path_join("project.godot"))):
		return found
	for file in DirAccess.get_files_at(dir):
		if not file.begins_with(".") and (extensions.is_empty() or file.get_extension() in extensions):
			found.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		var path := dir.path_join(sub)
		if sub.begins_with(".") or path == ADDON_DIR or (path == "res://addons" and not include_addons):
			continue
		found.append_array(list_files(extensions, include_addons, path))
	return found


## Every class_name in the project, with its base class and signals.
static func list_classes(include_addons := false) -> Array[Dictionary]:
	var class_regex := RegEx.create_from_string("(?m)^(?:@\\w+(?:\\([^)]*\\))?\\s+)*class_name\\s+(\\w+)")
	var extends_regex := RegEx.create_from_string("(?m)^(?:class_name\\s+\\w+\\s+)?extends\\s+([\\w.\"/:]+)")
	var signal_regex := RegEx.create_from_string("(?m)^signal\\s+(\\w+(?:\\s*\\([^)]*\\))?)")
	var classes: Array[Dictionary] = []
	for path in list_files(["gd"], include_addons):
		var src := FileAccess.get_file_as_string(path)
		var found := class_regex.search(src)
		if found == null:
			continue
		var base := extends_regex.search(src)
		var signals := PackedStringArray()
		for m in signal_regex.search_all(src):
			signals.append(" ".join(m.get_string(1).split("\n", false)))
		classes.append({
			"name": found.get_string(1),
			"extends": base.get_string(1) if base else "RefCounted",
			"path": path,
			"signals": signals,
		})
	return classes


static func _keys(config: ConfigFile, section: String) -> PackedStringArray:
	return config.get_section_keys(section) if config.has_section(section) else PackedStringArray()


static func _resolve_uid(path: String) -> String:
	if path.begins_with("uid://"):
		var id := ResourceUID.text_to_id(path)
		if ResourceUID.has_id(id):
			return ResourceUID.get_id_path(id)
	return path


static func _find_addons(enabled: PackedStringArray) -> Array[Dictionary]:
	var addons: Array[Dictionary] = []
	for dir in DirAccess.get_directories_at("res://addons"):
		var path := "res://addons".path_join(dir)
		if path == ADDON_DIR:
			continue
		var plugin := ConfigFile.new()
		plugin.load(path.path_join("plugin.cfg"))
		addons.append({
			"dir": dir,
			"name": plugin.get_value("plugin", "name", dir),
			"version": str(plugin.get_value("plugin", "version", "(unknown version)")),
			"enabled": path.path_join("plugin.cfg") in enabled,
		})
	return addons


static func _describe_event(event: Variant) -> String:
	if event is InputEventKey:
		return OS.get_keycode_string(event.physical_keycode if event.physical_keycode else event.keycode)
	return event.as_text() if event is InputEvent else "unknown"
