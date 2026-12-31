---
name: godot-menus-and-controls
description: Build the menus of a Godot game and let the player choose its buttons, for any kind of game. Use when creating or changing a main menu, pause menu, options or any screen made of Control nodes, when it has to work with keyboard, mouse, controller or touch, when remapping controls, detecting button conflicts or showing the current button in texts, or when focus is lost, a button does not respond, or the interface breaks at another window size.
---

# Menus and controls

A menu is finished when it can be used with each input device alone, at every window size, and when every text shows the buttons that the player really has.

## 1. Learn what exists

1. Call `get_rules` with the paths, and read what the design documents say about devices, languages and accessibility.
2. Look for an existing theme, menu script, settings file and pause logic. Extend them instead of adding a second system.
3. Run this with `run_gdscript` to see which actions lack a device and which share a button:

```gdscript
var users: Dictionary[String, Array] = {}
for action in InputMap.get_actions():
	var is_built_in: bool = action.begins_with("ui_")
	if is_built_in and not action in [&"ui_accept", &"ui_cancel"]:
		continue
	var keyboard: Array[String] = []
	var joypad: Array[String] = []
	for event in InputMap.action_get_events(action):
		var is_joypad: bool = event is InputEventJoypadButton or event is InputEventJoypadMotion
		(joypad if is_joypad else keyboard).append(event.as_text())
		if not is_built_in:
			users.get_or_add(event.as_text(), []).append(action)
	print("%s | %s | %s" % [action, ", ".join(keyboard) if keyboard else "NO KEYBOARD OR MOUSE", ", ".join(joypad) if joypad else "NO JOYPAD"])
for button in users:
	if users[button].size() > 1:
		print("SHARED: %s by %s" % [button, ", ".join(users[button])])
```

**By default `ui_accept` and `ui_cancel` have no joypad button**, so a controller can move through a menu but not choose anything. Add them in the Input Map (turn on "Show Built-in Actions"), or in `project.godot`. An action written there replaces all of its default buttons, so the keys have to be listed too:

```ini
ui_accept={
"deadzone": 0.5,
"events": [Object(InputEventKey,"device":-1,"keycode":4194309), Object(InputEventKey,"device":-1,"keycode":4194310), Object(InputEventKey,"device":-1,"keycode":32), Object(InputEventJoypadButton,"device":-1,"button_index":0)]
}
ui_cancel={
"deadzone": 0.5,
"events": [Object(InputEventKey,"device":-1,"keycode":4194305), Object(InputEventJoypadButton,"device":-1,"button_index":1)]
}
```

## 2. Lay out the screen

- Use containers for everything, and set sizes with `custom_minimum_size` and size flags. A position set by hand breaks with another language, font or window.
- Anchor each block to the edge or the center it belongs to. Set the root control to the full rectangle.
- Put colors, fonts and margins in one `Theme`, with a type variation for each special case, instead of overrides on every node.
- Check `display/window/stretch` before choosing sizes. With the mode `canvas_items`, sizes are in units of the base window size. With `disabled`, they are pixels, and the interface gets tiny on dense screens.
- Leave room for texts to grow: other languages can need a third more. Let long texts wrap, and put long lists in a `ScrollContainer` with `follow_focus` on.
- Decorative controls that cover others need `mouse_filter` set to ignore, or they take the clicks.
- On phones, keep the content inside `DisplayServer.get_display_safe_area()`.

## 3. Make it work without a mouse

- Something must have the focus whenever a page opens. Without a focused control, the arrows and the stick do nothing.
- Going back returns the focus to the button that opened the page.
- The focused control must be easy to see. Style `focus` in the theme, and do not rely on color alone.
- Set the neighbors in `focus_neighbor_*` only where the automatic search goes wrong. The script in step 6 finds those places. Projects created since Godot 4.8 use another search, so the result depends on `gui/common/auto_focus_strategy`.
- Do not use the actions of the game to move in menus. The `ui_*` actions are not remapped, so that a player can never lose the way back to the options.
- Do not show the focus after a mouse click if it disturbs: `grab_focus(true)` does that since Godot 4.6.

A pause menu made of pages. Each child of the node in `pages` is one page, and the first one opens with the menu:

