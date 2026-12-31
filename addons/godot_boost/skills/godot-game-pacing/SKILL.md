---
name: godot-game-pacing
description: Check a whole route of a Godot game from start to end, and adjust its rhythm, for any kind of game. Use when connecting levels, rooms or stages into one route, measuring how long each part takes or what the player has left along the way, placing checkpoints, pickups and rests, when a game feels long, empty, tiring or repetitive, when looking for places where the player can get stuck, or before giving a longer version to testers.
---

# Pacing of a route

Divide the route into stretches, measure each one with a simulated player, and compare it with the plan. For the numbers of a single fight, race or puzzle, use the `godot-game-balance` skill.

The measurement shows time, resources and places that trap the player. It does not show tension, curiosity or tiredness: a person decides those.

## 1. Write down the route

Read the design documents and the task, and call `get_rules` if the project has rules. Look at the levels with `scene_tree`. Then make a table, one line per stretch, in the order of play:

| Column | What to write |
|---|---|
| Stretch | A name that the team already uses, and where it ends |
| What happens | One main activity: danger, calm, puzzle, exploration, story, a new ability |
| Intensity | From 1 to 5, as the design wants it |
| Time | The range wanted |
| Gains and costs | What the player finds, spends and may lose |
| Safe point | Whether progress is kept here |

- A stretch is where one activity ends and another begins. In a game without places, use rounds, days or waves.
- If the design has no target for the time or for what should be left, propose one and ask the user. It is a design decision.
- Mark the main route and the optional parts. Measure the main route first, without anything optional.

## 2. Look for problems on paper

| Question | How to work it out |
|---|---|
| Shortest time of a stretch | Length ÷ usual speed, plus waits that cannot be skipped |
| Time lost by failing | Time from the last safe point to the place where players fail, plus loading |
| Whether a resource runs out | What is left on arrival + what is found - what is spent, line by line, for a careful player and a careless one |
| Whether the rhythm changes | Read the intensity column from top to bottom. Look for several equal lines in a row, and for a peak without calm after it |
| Whether something new is used | Between learning an ability and needing it under pressure, there should be a safe place to try it |

## 3. Measure with a simulated player

If the project has tests that already play the route, start from their helpers. Otherwise, save a script like this one, and change the constants, `_start()`, `_act()`, `_remaining()`, `_is_busy()` and `_is_lost()`:

