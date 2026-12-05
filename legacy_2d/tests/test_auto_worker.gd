extends SceneTree

var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://Main.tscn").instantiate()
	game.dialogue_test_enabled = false
	game.get_node("AutoWorker").auto_feed_once = false
	root.add_child(game)
	game.get_node("TickTimer").stop()
	var player = game.get_node("Worker")
	var worker = game.get_node("AutoWorker")
	var other = load("res://AutoWorker.tscn").instantiate()
	game.add_child(other)
	other.position = Vector2(600, 160)
	check(worker.get_script() != player.get_script(), "Independent controller")
	check(worker.sprite.sprite_frames == player.sprite.sprite_frames, "Reuses player frames without mutation")
	check(worker.sprite.material != null and player.sprite.material == null, "Grayscale only on AutoWorker")
	check(worker.sprite.material != other.sprite.material, "Material is instance-local")
	var initial: Vector2 = worker.position
	var player_initial: Vector2 = player.position
	Input.action_press("move_right")
	Input.action_press("dash")
	for tick in 6:
		await physics_frame
	Input.action_release("move_right")
	Input.action_release("dash")
	check(worker.position == initial and worker.sprite.animation == &"idle", "Keyboard cannot move or dash AutoWorker")
	check(player.position.x > player_initial.x, "Player input still works")
	worker.move_speed = 80.0
	worker.set_carrying_box(true)
	check(worker.sprite.animation == &"hold_idle" and worker.carried_box.visible, "Carry idle visual")
	worker.set_move_direction(Vector2.LEFT)
	for tick in 6:
		await physics_frame
	check(worker.position.x < initial.x and worker.sprite.animation == &"hold_walk", "External carry movement")
	check(worker.sprite.flip_h and worker.carried_box.position.x < 0, "Box follows facing")
	check(other.position == Vector2(600, 160) and not other.carrying_box and other.move_speed == 160.0, "Instance state is independent")
	worker.stop()
	worker.set_carrying_box(false)
	worker.set_move_direction(Vector2.RIGHT)
	for tick in 3:
		await physics_frame
	check(worker.sprite.animation == &"walk", "External normal movement")
	worker.stop()
	check(worker.sprite.animation == &"idle" and worker.velocity == Vector2.ZERO, "Stop restores idle")
	# 工人仍使用设施碰撞，但不成为玩家或机器的新障碍。
	check(worker.collision_layer == 0 and worker.collision_mask == 1, "Non-blocking actor, facility collision retained")
	worker.position = Vector2(480, 10)
	worker.set_move_direction(Vector2.UP)
	for tick in 6:
		await physics_frame
	check(worker.position.y >= 9.5, "Workshop wall blocks external movement")
	game.free()
	print("AutoWorker: %d failures" % failures)
	quit(1 if failures else 0)
