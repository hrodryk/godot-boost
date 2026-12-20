## Project rules

This project records its own conventions in `.ai/rules`. They take precedence over the general guidelines above.

- Before editing files, call `get_rules` with their paths and follow what it returns.
- When the user corrects you, or states a convention that should last, record it with `record_rule`: a glob for the files it covers, a short title, and the rule in one or two sentences. Do not record one-off requests, secrets, or anything these guidelines already say.
- To propose rules from the existing code, use the `godot-infer-conventions` skill.

{{rules}}
