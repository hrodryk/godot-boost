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

```sh
godot --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://test -ginclude_subdirs -gexit
```

Add `-gselect=test_health` to run one file, or `-gunit_test_name=test_damage` to run matching tests. `project_info` shows the path of the Godot executable if `godot` is not on the PATH.

A script that does not compile is skipped, so run `check_scripts` on the tests first and confirm that the number of tests that ran is what you expect.

## Fixing a bug

Write the failing test, confirm that it fails for the right reason, fix the code, then run the whole suite.
