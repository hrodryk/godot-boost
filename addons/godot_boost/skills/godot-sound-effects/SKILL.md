---
name: godot-sound-effects
description: Create, measure and choose original sound effects for a Godot game with SFX Brew or another synthesizer, for any kind of game and style. Use when making or changing the sound of an action, hit, movement, machine, creature, warning, reward or button, when a sound is weak, artificial, late or does not fit its animation, when one sound needs variations, or before showing new sounds to the user.
---

# Sound effects

You build the sound without hearing it. Plan what it has to say, measure it, and give the user a few different versions to choose from. Expect several rounds.

For buses, volumes and players in the game, follow the `godot-audio` skill. For music, follow `godot-music`.

## 1. Learn what the sound has to do

1. Call `get_rules` with the paths, and read what the design documents say about sound, mood and the origin of the sounds.
2. For each sound, write these down, and ask the user about the ones that only they can answer:

| Question | Why it matters |
|---|---|
| What is it made of, how big and how heavy? | Size sets the pitch, and material sets how long it rings |
| What does it tell the player? | Two sounds with different meanings must not be confused |
| At which moment does it have to be loudest? | It has to match the animation or the rule, such as the instant of contact |
| How often is it heard? | A frequent sound is short, discreet and needs variations |
| What else sounds at the same time? | Each one needs its own range of pitch |
| Is there a sound in the game already, or a reference? | It is the measure for length, moment and volume |

3. Ask whether the sounds have to be made from nothing, or whether recordings by other people are accepted. Until the user says so, use only synthesis.
4. Check whether you have a tool that creates sounds, such as an MCP server for SFX Brew. Without one, tell the user before you start, and let them choose:
   - Add the MCP server of SFX Brew to the project. It is free and needs Node.js. The README of Godot Boost has the command.
   - Give you the files, made in any program. Hand over the answers of step 2 as a description of each sound.

   Sections 3 to 5 need only Godot, so they work with files from any origin.

## 2. Build it in layers

One layer alone sounds like a test tone. Give each sound two to four, with separate jobs:

| Layer | Job | How |
|---|---|---|
| Start | Says that something happened | Noise of 5 to 50 ms with an immediate attack |
| Body | Size and weight | A low tone that falls quickly, or filtered noise |
| Material | What it is made of | `bell` with its own `partials` |
| Tail | The space around it | Little reverb. The game can add its own |

- **Movement through the air:** noise through a `bandpass` filter that rises to `cutoffPeak` and falls again. `attack` is the moment of passing. Big and slow things have a lower peak and more time.
- **Impact:** start and body together, without `attack`. The heavier it is, the lower the body and the longer its fall.
- **Metal and glass:** `partials` that are not whole multiples, such as 1, 1.47, 2.09 and 2.76. Metal rings long, and a second `bell` a few Hz away makes it alive. Wood, stone and bone are the same with a very short `decay`.
- **Machine, engine, fire:** repeated short layers with `rep`, `jitter` and `pitchJitter`, over a low continuous one.
- **Interface, reward, error:** short clear tones. Going up sounds like success, and going down like failure. Use notes that fit the music.
- **Mood:** for something darker, lower the filters, shorten the ringing and remove the highest range. For an old, low-resolution look, a lower `cutoff` or a little `crush` fits.

With SFX Brew, `render_patch` takes a patch such as this one, a piece of metal that is hit:

```json
{
  "layers": [
    {"type": "tone", "freq": 190, "freqEnd": 60, "slideTime": 0.05, "attack": 0.001, "decay": 0.15, "vol": 0.3},
    {"type": "noise", "color": "pink", "filter": "bandpass", "cutoff": 1900, "cutoffEnd": 700, "q": 0.5, "attack": 0.001, "decay": 0.1, "vol": 0.9},
    {"type": "bell", "freq": 640, "freqEnd": 640, "partials": [[1, 1, 1], [1.47, 0.7, 0.8], [2.09, 0.55, 0.6], [2.76, 0.4, 0.45]], "attack": 0.001, "decay": 0.3, "vol": 0.35}
  ],
  "drive": 0.1, "gain": 0.8
}
```

- Write `freqEnd` and `cutoffEnd` always. Without them, the sound slides to 440 Hz, and the filter to 4000 Hz.
- Presets are a source of ideas: `generate_sfx` returns their patch. If a layer has `"type": "sample"`, it plays a recording. Remove that layer, or build the sound yourself.
- Make three versions that differ in an idea, such as light, heavy and bright, and not in details.
- Write to a folder outside the project.

