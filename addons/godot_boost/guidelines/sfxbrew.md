## SFX Brew

The `{{sfxbrew}}` MCP server creates sound effects by synthesis, on the user's computer. When it is available:

- Follow the `godot-sound-effects` skill to create, measure and choose a sound, and `godot-audio` to play it in the game.
- Build sounds with `render_patch`. More than half of the presets of `generate_sfx` contain recordings made by other people, and their descriptions do not say it. When a layer of the returned patch has `"type": "sample"`, the sound has one. Use those only if the user accepts recordings.
- Give full paths, in a folder outside the project. `render_patch` and `generate_sfx` replace existing files without asking.
- Save the patch of each sound that is used. The server does not keep it, and without it the sound cannot be changed later.
- `generate_music` can download a library of 51 MB the first time. Ask before you use it.
- You cannot hear the result. Measure it with the script in the skill, then let the user listen.