```gdscript
extends SceneTree

const LEVEL: String = "res://levels/level.tscn"
const PLAYER: String = "Player"
## In order: the name, and where it ends. Either a node or a position.
const STRETCHES: Array[Array] = [
	["Entrance", "Route/Hall"],
	["Hall", "Route/Bridge"],
	["Bridge", "Route/Exit"],
]
## What to follow along the way: the name, the node and its property.
const VALUES: Array[Array] = [["health", "Player", "health"]]
## Ways to play, with whatever _act() needs to know about each one.
const STYLES: Dictionary[String, Dictionary] = {
	"careful": {"recovers_below": 60.0}, "hurried": {"recovers_below": 0.0},
}
const ACTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]
const RUNS: int = 10
## How close counts as there, in the units of the game.
const ARRIVAL: float = 8.0
## Without getting closer for this long, the player is stuck.
const STUCK_SECONDS: float = 5.0
const MAX_STRETCH_SECONDS: float = 300.0


func _initialize() -> void:
	_measure.call_deferred()


func _measure() -> void:
	await process_frame
	for style: String in STYLES:
		var endings: Dictionary[String, int] = {}
		var results: Array[Array] = []
		for stretch in STRETCHES:
			results.append([])
		for index in RUNS:
			seed(index)
			var ending: String = await _play(STYLES[style], results)
			endings[ending] = endings.get(ending, 0) + 1
		_report(style, endings, results)
	quit()


## Plays the route once. Returns how it ended.
func _play(style: Dictionary, results: Array[Array]) -> String:
	var level: Node = (load(LEVEL) as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	_start(level)
	var ending: String = "finished"
	for index in STRETCHES.size():
		var result: Dictionary = await _play_stretch(level, style, STRETCHES[index][1])
		if result.problem:
			ending = "%s in %s, near %s" % [result.problem, STRETCHES[index][0], result.position]
			break
		results[index].append(result)
	for action in ACTIONS:
		_press(action, 0.0)
	level.free()
	await process_frame
	return ending


func _play_stretch(level: Node, style: Dictionary, target: Variant) -> Dictionary:
	# Read now, because a node such as an item can go away on arrival.
	var goal: Variant = level.get_node(target).global_position if target is String else target
	var first: Array[float] = _read_values(level)
	var lowest: Array[float] = first.duplicate()
	var closest: float = INF
	var time: float = 0.0
	var waiting: float = 0.0
	var problem: String = ""
	while _remaining(level, goal) > ARRIVAL:
		_act(level, style, goal)
		await physics_frame
		var step: float = 1.0 / Engine.physics_ticks_per_second
		time += step
		waiting += step
		var values: Array[float] = _read_values(level)
		for index in values.size():
			lowest[index] = minf(lowest[index], values[index])
		if closest - _remaining(level, goal) > ARRIVAL * 0.5 or _is_busy(level, style):
			closest = minf(closest, _remaining(level, goal))
			waiting = 0.0
		if _is_lost(level):
			problem = "lost"
		elif waiting > STUCK_SECONDS:
			problem = "stuck"
		elif time > MAX_STRETCH_SECONDS:
			problem = "too long"
		if problem:
			break
	return {
		"problem": problem, "position": level.get_node(PLAYER).global_position.round(),
		"time": time, "first": first, "lowest": lowest, "last": _read_values(level),
	}


## Puts things in place. A small random difference keeps the runs from being all the same.
func _start(level: Node) -> void:
	level.get_node(PLAYER).position.y += randf_range(-4.0, 4.0)


## Plays like a person: uses only what a player can see, and only the game's own actions.
func _act(level: Node, style: Dictionary, goal: Variant) -> void:
	var direction: Vector2 = level.get_node(PLAYER).global_position.direction_to(goal)
	if _is_busy(level, style):
		direction = Vector2.ZERO
	_press(&"ui_left", maxf(-direction.x, 0.0))
	_press(&"ui_right", maxf(direction.x, 0.0))
	_press(&"ui_up", maxf(-direction.y, 0.0))
	_press(&"ui_down", maxf(direction.y, 0.0))


## What is left of the stretch: a distance here. It can also be rounds, points or enemies.
func _remaining(level: Node, goal: Variant) -> float:
	return level.get_node(PLAYER).global_position.distance_to(goal)


## True while standing still is right, such as in a fight, a puzzle or a rest.
func _is_busy(level: Node, style: Dictionary) -> bool:
	var player: Node = level.get_node(PLAYER)
	return player.is_safe and player.health < style.recovers_below


func _is_lost(level: Node) -> bool:
	return level.get_node(PLAYER).health <= 0.0


func _read_values(level: Node) -> Array[float]:
	var values: Array[float] = []
	for value in VALUES:
		values.append(float(level.get_node(value[1]).get_indexed(value[2])))
	return values


func _press(action: StringName, strength: float) -> void:
	if is_equal_approx(Input.get_action_strength(action), strength):
		return
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = strength > 0.0
	event.strength = strength
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _report(style: String, endings: Dictionary[String, int], results: Array[Array]) -> void:
	print("\n%s: %s" % [style, endings])
	var header: String = "stretch | runs | seconds"
	for value in VALUES:
		header += " | %s at start, lowest, at end" % value[0]
	print(header)
	var total: float = 0.0
	for index in STRETCHES.size():
		var runs: Array = results[index]
		if runs.is_empty():
			print("%s | 0" % STRETCHES[index][0])
			continue
		var times: Array = runs.map(func(run: Dictionary) -> float: return run.time)
		total += _median(times)
		var line: String = "%s | %d | %.1f (%.1f to %.1f)" % [STRETCHES[index][0], runs.size(), _median(times), times.min(), times.max()]
		for value in VALUES.size():
			var parts: PackedStringArray = []
			for moment: String in ["first", "lowest", "last"]:
				parts.append("%.0f" % _median(runs.map(func(run: Dictionary) -> float: return run[moment][value])))
			line += " | " + ", ".join(parts)
		print(line)
	print("total | | %.1f" % total)


func _median(numbers: Array) -> float:
	var sorted: Array = numbers.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
```

