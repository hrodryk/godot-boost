# Releasing

## 1. Prepare

1. Update `version` in `addons/godot_boost/plugin.cfg` and add an entry to `CHANGELOG.md`.
2. Run the tests on the oldest supported Godot and on the latest:

   ```sh
   godot --headless --path . -s res://tests/run.gd
   ```

3. Commit, tag and push:

   ```sh
   git tag v0.1.1
   git push origin main v0.1.1
   ```

4. Build the zip. It contains only `addons/godot_boost`, because `.gitattributes` leaves everything else out:

   ```sh
   git archive --format=zip -o godot-boost-0.1.1.zip v0.1.1
   ```

5. On GitHub, create a release from the tag, paste the changelog entry, and attach the zip.

## 2. Asset Store (Godot 4.7 and later)

Go to https://store.godotengine.org, sign in, and choose **Upload Asset**. For a new version of an existing asset, open its **Versions** tab.

| Field | Value |
|---|---|
| Asset name | Godot Boost |
| URL slug | godot-boost |
| Asset type | Addon |
| License | MIT |
| Source code | https://github.com/hrodryk/godot-boost |
| Tags | ai, mcp, tools, editor, gdscript |
| Thumbnail | `media/icon.png` |
| Screenshots | `media/install.png`, `media/installed.png` |
| Version name | 0.1.1 |
| Minimum Godot version | 4.5 |
| Changelog | The `CHANGELOG.md` entry |
| File | The zip from step 1.4 |

**Summary**

Version-aware guidelines, skills and MCP tools that help AI coding agents write correct Godot code.

**Description**

Godot Boost gives AI coding agents, such as Claude Code, GitHub Copilot, Cursor, Codex and Gemini CLI, the context they need to write correct code for your project. Inspired by Laravel Boost.

It needs nothing besides Godot. Enable the plugin, choose your agents and click Install. It then sets up three things:

- Guidelines for your project's Godot version, so agents stop writing Godot 3 code.
- Skills that agents load only when they need them: scenes and signals, performance, and GUT testing.
- An MCP server, run by Godot itself, that lets agents search the class reference of your exact Godot version, read scenes, check scripts, run the game and read its errors.

Your own content in CLAUDE.md, AGENTS.md and your agents' settings is kept. The addon removes itself from exported games.

Requires Godot 4.5 or later.

**AI usage disclosure**

Review this before submitting: it must describe how the asset was actually made.

The code, documentation and icon of this addon were written with the help of AI coding assistants (Claude), and reviewed and tested by the author.

## 3. Asset Library (Godot 4.5 and 4.6)

Editors before 4.7 only list assets from the older Asset Library. Go to https://godotengine.org/asset-library, sign in, and choose **Submit Assets**. For a new version, edit the existing asset instead.

| Field | Value |
|---|---|
| Asset name | Godot Boost |
| Category | Tools (under Addons) |
| Godot version | 4.5 |
| Version | 0.1.1 |
| Repository host | GitHub |
| Repository URL | https://github.com/hrodryk/godot-boost |
| Issues URL | Leave empty |
| Download commit | The full hash of the tagged commit: `git rev-parse v0.1.1` |
| Icon URL | https://raw.githubusercontent.com/hrodryk/godot-boost/v0.1.1/media/icon.png |
| License | MIT |
| Preview | Image: https://raw.githubusercontent.com/hrodryk/godot-boost/v0.1.1/media/install.png |

**Description** (plain text)

The description from the Asset Store, without the bullet characters.
