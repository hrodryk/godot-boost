<img src="media/icon.png" width="96" alt="">

# Godot Boost

Gives AI coding agents the context they need to write correct Godot code. Inspired by [Laravel Boost](https://github.com/laravel/boost).

It is a regular Godot addon written in GDScript. You need nothing besides Godot.

- **Guidelines** for your project's Godot version, so agents stop writing Godot 3 code.
- **Skills** that agents load only when they need them.
- **Project rules**: your project's own conventions, which agents record when you correct them and follow in later sessions.
- **An MCP server**, run by Godot itself, that lets agents search the docs, check scripts, run the game and read its errors.

## Install

You need Godot 4.5 or later.

1. Install **Godot Boost** from the Asset Library tab of the editor, or copy `addons/godot_boost` into your project's `addons` folder.
2. Open **Project > Project Settings > Plugins** and enable **Godot Boost**.
3. Choose the agents you use and click **Install**.
4. Restart your agent.

![The Godot Boost install dialog](media/install.png)

The editor does not need to stay open. Your agent starts the server when it needs it.

After you upgrade Godot, move the project, or change addons, open **Project > Tools > Godot Boost...** and click **Update**.

### What it writes

| Agent | Guidelines | Skills | MCP configuration |
|---|---|---|---|
| Claude Code | `CLAUDE.md` | `.claude/skills` | `.mcp.json` |
| GitHub Copilot | `AGENTS.md` | `.github/skills` | `.mcp.json` |
| Cursor | `AGENTS.md` | `.agents/skills` | `.cursor/mcp.json` |
| Codex | `AGENTS.md` | `.agents/skills` | `.codex/config.toml` |
| Gemini CLI | `GEMINI.md` | `.agents/skills` | `.gemini/settings.json` |

Your own content is kept. Boost only changes its `<godot-boost-guidelines>` block, its `godot-boost` MCP entry, and the skills it installed. It also writes `.godot-boost.json` to remember your choices, and `.ai/rules/index.md` once there are project rules.

Codex only reads `.codex/config.toml` in projects you have marked as trusted.

### Working in a team

The MCP configuration contains the paths of Godot and the project on your computer. Keep it out of version control, and have each person click **Install** once.

With Claude Code and GitHub Copilot you can commit `.mcp.json` instead. This also helps if you use the same project on more than one computer:

1. Check **Share .mcp.json** in the dialog and click **Update**.
2. On each computer, set the `GODOT_PATH` environment variable to the Godot executable. The dialog shows the path to use. If the `godot` command already works in your terminal, you can skip this step.
3. Start your agent from the project folder, not from a folder inside it.

### Other MCP servers

When these servers are in your project's MCP configuration, the guidelines also tell agents how to use them together with Godot:

- [godot-mcp-runtime](https://github.com/Erodenn/godot-mcp-runtime), which lets agents see and play the running game.
- [MCP for Blender](https://github.com/ahujasid/mcp-for-blender), which lets agents make 3D models. Its setup adds it to your user settings. To add it to the project for Claude Code, run `claude mcp add --scope project blender uvx mcp-for-blender`.
- [Linear](https://linear.app/docs/mcp), which lets agents read and update your team's issues. For Claude Code, run `claude mcp add --scope project --transport http linear https://mcp.linear.app/mcp`.
- [lmms-mcp](https://github.com/ZipseLu/lmms-mcp), which lets agents write music with [LMMS](https://lmms.io). It needs LMMS and uv installed. To add it to the project for Claude Code, run `claude mcp add --scope project lmms -- uvx --python 3.12 --with mcp==2.4.1 --from git+https://github.com/ZipseLu/lmms-mcp.git@7ebc3f48eae57199a31e3a80a42904889879216f lmms-mcp`.
- [SFX Brew](https://github.com/2365836149-sketch/sfxbrew), which lets agents create sound effects by synthesis. It needs Node.js installed. To add it to the project for Claude Code, run `claude mcp add --scope project sfxbrew -- npx -y sfxbrew@0.5.0 mcp`.

Click **Update** after you add or remove one. Servers in your user settings are not detected.

### Uninstall

Open the Godot Boost dialog, uncheck every agent and click **Uninstall**. Then turn the plugin off and delete `addons/godot_boost`. Unchecking only some agents and clicking **Update** removes what was written for them.

Your own content stays, including the project rules in `.ai/rules`.

## Tools

| Tool | What it does |
|---|---|
| `project_info` | Version, autoloads, input actions, layers, addons, scenes, classes and their signals |
| `search_docs` | Searches the class reference of your Godot version, offline |
| `scene_tree` | Shows a scene's nodes, scripts, groups, instances and signal connections, including what it inherits. Can add positions and sizes, and the inside of instances |
| `build_room` | Writes the floor, walls and ceiling of a 3D room into a scene, with its openings, and changes them later |
| `check_level` | Measures a 3D level: what a body can reach by walking and jumping, tight places, places without a way back, blocks that flicker, and a map in text |
| `check_scripts` | Compiles scripts and reports errors with file and line |
| `check_scenes` | Loads scenes and reports missing files, repeated IDs, properties that do not exist, exported nodes that lead nowhere and broken signal connections |
| `import_project` | Imports new and changed files, and lists what was imported and what failed |
| `export_project` | Exports the game with one of its presets, lists what went in and what was left out, and starts the result. Checks without export templates by default |
| `project_health` | Finds files that nothing uses, the largest textures and models, and the scenes that load the most with them. Only reads |
| `run_project` | Runs the game or a scene for a few seconds and summarizes its errors |
| `take_pictures` | Takes pictures of a scene, from the game's camera or from chosen views, in several states or frame by frame, and compares them with earlier ones |
| `measure_performance` | Measures what a scene costs, from the game's camera or from chosen views, in several states: graphics card, draw calls, triangles, video memory, scripts and physics. Compares it with earlier measures |
| `run_tests` | Runs the project's [GUT](https://github.com/bitwes/Gut) tests and reports what failed. Can run only those that a change can affect, divide them among several processes, repeat them to find unstable tests, and show what they print. Offered only if the project has GUT |
| `read_logs` | Reads the game's logs, including runs started from the editor |
| `run_gdscript` | Runs a piece of GDScript inside the project |
| `get_rules` | Returns the project rules for the files an agent is about to edit |
| `record_rule` | Records a convention of this project in `.ai/rules` |

`check_scripts` understands autoloads, unlike `godot --check-only`, which reports them as unknown identifiers.

`check_scenes` also finds mistakes that Godot ignores in silence, such as a connection to a method that was renamed. It creates the scenes without running `_ready()`, so it does not replace `run_project`.

`take_pictures` opens a window for a moment, because Godot draws nothing without one. The game runs in it with an empty `user://` folder, so your saves and settings are not used or changed. The pictures stay in `.godot/godot_boost/pictures`.

`measure_performance` opens a window in the same way. Its times are of a debug run on your computer, so use them to compare two versions, and not as the speed that players get.

`run_tests` remembers with which files each test script passed, in `.godot/godot_boost`. With `changed`, it leaves out the scripts that cannot give another result, or runs only the closest ones to the change. It follows paths, UIDs and class names, so it does not see a file whose whole path is built by code.

`check_level` works with collision shapes, so it does not know what a door, a ladder or a moving platform does. Jumps are estimates.

`project_health` follows paths, UIDs, class names and `preload()` through the whole project, without running it. Code can also open files by names that it builds, so check a file before deleting it.

`search_docs` exports the reference from Godot the first time it runs and caches it. It covers the class reference, not the tutorials in the manual.

## Project rules

Agents forget a correction as soon as the session ends. Project rules keep it. When you tell an agent how things are done in your project, it records a rule:

```markdown
---
paths:
  - "scenes/enemies/**/*.gd"
---

# Enemy scripts

- Extend EnemyBase and override _on_hit() instead of connecting area_entered again.
```

Each rule is a Markdown file in `.ai/rules`, with the paths it applies to: `*` matches within a folder and `**` across folders. Before editing a file, agents read the rules for it, and the list of rules is part of their guidelines. Commit the folder so the whole team, and every agent, shares the rules.

To start from your existing code, ask your agent to infer the project's conventions. It proposes rules and records the ones you approve.

You can edit or delete rule files by hand. Click **Update** in the Godot Boost dialog afterwards to refresh the list in your guidelines. To turn project rules off, uncheck **Project rules** in the dialog.

## Skills

- `godot-scenes-and-signals`
- `godot-3d-greybox`, for building and checking 3D levels made of simple blocks
- `godot-3d-environments`, for giving a level its final look without changing how it plays: surfaces, reusable pieces and objects, with scripts that compare the collision and find textures with the wrong scale
- `godot-3d-lighting`, for light, shadows, fog and screen effects, with a script that measures what stands out in the picture
- `godot-character-animation`, for planning a movement, measuring feet, hands, items and loops, and looking at it frame by frame
- `godot-3d-models`, for bringing models and skeletal animations into the game: export, measures, scene, and actions that keep the timing of the game
- `godot-audio`, for buses, music, sounds in the world and volume options, with a script that measures the level of every sound
- `godot-saving`, for saves that survive crashes and new versions, and a world that stays as the player left it, with a script that finds missing and repeated ids
- `godot-menus-and-controls`, for menus that work with every device and window size, options, and buttons that the player can change, with scripts that find missing buttons and controls that the arrows do not reach
- `godot-enemies-and-bosses`, for opponents with states, senses, warnings, turns to attack and boss phases, with a script that checks whether every attack can be avoided
- `godot-export`, for making a build: preset, filters, feature tags and what to check
- `godot-game-balance`, for tuning the game's numbers and simulating many runs before and after a change
- `godot-game-pacing`, for checking a whole route: time and resources in each stretch, safe points, and places that trap the player, with a script that plays it many times
- `godot-music`, for composing, exporting and checking original music, with a script that makes loops without clicks and finds distortion
- `godot-sound-effects`, for creating original sound effects in layers, with a script that brings them to the same volume and finds the ones that are late, cut, repeated or too low for small speakers
- `godot-design-documents`, for keeping the design document, plans and README in agreement with each other and with the game, with a script that finds links, files, names and numbers that no longer match
- `godot-playtesting`, for tests with real people: the question, permission to record, a recorder of events, the guide for who watches, and a script that reads the results of each round
- `godot-performance`
- `godot-gut-testing`, installed only if the project has the [GUT](https://github.com/bitwes/Gut) addon
- `godot-infer-conventions`, which proposes project rules from your code

## Guidance from other addons

Other addons can ship guidelines and skills for agents. The dialog lists the addons that do. They start unchecked, because your agents will follow that text: read it in the addon's `boost` folder before you include it. After you update one of these addons, click **Update**.

If you make an addon, add a `boost` folder to it:

```
addons/your_addon/
  boost/
    guidelines.md
    skills/
      your-addon-topic/
        SKILL.md
```

Both parts are optional.

- `guidelines.md` is always in the agent's context, so keep it short: what to use, and the mistakes to avoid. It goes under a heading with your addon's name, so start your own headings at `###`.
- Use a skill for longer instructions that only some tasks need. Start its name with your addon's name. Only `SKILL.md` is copied, so refer to other files by their full path, such as `res://addons/your_addon/boost/example.gd`.

## Exported games

The addon removes itself, `.mcp.json` and `.godot-boost.json` from exported games while the plugin is enabled.

## Security

`run_gdscript`, `run_project`, `export_project`, `run_tests`, `take_pictures`, `check_level`, `check_scripts` and `check_scenes` run code from your project, or written by the agent, with your user's permissions. Autoloads start too, so code that writes to `user://` on startup will do so. Keep your agent's approval prompts on for these tools if that is a concern.

## Limits

- GDScript only. `check_scripts` does not check C#.
- Headless runs render nothing, so they do not catch visual or shader problems. To let agents see and play the game, add [godot-mcp-runtime](https://github.com/Erodenn/godot-mcp-runtime), which needs Node.js. Click **Update** afterwards, and the guidelines will tell agents when to use each server.
- Tested on macOS and Windows. Linux should work, but has not been tested.

## Development

Open this folder as a Godot project, or run the tests from a terminal:

```sh
godot --headless --path . -s res://tests/run.gd
```

To install without the editor, for example in a script:

```sh
godot --headless --path <project> -s res://addons/godot_boost/server/install.gd -- claude copilot cursor codex gemini
```

Agents that were installed before and are not in the list are removed. Use `--uninstall` instead of a list to remove everything. Add `--no-rules` to turn project rules off, `--shared` for a `.mcp.json` that can be committed, or `--addon=<folder>` to include the guidance that another addon ships.

Guidelines are in `addons/godot_boost/guidelines`: `core.md`, `gdscript.md`, and one file per Godot version, named `4.x.md`. A project gets every version file up to its own.

## License

MIT. Not affiliated with the Godot Foundation or Laravel.
