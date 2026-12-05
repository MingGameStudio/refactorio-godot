extends SceneTree
const Patrol = preload("res://debug/AutoWorkerPatrol.gd")
var failures := 0
var game: Node2D
var worker: CharacterBody2D

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func center(cell: Vector2i) -> Vector2:
	return game.to_global((Vector2(cell) + Vector2.ONE * 0.5) * game.CELL)

func step() -> void:
	await physics_frame
	worker._physics_process(worker.get_physics_process_delta_time())

func travel(target: Vector2) -> void:
	var saw_walk := false
	for tick in 1800:
		var before := worker.global_position
		await step()
		check(game.is_cell_walkable(game.world_to_cell(worker.global_position)), "Stays on walkable floor")
		check(before.distance_to(worker.global_position) <= worker.move_speed * worker.get_physics_process_delta_time() + 0.01, "No teleport or excess speed")
		check(worker._can_stand_at(worker.global_position), "Feet do not overlap physical facilities or walls")
		saw_walk = saw_walk or worker.sprite.animation in [&"walk", &"hold_walk"]
		if not worker.is_moving():
			break
	check(worker.has_reached_destination() and worker.global_position.distance_to(target) <= worker.ARRIVAL_DISTANCE, "Arrives at destination")
	check(saw_walk, "Walk animation played")
	check(worker.sprite.animation == (&"hold_idle" if worker.carrying_box else &"idle"), "Arrival idles")
	var stopped := worker.global_position
	for tick in 8:
		await step()
	check(worker.global_position == stopped, "Arrival does not jitter")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.time_scale = 4.0
	game = load("res://Main.tscn").instantiate()
	game.dialogue_test_enabled = false
	game.get_node("AutoWorker").auto_feed_once = false
	root.add_child(game)
	game.get_node("TickTimer").stop()
	worker = game.get_node("AutoWorker")
	worker.set_physics_process(false)
	await physics_frame
	check(not worker.is_moving() and not worker.has_reached_destination(), "Default has no autonomous task")
	check(worker.move_speed == game.get_node("Worker").move_speed, "Player speed reused")
	var targets := Patrol.destinations(game)
	print("Patrol targets: ", targets)
	for i in targets.size():
		check(worker.move_to(targets[i]), "A/B/C accepted")
		if i > 0:
			check(worker._path.size() > 3, "Detours around machine/belt row")
		await travel(targets[i])
	check(worker.move_to(worker.global_position + Vector2(0.1, 0)), "Nearby target accepted")
	check(worker.has_reached_destination() and worker.sprite.animation == &"idle", "Nearby target has no walk flash")
	check(worker.move_to(center(Vector2i(3, 1))), "Move before cancellation")
	worker.stop_moving()
	check(not worker.is_moving() and not worker.has_reached_destination() and worker._path.is_empty(), "Explicit stop clears goal without reporting arrival")
	worker.move_speed = 0.0
	check(worker.move_to(center(Vector2i(3, 1))), "Zero speed command accepted")
	for tick in 40:
		await step()
	check(not worker.is_moving() and worker.last_move_error == "stuck", "Zero speed times out")
	worker.move_speed = 160.0
	for target in [center(game.SOURCE_POS), Vector2(-32, 32), Vector2(1, 96)]:
		check(not worker.move_to(target), "Machine, outside and wall-clearance targets rejected")
		check(not worker.is_moving() and not worker.has_reached_destination(), "Failure is not arrival")
	# 占用变化后重新规划；目的地被占用时立即失败。
	worker.global_position = center(Vector2i(5, 1))
	var destination := center(Vector2i(8, 1))
	check(worker.move_to(destination), "Initial route")
	await step()
	game._set_building(Vector2i(6, 1), game.Building.BELT)
	await travel(destination)
	game._clear_building(Vector2i(6, 1))
	check(worker.move_to(center(Vector2i(5, 1))), "Route before blocking goal")
	game._set_building(Vector2i(5, 1), game.Building.BELT)
	check(not worker.is_moving() and not worker.has_reached_destination(), "Blocked goal cancels movement")
	game._clear_building(Vector2i(5, 1))
	var enclosed := Vector2i(7, 6)
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		game._set_building(enclosed + direction, game.Building.BELT)
	check(not worker.move_to(center(enclosed)), "Enclosed free destination rejected")
	# 未登记进占用表的临时物理障碍：不能穿过，也不能无限滑墙重试。
	worker.global_position = center(Vector2i(5, 1))
	var barrier := StaticBody2D.new()
	barrier.collision_layer = 1
	barrier.collision_mask = 0
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(10, 64)
	collider.shape = shape
	barrier.add_child(collider)
	game.add_child(barrier)
	barrier.position = Vector2(400, 96)
	await physics_frame
	check(worker.move_to(center(Vector2i(8, 1))), "Grid route exists before physical obstruction")
	for tick in 120:
		await step()
		if not worker.is_moving():
			break
	check(not worker.is_moving() and not worker.has_reached_destination() and worker.last_move_error == "stuck", "Physical obstruction times out")
	check(worker.position.x < 386, "Cannot cross temporary barrier")
	barrier.free()
	await physics_frame
	worker.set_carrying_box(true)
	check(worker.move_to(center(Vector2i(8, 1))), "Can recover after failure")
	await travel(center(Vector2i(8, 1)))
	worker.set_carrying_box(false)
	check(worker.move_to(game._source_machine.delivery_position()), "Stage-three feeding approach is reachable")
	await travel(game._source_machine.delivery_position())
	game.queue_free()
	await process_frame
	print("AutoWorker navigation: %d failures" % failures)
	quit(1 if failures else 0)
