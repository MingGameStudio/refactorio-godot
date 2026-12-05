extends SceneTree
var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://WorkerAutomationTest.tscn").instantiate()
	root.add_child(game)
	game.get_node("AutoWorker").disable_auto_work()
	game.get_node("TickTimer").stop()
	var player = game.get_node("Worker")
	player.set_physics_process(false)
	for source in game.get_source_machines():
		var box = game._box
		player.global_position = box.pickup_approach()
		await physics_frame
		check(game.welding_interaction.operate(), "Player picks up supply")
		await process_frame
		check(player.carried_box_node == box and game._box != box and game._box.visible, "Refill does not steal held box")
		check(not game.get_node("AutoWorker").pickup_box(box), "Worker cannot also pick up player cargo")
		player.global_position = source.delivery_position()
		await physics_frame
		check(game.welding_interaction.operate(), "Player can feed each line with existing E interaction")
		check(not player.carrying_box and source.feeding, "Original machine accepts cargo")
		await create_timer(1.2).timeout
		check(source.capacity == 10, "One box adds exactly ten cells")
	await create_timer(1.1).timeout
	check(game._supplies.size() == 1, "Consumed supply nodes are cleaned up")
	game.queue_free()
	await process_frame
	print("Three-line player interaction: %d failures" % failures)
	quit(1 if failures else 0)
