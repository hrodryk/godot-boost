---
name: godot-enemies-and-bosses
description: Create enemies, bosses and other opponents in Godot that are clear, fair and different from each other, for any kind of 2D or 3D game. Use when adding or changing an enemy, its states, senses, attacks, warnings or stun, several enemies that attack together, waves, a boss with phases or its arena, or when an enemy feels unfair, too easy to exploit, gets stuck, attacks through walls, hits twice, or does not go back to normal after the player loses.
---

# Enemies and bosses

An opponent asks the player a question, warns, acts, and leaves an opening. Decide the question first, then write the states, and measure whether every attack has an answer.

## 1. Decide what it asks

Read the design documents and the existing opponents, and call `get_rules` if the project has rules. If there is a base class, extend it and skip what it already does. Write down:

| Question | Example of an answer |
|---|---|
| What does the player have to do that no other opponent asks? | "Get close without being seen" |
| How does the player know what is coming? | A pose and a sound, both only for this attack |
| What are the answers to each attack? | Step back, step aside, block, interrupt |
| When can the player act freely? | After each attack, for a little longer than the player's usual action |
| What happens if the player does nothing, or runs away? | It hits. It gives up after losing sight |
| What does it do with others around? | Waits for its turn |

If it asks the same as another one with other numbers, it is a variant: reuse the scene with another resource.

Not every game needs all of the steps below:

| Kind of opponent | What to keep |
|---|---|
| Stands still and shoots | Senses, warning, attack, recovery. The danger is the projectile, so check that one |
| Many weak ones | The smallest number of states, turns to attack, and step 9 for the cost |
| Must be avoided, not beaten | Senses and search matter most. Show how close it is to noticing |
| Turn-based | No times. The warning is the announced action, and the answer is what the player can still do in that turn |
| Rival in a race or a board game | The same rules as the player, with mistakes on purpose instead of less information |

## 2. Keep each attack as numbers

The game decides when an attack hurts. Animations, sounds and effects follow these numbers, so that changing an animation never changes the fight:

```gdscript
class_name OpponentAttack
extends Resource

@export var name: StringName
## From how far it can start.
@export var min_distance: float = 0.0
@export var max_distance: float = 60.0
@export_group("Times")
## What the player sees and hears before the danger.
@export var warning_time: float = 0.6
## The last part of the warning, when it no longer turns. Without it, stepping aside never works.
@export var fixed_aim_time: float = 0.25
@export var active_time: float = 0.15
## The opening for the player.
@export var recovery_time: float = 0.8
@export var cooldown: float = 0.0
@export_group("Effect")
@export var damage: float = 1.0
@export var reach: float = 70.0
@export_range(0.0, 360.0, 1.0, "radians_as_degrees") var angle: float = deg_to_rad(90.0)
## Moves forward at this speed while it is active.
@export var lunge_speed: float = 0.0
@export var can_be_interrupted: bool = true
```

Work out the first numbers from the player, in the units of the game:

- **Warning:** time to react + time that the answer takes to work. Expect at least 0.25 s to react to one expected signal, and more for a new attack or a choice. Work out the distance to leave ÷ the player's speed, and add a margin.
- **Recovery:** longer than one usual action of the player, from the place where the player ends up after avoiding the attack. Otherwise, avoiding it well gives nothing.
- **Reach:** what the picture shows, or a little less. A hit from something that did not seem to touch is unfair, and the opposite never bothers anyone.
- **Damage:** from how many mistakes the player may make. See the `godot-game-balance` skill.

## 3. Write the states

One state at a time, with a single function that changes it. This is a 2D version that works as it is:

