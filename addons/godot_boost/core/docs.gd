extends RefCounted
## Searches the class reference of the running Godot version. The engine exports the reference
## itself, once per version, into the user's cache folder.

const Runner := preload("runner.gd")
const Output := preload("output.gd")
const GDScriptDocs := preload("gdscript_docs.gd")
const Vocabulary := preload("vocabulary.gd")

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
	"Dictionary", "String", "Vector2", "Vector3", "NavigationAgent2D", "NavigationAgent3D", "Engine", "OS", "Time", "DisplayServer", "Window", "AudioServer", "@GlobalScope", "@GDScript",
]
## Specialized or internal classes, by the start or end of their name. They rank below the rest.
const NICHE_PREFIXES: PackedStringArray = [
	"VisualShader", "OpenXR", "WebXR", "XR", "Editor", "GLTF", "SkeletonModification", "PhysicsServer",
	"PhysicsDirect", "Multiplayer", "PacketPeer", "StreamPeer", "RenderingServer", "RenderingDevice", "NavigationServer", "TextServer", "RD", "WebRTC",
]
const NICHE_SUFFIXES: PackedStringArray = ["Extension", "ExtensionManager"]
const SYNONYM_WEIGHT := 0.7
## How many further results to list by name only.
const RELATED := 10
const STOP_WORDS: PackedStringArray = [
	"a", "an", "and", "are", "as", "at", "be", "by", "can", "do", "does", "for", "from", "get", "how", "i", "if",
	"in", "is", "it", "make", "my", "of", "on", "or", "that", "the", "this", "to", "use", "using", "what", "when", "with",
	"all", "any", "between", "check", "let", "out", "some", "something", "two", "user", "whether",
]
## In a question these are characters of the game, unless they are part of a class name such as
## AudioStreamPlayer.
const GAME_ACTORS: PackedStringArray = ["player", "enemy", "enemies"]

## Entries are {title, kind, signature, text, weight} plus the *_key texts used to search.
var _entries: Array[Dictionary] = []
## Class name to {inherits, entries}.
var _classes := {}
## Title and text of each entry, in a packed array because every search scans all of it.
var _search_keys := PackedStringArray()
## Lowercase title to the entries that have it.
var _by_title := {}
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


## The best results in full, then the names of the next ones so an agent can spot the right API.
func search(query: String, limit: int) -> String:
	var groups := _grouped(query, limit + RELATED)
	if groups.is_empty():
		return "No results for \"%s\". Try other words, in English, or an API name." % query
	var parts := PackedStringArray()
	for group: Array in groups.slice(0, limit):
		var text := _format(group[0], 1_500)
		if group.size() > 1:
			text += "\nSame in: " + _titles(group.slice(1))
		parts.append(text)
	if groups.size() > limit:
		var related: Array[Dictionary] = []
		for group: Array in groups.slice(limit):
			related.append(group[0])
		parts.append("Also related: " + _titles(related))
	return "\n\n".join(parts)


## Titles found within the first `limit` results, including 2D/3D twins. Used to evaluate the ranking.
func search_titles(query: String, limit: int) -> PackedStringArray:
	var titles := PackedStringArray()
	for group in _grouped(query, limit):
		for entry: Dictionary in group:
			titles.append(entry.title)
	return titles


## Results in order, with the 2D and 3D versions of the same API in one group.
func _grouped(query: String, count: int) -> Array[Array]:
	var groups: Array[Array] = []
	var by_key := {}
	for entry: Dictionary in _exact(query) + _ranked(query, count * 3):
		var key: String = entry.title.replace("2D", "#D").replace("3D", "#D") + entry.kind
		if by_key.has(key):
			if not entry in by_key[key]:
				by_key[key].append(entry)
		elif groups.size() < count:
			by_key[key] = [entry]
			groups.append(by_key[key])
	return groups


func _titles(entries: Array) -> String:
	return ", ".join(entries.map(func(e: Dictionary) -> String: return e.title))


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
	var found: Array[Dictionary] = []
	found.assign(_by_title.get(name, []))
	var owner := find_class(name.get_slice(".", 0))
	if found.is_empty() and "." in name and not owner.is_empty():
		for parent in _ancestors(owner):
			var title := parent.to_lower() + "." + name.get_slice(".", 1)
			found.assign(_by_title.get(title, []))
			if not found.is_empty():
				break
	return found


