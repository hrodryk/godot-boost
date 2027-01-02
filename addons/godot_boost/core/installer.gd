extends RefCounted
## Writes guidelines, skills and the MCP configuration for the chosen agents.

const Project := preload("project.gd")
const Rules := preload("rules.gd")
const MANIFEST := "res://.godot-boost.json"
## Other MCP servers that the guidelines explain when the project has them, and the package names or
## addresses that identify each one. The key is the name of its guidelines file, and of the placeholder in it.
const COMPANIONS: Dictionary[String, Array] = {
	"runtime": ["godot-mcp-runtime"],
	# blender-mcp is the former name, and blender_mcp the Python module.
	"blender": ["mcp-for-blender", "blender-mcp", "blender_mcp"],
	"linear": ["mcp.linear.app"],
	"lmms": ["lmms-mcp", "lmms_mcp"],
	"sfxbrew": ["sfxbrew"],
}
## Agents that read this file can also expand environment variables with a default value in it.
const SHARED_CONFIG := ".mcp.json"
## Folder in which another addon can ship its own guidelines.md and skills for agents.
const GUIDANCE_DIR := "boost"
const TAG_OPEN := "<godot-boost-guidelines>"
const TAG_CLOSE := "</godot-boost-guidelines>"

## `detect` lists files that suggest the agent is already used in the project.
const AGENTS: Dictionary[String, Dictionary] = {
	"claude": {"label": "Claude Code", "detect": [".claude", "CLAUDE.md", ".mcp.json"], "guidelines": "CLAUDE.md", "skills": ".claude/skills", "mcp": SHARED_CONFIG},
	"copilot": {"label": "GitHub Copilot", "detect": [".github/copilot-instructions.md", ".github/skills"], "guidelines": "AGENTS.md", "skills": ".github/skills", "mcp": SHARED_CONFIG},
	"cursor": {"label": "Cursor", "detect": [".cursor"], "guidelines": "AGENTS.md", "skills": ".agents/skills", "mcp": ".cursor/mcp.json"},
	"codex": {"label": "Codex", "detect": [".codex"], "guidelines": "AGENTS.md", "skills": ".agents/skills", "mcp": ".codex/config.toml"},
	"gemini": {"label": "Gemini CLI", "detect": [".gemini", "GEMINI.md"], "guidelines": "GEMINI.md", "skills": ".agents/skills", "mcp": ".gemini/settings.json"},
}

var written := PackedStringArray()
var removed := PackedStringArray()
var warnings := PackedStringArray()
var _dry_run := false


static func detect_agents() -> PackedStringArray:
	var found := PackedStringArray()
	for agent in AGENTS:
		for path: String in AGENTS[agent].detect:
			if _exists("res://" + path) and not agent in found:
				found.append(agent)
	return found


## Agents chosen in the last install. Empty when Godot Boost is not installed.
static func installed_agents() -> PackedStringArray:
	return PackedStringArray(_read_manifest().get("agents", []))


## Whether project rules are on. They are unless the user turned them off.
static func rules_enabled() -> bool:
	return _read_manifest().get("rules", true)


## Whether .mcp.json has no paths from this computer, so that it can be committed.
static func is_shared() -> bool:
	return _read_manifest().get("shared", false)


## Folder names of the addons whose guidance the user accepted.
static func accepted_addons() -> PackedStringArray:
	return PackedStringArray(_read_manifest().get("addons", []))


## Those of `addons`, from Project.load_info(), that ship guidelines or skills for agents.
static func addons_with_guidance(addons: Array) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for addon: Dictionary in addons:
		if _addon_guidelines(addon.dir) or _addon_skills(addon.dir):
			found.append(addon)
	return found


## Whether any of these agents reads .mcp.json.
static func can_share(agents: PackedStringArray) -> bool:
	return Array(agents).any(func(id: String) -> bool: return AGENTS[id].mcp == SHARED_CONFIG)


## Whether installing again would change something, for example after a Godot or addon upgrade.
static func is_outdated() -> bool:
	var check := new()
	check.install(installed_agents(), rules_enabled(), is_shared(), accepted_addons(), true)
	return not check.written.is_empty() or not check.removed.is_empty()


