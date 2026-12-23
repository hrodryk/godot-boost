## Blender

The `{{blender}}` MCP server controls Blender on the user's computer. When it is available:

- Use it to create or change 3D models, materials and animations. Build the game's scenes, lighting, physics and logic in Godot.
- Export models as `.glb` into the folder where the project keeps its models. Use `.blend` files in the project only if it already does, because Godot then needs Blender on every computer that imports them.
- One Blender unit is one meter in Godot. Apply rotation and scale before exporting. The front of a model should face -Y in Blender, which becomes +Z in Godot (`Vector3.MODEL_FRONT`).
- Object names can end in an import hint: `-col` adds a collision shape, `-colonly` turns the object into one, and `-noimp` skips it. An animation name that ends in `-loop` loops.
- Godot has to import a new or changed file before a scene can use it. The editor does it when it gets focus. Without the editor, run `godot --headless --path . --import`.
- Instance the imported scene in your own scene instead of changing it, so that exporting again does not lose work.
- The open Blender file is the user's work. Ask before deleting or replacing objects you did not create.
