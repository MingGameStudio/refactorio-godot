extends SceneTree
var failures := 0
var tasks: Array = []

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://WorkerAutomationTest.tscn").instantiate()
	root.add_child(game)
	var worker = game.get_node("AutoWorker")
	worker.task_finished.connect(func(kind, ok, reason):
		tasks.append(kind)
		check(ok, "Task succeeds: " + reason))
	check(worker.auto_work_unlocked and worker.is_auto_work_enabled(), "Worker starts ready without story")
	check(worker.pathfinder.is_valid() and game.navigation is AStarGrid2D, "Reuses Main navigation")
	check(game.get_children().filter(func(node): return node.get_script() == load("res://AutoWorker.gd")).size() == 1, "Exactly one AutoWorker")
	check(game.score == 0 and game._source_machine.capacity == 0 and game._box.visible, "Starts with real raw box, no fabricated stock or score")
	check(game.get_source_machines().size() == 3 and game.get_packing_machines().size() == 3 and game.get_welding_machines().size() == 3, "Three complete production lines")
	for row in [1, 4, 7]:
		check(not game.is_cell_walkable(Vector2i(1, row)), "Every input belt blocks navigation")
	var produced_rows: Dictionary = {}
	var original_box = game._box
	var checked_refill := false
	# 正常时间运行，等待三条线真实完成装箱；不修改库存或加速生产。
	for tick in 18000:
		await physics_frame
		if not checked_refill and worker.carrying_box:
			await process_frame
			check(worker.carried_box_node == original_box and game._box != original_box and game._box.visible, "Pickup preserves original ownership and creates a new visible supply")
			checked_refill = true
		for box in game.packed_boxes:
			if box.visible:
				produced_rows[game.world_to_cell(box.global_position).y] = true
		if game.score >= 3 and produced_rows.size() == 3:
			break
	worker.disable_auto_work()
	for tick in 3600:
		if not worker.is_busy():
			break
		await physics_frame
	check(checked_refill and game._box.visible, "Inlet keeps supplying independent boxes")
	check(produced_rows.size() == 3 and game.score >= 3, "All three lines produce real crates and worker ships at least three")
	check(not worker.is_busy(), "Auto mode stops safely after current task")
	check(not game.dialogue_ui.is_active, "Test scene has no story interruption")
	print("Three lines: produced rows=", produced_rows.keys(), " shipments=", game.score, " tasks=", tasks.size())
	for key in [game.FIRST_ORDER_STORY_KEY, game.AUTO_WORK_UNLOCKED_KEY, game.AUTO_WORK_STARTER_SUPPLY_KEY]:
		check(not root.has_meta(key), "Test does not modify global story flags")
	game.queue_free()
	await process_frame
	# 同一 SceneTree 再载入正式 Main，确认测试场景没有留下全局解锁/跳过剧情状态。
	var normal = load("res://Main.tscn").instantiate()
	root.add_child(normal)
	check(not normal.get_node("AutoWorker").auto_work_unlocked and not normal.get_node("AutoWorker").is_auto_work_enabled(), "Normal Main keeps unlock gate")
	normal.score = 1 # 仅检查正式场景仍走自己的剧情入口。
	normal._try_first_order_dialogue()
	check(normal.dialogue_ui.is_active, "Normal Main still triggers first-order dialogue")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://Intro.tscn", "Default startup scene unchanged")
	normal.queue_free()
	await process_frame
	print("WorkerAutomationTest scene: %d failures" % failures)
	quit(1 if failures else 0)