## Agents from the last install that are no longer in `agents` lose what Godot Boost wrote for them,
## so an empty list uninstalls. Project rules belong to the user and stay.
## `accepted` has the folder names of the addons whose own guidelines and skills are included. Their
## text instructs the agent, so it is never included without the user's choice.
func install(agents: PackedStringArray, rules := true, shared := false, accepted := PackedStringArray(), dry_run := false) -> void:
	_dry_run = dry_run
	written.clear()
	removed.clear()
	warnings.clear()
	var info := Project.load_info()
	# An addon that was removed has to be accepted again if it comes back.
	var guides := addons_with_guidance(info.addons).filter(func(a: Dictionary) -> bool: return a.dir in accepted)
	var skills := _collect_skills(info.addons, rules, guides)
	var owned := PackedStringArray(_read_manifest().get("skills", []))
	_remove_unused(agents, owned)
	if agents.is_empty():
		if _exists(MANIFEST):
			_delete(MANIFEST.trim_prefix("res://"))
		return
	var installed := PackedStringArray()
	var done := {}
	for id in agents:
		var agent: Dictionary = AGENTS[id]
		if not done.has(agent.guidelines):
			var guidelines := compose_guidelines(info, rules, _find_companions(agents, agent.guidelines), guides)
			_edit(agent.guidelines, merge_block.bind(guidelines))
		var server := shared_server_command() if shared and agent.mcp == SHARED_CONFIG else server_command()
		_edit(agent.mcp, (merge_toml if agent.mcp.ends_with(".toml") else merge_json).bind(server))
		if not done.has(agent.skills):
			installed.append_array(_install_skills(agent.skills, skills, owned))
		done[agent.guidelines] = true
		done[agent.skills] = true
	if shared and can_share(agents) and OS.get_environment("GODOT_PATH").is_empty():
		warnings.append("Set the GODOT_PATH environment variable to %s, unless the godot command already works in your terminal." % server_command().command)
	if rules and not dry_run:
		Rules.write_index()
	var choices := {"agents": agents, "rules": rules, "shared": shared, "skills": installed}
	if guides:
		choices["addons"] = guides.map(func(a: Dictionary) -> String: return a.dir)
	var manifest := JSON.stringify(choices, "  ", false) + "\n"
	_edit(MANIFEST.trim_prefix("res://"), func(_old: String) -> String: return manifest)


## Command that starts the MCP server with the Godot that is running now.
static func server_command() -> Dictionary:
	var godot := OS.get_executable_path()
	# On Windows, the regular executable is not attached to a console. The one beside it is.
	var console := godot.get_basename() + "_console.exe"
	if OS.get_name() == "Windows" and FileAccess.file_exists(console):
		godot = console
	var root := ProjectSettings.globalize_path("res://")
	return {"command": godot, "args": ["--headless", "--no-header", "--path", root, "--log-file",
			root.path_join(".godot/godot_boost/server.log"), "-s", Project.ADDON_DIR + "/server/server.gd"]}


## The same command on every computer. The agent expands the variables: GODOT_PATH is set by each
## person, and TEMP always exists on Windows. The log path has to be absolute, because Godot crashes
## when a relative one is in a folder that does not exist, such as .godot in a new clone.
static func shared_server_command() -> Dictionary:
	var name := str(ProjectSettings.get_setting("application/config/name", "")).to_lower()
	var slug := RegEx.create_from_string("[^a-z0-9]+").sub(name, "-", true)
	return {"command": "${GODOT_PATH:-godot}", "args": ["--headless", "--no-header", "--path", ".", "--log-file",
			"${TEMP:-/tmp}/godot-boost-%s.log" % slug, "-s", Project.ADDON_DIR + "/server/server.gd"]}


## Name that the user gave to the server with one of these identifiers in an MCP configuration, or "".
static func find_server(config: String, is_toml: bool, identifiers: Array) -> String:
	var matches := func(text: String) -> bool: return identifiers.any(func(identifier: String) -> bool: return identifier in text)
	if not matches.call(config):
		return ""
	if is_toml:
		for table in ("\n" + config).split("\n[", false):
			var header := RegEx.create_from_string("^mcp_servers\\.\"?([^\\].\"]+)\"?\\]").search(table)
			if header and matches.call(table):
				return header.get_string(1)
		return ""
	var json := JSON.new()
	if json.parse(config) != OK or not json.data is Dictionary:
		return ""
	var servers: Variant = json.data.get("mcpServers")
	if servers is Dictionary:
		for name: String in servers:
			if matches.call(JSON.stringify(servers[name])):
				return name
	return ""


