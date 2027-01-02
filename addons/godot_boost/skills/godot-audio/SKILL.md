---
name: godot-audio
description: Add, organize, mix and check the sound of a Godot game, for any kind of 2D or 3D game. Use when adding sound effects, music, ambience or voices, setting up audio buses, volume options, reverb or ducking, fading or changing music, placing sounds in the world, avoiding repetitive or piled-up sounds, or when something is too loud, too quiet, cut off, delayed or not heard.
---

# Audio

You cannot hear the result, so measure what can be measured and leave the rest to the user's ears. Levels, silence at the start, wrong buses and cut sounds can be found without a speaker, also in a headless run.

## 1. Learn what the sound has to do

1. Call `get_rules` with the paths, and read what the design documents say about sound. Look for the sounds that carry information, such as a warning, a success or a threat out of view. They come first in the mix.
2. Run the script in step 2 to see what exists.
3. Search the scripts for `.play()`, `AudioServer` and `AudioStreamPlayer`, to find who starts sounds and where volumes are set. Follow that pattern.
4. Check whether noise is also a rule of the game, such as enemies that hear the player. If it is, keep its range in its own value, and do not read it from the volume of the sound.
5. Do not take sounds from the internet by yourself. Ask the user for the files, and note the origin and license of each one where the project keeps them. To create new ones, follow the `godot-sound-effects` skill.

## 2. Measure the files

Run this with `run_gdscript`. It decodes every sound, and lists the players in the scenes:

```gdscript
extends Node

const FOLDERS: Array[String] = ["res://"]
## Longer files are measured only up to here.
const MAX_SECONDS: float = 60.0
const WINDOW_SECONDS: float = 0.4

var _files: Array[String] = []
var _loudness: Dictionary[String, float] = {}
var _uses: Dictionary[String, int] = {}


func run() -> void:
	for folder in FOLDERS:
		_find(folder)
	var players: Array[String] = []
	for path in _files:
		if path.get_extension() in ["tscn", "scn"]:
			_read_scene(path, players)
	print("file | seconds | loudness dB | peak dB | silence at the start ms | notes")
	for path in _files:
		if path.get_extension() in ["wav", "ogg", "mp3"]:
			_measure(path)
	print("\nplayer | bus | loudness with its volume dB")
	for line in players:
		var file: String = line.get_slice("|", 2)
		var level: String = "%.1f" % (_loudness[file] + line.get_slice("|", 3).to_float()) if file in _loudness else "set in code"
		print("%s | %s | %s" % [line.get_slice("|", 0), line.get_slice("|", 1), level])


func _find(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		_files.append(folder.path_join(file))
	for child in DirAccess.get_directories_at(folder):
		if not child.begins_with(".") and folder.path_join(child) != "res://addons":
			_find(folder.path_join(child))


func _read_scene(path: String, players: Array[String]) -> void:
	var state: SceneState = (load(path) as PackedScene).get_state()
	for i in state.get_node_count():
		var values: Dictionary[StringName, Variant] = {}
		for j in state.get_node_property_count(i):
			var value: Variant = state.get_node_property_value(i, j)
			values[state.get_node_property_name(i, j)] = value
			if value is AudioStream:
				_uses[value.resource_path] = _uses.get(value.resource_path, 0) + 1
		if not state.get_node_type(i).begins_with("AudioStreamPlayer"):
			continue
		var bus: String = values.get(&"bus", &"Master")
		if AudioServer.get_bus_index(bus) == -1:
			bus += " DOES NOT EXIST, plays on Master"
		var stream: AudioStream = values.get(&"stream")
		players.append("%s %s|%s|%s|%s" % [path, state.get_node_path(i), bus,
				stream.resource_path if stream else "", values.get(&"volume_db", 0.0)])


func _measure(path: String) -> void:
	var stream: AudioStream = load(path)
	if stream == null:
		print("%s | CANNOT BE LOADED" % path)
		return
	var rate: float = AudioServer.get_mix_rate()
	var limit: int = int(minf(stream.get_length(), MAX_SECONDS) * rate)
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start()
	var frames: PackedVector2Array = []
	while playback.is_playing() and frames.size() < limit:
		frames.append_array(playback.mix_audio(1.0, 4096))
	frames.resize(mini(frames.size(), limit))
	var peak: float = 0.0
	var loudest: float = 0.0
	var sum: float = 0.0
	var at_limit: int = 0
	var window: int = maxi(mini(int(WINDOW_SECONDS * rate), frames.size()), 1)
	for i in frames.size():
		var level: float = maxf(absf(frames[i].x), absf(frames[i].y))
		peak = maxf(peak, level)
		at_limit += int(level > 0.999)
		sum += frames[i].length_squared() / 2.0
		if i >= window:
			sum -= frames[i - window].length_squared() / 2.0
		loudest = maxf(loudest, sum)
	var start: int = 0
	while start < frames.size() and maxf(absf(frames[start].x), absf(frames[start].y)) <= peak * 0.01:
		start += 1
	_loudness[path] = linear_to_db(sqrt(loudest / window))
	var notes: PackedStringArray = []
	if at_limit > 10:
		notes.append("probably distorted, %d samples at the limit" % at_limit)
	if stream.get("loop") or stream.get("loop_mode"):
		notes.append("loops")
		if frames and frames[0].distance_to(frames[-1]) > 0.1:
			notes.append("may click where it loops")
	if not path in _uses:
		notes.append("not in a scene")
	print("%s | %.2f | %.1f | %.1f | %d | %s" % [path, stream.get_length(), _loudness[path], linear_to_db(peak),
			roundi(start * 1000.0 / rate), ", ".join(notes)])
```

