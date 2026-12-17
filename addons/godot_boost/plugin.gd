@tool
extends EditorPlugin

const Dialog := preload("dialog.gd")
const ExportFilter := preload("export_filter.gd")
const MENU_ITEM := "Godot Boost..."

var _dialog: AcceptDialog
var _export_filter := ExportFilter.new()


func _enter_tree() -> void:
	# In Godot 4.4, starting a child process breaks the standard input that the MCP server reads.
	if Engine.get_version_info().hex < 0x040500:
		_dialog = AcceptDialog.new()
		_dialog.title = "Godot Boost"
		_dialog.dialog_text = "Godot Boost needs Godot 4.5 or later."
	else:
		_dialog = Dialog.new()
	EditorInterface.get_base_control().add_child(_dialog)
	add_tool_menu_item(MENU_ITEM, _open)
	add_export_plugin(_export_filter)


func _exit_tree() -> void:
	remove_export_plugin(_export_filter)
	remove_tool_menu_item(MENU_ITEM)
	_dialog.queue_free()


## Runs only when the user turns the plugin on, not every time the editor starts.
func _enable_plugin() -> void:
	_open.call_deferred()


func _open() -> void:
	if _dialog is Dialog:
		_dialog.open()
	else:
		_dialog.popup_centered()
