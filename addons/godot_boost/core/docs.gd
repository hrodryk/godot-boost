extends RefCounted
## Searches the class reference of the running Godot version. The engine exports the reference
## itself, once per version, into the user's cache folder.

const Runner := preload("runner.gd")
const Output := preload("output.gd")
const GDScriptDocs := preload("gdscript_docs.gd")

## Classes whose deprecation is missing from the API dump.
const DEPRECATED: Dictionary[String, String] = {
	"TileMap": "Deprecated since 4.3. Use one TileMapLayer node per layer.",
	"ParallaxBackground": "Superseded by Parallax2D.",
	"ParallaxLayer": "Superseded by Parallax2D.",
	"SkeletonIK3D": "Deprecated. From 4.6, use an IKModifier3D node such as TwoBoneIK3D or FABRIK3D.",
}
## Everyday classes. They rank above the many specialized ones that share the same words.
const COMMON: PackedStringArray = [
	"Node", "Node2D", "Node3D", "CanvasItem", "Control", "SceneTree", "Viewport", "PackedScene", "Resource",
	"Object", "Input", "InputEvent", "CharacterBody2D", "CharacterBody3D", "RigidBody2D", "RigidBody3D",
	"Area2D", "Area3D", "CollisionObject2D", "CollisionObject3D", "RayCast2D", "RayCast3D", "Camera2D",
	"Camera3D", "Sprite2D", "Sprite3D", "AnimatedSprite2D", "AnimationPlayer", "Tween", "Timer",
	"AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D", "Label", "Button", "TileMapLayer",
	"FileAccess", "ConfigFile", "JSON", "ResourceLoader", "ResourceSaver", "RandomNumberGenerator", "Array",
	"Dictionary", "String", "Vector2", "Vector3", "NavigationAgent2D", "NavigationAgent3D", "@GlobalScope", "@GDScript",
]
const STOP_WORDS: PackedStringArray = [
	"a", "an", "and", "are", "as", "at", "be", "by", "can", "do", "does", "for", "from", "get", "how", "i", "if",
	"in", "is", "it", "make", "my", "of", "on", "or", "that", "the", "this", "to", "use", "using", "what", "when", "with",
]

## Entries are {title, kind, owner, signature, text, title_key, text_key}.
var _entries: Array[Dictionary] = []
## Class name to {inherits, entries}.
var _classes := {}
var _average_length := 1.0

var _separator_regex := RegEx.create_from_string("[^\\p{L}\\p{N}]+")
var _camel_regex := RegEx.create_from_string("([a-z])([A-Z0-9])")
var _acronym_regex := RegEx.create_from_string("([A-Z]+)([A-Z][a-z])")
var _markup: Array[Array] = []


## Returns an error message, or "" when the reference is ready.
func load_reference() -> String:
	var engine := Engine.get_version_info()
	var dir := OS.get_cache_dir().path_join("godot-boost/%s-%s" % [engine.string.validate_filename(), engine.hash.left(9)])
	var api_path := dir.path_join("extension_api.json")
	if not FileAccess.file_exists(api_path):
		# Exports to a separate folder first, so an interrupted export is never mistaken for a complete one.
		var tmp := "%s-tmp-%d" % [dir, OS.get_process_id()]
		DirAccess.make_dir_recursive_absolute(tmp)
		var result := Runner.run(["--headless", "--path", tmp, "--dump-extension-api-with-docs"], 120)
		Runner.run(["--headless", "--doctool", tmp], 120)
		if not FileAccess.file_exists(tmp.path_join("extension_api.json")):
			return "Godot could not export its API reference:\n" + Output.tail(result.output, 20)
		DirAccess.make_dir_recursive_absolute(dir)
		DirAccess.copy_absolute(tmp.path_join("modules/gdscript/doc_classes/@GDScript.xml"), dir.path_join("gdscript.xml"))
		DirAccess.rename_absolute(tmp.path_join("extension_api.json"), api_path)
		_remove_recursive(tmp)
	var api: Variant = JSON.parse_string(FileAccess.get_file_as_string(api_path))
	if not api is Dictionary:
		DirAccess.remove_absolute(api_path)
		return "The cached API reference was damaged and has been removed. Try again."
	_build(api, dir.path_join("gdscript.xml"))
	return ""


