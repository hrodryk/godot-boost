## LMMS

The `{{lmms}}` MCP server writes songs for LMMS, a music program. When it is available:

- Follow the `godot-music` skill to compose, export and check a piece, and `godot-audio` to play it in the game.
- The server edits project files, and nothing is written until `save_project`. Give it a full path. Otherwise the song goes to the user's own LMMS folder, outside the game.
- Start tracks at a volume of 25 to 30. At the default of 100, a few instruments together are already distorted.
- `render_project` adds some seconds after the last bar, for the echo. Use it for pieces that play once. For loops and layers, run the `lmms_executable` that `get_environment` reports, with `render <song> --loop --format wav --output <file>`.
- After the user changes a song in LMMS, call `open_project` again before you edit it. The server still has the old version, and saving it would erase their changes. Before `new_project`, save the open song.
- You cannot hear the result. Measure it with the script in the skill, then use `open_in_lmms` or the exported file to let the user listen.
