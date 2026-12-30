---
name: godot-export
description: Export a Godot game to an executable, web page or mobile app, and check the result. Use when making a build, a release, a demo or a version for testers, writing or changing export_presets.cfg, choosing which files go into the game, using feature tags, or fixing a game that works in the editor but not after exporting.
---

# Exporting a game

Most problems of an exported game come from files that did not go into it, and nobody sees them in the editor. `export_project` lists what went in and starts the result, so use it before a build goes to anyone.

## 1. Learn what to deliver

Find out from the project, or ask the user: which systems, who receives it (testers, a store, a web page), and whether it replaces an earlier version. Building replaces the file in `export_path`. If the earlier one must stay, change the path first.

## 2. Write the preset

Presets are in `export_presets.cfg`. If the editor is open, ask the user to close it or reload the project after you change this file, because it can write over it. A small preset is enough, since Godot fills in the options that are missing:

```ini
[preset.0]

name="Windows"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="*.txt"
exclude_filter="docs/*, test/*, addons/gut/*"
export_path="build/game.exe"

[preset.0.options]

binary_format/embed_pck=true
```

- Number the presets in sequence. The platforms are "Windows Desktop", "Linux", "macOS", "Web", "Android" and "iOS".
- Commit `export_presets.cfg`. Godot keeps passwords in `.godot/export_credentials.cfg`, which stays out of version control.
- Put the builds in a folder of their own, with an empty `.gdignore` file, and leave it out of version control.
- `binary_format/embed_pck` makes a single file for Windows or Linux. Without it, the `.pck` has to be delivered beside the executable.

## 3. Choose the files

- `all_resources` includes what Godot knows as a resource: scenes, scripts, imported files. Text and data files of other kinds, such as `.txt`, `.csv` read as text, or `.db`, need `include_filter`.
- `exclude_filter` wins over the rest. Leave out tests, documents and tools for development, but check that nothing in the game loads them. An addon that is an autoload has to stay.
- With `selected_scenes` or `selected_resources`, Godot follows the references between files, but not a path built in the code, such as `load("res://levels/%d.tscn" % index)`.

Code that works in the editor and fails after exporting:

| Code | Use |
|---|---|
| Listing a folder with `DirAccess` to find resources | `ResourceLoader.list_directory()`, because files are converted and renamed |
| `FileAccess.file_exists()` for a resource | `ResourceLoader.exists()` |
| Opening an imported file, such as a `.png`, with `FileAccess` | `load()` |
| Writing to `res://` | `user://`, because `res://` is read-only |
| A path with the wrong case, such as `Player.tscn` for `player.tscn` | The exact name. Exported files are case-sensitive |

## 4. Versions that behave differently

Add a tag in the preset, `custom_features="demo"`, and check it with `OS.has_feature("demo")`. A setting in `project.godot` can have its own value for the tag, such as `config/name.demo`. `OS.has_feature("editor")` and `OS.is_debug_build()` separate development from release.

If people keep an earlier version, decide whether both should share saves. `application/config/custom_user_dir_name` changes the folder, and accepts a tag too.

## 5. Check and build

1. Run the tests, `check_scripts` and `check_scenes`.
2. Run `export_project` with the preset. Its default mode only checks: it makes a temporary pack, needs no export templates, and replaces nothing.
3. Read the result:

| Result | What to do |
|---|---|
| A file that the game needs is under "Left out" | Correct the filters |
| Tests, notes or tools are among the files in it | Add them to `exclude_filter` |
| Hidden files in it | Add their names to `exclude_filter`. Settings of tools can show paths and names from your computer |
| "Cannot open file" or "Failed loading" after starting | Something loads a file that was left out |
| Something very large | See whether it is used, and its import options |
| Export templates are missing | The user installs them in Editor > Manage Export Templates. They must match the exact Godot version |

4. Run it again with `mode` set to `release`, or `debug` for a version that shows more in its log.
5. Starting shows only the first seconds, without a window. Ask the user to play the build from start to end, on a computer without Godot when possible. Pay attention to saving, changing scenes and quitting.

## 6. What each system asks for

These need accounts, certificates or programs that belong to the user. Say what is missing, and do not type passwords into files of the project.

- **Windows:** an executable that is not signed shows a warning the first time.
- **macOS:** an app that is not signed and notarized is blocked. To make it from another system, use an `export_path` that ends in `.zip`.
- **Web:** the main file has to be called `index.html`, and has to be opened from a server, not from the disk. The Compatibility renderer is the only one available. With threads on, the server has to send the cross-origin isolation headers.
- **Android:** needs the Android SDK, Java and a keystore, set in the editor.
- **iOS:** needs a Mac with Xcode.
