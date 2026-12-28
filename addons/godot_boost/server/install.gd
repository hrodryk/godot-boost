extends SceneTree
## Installs without opening the editor:
## godot --headless --path <project> -s res://addons/godot_boost/server/install.gd -- claude copilot cursor codex gemini
## Add --no-rules to turn project rules off, or --rules to turn them back on.
## Add --uninstall instead of agents to remove everything that Godot Boost wrote, except project rules.
## Add --shared for a .mcp.json that can be committed, or --no-shared to undo it.
## Add --addon=<folder> to include the guidelines and skills that another addon ships for agents, or
## --no-addon=<folder> to leave them out again.

const Project := preload("../core/project.gd")
const Installer := preload("../core/installer.gd")


func _init() -> void:
	var agents := PackedStringArray()
	var rules := Installer.rules_enabled()
	var shared := Installer.is_shared()
	var accepted := Installer.accepted_addons()
	var available := Installer.addons_with_guidance(Project.load_info().addons).map(func(a: Dictionary) -> String: return a.dir)
	var uninstall := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--addon=") or arg.begins_with("--no-addon="):
			var addon := arg.get_slice("=", 1)
			if arg.begins_with("--no-"):
				accepted = PackedStringArray(Array(accepted).filter(func(a: String) -> bool: return a != addon))
			elif not addon in available:
				printerr("No guidelines or skills for agents in addons/%s." % addon)
				quit(1)
				return
			elif not addon in accepted:
				accepted.append(addon)
			continue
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
	installer.install(agents, rules, shared, accepted)
	for path in installer.written:
		print("Updated ", path)
	for path in installer.removed:
		print("Removed ", path)
	for warning in installer.warnings:
		print("Warning: ", warning)
	for addon: String in available:
		if agents and not addon in accepted:
			print("addons/%s has its own guidance for agents. Read addons/%s/%s, then add --addon=%s to include it." % [addon, addon, Installer.GUIDANCE_DIR, addon])
	quit()
