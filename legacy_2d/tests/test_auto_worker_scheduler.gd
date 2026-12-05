extends SceneTree
var failures := 0
var game
var worker
var scheduler
var machine
var results: Array = []

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func setup() -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
	root.remove_meta(&"refactorio_auto_work_unlocked")
	root.remove_meta(&"refactorio_first_order_story_started")
	root.remove_meta(&"refactorio_auto_work_starter_supplied")
	game = load("res://Main.tscn").instantiate()
	root.add_child(game)
	game.get_node("TickTimer").stop()
	worker = game.get_node("AutoWorker")
	scheduler = worker.get_node("Scheduler")
	machine = game.get_welding_machines()[0]
	results.clear()
	worker.task_finished.connect(func(kind, ok, reason): results.append([kind, ok, reason]))
	await physics_frame

func advance(seconds: float) -> void:
	await create_timer(seconds, false).timeout

func until_idle() -> void:
	for tick in 1500:
		await physics_frame
		if not worker.is_busy():
			return
	check(false, "Task ends within bound")

func arm() -> void:
	worker.unlock_auto_work()
	check(worker.enable_auto_work(), "Unlocked worker enables")
	scheduler._timer.stop() # 单元测试只在明确检查点触发扫描。

func crate() -> Sprite2D:
	for i in 5:
		game._packing_machine.accept_battery()
	game._packing_machine.try_pack(game)
	return game.packed_boxes[-1]

func ready_machine() -> void:
	machine.accept_cell()
	machine.accept_cell()

func _run() -> void:
	Engine.time_scale = 4.0
	await setup()
	check(not worker.enable_auto_work() and not worker.is_auto_work_enabled(), "Cannot enable before story unlock")
	await advance(1.0)
	check(not worker.is_busy() and game._box.visible, "No automatic startup before unlock")
	game.score = 1 # 只验证既有剧情门禁；真实生产在集成测试覆盖。
	game._try_first_order_dialogue()
	check(not worker.auto_work_unlocked and not worker.enable_auto_work(), "Starting first-order dialogue is not unlock")
	game.dialogue_ui.finish_dialogue()
	check(worker.auto_work_unlocked and worker.is_auto_work_enabled(), "Finishing existing story unlocks and enables")
	worker.disable_auto_work()
	check(not worker.is_auto_work_enabled(), "Disable after unlock")
	await setup()
	arm()
	ready_machine()
	crate()
	scheduler._check()
	check(worker.current_task == &"shipping", "Shipping wins over welding and loading")
	worker.disable_auto_work()
	await until_idle()
	check(game.score == 1 and not worker.carrying_box, "Disable permits committed task to finish")
	await advance(1.0)
	check(not worker.is_busy() and not machine.processing and game._box.visible, "Disabled mode starts no new task")
	await setup()
	arm()
	ready_machine()
	scheduler._check()
	check(worker.current_task == &"welding", "Welding wins over loading")
	await until_idle()
	check(machine.processing and worker.last_task_success, "Scheduler does not wait for welding")
	await setup()
	arm()
	scheduler._check()
	check(worker.current_task == &"loading", "Loading selected when higher priorities unavailable")
	ready_machine()
	scheduler._check()
	check(worker.current_task == &"loading" and not machine.processing, "New ready machine cannot preempt loading")
	worker.disable_auto_work(true)
	check(not worker.is_busy(), "Explicit immediate cancellation before transfer")
	await setup()
	arm()
	game._box.hide()
	for i in 20:
		scheduler._check()
	check(results.is_empty() and not worker.is_busy(), "No raw material does not create failed tasks")
	game._box.show()
	game._source_machine.capacity = 10
	scheduler._check()
	check(not worker.is_busy(), "Stocked source is not topped up")
	game._source_machine.capacity = 0
	game._set_building(Vector2i(0, 4), game.Building.BELT)
	for i in 10:
		scheduler._check()
	check(results.is_empty(), "Unreachable approach filtered before task start")
	game._clear_building(Vector2i(0, 4))
	scheduler._check()
	check(worker.current_task == &"loading", "Layout change restores executable task")
	worker.disable_auto_work(true)
	await setup()
	arm()
	var box := crate()
	game._set_building(Vector2i(11, 4), game.Building.BELT)
	ready_machine()
	scheduler._check()
	check(worker.current_task == &"welding" and box.visible, "Blocked port skips shipping without claiming crate")
	worker.disable_auto_work(true)
	await setup()
	arm()
	box = crate()
	worker.global_position = box.pickup_approaches()[0]
	check(worker.pickup_box(box), "Set owned finished cargo")
	game._set_building(Vector2i(11, 4), game.Building.BELT)
	ready_machine()
	scheduler._check()
	check(not worker.is_busy() and worker.carried_box_node == box, "Owned blocked cargo never replaced with welding/raw pickup")
	game._clear_building(Vector2i(11, 4))
	scheduler._check()
	check(worker.current_task == &"shipping", "Owned cargo resumes when port clears")
	worker.disable_auto_work(true)
	check(worker.carrying_box and worker.carried_box_node == box, "Immediate cancellation preserves cargo")
	await setup()
	arm()
	game._box.hide()
	ready_machine()
	scheduler._check()
	worker.stop_moving() # 模拟执行期间被外部中断。
	await until_idle()
	check(not worker.last_task_success and results.size() == 1, "Failure reported once")
	for i in 20:
		scheduler._check()
	check(results.size() == 1 and not worker.is_busy(), "Unchanged failed task is not retried")
	worker.disable_auto_work()
	worker.enable_auto_work()
	scheduler._timer.stop()
	scheduler._check()
	check(not worker.is_busy(), "Mode toggle cannot bypass failure memory")
	game._set_building(Vector2i(0, 0), game.Building.BELT)
	scheduler._check()
	check(worker.current_task == &"welding", "Changed navigation permits retry")
	worker.disable_auto_work()
	await until_idle()
	check(worker.last_task_success, "Retry can recover")
	await setup()
	arm()
	game._box.hide()
	ready_machine()
	machine.output_pending = true
	for i in 20:
		scheduler._check()
	check(results.is_empty(), "Long-term pending output does not start failures")
	machine.output_pending = false
	check(worker.start_welding_task(machine), "Manual Debug task still works")
	scheduler._check()
	check(worker.current_task == &"welding", "Scheduler does not duplicate manual task")
	worker.disable_auto_work()
	await until_idle()
	check(results.size() == 1 and results[0][1], "Manual task has one completion")
	await setup()
	arm()
	ready_machine()
	scheduler._check()
	machine.queue_free()
	await until_idle()
	check(results.size() == 1 and not worker.last_task_success, "Deleted automatic target produces one safe failure snapshot")
	await setup()
	arm()
	game._source_machine.capacity = 10 # 竞争失败后无其他可选任务。
	box = crate()
	scheduler._check()
	var player = game.get_node("Worker")
	player.global_position = box.pickup_approaches()[0]
	check(player.pickup_box(box), "Player wins real pickup race")
	player.global_position = game.get_node("WorkshopWalls/OutletApproach").global_position
	player.sprite.flip_h = false
	check(game._ship_carried_box(), "Player ships before worker arrival")
	await process_frame
	await until_idle()
	check(game.score == 1 and not worker.carrying_box and results.size() == 1, "Deleted shipped crate cannot duplicate ownership or score")
	game.queue_free()
	await process_frame
	print("AutoWorker scheduler: %d failures" % failures)
	quit(1 if failures else 0)
