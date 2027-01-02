# Changelog

## Unreleased

- Project rules: agents record the project's conventions in `.ai/rules` with the new `record_rule` tool, and read them with `get_rules` before editing files. The rules are listed in the guidelines, and can be turned off in the dialog.
- New tool, `project_health`, which finds files that nothing uses, the largest textures and models, and the scenes that load the most with them, and through which files.
- New tool, `take_pictures`, which shows agents how a scene looks, in 2D or 3D: from the game's camera, from chosen views or fitted to a node, and in several states. It can also show a movement as a sequence of frames, compare the pictures with earlier ones and say where they differ.
- New tool, `measure_performance`, which measures what a scene costs, in 2D or 3D, from several views and in several states: time of the graphics card, draw calls, triangles, video memory, scripts and physics. It compares the values with earlier ones, and says which differences are too small to be sure.
- New tool, `build_room`, which writes the floor, walls and ceiling of a 3D room into a scene and cuts its openings, with the project's own block or `CSGBox3D`. Calling it again changes the room and keeps everything else.
- New tool, `check_level`, which measures a 3D level: what a body of a given size can reach by walking, dropping and jumping, tight places, places without a way back, edges with nothing below and blocks that flicker. It draws a map from above in text.
- New skill, `godot-3d-greybox`, for building 3D levels from simple blocks in any kind of game, and checking their measures and what can be reached.
- New skill, `godot-3d-environments`, for giving a level of any kind of 3D game its final look without changing how it plays: texture scale, shared materials, reusable pieces, scattered details and objects with models. It has scripts that find changes in the collision, and textures that are stretched or have another scale.
- New skill, `godot-3d-models`, for bringing 3D models and skeletal animations into any kind of game: preparing the file, measuring what was imported, building the scene, and fitting the animations to the timing of the game.
- New skill, `godot-character-animation`, for movements that look right, with any kind of body: what each one has to show, and a check before the user sees it. It has scripts that find feet that slide or sink, loops that jump, items that go through the body and hands that let go, in the file and in the running game.
- New skill, `godot-3d-lighting`, for the light and visual style of any kind of 3D game: environment, shadows, fog, a low-resolution look, and dark places that stay readable. It has a script that takes pictures and measures how much a subject stands out, before and after a change.
- New skill, `godot-audio`, for the sound of any kind of 2D or 3D game: buses, volume options, music that fades, sounds in the world and variation. It has a script that measures every sound file and finds players on a bus that does not exist.
- New skill, `godot-saving`, for saves and persistent worlds in any kind of game: safe writing with a backup, old and newer versions, objects that keep their state between levels, slots and settings. It has scripts that check the save code and find objects with a missing or repeated id.
- New skill, `godot-menus-and-controls`, for the menus of any kind of game: pages with focus for keyboard and controller, options, remapping with a check for conflicts, and texts that show the current button. It has scripts that find actions without a button, controls outside the screen and controls that the arrows do not reach.
- New skill, `godot-enemies-and-bosses`, for the opponents of any kind of 2D or 3D game: what each one asks of the player, states, senses, warnings, groups that take turns to attack, and bosses with phases. It has a script that checks whether every attack can be avoided.
- New skill, `godot-game-balance`, for tuning the numbers of any kind of game: comparing the values, simulating many runs, and measuring before and after a change.
- New skill, `godot-game-pacing`, for the rhythm of a whole route in any kind of game: planning its stretches, measuring the time and what the player has left in each one, and finding places that trap the player. It has a script that plays the route many times, in different ways.
- New skill, `godot-playtesting`, for playtests of any kind of game: choosing the question and the people, recording a session with permission, the guide for who watches, and turning the results into decisions. It has a script that reads the recordings of each round.
- New skill, `godot-music`, for original music in any kind of game: planning a piece, composing, mixing, exporting and letting the user judge it. It has a script that turns an exported piece into a loop without clicks that keeps its echo, and measures distortion, loudness and what the music covers.
- New skill, `godot-sound-effects`, for original sound effects in any kind of game: planning a sound, building it in layers, fitting it to its animation, and making variations. It has a script that brings the versions to the same volume, and finds the ones that are late, cut, repeated or too low for small speakers.
- New skill, `godot-design-documents`, for documents that agree with each other and with the game: where each fact belongs, what to update after a change, and how to look for conflicts. It has a script that finds links, files, sections, names and numbers that no longer match.
- New skill, `godot-infer-conventions`, which proposes rules from the existing code.
- The guidelines tell agents to load the skills that fit a task before starting it.
- New tool, `run_tests`, for projects with the GUT addon. It reports only the failures, with file and line, and names the test scripts that did not run, which GUT skips without failing. With `repeat`, it runs them several times and counts how often each one fails. With `parallel`, it divides them among several processes, each with its own `user://` folder. With `output`, it also shows what the tests print.
- `run_tests` can leave out what a change does not affect: with `changed` set to `all`, the scripts that passed before with the same files, and with `near`, all but the closest ones to the change. It also says which scripts take the longest, and uses their times to divide them among processes.
- New tool, `check_scenes`, which loads scenes and reports what is broken in them, including mistakes that Godot ignores in silence: repeated IDs, properties that do not exist, exported nodes whose path leads nowhere, and signal connections to a missing node or method.
- New tool, `import_project`, which imports new and changed files without the editor, and lists what was imported and what failed.
- New tool, `export_project`, which exports the game with one of its presets, lists which files went in and which were left out, and starts the result. By default it only checks, without export templates and without replacing a build.
- New skill, `godot-export`, for making a build: writing the preset, choosing the files, versions with their own behavior, and what to check.
- `scene_tree` shows the nodes that come from an inherited scene. New options: `layout` for positions, rotations and sizes, `expand` for the inside of instances, and `node` for a single branch.
- The GUT skill runs tests with `--fixed-fps 60`, so tests that wait for physics or time finish much faster.
- When the project also uses the [godot-mcp-runtime](https://github.com/Erodenn/godot-mcp-runtime), [MCP for Blender](https://github.com/ahujasid/mcp-for-blender), [Linear](https://linear.app/docs/mcp), [LMMS](https://github.com/ZipseLu/lmms-mcp) or [SFX Brew](https://github.com/2365836149-sketch/sfxbrew) server, the guidelines tell agents how to use it together with Godot Boost.
- Guidelines for Godot 4.7 and 4.8.
- The performance skill profiles with a server that controls the running game when there is one, instead of always asking the user.
- The performance skill shows how to reuse the objects of physics queries, including the faster methods of Godot 4.8.
- Fixed `.mcp.json` and `.godot-boost.json` going into exported games. The first one has paths of your computer.
- Fixed the `.tscn` example in the scenes and signals skill, which connected a signal from a node that did not exist.
- `search_docs` shows the notes and warnings in the Godot 4.8 reference as Markdown.
- Guidance from other addons: an addon can ship guidelines and skills for agents in a `boost` folder. The dialog lists the addons that do, and includes only the ones you check.
- Support for GitHub Copilot and Gemini CLI.
- New option, **Share .mcp.json**, which leaves the paths of your computer out of the file that Claude Code and GitHub Copilot read. You can then commit the file, or use the same project on Windows and macOS.
- Uninstall: unchecking an agent in the dialog now removes what Godot Boost wrote for it, and unchecking all of them removes everything except your project rules.
- `search_docs` finds more from questions in plain English. It knows everyday words such as "spawn" and "click", ranks common classes above internal ones, shows the 2D and 3D versions of an API as one result, and lists the names of further matches.

## 0.1.1 - 2026-12-19

- Name the copyright holder in the license.

## 0.1.0 - 2026-12-19

First release.

- Install dialog for Claude Code, Cursor and Codex, under Project > Tools > Godot Boost...
- Guidelines for the project's Godot version, from 4.3 on.
- Skills: scenes and signals, performance, and GUT testing when the GUT addon is installed.
- MCP server run by Godot itself, with seven tools: `project_info`, `search_docs`, `scene_tree`, `check_scripts`, `run_project`, `read_logs` and `run_gdscript`.
- Requires Godot 4.5 or later. Tested on macOS and Windows.