## Names of the companion servers configured for any of the agents that read this guidelines file.
static func _find_companions(agents: PackedStringArray, guidelines_file: String) -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {}
	for id in agents:
		var agent: Dictionary = AGENTS[id]
		var path: String = "res://" + agent.mcp
		if agent.guidelines == guidelines_file and FileAccess.file_exists(path):
			var config := FileAccess.get_file_as_string(path)
			for companion in COMPANIONS:
				var name := find_server(config, path.ends_with(".toml"), COMPANIONS[companion])
				if name and not found.has(companion):
					found[companion] = name
	return found


## Core rules, one file per engine minor version up to the project's, and the project's own rules.
## `companions` has the names of the other MCP servers the project uses, by their key in COMPANIONS.
## `guides` has the addons whose own guidelines are included.
static func compose_guidelines(info: Dictionary, rules := true, companions: Dictionary[String, String] = {}, guides: Array = []) -> String:
	var dir := Project.ADDON_DIR.path_join("guidelines")
	var parts := PackedStringArray()
	var files := ["core.md"]
	for companion in COMPANIONS:
		if companions.has(companion):
			files.append(companion + ".md")
	files.append("gdscript.md")
	for minor in range(str(info.version).get_slice(".", 1).to_int(), -1, -1):
		files.append("4.%d.md" % minor)
	for file: String in files:
		if FileAccess.file_exists(dir.path_join(file)):
			var part := FileAccess.get_file_as_string(dir.path_join(file)).strip_edges().replace("{{version}}", info.version)
			for companion in companions:
				part = part.replace("{{%s}}" % companion, companions[companion])
			parts.append(part)
	if not info.addons.is_empty():
		var lines := PackedStringArray(["## Installed addons", "", "Prefer these over writing your own equivalent. Read their source for the API, and do not edit them.", ""])
		for a: Dictionary in info.addons:
			var usage := ". Run the tests with the `run_tests` tool." if a.dir == "gut" else ""
			lines.append("- %s %s (`addons/%s`)%s" % [a.name, a.version, a.dir, usage])
		parts.append("\n".join(lines))
	for addon: Dictionary in guides:
		var text := _addon_guidelines(addon.dir)
		if text:
			parts.append("## %s addon\n\n%s" % [addon.name, text])
	if rules:
		var recorded := Rules.summary()
		var section := FileAccess.get_file_as_string(dir.path_join("rules.md")).strip_edges()
		parts.append(section.replace("{{rules}}", "Recorded rules:\n\n" + "\n".join(recorded) if recorded else "No rules have been recorded yet."))
	return "\n\n".join(parts)


## The guidelines that an addon ships, or "". Our tags would break the block that contains them.
static func _addon_guidelines(addon: String) -> String:
	var path := "res://addons".path_join(addon).path_join(GUIDANCE_DIR).path_join("guidelines.md")
	if not FileAccess.file_exists(path):
		return ""
	var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	return text.replace(TAG_OPEN, "").replace(TAG_CLOSE, "").strip_edges()


## The skills that an addon ships: the path of each SKILL.md, by name.
static func _addon_skills(addon: String) -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {}
	var dir := "res://addons".path_join(addon).path_join(GUIDANCE_DIR).path_join("skills")
	if DirAccess.dir_exists_absolute(dir):
		for skill in DirAccess.get_directories_at(dir):
			var path := dir.path_join(skill).path_join("SKILL.md")
			if FileAccess.file_exists(path):
				found[skill] = path
	return found


## The path of each SKILL.md to install, by name. The first skill with a name wins, and ours come first.
func _collect_skills(addons: Array, rules: bool, guides: Array) -> Dictionary[String, String]:
	var skills: Dictionary[String, String] = {}
	for skill in select_skills(addons, rules):
		skills[skill] = Project.ADDON_DIR.path_join("skills").path_join(skill).path_join("SKILL.md")
	for addon: Dictionary in guides:
		var shipped := _addon_skills(addon.dir)
		for skill in shipped:
			if skills.has(skill):
				warnings.append("Skipped the skill %s of %s: another one has the same name." % [skill, addon.name])
			else:
				skills[skill] = shipped[skill]
	return skills