```sh
godot --headless --fixed-fps 60 --path . -s /path/to/route.gd
```

- The route is measured again after every change, so this script is worth keeping. Ask the user before adding it to the project, in the folder where its tools are, and leave that folder out of the exported game. Otherwise, use a temporary folder.
- Run `check_scripts` first. It also registers new classes, which this command does not do by itself.
- Use the project's physics ticks per second in `--fixed-fps`. Ignore the numbers if the output has a `SCRIPT ERROR`.
- Search the project for `user://` first. The simulation must neither read nor write the player's save.
- The simulated player goes straight to the goal. Around corners, add stretches or positions on the way, or ask `NavigationServer2D.map_get_path()` or `NavigationServer3D.map_get_path()` for the next point.
- In 3D, turn the direction into the actions that the game reads. If they depend on the camera, turn it with the camera's basis.
- To jump, open, fight or solve something, use the helpers of the tests or add it to `_act()`. If a stretch is too hard to play by script, let the script put its result in place, write down that it was skipped, and measure it on its own.
- If the route goes through several scenes, load the scene that changes them, or measure each level in its own script and start with the values that the one before ended with.
- A run stops where the player loses. To see what comes after, start at the next safe point, with the least that a player can have there.

Compare at least a careful player and a hurried one. Add one that finds nothing optional, because everything must still be possible for them.

## 4. Read the result

| What the table shows | What it can mean |
|---|---|
| A value near its maximum in every stretch | It never forces a choice. There is too much to find, or it costs too little |
| A value at zero for several stretches | The options that need it are gone, and the player only has the basic one |
| The lowest is close to zero, but the end is high | A good scare, or luck. Look at the range of single runs |
| Large difference between the ways to play | Good if the design wants it. If not, one of them is punished twice |
| One stretch much longer than the ones around it | Empty distance, a wait, or several activities that should be separate stretches |
| Many runs lost in the same place | Compare the time since the last safe point with the difficulty |
| "stuck" | The script, in most cases. Go there and check, because it can also be a real trap |

The simulated player knows the way, never stops to look and never reads. Its time is a minimum. To estimate the time of a person, ask the user to play a few stretches, divide their time by the simulated one, and use that ratio for stretches of the same kind. Puzzles and exploration need their own ratio, or only real players.

## 5. Look for places that trap the player

Check each of these on the route, with the least that a player can have at that point:

- Every place that the player can fall or slide into has a way out, or counts as a loss.
- What closes behind the player does not separate them from something they need.
- Nothing required can be used up, lost, sold, or left in a place that cannot be reached again.
- Objects that move can be put back.
- Saving and loading at each safe point brings back a state from which the end can be reached. Try also right after a big event, and with a save from an earlier version if players have one.
- Doing things in another order, or arriving with a later ability, does not skip something that is needed.

## 6. Adjust

Start with the cheapest change that solves the problem, and measure again after each one:

1. Move what already exists: a pickup, a safe point, an enemy, the order of two stretches.
2. Shorten or remove. An empty stretch is better shorter than filled.
3. Change an amount, such as what a pickup gives.
4. Add something new only when the others are not enough.

- After a peak, give a calm stretch with something to see or find. Calm does not need to be empty.
- Put a safe point before a difficult place, not after a long walk that has to be repeated.
- A change in one stretch alters what the player has in all the next ones. Compare the whole table, not one line.

## 7. Confirm and report

1. Run the project's tests. Turn the rules that must stay true into tests, such as "the end can be reached without anything optional" and the longest way back after a loss.
2. If the route has grown, measure its performance too, with the `godot-performance` skill. A headless run says nothing about drawing.
3. Report the table of the route, with the plan and the measure side by side, how many runs there were, what the script skipped, and what you changed.
4. If the game records playtests, use the same names for the stretches there, so that real players can be compared with this table.
5. Tell the user which stretches to play by hand, and what to notice: where they got bored, tired or lost.
