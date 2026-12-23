extends SceneTree

func _init():
	call_deferred("test")

func test():
	var actor = AnimatedSprite2D.new()
	root.add_child(actor)
	actor.sprite_frames = load("res://hero.tres")
	actor.animation = "run"
	var helper = load("res://ShadowHitboxes.gd").new()
	helper.sprite = actor
	helper.metadata_file = "res://hero.shadow.json"
	root.add_child(helper)
	await process_frame
	await process_frame
	var shape = helper.collision_area.get_child(0)
	if shape.disabled or shape.position != Vector2(-4, -3) or shape.shape.size != Vector2(4,4):
		quit(1)
		return
	actor.flip_h = true
	await process_frame
	await process_frame
	if shape.position != Vector2(4,-3):
		quit(2)
		return
	actor.animation = "attack"
	await process_frame
	await process_frame
	var hit = helper.attack_area.get_child(0)
	if not shape.disabled or hit.disabled or hit.shape.size != Vector2(8,5):
		quit(3)
		return
	actor.frame = 1
	await process_frame
	await process_frame
	if not hit.disabled:
		quit(4)
		return
	print("PASS: hitbox positions, flips, attack direction and disabled frames")
	quit(0)