func search(query: String, limit: int) -> String:
	var hits := _exact(query)
	for entry in _ranked(query, limit):
		if hits.size() < limit and not entry in hits:
			hits.append(entry)
	if hits.is_empty():
		return "No results for \"%s\". Try other words, in English, or an API name." % query
	return "\n\n".join(hits.slice(0, limit).map(_format.bind(1_500)))


## Titles only. Used to evaluate the ranking.
func search_titles(query: String, limit: int) -> PackedStringArray:
	var titles := PackedStringArray()
	for m in RegEx.create_from_string("(?m)^### (\\S+) \\(").search_all(search(query, limit)):
		titles.append(m.get_string(1))
	return titles


func find_class(name: String) -> String:
	for known: String in _classes:
		if known.nocasecmp_to(name) == 0:
			return known
	return ""


## Description of one class plus the signature of every member it declares.
func describe_class(name: String) -> String:
	var owner := find_class(name)
	if owner.is_empty():
		return "There is no class \"%s\" in this Godot version. Closest matches:\n\n%s" % [name, search(name, 3)]
	var parts := PackedStringArray()
	var members := {}
	for entry: Dictionary in _classes[owner].entries:
		if entry.kind == "class":
			parts.append(_format(entry, 3_000))
		else:
			members.get_or_add(entry.kind, PackedStringArray()).append("- " + entry.signature)
	var ancestors := _ancestors(owner)
	if not ancestors.is_empty():
		parts.append("Inherits: %s. Members of these classes are also available." % " < ".join(ancestors))
	for kind: String in ["property", "method", "function", "signal", "enum", "constant", "annotation"]:
		if members.has(kind):
			parts.append("**%s**\n%s" % [kind.capitalize(), "\n".join(members[kind])])
	return "\n\n".join(parts)


# Ranking


## Exact names, including members inherited from a parent class.
func _exact(query: String) -> Array[Dictionary]:
	var name := query.strip_edges().get_slice("(", 0).to_lower()
	var found := _entries.filter(func(e: Dictionary) -> bool: return e.title_lower == name)
	var owner := find_class(name.get_slice(".", 0))
	if found.is_empty() and "." in name and not owner.is_empty():
		for parent in _ancestors(owner):
			var title := parent.to_lower() + "." + name.get_slice(".", 1)
			found.assign(_classes[parent].entries.filter(func(e: Dictionary) -> bool: return e.title_lower == title))
			if not found.is_empty():
				break
	return found


## BM25 over whole-word prefixes, with the title weighted above the description.
func _ranked(query: String, limit: int) -> Array[Dictionary]:
	var terms := PackedStringArray()
	for word in _words(query).split(" ", false):
		var term := _stem(word)
		if not word in STOP_WORDS and not term in terms:
			terms.append(term)
	var scores := {}
	for term in terms:
		var needle := " " + term
		var matches: Array[PackedInt32Array] = []
		for i in _entries.size():
			var entry := _entries[i]
			var in_title: int = 1 if needle in entry.title_key else 0
			var in_text: int = entry.text_key.count(needle) if needle in entry.text_key else 0
			if in_title or in_text:
				matches.append(PackedInt32Array([i, in_title, in_text]))
		var idf := log(1.0 + (_entries.size() - matches.size() + 0.5) / (matches.size() + 0.5))
		for m in matches:
			var entry := _entries[m[0]]
			var title_length: float = entry.title_key.count(" ")
			var length_factor: float = 0.4 + 0.6 * entry.text_key.length() / _average_length
			var score := idf * (m[2] * 2.2 / (m[2] + 1.2 * length_factor))
			if m[1]:
				score += idf * 4.0 * 3.0 / (2.0 + title_length)
			scores[m[0]] = scores.get(m[0], Vector2.ZERO) + Vector2(score, 1)
	var ranked: Array[Vector2] = []
	for i: int in scores:
		# Favors entries that match every word over those that repeat one of them.
		var coverage: float = scores[i].y / terms.size()
		ranked.append(Vector2(scores[i].x * coverage * _entries[i].weight, i))
	ranked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var found: Array[Dictionary] = []
	for r: Vector2 in ranked.slice(0, limit + 5):
		found.append(_entries[int(r.y)])
	return found


