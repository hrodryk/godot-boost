<img src="media/icon.png" width="96" alt="">

# Godot Boost

Gives AI coding agents the context they need to write correct Godot code. Inspired by [Laravel Boost](https://github.com/laravel/boost).

It is a regular Godot addon written in GDScript. You need nothing besides Godot.

- **Guidelines** for your project's Godot version, so agents stop writing Godot 3 code.
- **Skills** that agents load only when they need them.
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
| Cursor | `AGENTS.md` | `.agents/skills` | `.cursor/mcp.json` |
| Codex | `AGENTS.md` | `.agents/skills` | `.codex/config.toml` |

Your own content is kept. Boost only changes its `<godot-boost-guidelines>` block, its `godot-boost` MCP entry, and the skills it installed. It also writes `.godot-boost.json` to remember your choices.

Codex only reads `.codex/config.toml` in projects you have marked as trusted.

### Working in a team

The MCP configuration contains the paths of Godot and the project on your computer. Keep it out of version control, and have each person click **Install** once.

## Tools

| Tool | What it does |
|---|---|
| `project_info` | Version, autoloads, input actions, layers, addons, scenes, classes and their signals |
| `search_docs` | Searches the class reference of your Godot version, offline |
| `scene_tree` | Shows a scene's nodes, scripts, groups, instances and signal connections |
| `check_scripts` | Compiles scripts and reports errors with file and line |
| `run_project` | Runs the game or a scene for a few seconds and summarizes its errors |
| `read_logs` | Reads the game's logs, including runs started from the editor |
| `run_gdscript` | Runs a piece of GDScript inside the project |

`check_scripts` understands autoloads, unlike `godot --check-only`, which reports them as unknown identifiers.

`search_docs` exports the reference from Godot the first time it runs and caches it. It covers the class reference, not the tutorials in the manual.

## Skills

- `godot-scenes-and-signals`
- `godot-performance`
- `godot-gut-testing`, installed only if the project has the [GUT](https://github.com/bitwes/Gut) addon

## Exported games

The addon removes itself from exported games while the plugin is enabled.

## Security

`run_gdscript`, `run_project` and `check_scripts` run code from your project, or written by the agent, with your user's permissions. Autoloads start too, so code that writes to `user://` on startup will do so. Keep your agent's approval prompts on for these tools if that is a concern.

## Limits

- GDScript only. `check_scripts` does not check C#.
- Headless runs render nothing, so they do not catch visual or shader problems.
- Tested on macOS only so far.

## Development

Open this folder as a Godot project, or run the tests from a terminal:

```sh
godot --headless --path . -s res://tests/run.gd
```

To install without the editor, for example in a script:

```sh
godot --headless --path <project> -s res://addons/godot_boost/server/install.gd -- claude cursor codex
```

Guidelines are in `addons/godot_boost/guidelines`: `core.md`, `gdscript.md`, and one file per Godot version, named `4.x.md`. A project gets every version file up to its own.

## License

MIT. Not affiliated with the Godot Foundation or Laravel.