```gdscript
class_name Opponent
extends CharacterBody2D
## Notices its target, follows it, warns, attacks and recovers.

## For looks, sounds and the arena. They show the state, and never decide it.
signal state_changed(state: State)

enum State { IDLE, CHASE, WARNING, ATTACK, RECOVERY, STUNNED, CHANGING, DEAD }

## Needs take_damage(amount: float, from: Node2D). May have is_dead().
@export var target: Node2D
@export var attacks: Array[OpponentAttack] = []
## Shared by the ones that fight together. Without it, this one never waits.
@export var turns: AttackTurns
@export var max_health: float = 3.0
@export var speed: float = 90.0
@export_range(0.0, 1440.0, 1.0, "radians_as_degrees") var turn_speed: float = deg_to_rad(540.0)
@export_group("Senses")
@export var sight_distance: float = 300.0
@export_range(0.0, 360.0, 1.0, "radians_as_degrees") var sight_angle: float = deg_to_rad(160.0)
## How long it keeps looking for a target that it no longer sees.
@export var memory_time: float = 2.0
@export_flags_2d_physics var wall_mask: int = 1
@export_group("")
## After being stunned, it cannot be stunned again for this long.
@export var stun_immunity: float = 1.5

var state: State = State.IDLE
var health: float = 0.0
var attack: OpponentAttack
var facing: Vector2 = Vector2.RIGHT
## Tests give it a seed, to get the same choices every time.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _home: Transform2D
var _state_time: float = 0.0
var _hold_time: float = 0.0
var _unseen_time: float = 0.0
var _last_seen: Vector2
var _has_hit: bool = false
var _immune_left: float = 0.0
var _cooldowns: Dictionary[OpponentAttack, float] = {}


func _ready() -> void:
	_home = global_transform
	facing = _home.x.normalized()
	health = max_health


func _exit_tree() -> void:
	if turns:
		turns.give_back(self)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	_state_time += delta
	_immune_left = maxf(_immune_left - delta, 0.0)
	for known in _cooldowns:
		_cooldowns[known] = maxf(_cooldowns[known] - delta, 0.0)
	velocity = Vector2.ZERO
	match state:
		State.IDLE:
			if can_see():
				_notice(target.global_position)
			elif global_position.distance_to(_home.origin) > speed * 0.1:
				_move_to(_home.origin, delta)
		State.CHASE:
			_chase(delta)
		State.WARNING:
			if _has_target() and _state_time < attack.warning_time - attack.fixed_aim_time:
				_face(target.global_position, delta)
			if _state_time >= attack.warning_time:
				_enter(State.ATTACK)
		State.ATTACK:
			velocity = facing * attack.lunge_speed
			_try_to_hit()
			if _state_time >= attack.active_time:
				_enter(State.RECOVERY)
		State.RECOVERY:
			if _state_time >= attack.recovery_time:
				_enter(State.CHASE)
		State.STUNNED, State.CHANGING:
			if _state_time >= _hold_time:
				_enter(State.CHASE)
	move_and_slide()


## Inside its view, with nothing in the way.
func can_see() -> bool:
	if not _has_target():
		return false
	var offset: Vector2 = target.global_position - global_position
	return offset.length() <= sight_distance and absf(facing.angle_to(offset)) <= sight_angle * 0.5 and _is_clear(target.global_position)


## Also for tests and scripted moments, which choose the attack themselves.
func start_attack(new_attack: OpponentAttack) -> void:
	attack = new_attack
	_has_hit = false
	_cooldowns[attack] = attack.warning_time + attack.active_time + attack.recovery_time + attack.cooldown
	_enter(State.WARNING)


func take_damage(amount: float, from: Node2D = null) -> void:
	if state in [State.DEAD, State.CHANGING]:
		return
	health = maxf(health - amount, 0.0)
	if health == 0.0:
		_enter(State.DEAD)
	elif state == State.IDLE and from:
		# A hit from behind is noticed too.
		_notice(from.global_position)


## Returns false when it has no effect, so that the game can show that it was resisted.
func stun(seconds: float) -> bool:
	var is_attacking: bool = state in [State.WARNING, State.ATTACK]
	if state in [State.DEAD, State.CHANGING, State.STUNNED] or _immune_left > 0.0 or (is_attacking and not attack.can_be_interrupted):
		return false
	_immune_left = seconds + stun_immunity
	_hold(State.STUNNED, seconds)
	return true


## As the level made it: after the player loses, rests or comes back.
func reset() -> void:
	global_transform = _home
	facing = _home.x.normalized()
	health = max_health
	_immune_left = 0.0
	_cooldowns.clear()
	attack = null
	_enter(State.IDLE)


func _chase(delta: float) -> void:
	if not _has_target():
		_enter(State.IDLE)
		return
	# Once it knows about the target, it can turn to follow it. Only walls and distance hide it.
	var distance: float = global_position.distance_to(target.global_position)
	if distance <= sight_distance and _is_clear(target.global_position):
		_last_seen = target.global_position
		_unseen_time = 0.0
		var next: OpponentAttack = _choose_attack(distance)
		if next and (turns == null or turns.ask(self)):
			start_attack(next)
			return
	else:
		_unseen_time += delta
		if _unseen_time > memory_time:
			_enter(State.IDLE)
			return
	# Where it was last seen, not where it is: hiding has to work.
	if global_position.distance_to(_last_seen) > _get_preferred_distance():
		_move_to(_last_seen, delta)
	else:
		_face(_last_seen, delta)


## Any attack that fits the distance, but not the same one again if there is another.
func _choose_attack(distance: float) -> OpponentAttack:
	var options: Array[OpponentAttack] = attacks.filter(func(option: OpponentAttack) -> bool:
		return distance >= option.min_distance and distance <= option.max_distance and _cooldowns.get(option, 0.0) == 0.0)
	if options.size() > 1:
		options.erase(attack)
	return options[rng.randi_range(0, options.size() - 1)] if options else null


## Close enough for its shortest attack, with something to spare.
func _get_preferred_distance() -> float:
	var distance: float = INF
	for option in attacks:
		distance = minf(distance, lerpf(option.min_distance, option.max_distance, 0.8))
	return distance if attacks else 0.0


func _try_to_hit() -> void:
	if _has_hit or not _has_target():
		return
	var offset: Vector2 = target.global_position - global_position
	if offset.length() <= attack.reach and absf(facing.angle_to(offset)) <= attack.angle * 0.5 and _is_clear(target.global_position):
		_has_hit = true
		target.take_damage(attack.damage, self)


## Goes straight. With walls or holes, ask a NavigationAgent2D for the next point here.
func _move_to(point: Vector2, delta: float) -> void:
	_face(point, delta)
	velocity = global_position.direction_to(point) * speed


func _face(point: Vector2, delta: float) -> void:
	var turn: float = facing.angle_to(point - global_position)
	facing = facing.rotated(clampf(turn, -turn_speed * delta, turn_speed * delta))


func _is_clear(point: Vector2) -> bool:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, point, wall_mask, [get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _has_target() -> bool:
	return is_instance_valid(target) and not (target.has_method(&"is_dead") and target.is_dead())


func _notice(point: Vector2) -> void:
	_last_seen = point
	_unseen_time = 0.0
	_enter(State.CHASE)


func _hold(new_state: State, seconds: float) -> void:
	_hold_time = seconds
	_enter(new_state)


## The only place that changes the state.
func _enter(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	if turns and not state in [State.WARNING, State.ATTACK, State.RECOVERY]:
		turns.give_back(self)
	state_changed.emit(state)
```