## Lowercase words with identifiers split: "CharacterBody2D" becomes " character body 2d ".
func _words(text: String) -> String:
	var split := _camel_regex.sub(text, "$1 $2", true)
	split = _acronym_regex.sub(split, "$1 $2", true)
	return " " + _separator_regex.sub(split, " ", true).to_lower() + " "


func _stem(word: String) -> String:
	if word.length() > 5 and word.ends_with("ing"):
		return word.trim_suffix("ing")
	if word.length() > 3 and word.ends_with("s") and not word.ends_with("ss"):
		return word.trim_suffix("s")
	return word


# Building the index


func _build(api: Dictionary, gdscript_xml: String) -> void:
	for c: Dictionary in api.classes + api.builtin_classes:
		_add_class(c)
	_classes["@GlobalScope"] = {"inherits": "", "entries": []}
	for f: Dictionary in api.utility_functions:
		_add("@GlobalScope", f.name, "function", _method_signature(f), f.get("description", ""))
	for e: Dictionary in api.global_enums:
		_add_enum("@GlobalScope", e.name, e)
	_add_gdscript(gdscript_xml)
	var total := 0
	for entry in _entries:
		total += entry.text_key.length()
	_average_length = maxf(1.0, float(total) / _entries.size())


func _add(owner: String, title: String, kind: String, signature: String, text: String) -> void:
	var weight := 1.5 if owner in COMMON else 1.0
	if kind == "class":
		weight *= 1.3
	if DEPRECATED.has(owner):
		weight *= 0.5
	var entry := {
		"title": title,
		"title_lower": title.to_lower(),
		"kind": kind,
		"signature": signature,
		"text": text,
		"weight": weight,
		"title_key": _words(title),
		"text_key": _words(text),
	}
	_entries.append(entry)
	_classes[owner].entries.append(entry)


func _add_class(c: Dictionary) -> void:
	var owner: String = c.name
	var inherits: String = c.get("inherits", "")
	_classes[owner] = {"inherits": inherits, "entries": []}
	var text := "%s\n%s" % [c.get("brief_description", ""), c.get("description", "")]
	if DEPRECATED.has(owner):
		text = "[b]%s[/b]\n%s" % [DEPRECATED[owner], text]
	_add(owner, owner, "class", owner + (" extends " + inherits if inherits else ""), text)
	for m: Dictionary in c.get("constructors", []):
		m.merge({"name": owner, "return_type": owner})
		_add(owner, "%s.%s" % [owner, owner], "method", _method_signature(m), m.get("description", ""))
	for m: Dictionary in c.get("methods", []):
		_add(owner, "%s.%s" % [owner, m.name], "method", _method_signature(m), m.get("description", ""))
	for p: Dictionary in c.get("properties", []) + c.get("members", []):
		_add(owner, "%s.%s" % [owner, p.name], "property", "%s: %s" % [p.name, _type(p.type)], p.get("description", ""))
	for s: Dictionary in c.get("signals", []):
		_add(owner, "%s.%s" % [owner, s.name], "signal", "signal %s(%s)" % [s.name, _arguments(s)], s.get("description", ""))
	for k: Dictionary in c.get("constants", []):
		_add(owner, "%s.%s" % [owner, k.name], "constant", "%s = %s" % [k.name, _number(k.value)], k.get("description", ""))
	for e: Dictionary in c.get("enums", []):
		_add_enum(owner, "%s.%s" % [owner, e.name], e)


func _add_enum(owner: String, title: String, e: Dictionary) -> void:
	var values := PackedStringArray()
	for v: Dictionary in e.values:
		values.append("- [code]%s[/code] = %s %s" % [v.name, _number(v.value), v.get("description", "")])
	_add(owner, title, "enum", "enum " + e.name, "\n".join(values))