```gdscript
class_name PageMenu
extends CanvasLayer
## Pauses the game and shows one page at a time.

## Any of these brings the focus back, after a click has taken it away.
const MOVE_ACTIONS: Array[StringName] = [
	&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next", &"ui_focus_prev", &"ui_accept",
]

@export var pages: Control

var _page: Control
var _previous_pages: Array[Control] = []
var _last_focus: Dictionary[Control, Control] = {}
var _mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	# It has to hear the pause button while the game runs, and the rest while it is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()


func _exit_tree() -> void:
	if visible:
		get_tree().paused = false


func _input(event: InputEvent) -> void:
	if not visible or get_viewport().gui_get_focus_owner() != null:
		return
	for action in MOVE_ACTIONS:
		if event.is_action_pressed(action):
			_focus_page()
			get_viewport().set_input_as_handled()
			return


## Unhandled, so that an open list or a text field can use the button first.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		if event.is_action_pressed(&"pause"):
			open()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		go_back()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"pause"):
		close()
		get_viewport().set_input_as_handled()


## Does nothing when something else has already paused the game.
func open() -> void:
	if visible or get_tree().paused:
		return
	get_tree().paused = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_previous_pages.clear()
	_last_focus.clear()
	show()
	_show_page(pages.get_child(0) as Control)


func close() -> void:
	if not visible:
		return
	hide()
	Input.mouse_mode = _mouse_mode
	get_tree().paused = false


## Connect the buttons of a page to this, with the page to open.
func open_page(page: Control) -> void:
	_previous_pages.append(_page)
	_last_focus[_page] = get_viewport().gui_get_focus_owner()
	_last_focus.erase(page)
	_show_page(page)


func go_back() -> void:
	if _previous_pages.is_empty():
		close()
	else:
		_show_page(_previous_pages.pop_back())


func _show_page(page: Control) -> void:
	_page = page
	for other: Control in pages.get_children():
		other.visible = other == page
	_focus_page()


func _focus_page() -> void:
	var target: Control = _last_focus.get(_page)
	if target == null:
		target = _page.find_next_valid_focus()
	if target != null:
		target.grab_focus()
```

- Everything that must stop has to be pausable: check nodes with `process_mode` set to always, timers created with `create_timer()`, which run during a pause by default, and shaders that use `TIME`.
- The button that closes the menu must not also act in the game. Read game actions in `_unhandled_input()`, or with `Input` only while the tree is not paused.
- Ask before an action that loses something, with the focus on the safe answer.
- Pause when the window loses the focus or the controller disconnects (`Input.joy_connection_changed`), if the game would go on without the player.

## 4. Options

- Apply a change at once, so that the player sees or hears it. Save it when the change ends: for a slider, at `drag_ended` and when leaving the page, not at every step.
- Keep the values in one autoload that loads its `ConfigFile` and applies everything before the first scene. The controls of the page only show and change them.
- When a page opens, read the current values again with `set_value_no_signal()` and `set_pressed_no_signal()`. The value can change elsewhere: since Godot 4.8, Alt+Enter changes the full screen by itself.
- For full screen, set the `mode` of the main `Window`. For the size of the interface, use its `content_scale_factor`, and check the largest value with step 6.
- After a change that can leave the player without a picture, ask for confirmation, and undo it after some seconds without an answer.
- Offer "back to default" for each page.
- Options that let more people play, if the game has the matter: remapping, size of the texts, volume of each kind of sound, less shaking and flashing, hold or toggle, and information that does not depend on color or sound alone. Give controls without a text, such as an icon, a value in `accessibility_name`.

## 5. Let the player change the buttons

Register this script as the autoload `Controls`, and fill in `ACTIONS`. It keeps one place for the buttons and for their names:

