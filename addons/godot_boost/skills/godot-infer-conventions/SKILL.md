---
name: godot-infer-conventions
description: Find this project's own conventions in its code and record them as project rules. Use when the user asks to learn, document or bootstrap the project's conventions or rules, or when .ai/rules is empty in a project with existing code.
metadata:
  requires-feature: rules
---

# Infer conventions

Find the conventions that are specific to this project and record the ones the user approves.

## 1. Survey

1. Call `get_rules` without paths to see the rules that already exist.
2. Call `project_info`, then `project_info` with section `classes`.
3. For each main folder, read three to five representative scripts and run `scene_tree` on one or two scenes.

## 2. Look for patterns

Look for choices that the code makes consistently and that an agent would not guess:

- Folder layout: where scenes, scripts, resources and tests go, and how files are named.
- Base classes or components that new code is expected to extend or reuse.
- How systems communicate: an event bus autoload, signals, groups or direct calls.
- Data: custom `Resource` types, JSON files or constants.
- Typing, comment and test style, when it differs from the Godot defaults.
- Words that the project uses with a specific meaning.

Keep only patterns seen in at least three files. Skip anything the general guidelines already say.

## 3. Propose

Show the user a numbered list. For each rule, give its glob, its title, the rule in one or two sentences, and one file that shows it. For example:

1. `scenes/enemies/**/*.gd`, **Enemy scripts**: Extend `EnemyBase` and override `_on_hit()` instead of connecting `area_entered` again. See `scenes/enemies/bat.gd`.

Ask which rules to keep and whether to change any. Record nothing before the user answers, unless they asked you to skip the approval.

## 4. Record

Call `record_rule` once for each approved rule. Rules with the same title are merged into one file, so reuse a title to add a related note.

Finish with the list of files written in `.ai/rules`, and suggest committing them.