## 3. Finish and measure

Run this with `run_gdscript`. It removes the silence at the start, brings the sounds to the same volume so that the louder one does not win for that reason alone, writes the finished files, and measures them:

```gdscript
extends Node

## The sound that is in the game now, or one that has the right volume. It can be empty.
const REFERENCE: String = ""
## Each new sound, and the finished file to create.
const SOUNDS: Dictionary[String, String] = {
	"C:/path/raw/hit_1.wav": "C:/path/hit_1.wav",
}
## The highest peak, and the peak of every sound when there is no reference.
const PEAK_DB: float = -3.0
const FADE_SECONDS: float = 0.01
## The upper limits of the bands, in Hz. The last band is everything above.
const LIMITS: Array[float] = [200.0, 800.0, 3000.0]

var _rate: float = AudioServer.get_mix_rate()
var _seen: Dictionary[int, String] = {}


func run() -> void:
	print("file | seconds | loudest at ms | loudness dB | peak dB | dB below 200 Hz, to 800 Hz, to 3 kHz, above | notes")
	var wanted: float = 0.0
	if REFERENCE:
		var samples: PackedFloat32Array = _read(REFERENCE)
		wanted = _loudness(samples)
		_measure(REFERENCE, samples, ["reference"])
	for source in SOUNDS:
		_finish(source, SOUNDS[source], wanted)


func _finish(source: String, target: String, wanted: float) -> void:
	var samples: PackedFloat32Array = _read(source)
	var peak: float = _peak(samples)
	if peak == 0.0:
		print("%s | CANNOT BE READ, or is silent" % source)
		return
	var notes: Array[String] = []
	var at_limit: int = 0
	for sample in samples:
		at_limit += int(absf(sample) > 0.999)
	if at_limit > 10:
		notes.append("DISTORTED, %d samples at the limit" % at_limit)
	if _peak(samples.slice(-int(0.005 * _rate))) > peak * 0.05:
		notes.append("CUT at the end, make it longer")
	var start: int = 0
	while absf(samples[start]) < peak * 0.01:
		start += 1
	var end: int = samples.size()
	while absf(samples[end - 1]) < peak * 0.001:
		end -= 1
	samples = samples.slice(start, end)
	var highest: float = db_to_linear(PEAK_DB) / peak
	var gain: float = highest
	if wanted > 0.0:
		gain = wanted / maxf(_loudness(samples), 0.000001)
		if gain > highest * 1.06:
			notes.append("QUIETER than the reference by %.0f dB" % linear_to_db(gain / highest))
		gain = minf(gain, highest)
	var fade: float = minf(FADE_SECONDS * _rate, samples.size())
	var data: PackedByteArray = []
	data.resize(samples.size() * 2)
	for i in samples.size():
		samples[i] *= gain * minf((samples.size() - 1 - i) / fade, 1.0)
		data.encode_s16(i * 2, roundi(samples[i] * 32767.0))
	var same: int = hash(data)
	if same in _seen:
		notes.append("SAME as %s" % _seen[same])
	_seen[same] = target.get_file()
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = int(_rate)
	stream.data = data
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if stream.save_to_wav(target) != OK:
		notes.append("CANNOT BE WRITTEN")
	_measure(target, samples, notes)


## Mono, at the rate of the project.
func _read(path: String) -> PackedFloat32Array:
	var samples: PackedFloat32Array = []
	var stream: AudioStream
	if FileAccess.file_exists(path):
		match path.get_extension().to_lower():
			"ogg":
				stream = AudioStreamOggVorbis.load_from_file(path)
			"mp3":
				stream = AudioStreamMP3.load_from_file(path)
			"wav":
				stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		return samples
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start()
	while playback.is_playing():
		for frame in playback.mix_audio(1.0, 4096):
			samples.append((frame.x + frame.y) / 2.0)
	samples.resize(mini(samples.size(), roundi(stream.get_length() * _rate)))
	return samples


func _peak(samples: PackedFloat32Array) -> float:
	var peak: float = 0.0
	for sample in samples:
		peak = maxf(peak, absf(sample))
	return peak


## The loudest 50 ms, without the lowest pitches, which the ear and small speakers almost leave out.
func _loudness(samples: PackedFloat32Array) -> float:
	var weight: float = 1.0 - exp(-TAU * LIMITS[0] / _rate)
	var window: int = int(0.05 * _rate)
	var squares: PackedFloat32Array = []
	var low: float = 0.0
	var lower: float = 0.0
	var sum: float = 0.0
	var loudest: float = 0.0
	for i in samples.size():
		low += (samples[i] - low) * weight
		var high: float = samples[i] - low
		lower += (high - lower) * weight
		squares.append((high - lower) ** 2)
		sum += squares[i]
		if i >= window:
			sum -= squares[i - window]
		loudest = maxf(loudest, sum)
	return sqrt(loudest / window)


func _measure(path: String, samples: PackedFloat32Array, notes: Array[String]) -> void:
	var peak: float = _peak(samples)
	if peak == 0.0:
		print("%s | CANNOT BE READ, or is silent" % path)
		return
	var moment: int = 0
	while absf(samples[moment]) < peak:
		moment += 1
	var low: Array[float] = [0.0, 0.0, 0.0]
	var bands: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for sample in samples:
		var below: float = 0.0
		for band in 3:
			low[band] += (sample - low[band]) * (1.0 - exp(-TAU * LIMITS[band] / _rate))
			bands[band] += (low[band] - below) ** 2
			below = low[band]
		bands[3] += (sample - below) ** 2
	var levels: PackedStringArray = []
	for band in bands:
		levels.append(_to_db(sqrt(band / samples.size())))
	var loudness: float = _loudness(samples)
	if linear_to_db(peak / maxf(loudness, 0.000001)) > 20.0 and bands[0] > bands[1] + bands[2] + bands[3]:
		notes.append("ALMOST ONLY LOW, small speakers will not play it")
	print("%s | %.3f | %d | %s | %.1f | %s | %s" % [path, samples.size() / _rate, roundi(moment * 1000.0 / _rate),
			_to_db(loudness), linear_to_db(peak), ", ".join(levels), ", ".join(notes)])


func _to_db(level: float) -> String:
	return "%.0f" % maxf(linear_to_db(level), -99.0)
```