```gdscript
extends Node
## The buttons of each action, as the player chose them, and their names.

signal bindings_changed
## The player went from the keyboard to the joypad, or back.
signal device_changed

enum Device { KEYBOARD_MOUSE, JOYPAD }

## The actions that the player can change, with their names in the menu.
const ACTIONS: Dictionary[StringName, String] = {
	&"jump": "Jump",
	&"interact": "Interact",
}
const SECTION: String = "controls"
## How far a stick or a trigger moves before it counts as pressed.
const AXIS_PRESSED: float = 0.5
## Smaller mouse movements, in pixels, can come from a bump on the table.
const MOUSE_MOVED: float = 3.0
## Names for Xbox, PlayStation and Nintendo. Godot numbers buttons by position.
const BUTTON_NAMES: Dictionary[int, Array] = {
	JOY_BUTTON_A: ["A", "Cross", "B"],
	JOY_BUTTON_B: ["B", "Circle", "A"],
	JOY_BUTTON_X: ["X", "Square", "Y"],
	JOY_BUTTON_Y: ["Y", "Triangle", "X"],
	JOY_BUTTON_BACK: ["View", "Share", "-"],
	JOY_BUTTON_START: ["Menu", "Options", "+"],
	JOY_BUTTON_LEFT_STICK: ["LS", "L3", "Left stick press"],
	JOY_BUTTON_RIGHT_STICK: ["RS", "R3", "Right stick press"],
	JOY_BUTTON_LEFT_SHOULDER: ["LB", "L1", "L"],
	JOY_BUTTON_RIGHT_SHOULDER: ["RB", "R1", "R"],
	JOY_BUTTON_DPAD_UP: ["D-pad up", "D-pad up", "D-pad up"],
	JOY_BUTTON_DPAD_DOWN: ["D-pad down", "D-pad down", "D-pad down"],
	JOY_BUTTON_DPAD_LEFT: ["D-pad left", "D-pad left", "D-pad left"],
	JOY_BUTTON_DPAD_RIGHT: ["D-pad right", "D-pad right", "D-pad right"],
}
const TRIGGER_NAMES: Dictionary[int, Array] = {
	JOY_AXIS_TRIGGER_LEFT: ["LT", "L2", "ZL"],
	JOY_AXIS_TRIGGER_RIGHT: ["RT", "R2", "ZR"],
}
## Toward the negative side, and toward the positive one.
const STICK_NAMES: Dictionary[int, Array] = {
	JOY_AXIS_LEFT_X: ["Left stick left", "Left stick right"],
	JOY_AXIS_LEFT_Y: ["Left stick up", "Left stick down"],
	JOY_AXIS_RIGHT_X: ["Right stick left", "Right stick right"],
	JOY_AXIS_RIGHT_Y: ["Right stick up", "Right stick down"],
}
const MOUSE_NAMES: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "Left click",
	MOUSE_BUTTON_RIGHT: "Right click",
	MOUSE_BUTTON_MIDDLE: "Middle click",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up",
	MOUSE_BUTTON_WHEEL_DOWN: "Wheel down",
}

## Tests use another file, to leave the choices of the player alone.
var path: String = "user://settings.cfg"
## What the player used last.
var device: Device = Device.KEYBOARD_MOUSE

var _joypad: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_from_file()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length() < MOUSE_MOVED:
			return
	elif not is_button(event) or not is_pressed(event):
		return
	var used: Device = device_of(event)
	if used == device and (used == Device.KEYBOARD_MOUSE or event.device == _joypad):
		return
	device = used
	if used == Device.JOYPAD:
		_joypad = event.device
	device_changed.emit()


## The button of an action on a device, or null.
func get_event(action: StringName, on_device: Device) -> InputEvent:
	for event in InputMap.action_get_events(action):
		if device_of(event) == on_device:
			return event
	return null


## The other action that already uses this button, or an empty name.
func find_conflict(action: StringName, event: InputEvent) -> StringName:
	for other in ACTIONS:
		if other != action and to_text(event) in _to_texts(InputMap.action_get_events(other)):
			return other
	return &""


## Gives a button to an action. An action that already had it gets the old one.
func bind(action: StringName, event: InputEvent) -> Error:
	var on_device: Device = device_of(event)
	var old: InputEvent = get_event(action, on_device)
	var other: StringName = find_conflict(action, event)
	for current in InputMap.action_get_events(action):
		if device_of(current) == on_device:
			InputMap.action_erase_event(action, current)
	if other != &"":
		for current in InputMap.action_get_events(other):
			if to_text(current) == to_text(event):
				InputMap.action_erase_event(other, current)
		if old != null and get_event(other, on_device) == null:
			InputMap.action_add_event(other, old)
	InputMap.action_add_event(action, from_text(to_text(event)))
	bindings_changed.emit()
	return _save()


## Also undoes changes that other code made to the InputMap.
func reset() -> Error:
	InputMap.load_from_project_settings()
	bindings_changed.emit()
	return _save()


func load_from_file() -> void:
	InputMap.load_from_project_settings()
	var file: ConfigFile = ConfigFile.new()
	if file.load(path) == OK and file.has_section(SECTION):
		for action in file.get_section_keys(SECTION):
			var texts: Variant = file.get_value(SECTION, action)
			if not StringName(action) in ACTIONS or not texts is PackedStringArray:
				continue
			var events: Array[InputEvent] = []
			for text: String in texts:
				var event: InputEvent = from_text(text)
				if event != null:
					events.append(event)
			# A damaged entry keeps the default.
			if events.is_empty():
				continue
			InputMap.action_erase_events(action)
			for event in events:
				InputMap.action_add_event(action, event)
	bindings_changed.emit()


## The name of the button of an action, on the device in use.
func get_button_name(action: StringName) -> String:
	return get_event_name(get_event(action, device))


## Replaces each action in braces with its button: "Press {interact} to open".
func fill(text: String) -> String:
	var names: Dictionary[String, String] = {}
	for action in ACTIONS:
		names[String(action)] = get_button_name(action)
	return text.format(names)


func get_event_name(event: InputEvent) -> String:
	if event is InputEventKey:
		return _get_key_name(event as InputEventKey)
	if event is InputEventMouseButton:
		var button: int = (event as InputEventMouseButton).button_index
		return tr(MOUSE_NAMES.get(button, "Mouse %d" % button))
	if event is InputEventJoypadButton:
		var button: int = (event as InputEventJoypadButton).button_index
		return tr(BUTTON_NAMES[button][_get_family()]) if button in BUTTON_NAMES else "%d" % button
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		if motion.axis in TRIGGER_NAMES:
			return tr(TRIGGER_NAMES[motion.axis][_get_family()])
		if motion.axis in STICK_NAMES:
			return tr(STICK_NAMES[motion.axis][0 if motion.axis_value < 0.0 else 1])
		return "%d" % motion.axis
	return tr("Not set")


## Whether the event is one that an action can have.
func is_button(event: InputEvent) -> bool:
	return event is InputEventKey or event is InputEventMouseButton \
			or event is InputEventJoypadButton or event is InputEventJoypadMotion


func is_pressed(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) >= AXIS_PRESSED
	return event.is_pressed()


func device_of(event: InputEvent) -> Device:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return Device.JOYPAD
	return Device.KEYBOARD_MOUSE


## A short text for the settings file, without modifiers such as Ctrl.
func to_text(event: InputEvent) -> String:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		return "key:%d" % (key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	if event is InputEventMouseButton:
		return "mouse:%d" % (event as InputEventMouseButton).button_index
	if event is InputEventJoypadButton:
		return "button:%d" % (event as InputEventJoypadButton).button_index
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		return "axis:%d:%d" % [motion.axis, -1 if motion.axis_value < 0.0 else 1]
	return ""


## Returns null if the text is not one from to_text().
func from_text(text: String) -> InputEvent:
	var parts: PackedStringArray = text.split(":")
	if parts.size() < 2 or not parts[1].is_valid_int():
		return null
	var number: int = parts[1].to_int()
	var event: InputEvent = null
	match parts[0]:
		"key":
			var key: InputEventKey = InputEventKey.new()
			key.physical_keycode = number as Key
			event = key
		"mouse":
			var button: InputEventMouseButton = InputEventMouseButton.new()
			button.button_index = number as MouseButton
			event = button
		"button":
			var button: InputEventJoypadButton = InputEventJoypadButton.new()
			button.button_index = number as JoyButton
			event = button
		"axis":
			var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
			motion.axis = number as JoyAxis
			motion.axis_value = -1.0 if parts.size() > 2 and parts[2] == "-1" else 1.0
			event = motion
	if event != null:
		# Any device. The numbers change with each joypad, and with the Godot version.
		event.device = -1
	return event


## Stores only what differs from the project, so that new defaults still arrive.
func _save() -> Error:
	var file: ConfigFile = ConfigFile.new()
	# The file also has the other settings. Without a file yet, it starts empty.
	file.load(path)
	if file.has_section(SECTION):
		file.erase_section(SECTION)
	for action in ACTIONS:
		var defaults: Dictionary = ProjectSettings.get_setting("input/" + action)
		var texts: PackedStringArray = _to_texts(InputMap.action_get_events(action))
		if texts != _to_texts(defaults["events"]):
			file.set_value(SECTION, action, texts)
	return file.save(path)


func _to_texts(events: Array) -> PackedStringArray:
	var texts: PackedStringArray = []
	for event: InputEvent in events:
		texts.append(to_text(event))
	texts.sort()
	return texts


## What is printed on the key in the keyboard layout of the player.
func _get_key_name(event: InputEventKey) -> String:
	if event.physical_keycode == KEY_NONE:
		return OS.get_keycode_string(event.keycode)
	var label: Key = event.physical_keycode
	if OS.has_feature("pc") and DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_label_from_physical(event.physical_keycode)
	return OS.get_keycode_string(label if label != KEY_NONE else event.physical_keycode)


## The column of the names: 0 for Xbox and unknown ones, 1 for PlayStation, 2 for Nintendo.
func _get_family() -> int:
	var joypad: String = Input.get_joy_name(_joypad).to_lower()
	for word: String in ["playstation", "sony", "dualshock", "dualsense", "ps3", "ps4", "ps5"]:
		if word in joypad:
			return 1
	for word: String in ["nintendo", "switch", "joy-con"]:
		if word in joypad:
			return 2
	return 0
```

