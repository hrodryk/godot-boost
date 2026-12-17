extends SceneTree
# Loads the given script, adds it to the tree if it is a node, and calls its run() method.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var script := load(OS.get_cmdline_user_args()[0]) as GDScript
	if script == null or not script.can_instantiate():
		quit(1)
		return
	var instance: Variant = script.new()
	if instance is Node:
		root.add_child(instance)
	if not instance.has_method("run"):
		printerr("ERROR: The script must define a run() method.")
		quit(1)
		return
	var result: Variant = await instance.run()
	if result != null:
		print("=> ", var_to_str(result) if not result is Object else str(result))
	print("GODOT_BOOST_RUN_DONE")
	quit()
