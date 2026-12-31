extends RefCounted
## Looks at the project as a whole: files that nothing uses, the largest textures and models, and the
## scenes that bring the most with them. Only reads files, and runs no code of the project.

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
const TOP_SCENES := 5
const TOP_PARTS := 3

## Each file, and what it names. The value tells whether loading the first also loads the second.
var _links: Dictionary[String, Dictionary] = {}
## Folders that a script names, and the script. Their files can be opened by names made in code.
var _folders: Dictionary[String, String] = {}
var _files: Dictionary[String, bool] = {}
var _by_name: Dictionary[String, PackedStringArray] = {}
var _uids: Dictionary[String, String] = {}
var _classes: Dictionary[String, String] = {}
var _sizes: Dictionary[String, int] = {}
var _not_imported := 0
## Where the part of a path that code fills in begins.
var _pattern := RegEx.create_from_string("[%{*]")


static func run(folders: PackedStringArray, max_texture: int, max_triangles: int, limit: int) -> String:
	return new()._run(folders, max_texture, max_triangles, limit)


func _run(folders: PackedStringArray, max_texture: int, max_triangles: int, limit: int) -> String:
	for path in Project.list_files([], true):
		_files[path] = true
		_by_name.get_or_add(path.get_file(), PackedStringArray()).append(path)
	_read_links()

	var known: PackedStringArray = IMAGES + MODELS + SCENES + SCRIPTS + OTHERS
	var chosen := PackedStringArray()
	for path in _files:
		if path.get_extension().to_lower() in known and _is_chosen(path, folders):
			chosen.append(path)
			_sizes[path] = _loaded_size(path)
	if chosen.is_empty():
		return "No scenes, scripts, images, sounds, models or resources to look at."

	var parts := PackedStringArray(["Looked at %d file(s)%s." % [chosen.size(), "" if folders else ", without addons"]])
	if _not_imported:
		parts.append("%d file(s) are not imported, so their sizes are those of the original files. Run import_project first for better numbers." % _not_imported)
	parts.append(_describe_unused(chosen, limit))
	parts.append(_describe_textures(chosen, max_texture, limit))
	parts.append(_describe_models(chosen, max_triangles, limit))
	parts.append(_describe_scenes(chosen))
	return "\n\n".join(Array(parts).filter(func(part: String) -> bool: return not part.is_empty()))


func _is_chosen(path: String, folders: PackedStringArray) -> bool:
	if folders.is_empty():
		return not path.begins_with("res://addons/")
	return Array(folders).any(func(folder: String) -> bool: return folder == "res://" or path == folder or path.begins_with(folder + "/"))


#region What each file names

func _read_links() -> void:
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
	if folder != "res://" and not source.begins_with("res://addons/") and not _folders.has(folder):
		_folders[folder] = source


func _link(source: String, target: String, is_loaded: bool) -> void:
	if source != target:
		var links: Dictionary = _links.get_or_add(source, {})
		links[target] = links.get(target, false) or is_loaded

#endregion
#region Unused files

func _describe_unused(chosen: PackedStringArray, limit: int) -> String:
	var used_by: Dictionary[String, Array] = {}
	for source in _links:
		for target: String in _links[source]:
			used_by.get_or_add(target, []).append(source)
	var entry_regex := RegEx.create_from_string("(?m)^(?:class_name\\s+\\w+\\s+)?extends\\s+(GutTest|GdUnitTestSuite|SceneTree|MainLoop|Editor\\w+)\\b")
	var bus_layout: String = ProjectSettings.get_setting("audio/buses/default_bus_layout", "")
	var unused: Dictionary[String, bool] = {}
	var by_folder: Dictionary[String, int] = {}
	for path in chosen:
		if used_by.has(path) or path == bus_layout or path.get_extension() == "gd" and (
				path.get_file().begins_with("test_") or entry_regex.search(FileAccess.get_file_as_string(path))):
			continue
		var folder := _named_folder(path)
		if folder:
			by_folder[folder] = by_folder.get(folder, 0) + 1
		else:
			unused[path] = true
	# Then those that only unused files name, and so on.
	var indirect: Dictionary[String, bool] = {}
	var has_new := not unused.is_empty()
	while has_new:
		has_new = false
		for path in chosen:
			if unused.has(path) or indirect.has(path) or not used_by.has(path) or path == bus_layout or _named_folder(path):
				continue
			if used_by[path].all(func(source: String) -> bool: return unused.has(source) or indirect.has(source)):
				indirect[path] = true
				has_new = true

	var lines := PackedStringArray()
	if unused.is_empty():
		lines.append("Unused files: none found.")
	else:
		lines.append("Unused files: no path, UID or class name leads to these %d, %s once loaded:" % [unused.size(), _format_size(_total(unused.keys()))])
		var documents := ""
		for path in Project.list_files(DOCUMENTS):
			documents += FileAccess.get_file_as_string(path)
		for group: Array in [["Scenes, which a person can still open by hand", SCENES], ["Scripts and shaders", SCRIPTS], ["Images, sounds, models and resources", IMAGES + MODELS + OTHERS]]:
			var paths := unused.keys().filter(func(path: String) -> bool: return path.get_extension().to_lower() in group[1])
			if paths:
				lines.append("%s:%s" % [group[0], _list(_by_size(paths), limit, func(path: String) -> String:
					return "%s, %s%s" % [path, _format_size(_sizes[path]), ", named in a document" if path.get_file() in documents else ""])])
	if indirect:
		lines.append("Used only by the files above (%d, %s):%s" % [indirect.size(), _format_size(_total(indirect.keys())),
				_list(_by_size(indirect.keys()), limit, func(path: String) -> String: return "%s, %s" % [path, _format_size(_sizes[path])])])
	if by_folder:
		lines.append("Not named anywhere, but in a folder that a script names, so code may open them:%s" % _list(by_folder.keys(), limit,
				func(folder: String) -> String: return "%s: %d file(s), named in %s" % [folder, by_folder[folder], _folders[folder]]))
	if unused:
		lines.append("Code can also build names that this search does not see. Search for the name of a file, and ask the user, before deleting it.")
	return "\n".join(lines)