The button in the menu. Create two for each entry of `ACTIONS`, one for each device:

```gdscript
class_name RemapButton
extends Button
## Shows the button of one action, and waits for another one when pressed.

## Without an answer, it stops waiting. A joypad has no spare button to cancel with.
const WAIT_SECONDS: float = 6.0

@export var action: StringName
@export_enum("Keyboard and mouse", "Joypad") var device: int = 0

var _time_left: float = 0.0
var _caught: InputEvent
## A button of another action, which needs a second press.
var _offered: String = ""


func _ready() -> void:
	pressed.connect(_start)
	visibility_changed.connect(_stop)
	Controls.bindings_changed.connect(_stop)
	Controls.device_changed.connect(_stop)
	_stop()


func _process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		_stop()


func _input(event: InputEvent) -> void:
	if not Controls.is_button(event):
		return
	# Nothing reaches the menu while it waits.
	get_viewport().set_input_as_handled()
	if _caught != null:
		# Ends at the release, so that the same press does not also move the focus.
		if not Controls.is_pressed(event) and _is_same_part(event, _caught):
			_choose()
		return
	if event.is_echo() or not Controls.is_pressed(event):
		return
	var is_other_device: bool = Controls.device_of(event) != device
	if event.is_action(&"ui_cancel") and (event is InputEventKey or is_other_device):
		_stop()
	elif not is_other_device:
		_caught = event


func _start() -> void:
	_wait(tr("Press a button..."))


func _wait(message: String) -> void:
	text = message
	_caught = null
	_time_left = WAIT_SECONDS
	set_process(true)
	set_process_input(true)


func _stop() -> void:
	_caught = null
	_offered = ""
	set_process(false)
	set_process_input(false)
	text = Controls.get_event_name(Controls.get_event(action, device))


func _choose() -> void:
	var other: StringName = Controls.find_conflict(action, _caught)
	if other != &"" and _offered != Controls.to_text(_caught):
		_offered = Controls.to_text(_caught)
		_wait(tr("Used by %s. Press it again to swap.") % tr(Controls.ACTIONS[other]))
		return
	var error: Error = Controls.bind(action, _caught)
	if error != OK:
		push_warning("Could not save the controls: %s" % error_string(error))


## The direction of a stick is unknown once it is back in the middle.
func _is_same_part(a: InputEvent, b: InputEvent) -> bool:
	return Controls.to_text(a).split(":").slice(0, 2) == Controls.to_text(b).split(":").slice(0, 2)
```

