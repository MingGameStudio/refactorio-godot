extends SceneTree
var failures := 0
var events: Array = []

func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# 不逐次派发任务、不快进时间、不生成电池组；测试夹具只模拟首次解锁。
	var game = load("res://Main.tscn").instantiate()
	root.add_child(game)
	var worker = game.get_node("AutoWorker")
	worker.task_finished.connect(func(kind, ok, reason):
		events.append([kind, ok, reason])
		print("Auto work: ", kind, " ", ok, " ", reason))
	worker.unlock_auto_work()
	check(worker.enable_auto_work(), "Enable after simulated unlock")
	check(game._source_machine.capacity == 0 and game._box.visible and not worker.is_busy(), "Enabling itself changes no inventory or task")
	for cycle in 2:
		if cycle == 1:
			# 首单剧情结束后使用车间的一次性真实原料补给。
			check(game.dialogue_ui.is_active, "Existing first-order dialogue remains")
			game.dialogue_ui.finish_dialogue()
			worker.disable_auto_work()
			var refill: Sprite2D = game._box
			await create_timer(0.8).timeout
			check(not worker.is_busy() and refill.visible, "Disabled scheduler leaves new raw supply alone")
			worker.enable_auto_work()
		for tick in 10800:
			await physics_frame
			if game.score == cycle + 1:
				break
		check(game.score == cycle + 1 and not worker.carrying_box, "Autonomous cycle ships exactly one crate")
		check(game._source_machine.capacity == 0 and game.items.is_empty(), "Normal recipe consumed supplied ten cells")
	check(events.size() == 14, "Two batches require two loading, ten welding, two shipping tasks")
	for event in events:
		check(event[1], "No failing task loop: " + str(event))
	var previous_count := events.size()
	await create_timer(1.6).timeout
	check(events.size() == previous_count and not worker.is_busy() and worker.sprite.animation == &"idle", "Supply exhausted: stays idle without failed retries")
	check(game.get_node("UI/OrderHUD/Panel/DeliveryCount").text == "1/1", "Original one-box order requirement unchanged")
	worker.disable_auto_work()
	game.queue_free()
	await process_frame
	print("AutoWorker autonomous production: %d failures" % failures)
	quit(1 if failures else 0)