- Loudness is the average of the loudest 0.4 seconds. It does not know that the ear hears some pitches better than others, so use it to find what is far off, not to decide a difference of 1 or 2 dB.
- Compare sounds of the same kind. One that is 6 dB above the others will stand out, which is right only if it is more important.
- Silence at the start is felt as delay. Over about 20 ms, ask for a trimmed file when the sound answers an action.
- "Not in a scene" can still be loaded by a script or a resource. Search for the name before calling it unused.
- The last table counts the volume of the player, but not the distance, the bus or what a script changes.

## 3. Buses

Route each kind of sound to a bus of its own, so that the player can adjust them and one can make room for another. Without a layout, everything plays on Master. This is a complete `default_bus_layout.tres`, in the root of the project. Keep only the buses that the game needs:

```
[gd_resource type="AudioBusLayout" format=3]

[sub_resource type="AudioEffectHardLimiter" id="Limiter"]
ceiling_db = -1.0

[sub_resource type="AudioEffectCompressor" id="Ducking"]
threshold = -30.0
ratio = 6.0
release_ms = 400.0
sidechain = &"Voice"

[sub_resource type="AudioEffectReverb" id="Reverb"]
room_size = 0.7
damping = 0.6
dry = 0.0
wet = 0.5

[resource]
bus/0/name = &"Master"
bus/0/solo = false
bus/0/mute = false
bus/0/bypass_fx = false
bus/0/volume_db = 0.0
bus/0/send = &""
bus/0/effect/0/effect = SubResource("Limiter")
bus/0/effect/0/enabled = true
bus/1/name = &"Music"
bus/1/solo = false
bus/1/mute = false
bus/1/bypass_fx = false
bus/1/volume_db = 0.0
bus/1/send = &"Master"
bus/1/effect/0/effect = SubResource("Ducking")
bus/1/effect/0/enabled = true
bus/2/name = &"Effects"
bus/2/solo = false
bus/2/mute = false
bus/2/bypass_fx = false
bus/2/volume_db = 0.0
bus/2/send = &"Master"
bus/3/name = &"Reverb"
bus/3/solo = false
bus/3/mute = false
bus/3/bypass_fx = false
bus/3/volume_db = 0.0
bus/3/send = &"Effects"
bus/3/effect/0/effect = SubResource("Reverb")
bus/3/effect/0/enabled = true
bus/4/name = &"Voice"
bus/4/solo = false
bus/4/mute = false
bus/4/bypass_fx = false
bus/4/volume_db = 0.0
bus/4/send = &"Master"
bus/5/name = &"UI"
bus/5/solo = false
bus/5/mute = false
bus/5/bypass_fx = false
bus/5/volume_db = 0.0
bus/5/send = &"Master"
```

