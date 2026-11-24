extends SceneTree
var finished := false
var success := false
var failures := 0
var weld_count := 0
var last_processing := false
var weld_elapsed := 0.0

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# 不加速、不喂假物料、不手动推进机器：使用真实生产线及其正常 Timer。
	var game = load("res://debug/AutoWorkerTasks.tscn").instantiate()
	root.add_child(game)
	var worker = game.get_node("AutoWorker")
	var machine = game.get_welding_machines()[0]
	var debug = game.get_node("TaskDebug")
	debug.integration_finished.connect(func(ok, _reason):
		finished = true
		success = ok)
	debug.run_integration()
	for tick in 10800:
		await physics_frame
		if machine.processing:
			if not last_processing:
				weld_count += 1
				weld_elapsed = 0.0
			weld_elapsed += 1.0 / Engine.physics_ticks_per_second
		elif last_processing:
			check(weld_elapsed >= machine.PROCESS_SECONDS - 0.05, "Welding preserves full three-second duration")
		last_processing = machine.processing
		if finished:
			break
	check(finished and success, "Real pipeline completes")
	check(weld_count == 5, "Exactly five normal welds")
	check(game.score == 1 and game.packed_boxes.is_empty(), "One real five-battery crate shipped")
	check(game._source_machine.capacity == 0 and machine.cells == 0 and game.items.is_empty(), "Ten cells consumed without duplicates")
	check(not worker.carrying_box and not worker.is_busy() and worker.sprite.animation == &"idle", "Worker returns idle")
	check(game.dialogue_ui.is_active and game.get_node("Worker").dialogue_locked, "Auto shipment triggers existing first-order story")
	check(game.get_node("UI/ScoreLabel").text.begins_with("得分: 1"), "Existing HUD updates")
	check(game.get_node("UI/OrderHUD/Panel/DeliveryCount").text == "1/1" and game.get_node("UI/OrderHUD/Panel/PackingCount").text == "5/5", "Visible order HUD reflects completed delivery")
	check(game.get_node("ShipmentSound").playing, "Existing shipment sound plays")
	check(not game.ship_carried_box(worker) and game.score == 1, "Duplicate shipment rejected")
	game.queue_free()
	await process_frame
	print("AutoWorker real pipeline: %d failures" % failures)
	quit(1 if failures else 0)
