---
name: godot-design-documents
description: Keep the documents of a Godot game, such as the design document, level plans, README and story notes, in agreement with each other and with the game, for any kind of game. Use when writing or changing a design document (GDD), when a feature, rule, name or number that documents mention is added, changed or removed, when looking for conflicts or outdated parts, when a document and the game disagree, or before planning work from a document.
---

# Design documents

A document helps only while it can be trusted. Most conflicts start in the same way: a fact is written in two places, and a change reaches one of them. Write each fact once, look for the others when it changes, and let the user decide what the game should be.

## 1. Know what each document is for

Call `get_rules` with the paths of the documents, list the files with `.md` or the format that the project uses, and read the start of each one. Then find out where each kind of fact lives:

| Fact | Its usual home | Elsewhere |
|---|---|---|
| What the game should be, and why | The design document | A link to the section |
| Exact numbers, such as speed or damage | The settings in the project: a `Resource`, an exported variable or a constant | The reason for the number, and its limits. The number itself only where a person needs it to decide |
| The plan of one level, character or system | Its own document | One line in the design document |
| How to run, build and find things | The README | |
| What is done, and what comes next | The task tracker, if there is one | |
| How code and files must be written | The project's rules | |

If the project has another division, follow it. If two documents claim the same fact, propose which one keeps it.

- When two sources disagree and no rule says which one wins, do not guess. A newer date or a longer text proves nothing.
- Many documents mark what is decided and what is only proposed. Keep the marks. Never turn a proposal into a decision because the game already does it: ask.

## 2. Before you build something

1. Read the parts of the documents about it, and the parts that they refer to.
2. Say where your plan departs from them, before you write code. A test, a limit of the engine or a better idea can be a good reason, and the user decides.
3. If the documents do not answer something that changes the result, ask, and write the answer down where it belongs.

## 3. After a change

Do this in the same task as the change, before saying that it is done.

1. Write the list of what changed in words that a document would use: the names, old and new, the numbers, what was added to or removed from a set, and what the player can or cannot do now.
2. Search all the documents for each one, also by the other names it has, such as the one in the game's texts, in the code and in the language of the document. Search for the **old** name and number too.
3. Read the whole section around each result. A rule can be wrong without naming what changed, such as "no enemy flies" after adding one that does.
4. Check the sets: tables and lists of enemies, items, levels, controls and files, and totals such as "the four endings".
5. Correct what is a fact about the game as it is. Ask about what is a decision, showing both texts.
6. Say which documents you changed, and which parts you left for the user to decide.

Change only the sentences that are wrong. Keep the language, tone and format of the document, and do not rewrite a section to fix a number.

## 4. Check what a script can check

Run this with `run_gdscript`, after changing the values at the top. It finds links, files, sections and names that no longer exist, and numbers that differ from the game:

```gdscript
# Empty checks every .md file outside addons, except the instructions for agents.
var documents: Array[String] = []
# How the documents refer to a numbered section, in their language.
var section_words := "section|chapter"
# Numbers that must match the game: document, the text around the number, and where the game has it.
var numbers: Array[Array] = [
	["res://docs/design.md", "jumps ([\\d.,]+) m high", func() -> float: return load("res://player/player_settings.tres").jump_height],
]

var files: Dictionary[String, bool] = {}
var folders := PackedStringArray(["res://"])
while not folders.is_empty():
	var folder := folders[-1]
	folders.remove_at(folders.size() - 1)
	files[folder.trim_suffix("/")] = true
	for name in DirAccess.get_files_at(folder):
		files[folder.path_join(name)] = true
	for name in DirAccess.get_directories_at(folder):
		if not name.begins_with("."):
			folders.append(folder.path_join(name))
var find_all := RegEx.create_from_string("[\\p{L}_][\\p{L}\\p{N}_]*")
# Every word of the project, to know whether a name in a document still exists.
var words: Dictionary[String, bool] = {}
for path in files:
	if path.get_extension() in ["gd", "cs", "tscn", "tres", "gdshader", "godot", "cfg", "json", "csv"] and not path.begins_with("res://addons/"):
		for found in find_all.search_all(FileAccess.get_file_as_string(path)):
			words[found.get_string()] = true
	for part in path.trim_prefix("res://").split("/"):
		words[part.get_basename()] = true
if documents.is_empty():
	documents.assign(files.keys().filter(func(path: String) -> bool: return (
			path.get_extension() == "md" and not path.begins_with("res://addons/") and not path.get_file() in ["CLAUDE.md", "AGENTS.md", "GEMINI.md", "CHANGELOG.md"])))

var anchors := func(text: String) -> Array:
	var all := []
	for heading in RegEx.create_from_string("(?m)^#+\\s+(.+?)\\s*$").search_all(text):
		var plain := RegEx.create_from_string("[^\\p{L}\\p{N}\\s_-]").sub(heading.get_string(1).to_lower(), "", true)
		all.append(plain.replace(" ", "-"))
	return all
var without_code := func(text: String) -> String:
	# The lines stay, so that their numbers are right.
	for block in RegEx.create_from_string("(?ms)^\\s*```.*?^\\s*```").search_all(text):
		text = text.replace(block.get_string(), "\n".repeat(block.get_string().count("\n")))
	return text
var sections: Dictionary[String, bool] = {}
for document in documents:
	for heading in RegEx.create_from_string("(?m)^#+\\s+(\\d+(?:\\.\\d+)*)").search_all(without_code.call(FileAccess.get_file_as_string(document))):
		sections[heading.get_string(1)] = true
var settings := FileAccess.get_file_as_string("res://project.godot")
var problems := PackedStringArray()
for document in documents:
	var text: String = without_code.call(FileAccess.get_file_as_string(document).replace("\r", ""))
	var lines := text.split("\n")
	var near := func(path: String) -> String:
		return path if path.begins_with("res://") else document.get_base_dir().path_join(path).simplify_path()
	for index in lines.size():
		var place := "%s:%d" % [document.trim_prefix("res://"), index + 1]
		for link in RegEx.create_from_string("\\]\\(<?([^)\\s>]+)").search_all(lines[index]):
			var target := link.get_string(1).uri_decode()
			if ":" in target and not target.begins_with("res://"):
				continue
			var path: String = near.call(target.get_slice("#", 0)) if not target.begins_with("#") else document
			if not files.has(path.trim_suffix("/")) and not FileAccess.file_exists(path):
				problems.append("%s: LINK to %s, which does not exist" % [place, target])
			elif "#" in target and path.get_extension() == "md" and not target.get_slice("#", 1).to_lower() in anchors.call(FileAccess.get_file_as_string(path)):
				problems.append("%s: LINK to %s, where no heading has that name" % [place, target])
		for quoted in RegEx.create_from_string("`([^`]+)`").search_all(lines[index]):
			var name := quoted.get_string(1).trim_suffix("()")
			if RegEx.create_from_string("^(res://)?[\\p{L}\\p{N}_./-]+$").search(name) and (name.ends_with("/") or "/" in name and name.get_extension() or files.has("res://" + name)):
				var path := name.trim_prefix("res://").trim_suffix("/")
				var exists := files.has(near.call(path)) or files.keys().any(func(file: String) -> bool: return file.ends_with("/" + path))
				# Hidden folders are not part of the project, and a setting can look like a path.
				if not exists and not path.begins_with(".") and not name.get_basename().get_file() in settings:
					problems.append("%s: FILE %s does not exist" % [place, name])
			elif RegEx.create_from_string("^[\\p{L}_][\\p{L}\\p{N}_.]*$").search(name) and ("_" in name or name.to_snake_case().count("_") > 0):
				for part in name.split(".", false):
					if not words.has(part) and not words.has(name.get_basename()) and not ClassDB.class_exists(part):
						problems.append("%s: NAME %s is nowhere in the project" % [place, name])
						break
		for reference in RegEx.create_from_string("(?i)\\b(?:%s)\\s+(\\d+(?:\\.\\d+)*)" % section_words).search_all(lines[index]):
			if not sections.has(reference.get_string(1)):
				problems.append("%s: SECTION %s is in no document" % [place, reference.get_string(1)])
for entry in numbers:
	var found := RegEx.create_from_string(entry[1]).search_all(FileAccess.get_file_as_string(entry[0]))
	if found.is_empty():
		problems.append("%s: the text \"%s\" is gone. Update this check" % [entry[0].trim_prefix("res://"), entry[1]])
	for number in found:
		var written := number.get_string(1).replace(",", ".").trim_suffix(".")
		var value: float = entry[2].call()
		# As exact as the document is: 1.1 agrees with 1.12.
		if absf(written.to_float() - value) > 0.5 * pow(10, -written.get_slice(".", 1).length() if "." in written else 0) + 0.0001:
			problems.append("%s: NUMBER %s, but the game has %s, in \"%s\"" % [entry[0].trim_prefix("res://"), written, value, number.get_string()])
print("%d document(s), %d problem(s)%s" % [documents.size(), problems.size(), ":" if problems else ""])
print("\n".join(problems))
```

- FILE and NAME can be right: a file that is only planned, a bone inside a model or a tool from outside. Read the sentence before you change it.
- A clean result says nothing about the meaning. It only clears the way for section 5.
- When a number in a document matters, add it to `numbers`. If the project has tests, this makes a good one, so that whoever changes the value finds out at once.
- Prefer removing a number from a document to checking it, when nobody decides anything with it.

## 5. Look for conflicts

When the user asks for a review, or before a large piece of work, read the documents from start to end. A search finds only what you already suspect.

1. While you read, write each claim in a table, by subject and not by document:

| Subject | Says | Where | Mark |
|---|---|---|---|
| Falling into a pit | Costs a third of the health | design.md, section 6 | Decided |
| Falling into a pit | Returns to the last ledge, free | level_plan.md, Traps | Proposal |

2. Compare the claims with the same subject, and then the ones that touch each other:

| Kind | Example |
|---|---|
| Direct | Two values, two names or two orders for the same thing |
| Rule and exception | "Never" or "always" in one place, and a case that breaks it in another |
| Set | A list that lacks an item that another document describes |
| Consequence | Two rules that are fine alone and not together, such as a cost that a reward always pays back |
| Pillar | A feature that works against what the game says it is about |
| Time | Something that was decided, tested or removed, and a text that still treats it as open or present |

3. Compare the claims about what exists with the project: settings, scenes, input actions and the texts that the player reads. `project_info`, `scene_tree` and a search in the code answer most of them. Code that differs from a document is not always the one that is right, and it may simply not be done yet.
4. Check each finding again in its full section before you report it. An exception that is explained nearby is not a conflict.

Report them in order of how much they change the game, in this form, and leave out what is only style:

- **What disagrees**, with both texts and where each one is.
- **What the game does now**, if it does any of them.
- **What you suggest**, and why, in one sentence.

Separate the ones that you can correct alone, such as a wrong file name, from the ones that the user has to decide. Change nothing of the second kind before the answer. Afterwards, write the decision in one place, and correct all the others from it.

## 6. Write so that it lasts

- One subject for each section, and a heading that says which. Other documents link to it instead of repeating it.
- State the rule first, then the reason. The reason tells later whether an exception is fine.
- Write what the player can see or do. How it is coded belongs in the code.
- Mark what is open, and keep the open questions together. When one is answered, move the answer to its section and remove the question.
- Do not keep a history of changes inside the text, such as "it used to be 5". Version control has it. Keep only the reason why an idea was rejected, if someone could propose it again.
- Update the version or date, if the document has one.
