# Changelog

## Unreleased

- Project rules: agents record the project's conventions in `.ai/rules` with the new `record_rule` tool, and read them with `get_rules` before editing files. The rules are listed in the guidelines, and can be turned off in the dialog.
- New skill, `godot-infer-conventions`, which proposes rules from the existing code.

## 0.1.1 - 2026-12-19

- Name the copyright holder in the license.

## 0.1.0 - 2026-12-19

First release.

- Install dialog for Claude Code, Cursor and Codex, under Project > Tools > Godot Boost...
- Guidelines for the project's Godot version, from 4.3 on.
- Skills: scenes and signals, performance, and GUT testing when the GUT addon is installed.
- MCP server run by Godot itself, with seven tools: `project_info`, `search_docs`, `scene_tree`, `check_scripts`, `run_project`, `read_logs` and `run_gdscript`.
- Requires Godot 4.5 or later. Tested on macOS and Windows.
