extends SceneTree
# Loads and instantiates every scene listed in the given file, so Godot reports what is broken in it.
# Then looks for the mistakes that Godot ignores in silence. The scenes never enter the tree, so
# _ready() does not run, but _init() and the setters of saved properties do.


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	# Autoload names only resolve after the autoloads are registered.
	await process_frame
	var list := FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])
	for path in list.split("\n", false):
		print("GODOT_BOOST_SCENE ", path)
		_check_scene(path)
	print("GODOT_BOOST_CHECK_DONE")
	quit()


func _check_scene(path: String) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		_report("The scene could not be loaded.")
		return
	var root := scene.instantiate()
	if root == null:
		_report("The scene could not be instantiated.")
		return
	var state := scene.get_state()
	if range(state.get_node_count()).any(func(i: int) -> bool: return _has_broken_script(state, state.get_node_path(i))):
		print("GODOT_BOOST_BROKEN_SCRIPT")
	for index in state.get_node_count():
		for i in state.get_node_property_count(index):
			if state.get_node_property_name(index, i) != &"script":
				continue
			var script := state.get_node_property_value(index, i) as GDScript
			if script and script.is_abstract():
				_report("%s: its script, %s, is abstract, so a node cannot use it." % [_describe(state, state.get_node_path(index)), script.resource_path])
		var node := root.get_node_or_null(state.get_node_path(index))
		# Godot already reports a missing parent, a type that does not exist and a script with errors.
		if node == null or state.is_node_instance_placeholder(index) or not _is_reliable(state, state.get_node_path(index), node):
			continue
		var type := state.get_node_type(index)
		if type.is_empty() or node.is_class(type):
			_check_properties(state, index, node)
	for index in state.get_connection_count():
		_check_connection(state, index, root)
	root.free()


func _check_properties(state: SceneState, index: int, node: Node) -> void:
	var path := _describe(state, state.get_node_path(index))
	for i in state.get_node_property_count(index):
		var property := state.get_node_property_name(index, i)
		# Names with a slash are made by the node itself, such as theme overrides. Godot 3 left __meta__.
		if "/" in property or property == "__meta__":
			continue
		if not property in node:
			# A script can answer for names that it does not declare.
			if not node.has_method("_get"):
				_report("%s has no property \"%s\", so its saved value has no effect." % [path, property])
			continue
		var saved: Variant = state.get_node_property_value(index, i)
		var actual: Variant = node.get(property)
		# Exported nodes are saved as paths. Godot leaves them null when the path leads nowhere.
		if saved is NodePath and actual == null:
			_check_target(node, path, property, saved)
		elif saved is Array and actual is Array and saved.size() == actual.size():
			for item in saved.size():
				if saved[item] is NodePath and actual[item] == null:
					_check_target(node, path, "%s[%d]" % [property, item], saved[item])


func _check_target(node: Node, path: String, property: String, target: NodePath) -> void:
	if target.is_empty():
		return
	var problem := "leads to a node of another type" if node.get_node_or_null(target) else "does not lead to a node"
	_report("%s: the path \"%s\" in \"%s\" %s." % [path, target, property, problem])


func _check_connection(state: SceneState, index: int, root: Node) -> void:
	var signal_name := state.get_connection_signal(index)
	var method := state.get_connection_method(index)
	var source_path := state.get_connection_source(index)
	var target_path := state.get_connection_target(index)
	var title := "Connection %s.%s -> %s.%s()" % [
			_describe(state, source_path), signal_name, _describe(state, target_path), method]
	var source := root.get_node_or_null(source_path)
	var target := root.get_node_or_null(target_path)
	if source == null or target == null:
		_report("%s: there is no node %s." % [title, _describe(state, source_path if source == null else target_path)])
		return
	if not _is_reliable(state, source_path, source) or not _is_reliable(state, target_path, target):
		return
	# Godot already reports a signal that does not exist.
	var emitted := _find(source.get_signal_list(), signal_name)
	if emitted.is_empty():
		return
	if not target.has_method(method):
		_report("%s: the target has no such method." % title)
		return
	var called := _find(target.get_method_list(), method)
	if called.is_empty() or called.flags & METHOD_FLAG_VARARG:
		return
	var passed: int = maxi(emitted.args.size() - state.get_connection_unbinds(index), 0) + state.get_connection_binds(index).size()
	var most: int = called.args.size()
	var least: int = most - called.default_args.size()
	if passed < least or passed > most:
		_report("%s: the signal passes %d argument(s), but the method takes %s." % [
				title, passed, str(most) if least == most else "%d to %d" % [least, most]])


## Whether the members of a node can be trusted. A script that did not compile hides them, and this
## Godot may not be able to run scripts in other languages.
func _is_reliable(state: SceneState, path: NodePath, node: Node) -> bool:
	var script: Script = node.get_script()
	return (script == null or script is GDScript) and not _has_broken_script(state, path)


## Looks in the saved scenes, because Godot does not attach a script with errors to its node.
func _has_broken_script(state: SceneState, path: NodePath) -> bool:
	for index in state.get_node_count():
		if state.get_node_path(index) != path:
			continue
		for i in state.get_node_property_count(index):
			if state.get_node_property_name(index, i) == &"script":
				var script := state.get_node_property_value(index, i) as GDScript
				return script != null and not script.can_instantiate()
		var instance := state.get_node_instance(index)
		if instance:
			return _has_broken_script(instance.get_state(), ^".")
	# The node can come from the inherited scene.
	var base := state.get_node_instance(0) if state.get_node_count() else null
	return base != null and path != ^"." and _has_broken_script(base.get_state(), path)


func _find(members: Array[Dictionary], name: StringName) -> Dictionary:
	for member in members:
		if member.name == name:
			return member
	return {}


func _describe(state: SceneState, path: NodePath) -> String:
	return str(state.get_node_name(0)) if path == ^"." else str(path).trim_prefix("./")


## In the same format as the errors of the engine, so both are read in the same way.
func _report(message: String) -> void:
	print("ERROR: ", message)
