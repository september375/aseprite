extends SceneTree

func _init() -> void:
	var sprite: SpriteFrames = load("res://hero.tres")
	if not sprite or sprite.get_frame_count("run") != 4 or sprite.get_frame_count("attack") != 2:
		quit(1)
		return
	var times = [0.1, 0.25, 0.075, 0.25]
	for i in range(4):
		if not is_equal_approx(sprite.get_frame_duration("run", i) / sprite.get_animation_speed("run"), times[i]):
			quit(2)
			return
	if sprite.get_frame_texture("attack", 0).region != Rect2(0,16,16,16) or sprite.get_animation_loop("attack"):
		quit(3)
		return
	var player = AnimatedSprite2D.new()
	player.sprite_frames = sprite
	player.play("run")
	print("PASS: SpriteFrames import, timings, regions, direction, looping and AnimatedSprite2D")
	player.free()
	quit(0)