- Put it in the scene with a collision shape. Keep the looks in a child that listens to `state_changed` and turns with `facing`. For skeletal animations, follow the `godot-3d-models` skill.
- `wall_mask` has only the layers of the scenery. Leave out the target and the other opponents, or they hide the target.
- An attack with a projectile starts it on entering `ATTACK`. Set `reach` to 0, and give the projectile its own damage, speed and life time.
- Do not use `await` or a `Timer` for the steps of an attack. A stun, a death or a reset in the middle would not stop them, and the hit would still come.
- For more than one habit, such as keeping its distance or going for an object, add a state or override `_chase()`. Do not add flags that change what a state means.

In 3D, the structure is the same:

| 2D | 3D |
|---|---|
| `CharacterBody2D`, `Vector2`, `Transform2D` | `CharacterBody3D`, `Vector3`, `Transform3D` |
| `facing.angle_to(offset)` | `facing.signed_angle_to(offset, Vector3.UP)`, after setting `offset.y = 0` |
| `facing.rotated(turn)` | `facing.rotated(Vector3.UP, turn)` |
| `_home.x` | `_home.basis.z` if the model faces +Z, or `-_home.basis.z` if it faces -Z |
| `velocity = Vector2.ZERO` | Keep `velocity.y` and add gravity. The same goes for a 2D game seen from the side |
| `PhysicsRayQueryParameters2D` | `PhysicsRayQueryParameters3D`, from the eyes to the chest and not from the floor |
| Distance | Check the height apart, so that it does not attack someone on another floor |