- A bus can only send to one that comes before it in the list.
- The limiter is a safety net. If it works all the time, lower the sounds instead.
- The compressor lowers the music while something plays on the bus in `sidechain`. That bus can be the one for warnings, if the game has no voices.
- A name that does not exist plays on Master without any error. After renaming a bus, run the script of step 2, and search the scripts for the old name.
- Set `bus` on every existing player, including those created in code.

**Volume options.** Give at least music and effects a slider of their own, save the values with the other settings, and apply them when the game starts:

```gdscript
class_name BusVolume


## From 0 to 100, as in a slider.
static func apply(bus: StringName, percent: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index == -1:
		push_error("There is no audio bus named %s" % bus)
		return
	AudioServer.set_bus_volume_linear(index, percent / 100.0)
	AudioServer.set_bus_mute(index, is_zero_approx(percent))
```

The slider replaces the volume of the bus. Leave these buses at 0 dB in the layout, and balance the sounds in their players.

## 4. Choose the player

| Sound | Node |
|---|---|
| Music, a narrator | `AudioStreamPlayer` |
| Buttons and other controls | The theme since Godot 4.8, and `AudioStreamPlayer` before |
| Something at a place in the world | `AudioStreamPlayer2D` or `AudioStreamPlayer3D` |
| Ambience of a whole area | `AudioStreamPlayer`, with a few positional sounds on top, such as a drip or a bird |

- Import short effects as WAV, and music and long ambience as Ogg Vorbis or MP3. Looping is an import option: ask the user to set it in the Import dock. Repeating a sound with `finished` leaves a gap.
- Positional sounds should be mono files.
- Sounds stop with their node when the tree is paused. Set `process_mode` to always on what must go on, such as music and the sounds of the pause menu.
- Freeing a node cuts its sounds. When something disappears, let the sound outlive it:

```gdscript
class_name LastSound


## Plays a sound of a node that is about to be freed. Call it before queue_free().
static func play(player: Node, new_parent: Node) -> void:
	player.reparent(new_parent)
	player.connect(&"finished", player.queue_free)
	player.call(&"play")
```

**Sounds of the interface.** Since Godot 4.8, controls play sounds from their theme, such as `pressed_sound`, `hover_sound` and `focus_sound` of a `Button`. Set them once in the theme of the project, or with `add_theme_sound_override()` for a single control, instead of adding a player to each one. They also play while the tree is paused.

They go to Master, so the volume option of the interface does not reach them until `project.godot` names its bus:

```ini
[audio]

buses/gui_theme_bus="UI"
```

The script of step 2 does not list these sounds as players. If the project already has players for its buttons, do not add the theme sounds on top of them.

**Repetition.** A sound heard many times needs variation. Use an `AudioStreamRandomizer` with three or more recordings, plus a small `random_pitch_semitones` and `random_volume_offset_db`. With a single recording, use only the pitch, and keep it subtle.

**Many at once.** Calling `play()` again cuts the previous sound, unless `max_polyphony` is above 1. That limit is per node, so twenty enemies can still play twenty sounds. When equal sounds start in the same instant they only add up in volume: skip one that started less than about 50 ms ago, or let a single node play them for the group.

## 5. Place sounds in the world

- The listener is the camera in 3D, and the center of the screen in 2D. If the camera is far from the character, the distances are measured from the wrong place: put an `AudioListener3D` or `AudioListener2D` on the character, or between both, and make it current.
- Work out the distances from the game: at what distance must the player notice this, and from where should it be gone?
- In 3D, `AudioStreamPlayer3D.unit_size` is the distance at which the sound has its own volume. With the default attenuation, it loses 6 dB each time the distance doubles, and gains the same when closer, up to `max_db`.
- Set `max_distance` too. Without it, a 3D sound never ends completely and keeps using a voice.
- Far sounds are also muffled, by `attenuation_filter_cutoff_hz`. Raise it for a warning that must stay clear.
- Walls do not block sound. If that matters, lower the volume or the cutoff when a ray between the source and the listener hits a wall.

