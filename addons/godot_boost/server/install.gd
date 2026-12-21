extends SceneTree
## Installs without opening the editor:
## godot --headless --path <project> -s res://addons/godot_boost/server/install.gd -- claude copilot cursor codex gemini
## Add --no-rules to turn project rules off, or --rules to turn them back on.
## Add --uninstall instead of agents to remove everything that Godot Boost wrote, except project rules.
## Add --shared for a .mcp.json that can be committed, or --no-shared to undo it.

const Installer := preload("../core/installer.gd")


func _init() -> void:
	var agents := PackedStringArray()
	var rules := Installer.rules_enabled()
	var shared := Installer.is_shared()
	var uninstall := false
	for arg in OS.get_cmdline_user_args():
		match arg:
			"--rules", "--no-rules":
				rules = arg == "--rules"
			"--shared", "--no-shared":
				shared = arg == "--shared"
			"--uninstall":
				uninstall = true
			_:
				agents.append(arg)
	if agents.is_empty() and not uninstall:
		agents = Installer.installed_agents()
	var valid := agents.is_empty() == uninstall
	for agent in agents:
		valid = valid and Installer.AGENTS.has(agent)
	if not valid:
		printerr("Choose one or more agents: ", ", ".join(Installer.AGENTS.keys()))
		quit(1)
		return
	var installer := Installer.new()
	installer.install(agents, rules, shared)
	for path in installer.written:
		print("Updated ", path)
	for path in installer.removed:
		print("Removed ", path)
	for warning in installer.warnings:
		print("Warning: ", warning)
	quit()