## 4. Senses that feel fair

- Use the same information that a person would have in its place. It may hear, remember and guess, but not know where a hidden target is.
- Show the moment when it notices, with a sound or a pose, and leave a short time before the first attack.
- If hiding is part of the game, give it steps between "nothing" and "found", and show them.
- A value such as light or noise can change `sight_distance`. Keep the smallest and the largest value in the settings, and check both.
- Losing the target must end somewhere: it searches, gives up and goes home. Decide whether it recovers its health then.
- It must not fall, leave its area or get stuck in a corner. A target that it cannot reach must not be able to beat it for free: let it retreat, hide or use something that reaches.

## 5. Warnings that can be read

- **One warning per attack**, always the same. The player learns it, and a later and harder version may use it again.
- **Two ways to notice it**, such as a pose and a sound. Color alone is not enough, and neither is sound alone.
- **Visible where it happens.** Check the real size on the screen, against the background, and with several opponents in view. An attack from outside the screen needs a sound or a mark.
- **No surprise at the end.** The direction is fixed during `fixed_aim_time`, and the danger starts when the warning ends, not some time later.
- **Different rhythms.** If every warning has the same length, the player answers without looking.
- The opening should be seen too: a pose that shows that it is tired or off balance.

Stun and interruptions need a limit, or repeating them wins every fight. Use `stun_immunity`, or a number of hits that grows. Show when it resists.

## 6. Several at the same time

Each one is fair alone, and five at once are not. Let them take turns to attack, while the others move, threaten and wait:

```gdscript
class_name AttackTurns
extends Node
## Limits how many opponents attack at the same time. One for each group or arena.

@export var max_at_once: int = 1
## Between the end of a turn and the next one.
@export var pause_time: float = 0.3

var _attacking: Array[Node] = []
## In order of arrival, with the time since each one last asked.
var _waiting: Dictionary[Node, float] = {}
var _pause_left: float = 0.0


func _physics_process(delta: float) -> void:
	_pause_left = maxf(_pause_left - delta, 0.0)
	for who: Node in _waiting.keys():
		_waiting[who] += delta
		# It stopped asking, so it must not hold the others.
		if _waiting[who] > 0.5:
			_waiting.erase(who)


## Ask in every frame while an attack is possible. The one that has waited longest goes first.
func ask(who: Node) -> bool:
	if who in _attacking:
		return true
	_waiting[who] = 0.0
	if _attacking.size() >= max_at_once or _pause_left > 0.0 or _waiting.keys()[0] != who:
		return false
	_waiting.erase(who)
	_attacking.append(who)
	return true


func give_back(who: Node) -> void:
	_waiting.erase(who)
	if who in _attacking:
		_attacking.erase(who)
		_pause_left = pause_time
```

