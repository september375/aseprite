## Attach to a Node2D. Assign the AnimatedSprite2D and adjacent .shadow.json file.
## Set the two Area2D collision layers and masks for your game in the inspector.
extends Node2D

@export var sprite: AnimatedSprite2D
@export_file("*.json") var metadata_file: String
@export var collision_area: Area2D
@export var attack_area: Area2D

var _frames: Dictionary = {}
var _boxes: Dictionary = {}
var _pool: Dictionary = {}
var _refresh_pending := false

func _ready() -> void:
	if not sprite or not sprite.sprite_frames or metadata_file.is_empty():
		push_warning("Assign sprite, SpriteFrames and the .shadow.json metadata.")
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(metadata_file))
	if not parsed is Dictionary or not parsed.has("animations"):
		push_error("Invalid Shadow metadata file.")
		return
	for animation in parsed.animations:
		_frames[animation.name] = animation.frames
	if parsed.get("boxes") is Dictionary:
		_boxes = parsed.boxes
	collision_area = _area(collision_area, "Collision")
	attack_area = _area(attack_area, "Attack")
	if collision_area == attack_area:
		push_error("Collision and attack need separate Area2D nodes.")
		return
	_pool[collision_area] = []
	_pool[attack_area] = []
	sprite.frame_changed.connect(_queue_refresh)
	sprite.animation_changed.connect(_queue_refresh)
	sprite.sprite_frames_changed.connect(_queue_refresh)
	_queue_refresh()

func _area(existing: Area2D, label: String) -> Area2D:
	if existing:
		return existing
	var area := Area2D.new()
	area.name = label
	add_child(area)
	return area

func _queue_refresh() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		_refresh.call_deferred()

func _process(_delta: float) -> void:
	if not is_instance_valid(sprite) or _pool.is_empty():
		return
	# The helper and the sprite can have different parents.
	for area in _pool:
		if is_instance_valid(area):
			area.global_transform = sprite.global_transform
	var flip_state := Vector2i(int(sprite.flip_h), int(sprite.flip_v))
	if _last_flip != flip_state or _last_offset != sprite.offset or _centered != sprite.centered:
		_last_flip = flip_state
		_last_offset = sprite.offset
		_centered = sprite.centered
		_queue_refresh()

var _last_flip := Vector2i.ZERO
var _last_offset := Vector2.ZERO
var _centered := true

func _refresh() -> void:
	_refresh_pending = false
	if not is_instance_valid(sprite) or not is_inside_tree():
		return
	for area in _pool:
		for shape in _pool[area]:
			shape.disabled = true
	var anim := String(sprite.animation)
	var timeline: Array = _frames.get(anim, [])
	if not sprite.sprite_frames or sprite.frame >= timeline.size():
		return
	var key := "f%d" % int(timeline[sprite.frame])
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if not texture:
		return
	var size := texture.get_size()
	var offset := sprite.offset - (size * 0.5 if sprite.centered else Vector2.ZERO)
	var used := {}
	for box in _boxes.get(key, []):
		var area := attack_area if box.type == "attack" else collision_area
		if not is_instance_valid(area):
			continue
		var index: int = used.get(area, 0)
		var nodes: Array = _pool[area]
		if index == nodes.size():
			var child := CollisionShape2D.new()
			child.shape = RectangleShape2D.new()
			area.add_child(child)
			nodes.append(child)
		var node: CollisionShape2D = nodes[index]
		var extent := Vector2(box.w, box.h)
		var pos := Vector2(box.x, box.y) + extent * 0.5
		if sprite.flip_h:
			pos.x = size.x - pos.x
		if sprite.flip_v:
			pos.y = size.y - pos.y
		node.position = offset + pos
		node.shape.size = extent
		node.disabled = false
		used[area] = index + 1