func _add_gdscript(xml_path: String) -> void:
	_classes["@GDScript"] = {"inherits": "", "entries": []}
	var xml := XMLParser.new()
	if xml.open(xml_path) != OK:
		return
	var name := ""
	var returns := "void"
	var args := PackedStringArray()
	while xml.read() == OK:
		var type := xml.get_node_type()
		if type != XMLParser.NODE_ELEMENT and type != XMLParser.NODE_ELEMENT_END:
			continue
		var tag := xml.get_node_name()
		if type == XMLParser.NODE_ELEMENT:
			match tag:
				"method", "annotation":
					name = xml.get_named_attribute_value("name")
					returns = "void"
					args = []
				"return":
					returns = xml.get_named_attribute_value("type")
				"param":
					var arg := "%s: %s" % [xml.get_named_attribute_value("name"), xml.get_named_attribute_value("type")]
					if xml.has_attribute("default"):
						arg += " = " + xml.get_named_attribute_value("default")
					args.append(arg)
		elif tag in ["method", "annotation"]:
			var signature := "%s(%s)" % [name, ", ".join(args)]
			if tag == "method":
				signature += " -> " + returns
			_add("@GDScript", name, "function" if tag == "method" else "annotation", signature, GDScriptDocs.SUMMARIES.get(name, ""))


func _ancestors(owner: String) -> PackedStringArray:
	var chain := PackedStringArray()
	var parent: String = _classes[owner].inherits
	while _classes.has(parent):
		chain.append(parent)
		parent = _classes[parent].inherits
	return chain


# Formatting


func _format(entry: Dictionary, max_chars: int) -> String:
	var text := to_markdown(entry.text)
	if text.length() > max_chars:
		text = text.left(max_chars) + "…"
		if text.count("```") % 2:
			text += "\n```"
	return "### %s (%s)\n`%s`\n%s" % [entry.title, entry.kind, entry.signature, text if text else "(no description)"]


## Converts the reference's BBCode to Markdown, keeping only the GDScript samples.
func to_markdown(bbcode: String) -> String:
	if _markup.is_empty():
		for rule: Array in [
			["\\[csharp[^\\]]*\\][\\s\\S]*?\\[/csharp\\]", ""],
			["\\[/?codeblocks\\]", ""],
			["\\[(?:gdscript|codeblock)[^\\]]*\\]\\n?([\\s\\S]*?)\\n?\\[/(?:gdscript|codeblock)\\]", "\n```gdscript\n$1\n```\n"],
			["\\[code[^\\]]*\\]([\\s\\S]*?)\\[/code\\]", "`$1`"],
			["\\[url=([^\\]]*)\\]([\\s\\S]*?)\\[/url\\]", "$2 ($1)"],
			["\\[(?:method|member|signal|constant|enum|param|annotation|constructor|operator|theme_item) ([^\\]]+)\\]", "`$1`"],
			["\\[/?b\\]", "**"],
			["\\[/?i\\]", "*"],
			["\\[/?(?:kbd|u|s|center)\\]", ""],
			["\\[([A-Z@]\\w+)\\](?!\\()", "`$1`"],
			["\\n{3,}", "\n\n"],
		]:
			_markup.append([RegEx.create_from_string(rule[0]), rule[1]])
	var out := bbcode
	for rule in _markup:
		out = rule[0].sub(out, rule[1], true)
	return out.strip_edges()


func _method_signature(m: Dictionary) -> String:
	var returns: String = m.get("return_value", {}).get("type", m.get("return_type", "void"))
	var flags := PackedStringArray()
	for flag: String in ["static", "virtual", "const"]:
		if m.get("is_" + flag, false):
			flags.append(flag)
	return "%s(%s) -> %s%s" % [m.name, _arguments(m), _type(returns), " [%s]" % ", ".join(flags) if flags else ""]


func _arguments(m: Dictionary) -> String:
	var args := PackedStringArray()
	for a: Dictionary in m.get("arguments", []):
		args.append("%s: %s%s" % [a.name, _type(a.type), " = " + str(a.default_value) if a.has("default_value") else ""])
	if m.get("is_vararg", false):
		args.append("...")
	return ", ".join(args)


func _type(raw: String) -> String:
	if raw.begins_with("typedarray::"):
		return "Array[%s]" % raw.trim_prefix("typedarray::").get_slice(":", raw.trim_prefix("typedarray::").count(":"))
	if raw.begins_with("typeddictionary::"):
		return "Dictionary[%s]" % raw.trim_prefix("typeddictionary::").replace(";", ", ")
	return raw.trim_prefix("enum::").trim_prefix("bitfield::")


## JSON numbers arrive as floats, but constants are nearly always integers.
func _number(value: Variant) -> String:
	return str(int(value)) if value is float and value == floorf(value) else str(value)


func _remove_recursive(dir: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_remove_recursive(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