- Every way out of an attack gives the turn back: the end, a stun, death, a reset and being freed. In the script above, `_enter()` and `_exit_tree()` do it.
- Keep them apart with collision, avoidance or places around the target. In one line, they are a single opponent with more health.
- Decide whether they can hurt each other. If they can, the player will use it, so make it part of the plan.
- Combine opponents whose questions disagree, such as one that is solved by getting close and one that is solved by staying far. Two of the same kind only add health.
- In waves, show where the next ones come from before they come, and leave time to breathe between waves.

## 7. Bosses

A boss is an opponent that asks for what the player has learned, in more than one way. Each phase is data, and changes the question, not only the numbers:

```gdscript
class_name BossPhase
extends Resource

## Part of the health at which it begins: 1 for the first phase, 0.5 for one at half.
@export_range(0.0, 1.0) var starts_at: float = 1.0
@export var attacks: Array[OpponentAttack] = []
@export var speed: float = 90.0
## How long the change takes. Nothing hurts during it, on either side.
@export var change_time: float = 1.5
```

```gdscript
class_name Boss
extends Opponent

signal phase_changed(index: int)

## In order, from the highest starts_at to the lowest.
@export var phases: Array[BossPhase] = []

var phase: int = 0


func _ready() -> void:
	super()
	_use_phase(0)


func take_damage(amount: float, from: Node2D = null) -> void:
	var next: int = phase + 1
	if next < phases.size() and not state in [State.DEAD, State.CHANGING]:
		var limit: float = phases[next].starts_at * max_health
		if health - amount <= limit:
			# A very strong hit does not skip a phase.
			health = limit
			_use_phase(next)
			_hold(State.CHANGING, phases[next].change_time)
			return
	super(amount, from)


func reset() -> void:
	_use_phase(0)
	super()


func _use_phase(index: int) -> void:
	phase = index
	attacks = phases[index].attacks
	speed = phases[index].speed
	phase_changed.emit(index)
```

- **First phase:** show each attack alone, with room to fail. **Later phases:** combine them, or change the place. A new attack in the last moments, when a mistake costs the whole fight, is the one that feels most unfair.
- For each distance and place in the arena, there should be an attack. Look for a corner, an obstacle or a distance where the player is always safe.
- Cover that stops the player should stop the boss too, if that is how it looks.
- Say where the fight stands. If there is no health bar, show it in the body, the voice or the music.
- **Retry:** everything in the arena goes back: the boss, its phase, projectiles, what it called or broke, doors, lights and music. Decide what the player gets back. The way from the safe point to the fight should be short and without a fight.
- **Doors** that close behind the player open again on victory and on defeat, also when the player leaves in an unexpected way.
- **Victory** is saved once. The reward and the way out must still work after loading, and if the game closes between the victory and the reward. See the `godot-saving` skill.
- If both fall at the same time, decide who wins. Giving it to the player is kinder.

## 8. Check that every attack has an answer

This script starts each attack against targets that answer in different ways, from the closest and the farthest place where it can start. Save it in a temporary folder and change the constants:

