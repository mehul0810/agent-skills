# Bounded edits to existing Blender projects

Start by inventorying the actual source, scene ownership, material links, packed images and external dependencies. Preserve the original .blend; never run unknown drivers or embedded scripts. Work on a new copy and keep ownership/permissions and the expected camera and scene intact. A material or mesh can be shared across objects and scenes: duplicate only the selected data for a scoped edit, then verify that untouched users still reference the original.

The accompanying `project_edit.py` is a **narrow demonstration**, not a general-purpose project editor. It changes only the default roughness input of the single Principled node in one local mesh object's data-linked material slot. It refuses linked libraries, object-linked slots, node-linked or animated target roughness, missing file images and an existing output. Other complex scene dependencies, movies, UDIMs, caches, modifiers, geometry node systems and audio are outside this example's verification. Do not run it on a production file without inspecting the entire dependency graph and using the project's own acceptance checks.

In an existing parent directory, with the installed Blender executable and absolute paths:

```bash
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/project_edit.py -- inspect /absolute/source.blend Target 0
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/project_edit.py -- edit /absolute/source.blend /absolute/new-output Target 0 0.7 INSPECTED_SOURCE_SHA256
blender --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python blender-realistic-modeling/scripts/project_edit.py -- verify /absolute/source.blend /absolute/new-output
```

The inspect result records the exact source SHA-256, version, object/material names, scenes and image references. Supply that SHA-256 to edit; a changed source is rejected before output creation. Edit checks ordinary file images before writing, duplicates the mesh and material and writes an edit plan plus `edited.blend` to a new directory. A separate verify process rehashes source and output, checks that inventory, base mesh coordinates and topology, packed image bytes and external-image content persist, checks the neighbor material assignments and roughness, and checks the requested socket. Retry to the same directory is rejected without overwriting; inspect a failed output before any cleanup. A saved-but-unverified result is not a successful edit. Schema 1 plans lack geometry evidence; use the original source to repeat the bounded edit into a new directory before claiming this check.

The manifest is an integrity aid, not a signature; protect it and the input from concurrent changes. Absolute or remapped image references can still depend on the author's filesystem: a clean-room dependency package and destination renderer check remain separate. The base-mesh check does not cover UVs, shape keys, modifiers, evaluated geometry, all node values, caches, visuals, or audio. Verify the specific user journey and source assets. If the user asks to reopen the edited scene, separately check the actual scene, workspace and camera in the requested app; background reopening does not establish the UI presentation.
