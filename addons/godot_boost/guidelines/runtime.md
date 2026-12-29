## Running game

The `{{runtime}}` MCP server (godot-mcp-runtime) controls the running game. When it is available, divide the work this way, even though both servers have a `run_project` tool:

- Use `{{runtime}}` for anything visual or interactive: screenshots, simulated input, UI, animations and profiling. Check visible changes with it, because a headless run cannot show them.
- Use `godot-boost` for documentation, project rules, reading scenes with `scene_tree`, and script checks. Use its `run_project` only as a quick headless check for errors.
- `godot-boost` does not edit scenes. For changes that are too large to make by hand, use the scene tools of `{{runtime}}`, while no session is running.
- End each `{{runtime}}` session with its `stop_project` before you use the `godot-boost` tools that start Godot. During a session, the project has a temporary autoload that would start in those runs too.
