extends SceneTree
## Installs without opening the editor:
## godot --headless --path <project> -s res://addons/godot_boost/server/install.gd -- claude cursor codex

const Installer := preload("../core/installer.gd")


func _init() -> void:
	var agents := OS.get_cmdline_user_args()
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
	installer.install(agents)
	for path in installer.written:
		print("Updated ", path)
	for warning in installer.warnings:
		print("Warning: ", warning)
	quit()