```gdscript
extends SceneTree

const OPPONENT: String = "res://opponents/opponent.tscn"
## The speed of the player, and how close the bodies can get.
const PLAYER_SPEED: float = 160.0
const CONTACT: float = 24.0
## From the start of the warning until the player moves.
const REACTION: float = 0.3
## Where the target goes, if the opponent faces right. Add what the player can do.
const ANSWERS: Dictionary[String, Vector2] = {
	"still": Vector2.ZERO, "back": Vector2.RIGHT, "aside": Vector2.DOWN, "closer": Vector2.LEFT,
}


class Target extends Node2D:
	var hits: int = 0

	func take_damage(_amount: float, _from: Node2D) -> void:
		hits += 1


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	await process_frame
	for attack in await _get_attacks():
		for distance: float in [maxf(attack.min_distance, CONTACT), attack.max_distance]:
			var line: PackedStringArray = []
			var avoided: int = 0
			for answer in ANSWERS:
				var hits: int = await _try(attack, distance, ANSWERS[answer])
				line.append("%s %s" % [answer, "avoids it" if hits == 0 else "is hit" if hits == 1 else "is hit %d times" % hits])
				avoided += int(hits == 0 and answer != "still")
				if answer == "still" and hits == 0:
					line.append("NEVER HITS")
			if avoided == 0:
				line.append("NO ANSWER")
			print("%s from %.0f: %s" % [attack.name, distance, ", ".join(line)])
	quit()


func _get_attacks() -> Array[OpponentAttack]:
	var opponent: Opponent = (load(OPPONENT) as PackedScene).instantiate()
	root.add_child(opponent)
	var found: Array[OpponentAttack] = opponent.attacks.duplicate()
	if opponent is Boss:
		for phase: BossPhase in (opponent as Boss).phases:
			for attack in phase.attacks:
				if not attack in found:
					found.append(attack)
	opponent.free()
	await physics_frame
	return found


func _try(attack: OpponentAttack, distance: float, direction: Vector2) -> int:
	var opponent: Opponent = (load(OPPONENT) as PackedScene).instantiate()
	var target: Target = Target.new()
	target.position = Vector2(distance, 0)
	opponent.target = target
	root.add_child(target)
	root.add_child(opponent)
	await physics_frame
	opponent.facing = Vector2.RIGHT
	opponent.start_attack(attack)
	var step: float = 1.0 / Engine.physics_ticks_per_second
	var time: float = 0.0
	while opponent.state in [Opponent.State.WARNING, Opponent.State.ATTACK]:
		await physics_frame
		time += step
		if time >= REACTION:
			target.position += direction * PLAYER_SPEED * step
			# Bodies do not go through each other.
			if target.position.distance_to(opponent.position) < CONTACT:
				target.position = opponent.position + opponent.position.direction_to(target.position) * CONTACT
	var hits: int = target.hits
	opponent.free()
	target.free()
	return hits
```

```sh
godot --headless --fixed-fps 60 --path . -s /path/to/attack_check.gd
```

- Run `check_scripts` first. It also registers the new classes, which this command does not do by itself. Use the project's physics ticks per second in `--fixed-fps`.
- "NO ANSWER" is right only if the player has something else for it, such as a jump, a block or an interruption. Add that to the script, or make the warning longer.
- "NEVER HITS" means that the attack starts from too far, or that its lunge is too short.
- An attack that every answer avoids asks nothing. If the answers are always the same for all the attacks, the player does not need to look at which one comes.
- Run it again with a slower `REACTION`, such as 0.5, to see what a beginner gets.

## 9. Test, look and measure

If the project has tests, cover what must stay true, with the real player and the real level where it matters:

- It does not notice through walls, notices a hit from behind, and gives up.
- Standing still is hit once by each attack. Each planned answer avoids it.
- It can be beaten in each way that the design promises, and without resources that may have run out.
- A stun, its death and the death of the player in the middle of an attack leave no hit, sound, projectile or taken turn behind.
- After `reset()`, a second fight is equal to the first one.
- For a boss: each phase starts once, also with very strong damage, and retry and victory leave the arena as they should.

Then:

1. Run `check_scenes`, and `run_project` with a scene where it fights.
2. Use `take_pictures` to see each warning from the distance of the player, with the state prepared by code: `scene.get_node("Opponent").start_attack(...)`. Choose `wait` to fall inside the warning.
3. With many opponents, follow the `godot-performance` skill. Look for the target and for a new path a few times per second, not in every frame, and not all in the same frame. Stop the ones that are far away.
4. To compare whole fights, use the simulation of the `godot-game-balance` skill.
5. Tell the user which opponent to face, and what to notice: whether they knew why they were hit, which attack they never answered, and whether they found a way to win without playing.