## Skills with `requires-addon` in their frontmatter are only installed next to that addon, and
## those with `requires-feature: rules` only when project rules are on.
static func select_skills(addons: Array, rules := true) -> PackedStringArray:
	var dir := Project.ADDON_DIR.path_join("skills")
	var addon_regex := RegEx.create_from_string("(?m)^\\s*requires-addon:\\s*(\\S+)")
	var feature_regex := RegEx.create_from_string("(?m)^\\s*requires-feature:\\s*rules\\s*$")
	var selected := PackedStringArray()
	for skill in DirAccess.get_directories_at(dir):
		var text := FileAccess.get_file_as_string(dir.path_join(skill).path_join("SKILL.md"))
		var addon := addon_regex.search(text)
		if addon and not addons.any(func(a: Dictionary) -> bool: return a.dir.to_lower() == addon.get_string(1)):
			continue
		if feature_regex.search(text) and not rules:
			continue
		selected.append(skill)
	return selected


# Merging. These return the new text, or an explanation starting with "Error:".


## Replaces only our tagged block, keeping everything the user wrote.
static func merge_block(existing: String, content: String) -> String:
	var block := "%s\n%s\n%s" % [TAG_OPEN, content, TAG_CLOSE]
	var start := existing.find(TAG_OPEN)
	var end := existing.find(TAG_CLOSE)
	if start != -1 and end > start:
		return existing.left(start) + block + existing.substr(end + TAG_CLOSE.length())
	if start != -1 or end != -1:
		return "Error: it has an incomplete %s block. Remove it and try again" % TAG_OPEN
	if existing.strip_edges().is_empty():
		return block + "\n"
	return "%s\n\n%s\n" % [existing.strip_edges(false, true), block]


static func remove_block(existing: String) -> String:
	var start := existing.find(TAG_OPEN)
	var end := existing.find(TAG_CLOSE)
	if start == -1 and end == -1:
		return existing
	if start == -1 or end < start:
		return "Error: it has an incomplete %s block. Remove it by hand" % TAG_OPEN
	var before := existing.left(start).strip_edges(false, true)
	var after := existing.substr(end + TAG_CLOSE.length()).strip_edges()
	var kept := before + ("\n\n" if before and after else "") + after
	return kept + "\n" if kept else ""


static func remove_json(existing: String) -> String:
	var json := JSON.new()
	if json.parse(existing) != OK or not json.data is Dictionary:
		return "Error: it is not a valid JSON configuration"
	var config: Dictionary = _restore_integers(json.data)
	var servers: Variant = config.get("mcpServers")
	if not servers is Dictionary or not servers.has("godot-boost"):
		return existing
	servers.erase("godot-boost")
	if servers.is_empty():
		config.erase("mcpServers")
	return _stringify(config, existing) if config else ""


static func merge_json(existing: String, server: Dictionary) -> String:
	var json := JSON.new()
	json.data = {}
	if not existing.strip_edges().is_empty():
		if json.parse(existing) != OK or not json.data is Dictionary or not json.data.get("mcpServers", {}) is Dictionary:
			return "Error: it is not a valid JSON configuration"
	var config: Dictionary = _restore_integers(json.data)
	var servers: Dictionary = config.get_or_add("mcpServers", {})
	if servers.get("godot-boost") == server:
		return existing
	servers["godot-boost"] = server
	return _stringify(config, existing)


## Uses the indentation of the existing text.
static func _stringify(config: Dictionary, existing: String) -> String:
	var indent := RegEx.create_from_string("(?m)^([ \\t]+)\"").search(existing)
	return JSON.stringify(config, indent.get_string(1) if indent else "  ", false) + "\n"


static func merge_toml(existing: String, server: Dictionary) -> String:
	# JSON strings and string arrays are also valid TOML.
	var table := "[mcp_servers.godot-boost]\ncommand = %s\nargs = %s\n" % [JSON.stringify(server.command), JSON.stringify(server.args)]
	var current := _find_toml_table(existing)
	if current:
		return (existing.left(current.get_start()) + table + existing.substr(current.get_end())).strip_edges(false, true) + "\n"
	return table if existing.strip_edges().is_empty() else "%s\n\n%s" % [existing.strip_edges(false, true), table]


