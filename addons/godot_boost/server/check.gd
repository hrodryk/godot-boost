extends SceneTree
# Loads every script listed in the given file, so Godot reports their compile errors.
# Waits one frame first: autoload names only resolve after the autoloads are registered,
# which is why `godot --check-only` reports false errors for them.


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	await process_frame
	var list := FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])
	for path in list.split("\n", false):
		load(path)
	print("GODOT_BOOST_CHECK_DONE")
	quit()
