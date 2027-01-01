## Running game

The `{{runtime}}` MCP server (godot-mcp-runtime) controls the running game. When it is available, divide the work this way, even though both servers have a `run_project` tool:

- Use `{{runtime}}` for anything visual or interactive: screenshots, simulated input, UI, animations and profiling while playing. Check visible changes with it, because a headless run cannot show them.
- Use `godot-boost` for documentation, project rules, reading scenes with `scene_tree`, and checks of scripts and scenes. Use its `run_project` only as a quick headless check for errors.
- To only see whether a scene renders or an animation moves, `render_movie` of `{{runtime}}` returns some frames without starting a session.
- For fixed views of a scene, the same scene in several states, or a comparison before and after a change, use `take_pictures` of `godot-boost`. It needs no session. What depends on playing still needs one. `measure_performance` does the same for the cost of a scene.
- `godot-boost` does not edit scenes. For changes that are too large to make by hand, use the scene tools of `{{runtime}}`, while no session is running.
- End each `{{runtime}}` session with its `stop_project` before you use the `godot-boost` tools that start Godot. During a session, the project has a temporary autoload that would start in those runs too.
