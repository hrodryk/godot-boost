extends SceneTree
## Installs without opening the editor:
## godot --headless --path <project> -s res://addons/godot_boost/server/install.gd -- claude cursor codex
## Add --no-rules to turn project rules off, or --rules to turn them back on.

const Installer := preload("../core/installer.gd")


func _init() -> void:
	var agents := OS.get_cmdline_user_args()
	var rules := Installer.rules_enabled()
	if "--no-rules" in agents or "--rules" in agents:
		rules = "--rules" in agents
		agents = Array(agents).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if agents.is_empty():
		agents = Installer.installed_agents()
	var valid := not agents.is_empty()
	for agent in agents:
		valid = valid and Installer.AGENTS.has(agent)
	if not valid:
		printerr("Choose one or more agents: ", ", ".join(Installer.AGENTS.keys()))
		quit(1)
		return
	var installer := Installer.new()
	installer.install(agents, rules)
	for path in installer.written:
		print("Updated ", path)
	for warning in installer.warnings:
		print("Warning: ", warning)
	quit()
