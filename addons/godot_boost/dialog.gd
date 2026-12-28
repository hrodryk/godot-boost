@tool
extends ConfirmationDialog
## Lets the user choose agents and install Godot Boost for them.

const Project := preload("core/project.gd")
const Installer := preload("core/installer.gd")

var _boxes: Dictionary[String, CheckBox] = {}
var _addon_boxes: Dictionary[String, CheckBox] = {}
var _addons := VBoxContainer.new()
var _rules := CheckBox.new()
var _shared := CheckBox.new()
var _status := Label.new()
var _idle_text := ""


func _init() -> void:
	title = "Godot Boost"
	ok_button_text = "Install"
	cancel_button_text = "Close"
	dialog_hide_on_ok = false

	var layout := VBoxContainer.new()
	add_child(layout)
	var intro := Label.new()
	intro.text = "Which coding agents do you use in this project?"
	layout.add_child(intro)
	for agent in Installer.AGENTS:
		var info := Installer.AGENTS[agent]
		var box := CheckBox.new()
		box.text = info.label
		box.tooltip_text = "Writes %s, %s and %s" % [info.guidelines, info.skills, info.mcp]
		box.toggled.connect(func(_on: bool) -> void: _update_button())
		layout.add_child(box)
		_boxes[agent] = box
	_rules.text = "Project rules (.ai/rules)"
	_rules.tooltip_text = "Lets agents record this project's conventions and follow them in later sessions."
	layout.add_child(HSeparator.new())
	layout.add_child(_rules)
	_shared.text = "Share .mcp.json (Claude Code and GitHub Copilot)"
	_shared.tooltip_text = "Leaves the paths of this computer out of the file, so you can commit it. Each person sets the GODOT_PATH environment variable."
	layout.add_child(_shared)
	layout.add_child(_addons)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(480, 0)
	layout.add_child(_status)
	confirmed.connect(_install)


func open() -> void:
	var installed := Installer.installed_agents()
	var selected := installed if installed else Installer.detect_agents()
	if selected.is_empty():
		selected = ["claude"]
	for agent in _boxes:
		_boxes[agent].button_pressed = agent in selected
	_rules.button_pressed = Installer.rules_enabled()
	_shared.button_pressed = Installer.is_shared()
	_list_addons()
	if installed.is_empty():
		_idle_text = "Your own content in these files is kept."
	elif Installer.is_outdated():
		_idle_text = "Godot, an addon or Godot Boost changed. Click Update to refresh the files."
	else:
		_idle_text = "Installed and up to date."
	_update_button()
	popup_centered()


## One checkbox for each addon that ships guidance. They start unchecked: the text instructs the agent.
func _list_addons() -> void:
	for child in _addons.get_children():
		_addons.remove_child(child)
		child.queue_free()
	_addon_boxes.clear()
	var available := Installer.addons_with_guidance(Project.load_info().addons)
	_addons.visible = not available.is_empty()
	if available.is_empty():
		return
	_addons.add_child(HSeparator.new())
	var label := Label.new()
	label.text = "Include the guidelines and skills of these addons?"
	_addons.add_child(label)
	var accepted := Installer.accepted_addons()
	for addon in available:
		var box := CheckBox.new()
		box.text = addon.name
		box.tooltip_text = "Your agents will follow this text. Read it first, in addons/%s/%s." % [addon.dir, Installer.GUIDANCE_DIR]
		box.button_pressed = addon.dir in accepted
		_addons.add_child(box)
		_addon_boxes[addon.dir] = box


func _update_button() -> void:
	var agents := _selected_agents()
	_shared.disabled = not Installer.can_share(agents)
	var installed := Installer.installed_agents()
	var dropped := Array(installed).filter(func(id: String) -> bool: return not id in agents)
	ok_button_text = "Install" if installed.is_empty() else "Update" if agents else "Uninstall"
	get_ok_button().disabled = agents.is_empty() and installed.is_empty()
	_status.text = _idle_text
	if installed and agents.is_empty():
		_status.text = "Removes everything Godot Boost wrote. Your own content and the project rules stay."
	elif dropped:
		var names := dropped.map(func(id: String) -> String: return Installer.AGENTS[id].label if Installer.AGENTS.has(id) else id)
		_status.text = "Removes what Godot Boost wrote for %s. Your own content stays." % ", ".join(names)


func _selected_agents() -> PackedStringArray:
	return PackedStringArray(_boxes.keys().filter(func(agent: String) -> bool: return _boxes[agent].button_pressed))


func _install() -> void:
	var agents := _selected_agents()
	var installer := Installer.new()
	var shared := _shared.button_pressed and Installer.can_share(agents)
	var accepted := PackedStringArray(_addon_boxes.keys().filter(func(addon: String) -> bool: return _addon_boxes[addon].button_pressed))
	installer.install(agents, _rules.button_pressed, shared, accepted)
	var lines := PackedStringArray()
	if agents.is_empty():
		lines.append("Uninstalled. You can now turn the plugin off and delete its folder.")
	elif installer.written or installer.removed:
		lines.append("Updated %d files." % installer.written.size() + (" Removed %d." % installer.removed.size() if installer.removed else ""))
		lines.append("Restart your agent to load the changes.")
		if not shared or Array(agents).any(func(id: String) -> bool: return not Installer.can_share([id])):
			lines.append("The MCP configuration%s contains paths from this computer, so avoid committing it." % (" of the other agents" if shared else ""))
	else:
		lines.append("Everything was already up to date.")
	lines.append_array(installer.warnings)
	_idle_text = "Installed and up to date." if agents else "Your own content in these files is kept."
	_update_button()
	_status.text = "\n".join(lines)