func _named_folder(path: String) -> String:
	var folder := path.get_base_dir()
	while folder.length() > "res://".length():
		if _folders.has(folder):
			return folder
		folder = folder.get_base_dir()
	return ""

#endregion
#region Textures, models and scenes

func _describe_textures(chosen: PackedStringArray, max_side: int, limit: int) -> String:
	var textures: Dictionary[String, Dictionary] = {}
	for path in chosen:
		if path.get_extension().to_lower() in IMAGES:
			var info := _read_texture(path)
			if info and (max_side == 0 or maxi(info.width, info.height) > max_side):
				textures[path] = info
	if textures.is_empty():
		return "Textures: none is larger than %d px." % max_side if max_side else ""
	return "%s:%s" % ["Textures larger than %d px on a side (%d)" % [max_side, textures.size()] if max_side else "Largest textures, in video memory",
			_list(_by_size(textures.keys()), limit if max_side else mini(limit, 5), func(path: String) -> String:
				var info := textures[path]
				return "%s: %d x %d, %s%s" % [path, info.width, info.height, _format_size(info.memory), "" if info.is_compressed else ", not compressed in video memory"])]


func _describe_models(chosen: PackedStringArray, max_triangles: int, limit: int) -> String:
	var triangles: Dictionary[String, int] = {}
	var unknown := 0
	for path in chosen:
		if path.get_extension().to_lower() in MODELS:
			var count := _count_triangles(path)
			if count < 0:
				unknown += 1
			elif max_triangles == 0 or count > max_triangles:
				triangles[path] = count
	var note := "\n%d model(s) in other formats than glTF were not counted." % unknown if unknown else ""
	if triangles.is_empty():
		return ("Models: none has more than %d triangles." % max_triangles if max_triangles else "") + note
	var paths := triangles.keys()
	paths.sort_custom(func(a: String, b: String) -> bool: return triangles[a] > triangles[b])
	return "%s:%s%s" % ["Models with more than %d triangles (%d)" % [max_triangles, paths.size()] if max_triangles else "Largest models",
			_list(paths, limit if max_triangles else mini(limit, 5), func(path: String) -> String:
				return "%s: %d triangles, %s" % [path, triangles[path], _format_size(_sizes[path])]), note]


## Loading a scene also loads all that it names, and all that its scripts preload or call by class.
func _describe_scenes(chosen: PackedStringArray) -> String:
	var scenes: Array[Dictionary] = []
	for path in chosen:
		if not path.get_extension() in SCENES:
			continue
		var came_from: Dictionary[String, String] = {path: ""}
		var queue := PackedStringArray([path])
		var next := 0
		while next < queue.size():
			for target: String in _links.get(queue[next], {}):
				if _links[queue[next]][target] and not came_from.has(target):
					came_from[target] = queue[next]
					queue.append(target)
			next += 1
		scenes.append({"path": path, "size": _total(queue), "came_from": came_from})
	if scenes.is_empty():
		return ""
	scenes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.size > b.size)
	var lines := PackedStringArray(["Heaviest scenes, with all that loads with them:"])
	for scene in scenes.slice(0, TOP_SCENES):
		var came_from: Dictionary = scene.came_from
		lines.append("- %s: %s in %d file(s)" % [scene.path, _format_size(scene.size), came_from.size()])
		for part: String in _by_size(came_from.keys()).slice(0, TOP_PARTS):
			if part == scene.path:
				continue
			var steps := PackedStringArray()
			var step: String = came_from[part]
			while step != scene.path:
				steps.insert(0, step.get_file())
				step = came_from[step]
			lines.append("  - %s %s%s" % [part, _format_size(_size_of(part)), ", through " + " > ".join(steps) if steps else ""])
	return "\n".join(lines)

