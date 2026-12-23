# Shadow Edition 1.0.0 for Aseprite

Start in **View > Shadow Edition > Float tools**. The full build also has a bottom strip. Choose **Float** to detach the tools or **Dock** to bring the strip back. **Ctrl+Shift+P** opens the command palette if that shortcut was free at launch. Type a word like 'terrain', select a match and press Run. View > Shadow Edition also lists every tool.

## First five minutes

1. Create a transparent 16×16 RGB sprite. Leave two pixels of space around your character.
2. Under Draw, try Smart outline on the painted cel. Select the original art layer again for Auto shading.
3. Choose Motion > Breathing loop. Open Playtest room on the resulting animation. Click inside the room and use WASD or the arrow keys. Close and reopen the room after changing the art.
4. In Game > Hitbox editor, drag a collision or attack box and click Save hitboxes. Save the source as an .aseprite file to keep project metadata.
5. Choose Game > Export to Godot 4. Save the .tres inside a Godot project. Keep the adjacent PNG with the resource. In Godot, assign the SpriteFrames resource to an AnimatedSprite2D and set texture filtering to Nearest for sharp pixels.

## Drawing

- Smart outline adds a layer at the current frame. Outer strokes stop at the canvas edge.
- Auto shading adjusts the selected cel based on the silhouette and light direction. Pixel cleanup can mark candidates on a separate review layer or fix the selected cel. Review one-pixel details before fixing them. Use Undo to reverse edits. Unlink shared cels before editing.
- Palette ramps append swatches to the first palette. Use a saturated seed for vivid results.
- Perspective guides create an ordinary translucent layer. Hide guides and review layers before export.
- Pixel rotation makes a separate sprite from the active cel. Right angles are exact. Other rotations sample neighboring pixels without inventing colors.

## Game assets

- To generate terrain, open one square tile of even width. Choose a border color and thickness. For hand-painted edges use five equal tiles side by side. Paint a filled square, a square with left and right edges, a square with top and bottom edges, an outer-corner square, and an inner-corner square. Each output quadrant samples the matching input quadrant. The 8×6 atlas leaves one cell empty. Optional JSON lists the 47 masks in row-major order. Bits 0 to 7 run clockwise from north. The atlas is not a configured Godot TileSet.
- Normal map uses the visible frame as a height field. Choose luminance or alpha. Turn on wrapping for seamless patterns.
- Hitboxes are indexed by the original one-based frame numbers. Recheck them after adding or reordering frames. They are saved in sprite properties and in the export's .shadow.json. Coordinates start at the canvas top left. Read this metadata in your game to drive collisions. The SpriteFrames resource contains the visual animations.
- Use Game > Godot hitbox script once per Godot project. Save the helper as ShadowHitboxes.gd, attach it to a Node2D, assign your AnimatedSprite2D and pick the exported .shadow.json file. Set two separate Area2D nodes for collisions and attacks or let it create them. Configure their collision layers, masks and signals for your game. These are overlap sensors. They do not handle physical movement, blocking or damage rules. Keep the JSON in your Godot export.
- Export uses visible layers. Each tag becomes an animation with per-frame durations. Reverse and ping-pong directions are expanded. A repeat count of 1 plays once. Other repeat counts loop. With no tags, the exporter creates a default animation. The PNG, .tres and JSON share one base name. Aseprite may ask to write each file.
- Equipment preview uses top-level groups as slots. For example, group three layers under Hair and choose one. Cancel keeps the previous outfit. Wear outfit commits the visibility changes.
- For directional movement use tags like walk, walk_left, walk_right, walk_up and walk_down. Select walk as the base tag. The test room simulates walking with simple obstacles and uses a snapshot of the visible frames.

## Motion

Each generator opens an untitled animation. Save it separately. Motion uses flattened visible frames unless you use the bone rig.

- In-betweens tracks the center of the visible bounds and dithers between poses. It works best on an isolated subject moving against transparency. The transition tool also offers slides, wipes and crossfades.
- Bone rig uses a visible, regular top-level image layer per body part. Put each parent below its children. Click each pivot on the rest pose, choose its parent and set the start and end angles. Drag Preview to check the pose. Save rig stores pivots and angles in the .aseprite file when saved. Save and bake renders a separate animation. Parts rotate as rigid cutouts and use normal blending. Keep layer names and order stable.
- Breathing loop anchors the bottom of the visible art. Leave room for the raised pose.
- Particles makes a standalone fire, smoke, rain or explosion animation. Reusing the same seed and settings reproduces the same frames.
- Movement trails overlays earlier frames with decreasing opacity. Hide opaque background layers first.

## Settings and storage

Studio > Shadow settings offers Low RAM mode, recent thumbnails and the launch screen. The full build also offers four dark accent variants. Select an accent and restart. Existing theme selections are respected.

Low RAM mode limits undo history to at most 64 MB per document, turns off retention of closed sprites and compressed tileset caching, lowers the playtest refresh rate and reduces pixel budgets. Turning it off restores the previous preferences if the extension's settings are still available. Evicted history cannot be recovered. This mode does not cap total process RAM. Turn it off before removing the extension to restore the original settings.

Recent projects keeps up to eight local paths and 24-pixel thumbnails in the plugin preferences. Low RAM mode keeps four. Very large canvases are skipped. Clear history from Recent projects or disable it in Settings. Extract personal builds to a writable folder so preferences can be saved.

The custom build uses Aseprite's normal profile. Keep a copy of your art and settings when trying a new build. Do not install a second copy of Shadow Tools alongside the bundled copy.

