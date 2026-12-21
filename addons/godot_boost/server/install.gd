extends SceneTree
## Installs without opening the editor:
## godot --headless --path <project> -s res://addons/godot_boost/server/install.gd -- claude cursor codex
## Add --no-rules to turn project rules off, or --rules to turn them back on.
## Add --shared for a Claude Code configuration that can be committed, or --no-shared to undo it.

const Installer := preload("../core/installer.gd")


func _init() -> void:
	var agents := PackedStringArray()
	var rules := Installer.rules_enabled()
	var shared := Installer.is_shared()
	for arg in OS.get_cmdline_user_args():
		match arg:
			"--rules", "--no-rules":
				rules = arg == "--rules"
			"--shared", "--no-shared":
				shared = arg == "--shared"
			_:
				agents.append(arg)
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
	installer.install(agents, rules, shared)
	for path in installer.written:
		print("Updated ", path)
	for warning in installer.warnings:
		print("Warning: ", warning)
	quit()
