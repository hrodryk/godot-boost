extends RefCounted
## Minimal MCP client that talks to the server through its standard input and output.

var noise := PackedStringArray()
var _pipe: Dictionary
var _next_id := 0


func start(command: String, args: PackedStringArray) -> void:
	_pipe = OS.execute_with_pipe(command, args)


func request(method: String, params := {}) -> Dictionary:
	_next_id += 1
	send_line(JSON.stringify({"jsonrpc": "2.0", "id": _next_id, "method": method, "params": params}))
	return _read_reply(_next_id)


## Id of the next reply, or -1 for an error that could not be tied to a request.
func reply_id() -> int:
	var id: Variant = _read_reply(-1).get("id")
	return -1 if id == null else int(id)


## Writes the text as it is, in a single write.
func send_raw(text: String) -> void:
	_pipe.stdio.store_string(text)
	_pipe.stdio.flush()


## The reply with this id, or the next one of any id when it is -1.
func _read_reply(expected: int) -> Dictionary:
	while OS.is_process_running(_pipe.pid):
		var line: String = _pipe.stdio.get_line()
		var message: Variant = JSON.parse_string(line) if line.begins_with("{") else null
		if message is Dictionary and message.has("jsonrpc"):
			if expected == -1 or message.id == null or int(message.id) == expected:
				return message
		elif line:
			noise.append(line)
	return {}


func send_line(line: String) -> void:
	_pipe.stdio.store_line(line)
	_pipe.stdio.flush()


func tool(name: String, arguments := {}) -> String:
	return request("tools/call", {"name": name, "arguments": arguments}).get("result", {}).get("content", [{"text": "(no reply)"}])[0].text


## Closes the server's input and reports whether it exits by itself.
func stop() -> bool:
	var pid: int = _pipe.pid
	_pipe.clear()
	for i in 100:
		if not OS.is_process_running(pid):
			return true
		OS.delay_msec(20)
	OS.kill(pid)
	return false