static func remove_toml(existing: String) -> String:
	var current := _find_toml_table(existing)
	if current == null:
		return existing
	var before := existing.left(current.get_start()).strip_edges(false, true)
	var after := existing.substr(current.get_end()).strip_edges()
	var kept := before + ("\n\n" if before and after else "") + after
	return kept + "\n" if kept else ""


static func _find_toml_table(text: String) -> RegExMatch:
	return RegEx.create_from_string("(?m)^\\[mcp_servers\\.godot-boost\\][^\\n]*\\n(?:(?!\\s*\\[)[^\\n]*(?:\\n|$))*").search(text)


## Godot reads every JSON number as a float and would write 30 back as 30.0.
static func _restore_integers(value: Variant) -> Variant:
	if value is float and value == floorf(value) and absf(value) < 1e15:
		return int(value)
	if value is Array:
		return value.map(_restore_integers)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _restore_integers(value[key])
		return out
	return value


# Files


static func _read_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	return data if data is Dictionary else {}


static func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


func _remove_unused(agents: PackedStringArray, owned: PackedStringArray) -> void:
	var used := {}
	for id in agents:
		for key: String in ["guidelines", "skills", "mcp"]:
			used[AGENTS[id][key]] = true
	for id in installed_agents():
		if not AGENTS.has(id):
			continue
		var agent: Dictionary = AGENTS[id]
		if not used.has(agent.guidelines) and _exists("res://" + agent.guidelines):
			_edit(agent.guidelines, remove_block)
		if not used.has(agent.mcp) and _exists("res://" + agent.mcp):
			_edit(agent.mcp, remove_toml if agent.mcp.ends_with(".toml") else remove_json)
	for path in owned:
		if not used.has(path.get_base_dir().get_base_dir()) and _exists("res://" + path):
			_delete(path)


func _edit(path: String, change: Callable) -> void:
	var file_path := "res://" + path
	var existing := FileAccess.get_file_as_string(file_path) if FileAccess.file_exists(file_path) else ""
	var next: String = change.call(existing)
	if next.begins_with("Error: "):
		warnings.append("Skipped %s: %s." % [path, next.trim_prefix("Error: ")])
	elif next.is_empty() and existing:
		_delete(path)
	elif next != existing:
		_store(path, next)


## Also removes the folders that this leaves empty.
func _delete(path: String) -> void:
	# A guidelines file can be shared by two agents that were both unchecked.
	if path in removed:
		return
	removed.append(path)
	if _dry_run:
		return
	var error := DirAccess.remove_absolute("res://" + path)
	if error:
		warnings.append("Could not remove %s: %s." % [path, error_string(error)])
		return
	var dir := path.get_base_dir()
	while dir and DirAccess.remove_absolute("res://" + dir) == OK:
		dir = dir.get_base_dir()


func _store(path: String, text: String) -> void:
	if not _dry_run:
		DirAccess.make_dir_recursive_absolute("res://".path_join(path.get_base_dir()))
		var file := FileAccess.open("res://" + path, FileAccess.WRITE)
		if file == null:
			warnings.append("Could not write %s: %s." % [path, error_string(FileAccess.get_open_error())])
			return
		file.store_string(text)
	written.append(path)


## `owned` has the skill files written by earlier installs. Any other file belongs to the user.
func _install_skills(base: String, skills: Dictionary[String, String], owned: PackedStringArray) -> PackedStringArray:
	var installed := PackedStringArray()
	for path in owned:
		if path.begins_with(base + "/") and not path.get_base_dir().get_file() in skills and _exists("res://" + path):
			_delete(path)
	for skill in skills:
		var path := base.path_join(skill).path_join("SKILL.md")
		if _exists("res://" + path) and not path in owned:
			warnings.append("Skipped %s: a skill with this name already exists." % path.get_base_dir())
			continue
		installed.append(path)
		var content := FileAccess.get_file_as_string(skills[skill])
		_edit(path, func(_old: String) -> String: return content)
	return installed
