@tool
extends ConfirmationDialog
## Lets the user choose agents and install Godot Boost for them.

const Installer := preload("core/installer.gd")

var _boxes: Dictionary[String, CheckBox] = {}
var _rules := CheckBox.new()
var _status := Label.new()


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
	ok_button_text = "Update" if installed else "Install"
	if installed.is_empty():
		_status.text = "Your own content in these files is kept."
	elif Installer.is_outdated():
		_status.text = "Godot, an addon or Godot Boost changed. Click Update to refresh the files."
	else:
		_status.text = "Installed and up to date."
	_update_button()
	popup_centered()


func _update_button() -> void:
	get_ok_button().disabled = not _boxes.values().any(func(box: CheckBox) -> bool: return box.button_pressed)


func _install() -> void:
	var agents := PackedStringArray()
	for agent in _boxes:
		if _boxes[agent].button_pressed:
			agents.append(agent)
	var installer := Installer.new()
	installer.install(agents, _rules.button_pressed)
	var lines := PackedStringArray()
	if installer.written:
		lines.append("Updated %d files." % installer.written.size())
		lines.append("Restart your agent to load the changes.")
		lines.append("The MCP configuration contains paths from this computer, so avoid committing it.")
	else:
		lines.append("Everything was already up to date.")
	lines.append_array(installer.warnings)
	_status.text = "\n".join(lines)
	ok_button_text = "Update"