A text that names buttons, for hints, prompts and the list of controls:

```gdscript
extends Label
## Shows a text with the buttons that the player has now.

@export_multiline var template: String = "{interact}"


func _ready() -> void:
	Controls.bindings_changed.connect(_refresh)
	Controls.device_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	text = Controls.fill(tr(template))
```

- Search the project for texts with a fixed button, such as "press E", and change all of them. One that stays is a lie after the first change.
- Read input only through actions. A key code in a script cannot be remapped, and neither can `ui_accept` used as a game action.
- Two actions can share a button if they never work at the same time. If the game has such pairs, let `find_conflict()` skip them.
- Leave out actions for debugging, and keep Escape free: it cancels. If the pause can be remapped, a joypad could lose it, so keep it in the list with the conflict check, or fix it.
- An event created by code for the InputMap needs `device` set to -1. Since Godot 4.7, keyboard and mouse have their own numbers instead of 0, and an event with the old number no longer matches. For the same reason, tell devices apart by the class of the event, not by the number.
- Icons read better than names. If the project has them, choose the image with the result of `to_text()` and the family.
- Steam Input and similar programs present any controller as an Xbox one. If the names must be right there, offer the choice in the options.
- For touch, controls on the screen send the same actions. Godot has a virtual joystick node since 4.7, and `TouchScreenButton` in all versions.

