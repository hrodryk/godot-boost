extends SceneTree
## MCP server over standard input and output. Agents start it with:
## godot --headless --no-header --path <project> -s res://addons/godot_boost/server/server.gd

const Tools := preload("../core/tools.gd")
const PROTOCOL_VERSIONS: PackedStringArray = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

var _tools := Tools.new()
var _control_regex := RegEx.create_from_string("[\\x00-\\x08\\x0B-\\x1F]")


## Runs here and not in _initialize(), because Godot starts the project's autoloads in between.
## Their prints would corrupt the protocol, and the game's code should not run in the server.
func _init() -> void:
	# A closed input reads as endless empty lines, and a blank line reads as a single one.
	var empty_reads := 0
	while empty_reads < 100:
		var line := OS.read_string_from_stdin(64 * 1024 * 1024).strip_edges()
		empty_reads = empty_reads + 1 if line.is_empty() else 0
		if line:
			_handle(line)
	# quit() would still start the autoloads first.
	OS.kill(OS.get_process_id())


func _handle(line: String) -> void:
	var json := JSON.new()
	if json.parse(line) != OK:
		_send({"id": null, "error": {"code": -32700, "message": "Parse error"}})
		return
	if not json.data is Dictionary or not json.data.get("method") is String:
		return
	var message: Dictionary = json.data
	if not message.has("id"):
		return
	# JSON numbers arrive as floats, but clients match the id exactly.
	var id: Variant = int(message.id) if message.id is float else message.id
	var params: Dictionary = message.get("params", {})
	match message.method:
		"initialize":
			var version: String = params.get("protocolVersion", "")
			_send({"id": id, "result": {
				"protocolVersion": version if version in PROTOCOL_VERSIONS else PROTOCOL_VERSIONS[0],
				"capabilities": {"tools": {}},
				"serverInfo": {"name": "godot-boost", "version": _version()},
			}})
		"ping":
			_send({"id": id, "result": {}})
		"tools/list":
			_send({"id": id, "result": {"tools": Tools.DEFINITIONS}})
		"tools/call":
			var arguments: Variant = params.get("arguments")
			var result := _tools.call_tool(str(params.get("name", "")), arguments if arguments is Dictionary else {})
			# JSON.stringify() does not produce valid JSON for most control characters.
			var text := _control_regex.sub(result.text, "", true)
			_send({"id": id, "result": {"content": [{"type": "text", "text": text}], "isError": result.is_error}})
		_:
			_send({"id": id, "error": {"code": -32601, "message": "Method not found: " + message.method}})


func _send(message: Dictionary) -> void:
	message["jsonrpc"] = "2.0"
	print(JSON.stringify(message))


func _version() -> String:
	var config := ConfigFile.new()
	config.load("res://addons/godot_boost/plugin.cfg")
	return config.get_value("plugin", "version", "0")
