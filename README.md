# Aseprite Shadow Edition 1.0.0

An independent personal build based on Aseprite v1.3.18.7 for Windows x64 and Linux x64. The project contains extension code, a native source patcher and a build workflow. It contains no compiled Aseprite binary.

## Use the complete version

1. In your own private GitHub repository, put the supplied Shadow YAML under the .github/workflows/ directory on the default branch. You can use an otherwise empty repository. Remove the old build workflow if you no longer want it listed.
2. In Actions choose Shadow Edition, click Run workflow, select Windows x64, Linux x64 or Both and keep v1.3.18.7 for the checked source layout.
3. After a successful run, open the summary and download the platform archive. It remains available for seven days. In public repositories, the upload step is disabled. Keep the personal builds private.
4. Extract the whole folder and launch the versioned executable next to data. Linux uses a tar.gz archive to retain executable permissions. Use an X11 or XWayland desktop. The Ubuntu 24.04 build needs compatible system libraries.
5. Choose View > Shadow Edition. Read START.md for all tools, settings and examples.

The workflow includes the complete patcher, scripts, guide and icon data. The build runner checks out the requested upstream source tag and submodules. It builds with MSVC or Clang, Ninja and the version of Skia named by that checkout. It verifies the CLI version, Windows version properties, required packaged files and Lua smoke tests. Other upstream tags may have a different source layout. If a patch location changes, the workflow stops with an explanatory error.

## Try the extension on an existing copy

Use Edit > Preferences > Extensions > Add Extension and choose the .aseprite-extension file. Restart Aseprite, then open View > Shadow Edition > Float tools. Use Aseprite v1.3.18.7 with scripting enabled. You can bind the command palette in Edit > Keyboard Shortcuts. The installable extension includes the floating panel, buttons, launch card, local history, settings, game and animation tools. The native build adds the dock, keyboard shortcut registration, theme variants, rounded menu highlights, eased tabs, app icon and edition labels. Remove the standalone copy before switching to the custom build if you use the same profile.

## Work on the source

- Edit the numbered Lua files. The packager concatenates them in lexical order.
- Edit ShadowHitboxes.gd for the Godot companion. The packager embeds a copy so it can be exported directly from the Game tab.
- The build directory holds the native patcher, base Actions template and PNG icon sizes. The patcher is meant for a fresh disposable checkout. It edits that checkout in place and verifies the expected source layout first at each change. Do not run it on your working tree.
- Run python3 assemble.py from this directory with Python 3.10 or newer. It rebuilds extension/shadow.lua, the installable extension and the self-contained workflow in out.
- The bundled workflow is the generated file. The template by itself builds a standard editor without the additions.

## Verification

After running the packager, enter extension/ and use texlua ../tests/run.lua and texlua ../tests/ui.lua for the offline checks. These use a simulated Aseprite host and canvas. The workflow additionally launches the actual packaged editor in batch mode and runs tests/core.lua.

From the project root, run texlua tests/godot.lua, copy ShadowHitboxes.gd into tests/godot/, then run the following in a terminal with Godot 4 available.

    godot --headless --path tests/godot --import
    godot --headless --path tests/godot --script check.gd
    godot --headless --path tests/godot --script boxes.gd

The supplied tests use a small synthetic sheet. They check atlas coordinates, tag ordering, timing, loop settings, hitbox positions, flips and activation changes.

## Scope

The procedural drawing and animation tools use deterministic pixel algorithms. The rig is a rigid layer hierarchy with two endpoint poses. The playtest room is a keyboard-driven preview with simple obstacle collision. The Godot export is an atlas, SpriteFrames and sidecar data. Follow START.md to export the helper and connect the Area2D sensors. Performance on individual computers and native UI behavior require testing on the intended desktop.

Aseprite retains its original EULA and credits. The workflow adapts the bundled Default Dark theme locally and includes the upstream author credits and CC BY 4.0 attribution. Shadow Edition is an independent project.