- `loudest at ms` has to match the animation or the rule. Compare it with the sound that is replaced, or with the time of the contact. For a movement, change `attack`. For an impact, it should be below about 15 ms.
- `ALMOST ONLY LOW` sounds strong in headphones and disappears in a laptop. Lower the body, or raise the start and the material.
- `QUIETER` means that one sharp point of the wave prevents a higher volume. Lower the layer that has it, or add a little `drive`.
- `DISTORTED` cannot be repaired afterwards. Lower `gain` or the layers.
- The bands show whether the material is heard at all. Compare the versions: when their numbers are almost the same, they will also sound alike.
- The numbers find mistakes. They do not say whether it sounds good or real.

## 4. Let the user hear it

1. Put the finished files and a copy of the current sound in one folder outside the project, and say what each version tries to be in a few words.
2. Ask about things that can be answered: which one fits, does it sound heavy enough, is something annoying after ten times.
3. Change one thing for each answer, and say what you changed. "Too artificial" usually asks for more noise and less tone, a shorter ringing, and small differences between repetitions. "Weak" asks for a stronger start or body, and not for more volume.
4. Ask for both headphones and small speakers, and for the sound inside the game, with the animation and the music.
5. Some things, such as voices, animals and complex materials, are hard to make by synthesis. If two rounds do not convince, say so, and let the user choose between another style, a recording of their own and files with a known license.

## 5. Variations, and into the game

Replace sounds of the game only after the user chose.

1. For a sound that is heard often, make three to six variations of the chosen patch. Change pitches, filters and times by 3 to 10%, and keep its character and the moment when it is loudest. Changing only `seed` is not enough: it has an effect only on layers with `jitter` or `pitchJitter`, and the script says `SAME` for the others.
2. Run the script again with all of them, with the chosen sound as `REFERENCE` and the files of the project as targets.
3. Save the patches as `.json` in version control, where the project keeps the sources of its art. Without them, the sound cannot be changed later.
4. Run `import_project`, then put the variations in an `AudioStreamRandomizer`, as the `godot-audio` skill explains.
5. Run the game or the tests, and check that the sound starts at the right moment.

## 6. Origin

Note, where the project keeps its credits, that the sounds were synthesized, with which program, and every recording they use, with origin and license. Do not use a recording whose license you cannot find.