#endregion
#region Sizes

func _size_of(path: String) -> int:
	if not _sizes.has(path):
		_sizes[path] = _loaded_size(path)
	return _sizes[path]


## About what the file takes when loaded: video memory for textures, and the imported file for others.
func _loaded_size(path: String) -> int:
	if not FileAccess.file_exists(path + ".import"):
		if path.get_extension().to_lower() in IMAGES + MODELS:
			_not_imported += 1
		return _length(path)
	var texture := _read_texture(path)
	if texture:
		return texture.memory
	var imported := _imported_files(path)
	if imported.is_empty():
		_not_imported += 1
		return _length(path)
	return _length(imported[0])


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


## Reads the size from the header of the imported texture, without decoding it.
func _read_texture(path: String) -> Dictionary:
	for imported in _imported_files(path):
		var file := FileAccess.open(imported, FileAccess.READ)
		if file == null or file.get_length() < 52 or file.get_buffer(4).get_string_from_ascii() != "GST2":
			continue
		file.seek(36)
		var data_format := file.get_32()
		var width := file.get_16()
		var height := file.get_16()
		var has_mipmaps := file.get_32() > 0
		var format := file.get_32()
		# The first format keeps the data as the graphics card gets it. PNG and WebP are decoded to
		# four bytes per pixel, and Basis Universal becomes a compressed format of one.
		var memory := file.get_length() - 52
		if data_format != 0:
			memory = int(width * height * (1 if data_format == 3 else 4) * (4.0 / 3.0 if has_mipmaps else 1.0))
		return {"width": width, "height": height, "memory": memory, "is_compressed": data_format == 3 or data_format == 0 and format >= Image.FORMAT_DXT1}
	return {}


## Triangles of a glTF file as placed in its scene, or -1 if they cannot be counted.
func _count_triangles(path: String) -> int:
	var text := ""
	match path.get_extension().to_lower():
		"gltf":
			text = FileAccess.get_file_as_string(path)
		"glb":
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null or file.get_length() < 20 or file.get_32() != 0x46546C67:
				return -1
			file.seek(12)
			var length := file.get_32()
			file.seek(20)
			text = file.get_buffer(length).get_string_from_utf8()
	var json := JSON.new()
	if text.is_empty() or json.parse(text) != OK or not json.data is Dictionary:
		return -1
	var accessors: Array = json.data.get("accessors", [])
	var meshes: Array = json.data.get("meshes", [])
	var total := 0
	for node: Dictionary in json.data.get("nodes", []):
		var mesh := int(node.get("mesh", -1))
		if mesh < 0 or mesh >= meshes.size():
			continue
		for primitive: Dictionary in meshes[mesh].get("primitives", []):
			var index := int(primitive.get("indices", primitive.get("attributes", {}).get("POSITION", -1)))
			if index < 0 or index >= accessors.size():
				continue
			var count := int(accessors[index].get("count", 0))
			match int(primitive.get("mode", 4)):
				4:
					total += count / 3
				5, 6:
					total += maxi(count - 2, 0)
	return total


func _total(paths: Array) -> int:
	return paths.reduce(func(sum: int, path: String) -> int: return sum + _size_of(path), 0)


func _by_size(paths: Array) -> Array:
	var sorted := paths.duplicate()
	sorted.sort_custom(func(a: String, b: String) -> bool:
		return _size_of(a) > _size_of(b) if _size_of(a) != _size_of(b) else a < b)
	return sorted


static func _list(paths: Array, limit: int, describe: Callable) -> String:
	var text := "\n- " + "\n- ".join(paths.slice(0, limit).map(describe))
	return text + ("\n… and %d more" % (paths.size() - limit) if paths.size() > limit else "")


static func _length(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file else 0


static func _format_size(bytes: int) -> String:
	return "%.1f MB" % (bytes / 1_000_000.0) if bytes >= 100_000 else "%.1f kB" % (bytes / 1000.0)

#endregion
