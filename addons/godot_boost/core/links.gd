extends RefCounted
## Finds which files of the project name which others, by path, UID, class name or a pattern filled by code.
## Only reads files, and runs no code of the project.

const GodotText := preload("godot_text.gd")
const Project := preload("project.gd")
const IMAGES: PackedStringArray = ["png", "jpg", "jpeg", "webp", "svg", "tga", "bmp", "exr", "hdr", "ktx", "dds"]
const MODELS: PackedStringArray = ["glb", "gltf", "blend", "fbx", "obj", "dae"]
const SCENES: PackedStringArray = ["tscn", "scn"]
const SCRIPTS: PackedStringArray = ["gd", "gdshader", "gdshaderinc"]
const OTHERS: PackedStringArray = ["tres", "res", "wav", "ogg", "mp3", "ttf", "otf", "woff", "woff2", "material", "mesh", "anim"]
## Files that can name others. Documents are not here, because a file that only they name is not used.
const READABLE: PackedStringArray = ["gd", "cs", "tscn", "tres", "gdshader", "gdshaderinc", "godot", "cfg", "json", "csv", "gltf", "import", "gdextension", "txt", "xml"]
const DOCUMENTS: PackedStringArray = ["md", "rst"]

## Each file, and what it names. The value tells whether loading the first also loads the second.
var _links: Dictionary[String, Dictionary] = {}
## Folders that a script names, and the script. Their files can be opened by names made in code.
var _folders: Dictionary[String, String] = {}
var _files: Dictionary[String, bool] = {}
var _by_name: Dictionary[String, PackedStringArray] = {}
var _uids: Dictionary[String, String] = {}
var _classes: Dictionary[String, String] = {}
## The same by script: every folder that each one names.
var _folder_links: Dictionary[String, Dictionary] = {}
## Where the part of a path that code fills in begins.
var _pattern := RegEx.create_from_string("[%{*]")


func _read_links() -> void:
	for path in Project.list_files([], true):
		_files[path] = true
		_by_name.get_or_add(path.get_file(), PackedStringArray()).append(path)
	var texts: Dictionary[String, String] = {}
	var uid_regex := RegEx.create_from_string("uid=\"(uid://\\w+)\"")
	for path in _files:
		var extension := path.get_extension().to_lower()
		if extension == "uid":
			_uids[FileAccess.get_file_as_string(path).strip_edges()] = path.trim_suffix(".uid")
		elif extension in ["scn", "res"]:
			var id := ResourceLoader.get_resource_uid(path)
			if id != ResourceUID.INVALID_ID:
				_uids[ResourceUID.id_to_text(id)] = path
		elif extension in READABLE:
			texts[path] = FileAccess.get_file_as_string(path)
			if extension in ["tscn", "tres", "import"]:
				var found := uid_regex.search(texts[path].left(2000))
				if found:
					_uids[found.get_string(1)] = path.trim_suffix(".import")
	# Hidden files are not part of the game, but some of them configure tools, such as .gutconfig.json.
	var root := DirAccess.open("res://")
	root.include_hidden = true
	for file in root.get_files():
		if file.begins_with(".") and file.get_extension() in ["json", "cfg"]:
			texts["res://" + file] = FileAccess.get_file_as_string("res://" + file)
	for c in Project.list_classes(true):
		_classes[c.name] = c.path

	var comments := RegEx.create_from_string("(?m)^\\s*#.*$")
	var strings := RegEx.create_from_string("\"([^\"\\n]*)\"|'([^'\\n]*)'")
	var loads := RegEx.create_from_string("(?:preload\\(\\s*|extends\\s+|#include\\s+)[\"']([^\"'\\n]+)[\"']")
	var headers := RegEx.create_from_string("(?m)^\\[ext_resource .*$")
	var names := RegEx.create_from_string("\\b(%s)\\b" % "|".join(_classes.keys())) if _classes else null
	for path in texts:
		var extension := path.get_extension().to_lower()
		# What an import file names belongs to the file it describes.
		var source := path.trim_suffix(".import")
		var text := comments.sub(texts[path], "", true) if extension == "gd" else texts[path]
		for m in strings.search_all(text):
			_add_link(source, m.get_string(1) + m.get_string(2), extension == "import", extension == "gd")
		for m in loads.search_all(text):
			_add_link(source, m.get_string(1), true, false)
		if extension in ["tscn", "tres"]:
			for m in headers.search_all(text):
				for quoted in GodotText.strings(m.get_string()):
					_add_link(source, quoted, true, false)
		if extension == "gd" and names:
			for m in names.search_all(text):
				_link(source, _classes[m.get_string()], true)
	for path in _files:
		if path.get_extension().to_lower() in ["scn", "res", "material", "mesh", "anim"] + Array(MODELS):
			for dependency in ResourceLoader.get_dependencies(path) if _can_load(path) else PackedStringArray():
				for piece in dependency.split("::", false):
					_add_link(path, piece, true, false)


## Godot complains about files that it did not import.
func _can_load(path: String) -> bool:
	return not FileAccess.file_exists(path + ".import") or not _imported_files(path).is_empty()


## Follows a quoted text to the files it can mean: a path, a UID, a name, or a pattern filled by code.
func _add_link(source: String, text: String, is_loaded: bool, can_be_folder: bool) -> void:
	text = text.trim_prefix("*")
	if text.length() < 3 or " " in text and not "/" in text and text.get_extension().is_empty():
		return
	if text.begins_with("uid://"):
		if _uids.has(text):
			_link(source, _uids[text], is_loaded)
		return
	var path := Project.to_res(text if text.begins_with("res://") else source.get_base_dir().path_join(text))
	if _files.has(path):
		_link(source, path, is_loaded)
		return
	if text.begins_with("res://") and text.trim_prefix("res://").is_empty():
		return
	var start := _pattern.search(text)
	if start == null:
		if not text.get_extension().is_empty():
			# Only the last part of a path, which the code joins to a folder.
			for candidate in _by_name.get(text.get_file(), PackedStringArray()):
				if candidate.ends_with("/" + text.trim_prefix("/")):
					_link(source, candidate, is_loaded)
		elif can_be_folder and text.begins_with("res://"):
			_add_folder(source, path if DirAccess.dir_exists_absolute(path) else path.get_base_dir())
	elif can_be_folder and text.begins_with("res://"):
		_add_folder(source, text.left(start.get_start()).get_base_dir())


func _add_folder(source: String, folder: String) -> void:
	if folder != "res://" and not source.begins_with("res://addons/"):
		_folders.get_or_add(folder, source)
		_folder_links.get_or_add(source, {})[folder] = true


func _link(source: String, target: String, is_loaded: bool) -> void:
	if source != target:
		var links: Dictionary = _links.get_or_add(source, {})
		links[target] = links.get(target, false) or is_loaded


## The files that Godot made from this one. A texture can have one for each kind of compression.
func _imported_files(path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var config := ConfigFile.new()
	if config.load(path + ".import") == OK and config.has_section("remap"):
		for key in config.get_section_keys("remap"):
			if key == "path" or key.begins_with("path."):
				var file: String = config.get_value("remap", key)
				if FileAccess.file_exists(file):
					found.append(file)
	return found