## BM25 over whole-word prefixes, with the title and the first sentence weighted above the rest.
func _ranked(query: String, limit: int) -> Array[Dictionary]:
	var concepts := _concepts(query)
	var scores := {}
	for concept in concepts:
		# A concept counts once per entry, by its best word: the one in the query or a synonym.
		var best := {}
		for i in concept.size():
			var word_scores := _score_word(concept[i])
			var weight := 1.0 if i == 0 else SYNONYM_WEIGHT
			for entry: int in word_scores:
				best[entry] = maxf(best.get(entry, 0.0), word_scores[entry] * weight)
		for entry: int in best:
			scores[entry] = scores.get(entry, Vector2.ZERO) + Vector2(best[entry], 1)
	# Favors entries that match every concept over those that repeat one of them.
	var totals := {}
	for i: int in scores:
		totals[i] = scores[i].x * scores[i].y / concepts.size() * _entries[i].weight
	# A class whose members match the question is a good answer too, even if its own text does not.
	for i: int in totals.keys():
		var overview: int = _entries[i].overview
		if overview != i and overview >= 0:
			totals[overview] = maxf(totals.get(overview, 0.0), totals[i] * 0.8)
	var ranked: Array[Vector2] = []
	for i: int in totals:
		ranked.append(Vector2(totals[i], i))
	ranked.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var found: Array[Dictionary] = []
	for r: Vector2 in ranked.slice(0, limit):
		found.append(_entries[int(r.y)])
	return found


## Each search word followed by its synonyms.
func _concepts(query: String) -> Array[PackedStringArray]:
	var text := _words(query)
	var concepts: Array[PackedStringArray] = []
	for phrase in Vocabulary.PHRASES:
		if " %s " % phrase in text:
			text = text.replace(" %s " % phrase, " ")
			for word in Vocabulary.PHRASES[phrase].split(" "):
				concepts.append(PackedStringArray([word]))
	var is_player_class := RegEx.create_from_string(" (?:animation|audio|video|stream|sound|music) ").search(text) != null
	var seen := PackedStringArray()
	for word in text.split(" ", false):
		var term := _stem(word)
		if word in STOP_WORDS or term in seen or (word in GAME_ACTORS and not is_player_class):
			continue
		seen.append(term)
		var concept := PackedStringArray([term])
		var synonyms: String = Vocabulary.SYNONYMS.get(word, Vocabulary.SYNONYMS.get(term, ""))
		concept.append_array(synonyms.split(" ", false))
		concepts.append(concept)
	return concepts


## Score of every entry that has the word, by entry index.
func _score_word(word: String) -> Dictionary:
	var needle := " " + word
	var matches: Array[int] = []
	for i in _entries.size():
		if needle in _search_keys[i]:
			matches.append(i)
	var idf := log(1.0 + (_entries.size() - matches.size() + 0.5) / (matches.size() + 0.5))
	var scores := {}
	for i in matches:
		var entry := _entries[i]
		var count: int = entry.text_key.count(needle)
		var length_factor: float = 0.4 + 0.6 * entry.text_key.length() / _average_length
		var score := count * 2.2 / (count + 1.2 * length_factor)
		if needle in entry.lead_key:
			score += 1.0
		if needle in entry.title_key:
			# Exact words beat prefixes: "pause" should not favor "paused" and "pausable" equally.
			var strength := 12.0 if needle + " " in entry.title_key else 10.0
			score += strength / (2.0 + entry.title_key.count(" "))
		scores[i] = score * idf
	return scores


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
	if DEPRECATED.has(owner) or _is_niche(owner):
		weight *= 0.5
	var text_key := _words(text)
	var title_key := _words(title)
	var entry := {
		"title": title,
		"kind": kind,
		"signature": signature,
		"text": text,
		"weight": weight,
		# Index of the entry that describes the whole class.
		"overview": _classes[owner].get("overview", -1),
		"title_key": title_key,
		"text_key": text_key,
		"lead_key": _words(text.get_slice(". ", 0).left(200)),
	}
	if kind == "class":
		_classes[owner].overview = _entries.size()
	_entries.append(entry)
	_search_keys.append(title_key + text_key)
	_by_title.get_or_add(title.to_lower(), []).append(entry)
	_classes[owner].entries.append(entry)


func _is_niche(owner: String) -> bool:
	for prefix in NICHE_PREFIXES:
		if owner.begins_with(prefix):
			return true
	for suffix in NICHE_SUFFIXES:
		if owner.ends_with(suffix):
			return true
	return false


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
			# Callouts, from Godot 4.8 on.
			["\\[note\\]", "**Note:** "],
			["\\[tip\\]", "**Tip:** "],
			["\\[important\\]", "**Important:** "],
			["\\[warning\\]", "**Warning:** "],
			["\\[/(?:note|tip|important|warning)\\]", ""],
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
