extends SceneTree
var failures := 0
var auto_tasks := 0

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func wait_for(predicate: Callable) -> bool:
	for tick in 3600:
		if predicate.call():
			return true
		await create_timer(0.05, false).timeout
	check(false, "Timed out waiting for real production")
	return false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Main F6 路径：玩家完成首单，原料耗尽，对话结束后只靠工人自动完成下一批。
	var game = load("res://Main.tscn").instantiate()
	root.add_child(game)
	var player = game.get_node("Worker")
	var worker = game.get_node("AutoWorker")
	var machine = game.get_welding_machines()[0]
	worker.task_finished.connect(func(_kind, ok, reason):
		auto_tasks += 1
		check(ok, "Automatic task succeeds: " + reason))
	player.request_pickup(game._box)
	if not await wait_for(func(): return player.carrying_box):
		quit(1)
		return
	game._request_box_delivery()
	await wait_for(func(): return not player.carrying_box)
	player.move_to(machine.interaction_position())
	await wait_for(func(): return player.global_position.distance_to(machine.interaction_position()) < 0.5)
	for batch in 5:
		await wait_for(func(): return machine.can_begin_operation(player))
		check(game.welding_interaction.operate(), "Player starts normal E welding")
	if not await wait_for(func(): return not game.packed_boxes.is_empty()):
		quit(1)
		return
	player.request_pickup(game.packed_boxes[0])
	await wait_for(func(): return player.carrying_box)
	var outlet: Vector2 = game.get_node("WorkshopWalls/OutletApproach").global_position
	player.move_to(outlet)
	await wait_for(func(): return player.global_position.distance_to(outlet) < 0.5)
	player._face_toward(outlet + Vector2.RIGHT * 64.0)
	check(game._ship_carried_box(), "Player ships first completed crate")
	check(game.dialogue_ui.is_active and not worker.is_auto_work_enabled(), "Worker waits until existing dialogue finishes")
	check(not game._box.visible and game._source_machine.capacity == 0, "First order consumed the only initial raw box")
	var old_id: int = game._box.get_instance_id()
	game.dialogue_ui.finish_dialogue()
	check(game._box.get_instance_id() != old_id and game._box.visible and game._box.is_port_pickup(), "Unlock provides one new real box at inlet")
	check(game.get_node("Box") == game._box and worker.get_node(worker.feed_box_path) == game._box, "Player and worker see same replacement box")
	check(game._source_machine.capacity == 0 and worker.is_auto_work_enabled(), "Supply does not directly fill machine")
	var supplied_id: int = game._box.get_instance_id()
	game._provide_worker_starter_box()
	check(game._box.get_instance_id() == supplied_id, "Repeated supply callback cannot duplicate crate")
	await wait_for(func(): return game.score == 2)
	await create_timer(1.2).timeout
	check(auto_tasks == 7 and game.score == 2, "One loading, five weld starts, one shipment")
	check(not game._box.visible and not worker.is_busy() and worker.sprite.animation == &"idle", "Next batch exhausted: worker waits without resupply")
	game._provide_worker_starter_box()
	await create_timer(0.8).timeout
	check(not game._box.visible and auto_tasks == 7, "One-time supply remains one-time after consumption")
	game.queue_free()
	await process_frame
	print("Main first-order worker handoff: %d failures" % failures)
	quit(1 if failures else 0)
