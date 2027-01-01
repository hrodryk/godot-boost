---
name: godot-gut-testing
description: Write and run automated tests with the GUT addon (Godot Unit Test). Use when adding or fixing tests, reproducing a bug with a test, mocking with doubles and stubs, testing signals, or running the test suite headless.
metadata:
  requires-addon: gut
---

# Testing with GUT

Read `.gutconfig.json` and an existing test first, and follow the project's folders and style. Method names vary between GUT versions, so confirm them in `addons/gut/test.gd`.

## Write a test

Files start with `test_` and extend `GutTest`. Each test is a `test_` method.

```gdscript
extends GutTest

var health: Health


func before_each() -> void:
	health = Health.new()
	health.maximum = 10
	add_child_autofree(health)


func test_damage_reduces_health() -> void:
	health.damage(3)
	assert_eq(health.current, 7)


func test_died_is_emitted_once() -> void:
	watch_signals(health)
	health.damage(10)
	health.damage(10)
	assert_signal_emit_count(health, "died", 1)
```

- Use `add_child_autofree()` for nodes that need `_ready()`, and `autofree()` for other nodes. Otherwise GUT reports orphans.
- Compare floats with `assert_almost_eq(value, expected, 0.001)`.
- Test scenes with `load("res://player/player.tscn").instantiate()`, because `.new()` creates no child nodes.
- Seed randomness: `seed(1234)`, or inject a `RandomNumberGenerator`.

## Wait for time, frames or signals

```gdscript
await wait_physics_frames(2)
await wait_seconds(0.5)
await wait_for_signal(door.opened, 2.0)
```

Prefer `simulate(node, times, delta)`, which calls `_process` and `_physics_process` directly. It is fast and predictable, but the physics engine does not step, so collisions need real physics frames.

## Doubles

```gdscript
var weapon: Weapon = double(Weapon).new()
stub(weapon.get_damage).to_return(5)
autofree(weapon)
player.weapon = weapon
player.attack()
assert_called(weapon, "get_damage")
```

`double()` replaces every method with an empty one. `partial_double()` keeps the original behavior except for what you stub. Prefer real objects when they are cheap.

## Run

Use the `run_tests` tool of the `godot-boost` server. It reports only the failures, and names the scripts that did not run. Pass `paths` or `filter` while you work on one thing.

After a complete run that passed, `changed` saves time:

| While you | Use |
|---|---|
| Try something, and want a quick answer | `changed: "near"`. It runs the scripts closest to the files that changed since the last run, and those that failed |
| Finish a change | `changed: "all"`. It runs every script that the changes can reach |
| Finish a large piece of work, or change files that code opens by a name it builds | Everything, without `changed` |

- `near` is a guess. Never report that the tests pass after it alone: the result says how many scripts are not known to pass.
- A test that loads the main scene depends on almost the whole game, so most changes reach it. A test that creates only what it checks is faster, runs less often, and points at the cause.
- The result names the slowest scripts when the run is long. One script runs in a single process, so the slowest one is the shortest time for the whole run. Divide it when it is much longer than the others.

- `parallel` divides the scripts among several processes. Use it when the whole suite takes long, for example with 4. Each process starts with an empty `user://`, but they share `res://`, so leave it out if tests write files there.
- A test that fails only with `parallel` may depend on real time, on files in `user://` or on another script that ran before it. Run it alone before you change the code.
- `output` also shows what the tests print, for example values that they measure. Without it, only failures appear.

Without the tool, or to see the whole output:

```sh
godot --headless --fixed-fps 60 --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://test -ginclude_subdirs -gexit
```

- Keep `--fixed-fps 60`. It simulates the same frames without waiting for the clock, so tests that wait for physics or time finish many times faster. Leave it out only for tests that depend on real time, such as those that compare `Time.get_ticks_msec()` or wait for a thread or the network.
- Add `-gselect=test_health` to run one file, or `-gunit_test_name=test_damage` to run matching tests.
- `project_info` shows the path of the Godot executable if `godot` is not on the PATH.
- GUT skips a script that does not compile, and can still report success. Run `check_scripts` on the tests first, and confirm that the number of tests that ran is what you expect.

## A test that fails only sometimes

Run it with `run_tests` and `repeat`, for example 20 times. The result says in how many runs it failed, and with which values. After a fix, repeat it at least as many times, because one passing run proves nothing. Look first for random numbers without a seed, work that finishes on another thread, such as baking navigation, and state left by an earlier test. Do not hide the problem with a looser assert or a longer wait before you know the cause.

## Fixing a bug

Write the failing test, confirm that it fails for the right reason, fix the code, then run every test that the fix can reach, with `changed: "all"`.
