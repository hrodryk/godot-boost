---
name: godot-game-balance
description: Tune the numbers of a Godot game and measure the effect, for any kind of game. Use when something is too easy, too hard, too slow, unfair or never used, when changing or adding values such as damage, speed, cost, timing, rewards or prices, when comparing characters, items or levels, or when simulating many runs before and after a change.
---

# Game balance

Turn the complaint into a number, measure it, change one thing, and measure again. A simulation shows what happens, not whether it is fun: a person decides that.

## 1. Say what should happen

Read the task and the design documents, and call `get_rules` if the project has rules. Write down:

- **The experience wanted**, in the project's own words: "waiting must not be the best answer".
- **A number that shows it**, with a target range: how long it takes, how often it succeeds, what is left at the end, how often each option is chosen.
- **What must not change**: other ways to win, other levels, the first minutes of the game.

If the target is not written anywhere, propose one and ask the user. It is a design decision.

## 2. Collect the current values

Do not read them from the `.tres` files alone. Godot leaves out every value that equals the default in the script. Print them side by side with `run_gdscript`:

```gdscript
var paths := ["res://data/first.tres", "res://data/second.tres"]

var items: Array = paths.map(func(path: String) -> Resource: return load(path))
var names: Array[String] = []
for item: Resource in items:
	for property in item.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_STORAGE and not property.name in names:
			names.append(property.name)
print("value | ", " | ".join(paths.map(func(path: String) -> String: return path.get_file().get_basename())))
for name in names:
	var values: Array = items.map(func(item: Resource) -> String: return str(item.get(name)) if name in item else "-")
	var differs := values.any(func(value: String) -> bool: return value != values[0])
	print("* " if differs else "  ", name, " | ", " | ".join(values))
```

A `*` marks the values that differ. Search the scripts and scenes for the same numbers too: a value can be written in the code, or changed on one instance in a level.

## 3. Calculate before simulating

Many questions need only arithmetic:

| Question | How to work it out |
|---|---|
| How many hits, uses or steps | `ceil(total / amount)`. Only a change that moves this number is felt |
| How long it takes | Time before the first one + (count - 1) × time between two |
| Can a person react to it | Length of the warning - time to react - time the answer takes to work. Expect at least 0.25 s to react to one expected signal, and more when there is a choice |
| Can it be avoided by moving | Distance to leave the danger ÷ speed, compared with the time from the warning to the effect |
| Does a resource matter | Everything gained on the way - everything the way costs. If the rest is always near the maximum, it never forces a choice |
| Is an option worth its cost | Effect ÷ cost, and effect ÷ time, next to the other options |
| Does growth stay under control | Cost and income at the start, in the middle and at the end, not only at the first level |

Look for an option that is better at everything, one that is never worth it, and something that is free to repeat forever.

## 4. Simulate what depends on movement and timing

Simulate when the result comes from many things at once, such as positions, reactions and chance. If the project has tests that already play the game, start from their helpers.

Save a script like this in a temporary folder outside the project. Change the constants, `_start()`, `_act()` and `_outcome()`:

```gdscript
extends SceneTree

const LEVEL: String = "res://levels/encounter.tscn"
const SETTINGS: String = "res://data/opponent.tres"
const RUNS: int = 30
const MAX_SECONDS: float = 120.0
const ACTIONS: Array[StringName] = [&"ui_accept"]
## What to compare. An empty one keeps the current values.
const VARIANTS: Array[Dictionary] = [{}, {"speed": 6.0}]
## Ways to play: seconds of delay before reacting.
const PLAYERS: Dictionary[String, float] = {"quick": 0.25, "slow": 0.6}


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	await process_frame
	# Loaded resources are shared, so the level uses these values. Nothing is saved.
	var settings: Resource = load(SETTINGS)
	for variant in VARIANTS:
		var original: Dictionary = {}
		for key: String in variant:
			if not key in settings:
				printerr("Unknown value: ", key)
				quit(1)
				return
			original[key] = settings.get(key)
			settings.set(key, variant[key])
		for player: String in PLAYERS:
			await _measure("%s, %s" % [variant if variant else "current", player], PLAYERS[player])
		for key: String in original:
			settings.set(key, original[key])
	quit()


func _measure(title: String, delay: float) -> void:
	var counts: Dictionary[String, int] = {}
	var times: Array[float] = []
	for index in RUNS:
		seed(index)
		var level: Node = (load(LEVEL) as PackedScene).instantiate()
		root.add_child(level)
		current_scene = level
		_start(level)
		var outcome: String = ""
		var time: float = 0.0
		while outcome.is_empty() and time < MAX_SECONDS:
			await physics_frame
			time += 1.0 / Engine.physics_ticks_per_second
			_act(level, time, delay)
			outcome = _outcome(level)
		if outcome.is_empty():
			outcome = "no end"
		counts[outcome] = counts.get(outcome, 0) + 1
		times.append(time)
		for action in ACTIONS:
			_press(action, false)
		level.free()
		await process_frame
	times.sort()
	print("%s: %s, median %.1f s (%.1f to %.1f)" % [title, counts, times[times.size() / 2], times[0], times[-1]])


## Puts things in place. A small random difference keeps the runs from being all the same.
func _start(level: Node) -> void:
	level.get_node("Opponent").warning_time_passed = randf_range(-0.2, 0.0)


## Plays like a person: uses only what a player can see, and only the game's own actions.
func _act(level: Node, _time: float, delay: float) -> void:
	_press(&"ui_accept", level.get_node("Opponent").warning_time_passed >= delay)


## Empty while it goes on.
func _outcome(level: Node) -> String:
	if level.get_node("Player").health <= 0:
		return "lost"
	return "won" if level.get_node("Opponent").health <= 0 else ""


func _press(action: StringName, pressed: bool) -> void:
	if Input.is_action_pressed(action) == pressed:
		return
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
```

```sh
godot --headless --fixed-fps 60 --path . -s /path/to/simulation.gd
```

- Run `check_scripts` first. It also registers new classes, which this command does not do by itself.
- Ignore the numbers if the output has a `SCRIPT ERROR`. The game was not working as it should.
- `--fixed-fps` simulates the same frames without waiting for the clock. Use the project's physics ticks per second. Do not raise `Engine.time_scale` instead, because `_process()` then gets much larger steps. `run_gdscript` runs in real time, so keep it for calculations.
- Code that reads the real clock, such as `Time.get_ticks_msec()`, does not speed up. Its waits last too long in the simulation.
- Before the first run, search the project for `user://` and check that the level neither reads nor writes the player's save. Use a scene that does not save, or give the save another path.
- The script cannot name autoloads. Get them with `root.get_node("Name")`.
- `seed()` covers the global random functions. Give a `RandomNumberGenerator` its own seed. If nothing in the game is random, all runs are the same unless `_start()` varies something, such as a position.
- Try the first version with few runs and print what happens in one of them. "no end" usually means that the simulated player is stuck, not that the game is hard. If the full set takes long, put each variant in its own script and run a few at the same time.

**Ways to play.** Compare at least a careful one and a careless one. Add each way that the design wants to work, and the lazy one that it wants to avoid, such as waiting, repeating the safest action or ignoring a mechanic. The balance is wrong when the lazy way wins as fast or as safely as the others.

**Number of runs.** With 30, a success rate can be off by about 18 points, and with 100 by about 10. Do not report a smaller difference as an effect.

## 5. Change one thing at a time

1. Pick the value closest to the cause. If players ignore a warning because they have time to spare, change the time, not the damage.
2. Start with a step large enough to notice, around 20%, then go back or forward by half.
3. Run the same simulation, with the same seeds, for every step. Change a second value only when the first is settled.
4. Write the chosen value where the project keeps it. If it is in the code, move it to an exported variable or a `Resource`.

- Changing a default in the script also changes every resource that does not write that value. Print the table of step 2 again to see what moved.
- A property exported with `radians_as_degrees` is stored in radians.
- Look for a rule that depends on the old number: tests, texts shown to the player, documents, and animations or sounds with the same length.

## 6. Confirm and report

1. Run the project's tests. A test that fails because it expects the old number needs a decision: fix the test only if the change was meant to alter that rule.
2. Simulate again what must not change from step 1.
3. Report a short table: value, before, after, and the measure before and after for each way to play. Say how many runs there were, and what the simulated player cannot do.
4. Tell the user what to try by hand, in one or two sentences: where to go, what to do, and what should feel different. Sound, clarity, surprise and fun need a person.