## 6. Check

1. Run this with `run_gdscript`, with the scene of the menu and the paths of its pages. It looks at each page at several shapes of window, and moves the focus from the first control:

```gdscript
extends Node

const SCENE: String = "res://interface/pause_menu.tscn"
## The pages, of which one is visible at a time. Empty checks the scene as it is.
const PAGES: Array[NodePath] = [^"Pages/Main", ^"Pages/Options"]
const SHAPES: Array[Vector2] = [Vector2(4, 3), Vector2(16, 10), Vector2(16, 9), Vector2(21, 9)]

var _problems: int = 0


func run() -> void:
	var base: Vector2 = Vector2(
			ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"))
	for shape in SHAPES:
		# The space that the interface gets when the stretch aspect is "expand".
		var ratio: float = shape.x / shape.y
		var screen: Vector2 = Vector2(maxf(base.x, base.y * ratio), maxf(base.y, base.x / ratio)).round()
		var viewport: SubViewport = SubViewport.new()
		viewport.size = screen
		add_child(viewport)
		var menu: Node = (load(SCENE) as PackedScene).instantiate()
		viewport.add_child(menu)
		menu.set("visible", true)
		for path in PAGES if PAGES else [^"."] as Array[NodePath]:
			for other in PAGES:
				(menu.get_node(other) as Control).visible = other == path
			await get_tree().process_frame
			await get_tree().process_frame
			_check_page(menu.get_node(path), "%s at %s" % [path, screen], Rect2(Vector2.ZERO, screen))
		viewport.free()
	print("%d problems" % _problems)


func _check_page(page: Node, place: String, screen: Rect2) -> void:
	var can_focus: Array[Control] = []
	for node in page.find_children("*", "Control", true, false):
		var control: Control = node as Control
		if not control.is_visible_in_tree():
			continue
		if control.focus_mode == Control.FOCUS_ALL:
			can_focus.append(control)
		if not _can_scroll(control) and not screen.grow(1.0).encloses(control.get_global_rect()):
			_report("OUTSIDE THE SCREEN", control, page, place)
		var label: Label = control as Label
		if label != null and label.get_visible_line_count() < label.get_line_count():
			_report("TEXT CUT", control, page, place)
	if can_focus.is_empty():
		_report("NOTHING TO FOCUS", page, page, place)
		return
	var reached: Array[Control] = [can_focus[0]]
	var next: int = 0
	while next < reached.size():
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var neighbor: Control = reached[next].find_valid_focus_neighbor(side)
			if neighbor != null and not neighbor in reached:
				reached.append(neighbor)
		next += 1
	for control in can_focus:
		if not control in reached:
			_report("NOT REACHED BY THE ARROWS", control, page, place)


func _can_scroll(control: Control) -> bool:
	var parent: Node = control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent()
	return false


func _report(problem: String, node: Node, page: Node, place: String) -> void:
	_problems += 1
	print("%s: %s in %s" % [problem, page.get_path_to(node), place])
```

   - A slider uses left and right for its value, so do not place anything important only beside one.
   - The sizes are right for the stretch mode `canvas_items` or `viewport` with the aspect `expand`. With another setting, write the sizes of the windows instead.
   - Repeat it with the longest language of the game and with the largest size of the interface. Before the translations exist, `TranslationServer.pseudolocalization_enabled` with an expansion ratio in the project settings imitates longer texts.
2. Run the script of step 1 again. Every action that a player needs has a button on each device that the game supports.
3. Test the remapping with another file in `path`: change, load again, swap, cancel, and reset. Then check that the other settings are still in the file.
4. Look at each page with a screenshot, if a tool for the running game is available, also with the focus on a control. A headless run cannot show whether it looks right.
5. Tell the user what to try, because only a person can judge it: the whole menu with only the controller, then only the keyboard, then only the mouse. Then change a button, close the game, open it, and look at the hints.