**Reverb.** Put an `Area3D` around the room, with `reverb_bus_enabled`, `reverb_bus_name` set to the reverb bus, and `reverb_bus_amount`. The `area_mask` of the players has to include the layer of the area, and since Godot 4.7 it starts at 0. `Area2D` can only change the bus, with `audio_bus_override`.

## 6. Music

To compose a piece or make a file loop, follow the `godot-music` skill.

Changing scenes frees the players in them. To keep the music going and fade between pieces, use one autoload, here named `Music`:

```gdscript
extends Node
## Plays one piece of music at a time, and fades from one to the next.

const BUS: StringName = &"Music"

var _player: AudioStreamPlayer
var _fade: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Null fades to silence. Nothing changes if the piece is already playing.
func play(stream: AudioStream, seconds: float = 1.0) -> void:
	if _player and _player.playing and _player.stream == stream:
		return
	if _player:
		# It may still be fading in.
		_fade.kill()
		var fade_out: Tween = _player.create_tween()
		fade_out.tween_property(_player, ^"volume_linear", 0.0, seconds)
		fade_out.tween_callback(_player.queue_free)
		_player = null
	if stream == null:
		return
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.bus = BUS
	_player.volume_linear = 0.0
	add_child(_player)
	_player.play()
	_fade = _player.create_tween()
	_fade.tween_property(_player, ^"volume_linear", 1.0, seconds)
```

- For layers that come and go with the action, use `AudioStreamSynchronized` and change the volume of each one. The files need the same length and tempo.
- For sections that change on the beat, use `AudioStreamInteractive`. Its table of transitions is easier for the user to fill in the editor.
- To follow the beat, do not count time in `_process()`. Use `get_playback_position() + AudioServer.get_time_since_last_mix()`, minus `AudioServer.get_output_latency()`, which is slow, so read it once.
- Silence is a choice too. Music that never stops loses its effect, so ask where it should be absent.

## 7. Sound is never the only sign

Many people play without sound or cannot hear it. Show everything the player needs to know on screen too, such as a flash, an icon at the edge of the screen or a caption. The reverse also helps: a sound for what is outside the view.

## 8. Check

1. Run `import_project` after adding files, then the script of step 2 again. Compare it with the first result.
2. Measure a scene while it runs. This plays it for a few seconds with `run_gdscript`, and shows the highest level of each bus:

```gdscript
var scene: Node = (load("res://levels/level.tscn") as PackedScene).instantiate()
add_child(scene)
var peaks: Dictionary[String, float] = {}
var end: int = Time.get_ticks_msec() + 5000
while Time.get_ticks_msec() < end:
	await get_tree().process_frame
	for bus in AudioServer.bus_count:
		var level: float = maxf(AudioServer.get_bus_peak_volume_left_db(bus, 0), AudioServer.get_bus_peak_volume_right_db(bus, 0))
		peaks[AudioServer.get_bus_name(bus)] = maxf(peaks.get(AudioServer.get_bus_name(bus), -200.0), level)
for bus in peaks:
	print("%s: %s" % [bus, "silent" if peaks[bus] < -80.0 else "%.1f dB" % peaks[bus]])
```

   - Start the sounds that you want to compare, as the game would. Use a scene that does not write the player's save.
   - Master close to 0 dB, or at the ceiling of the limiter, is too loud. Measure the busiest moment, not a calm one.
   - A bus that is silent when it should not be has no sound routed to it, or its sounds are too far from the listener.
3. For the web, sounds play as samples by default, which ignore the effects of the buses, such as reverb and ducking. Set `playback_type` to stream where they matter, and test it in a browser. Browsers allow no sound before the first click or key.
4. Tell the user what to listen to, and how to get there: the most important sound during the busiest moment, the same action ten times in a row, the edge of an area, and a change of music. Ask for headphones and for the speakers of a laptop. What sounds good is their decision.
