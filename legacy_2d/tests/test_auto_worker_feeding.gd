extends SceneTree

var failures := 0
var game: Node2D
var worker: CharacterBody2D
var source: Node2D
var box: Sprite2D
var completed: int = 0
var failed: int = 0
var saw_hold_walk: bool = false
var left_hold_seconds: float = 0.0
var right_hold_seconds: float = 0.0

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
	game = load("res://Main.tscn").instantiate()
	game.dialogue_test_enabled = false
	game.get_node("AutoWorker").auto_feed_once = false
	root.add_child(game)
	game.get_node("TickTimer").stop()
	worker = game.get_node("AutoWorker")
	source = game.get_node("BuildingLayer/SourceMachine")
	source.set_process(false)
	box = game.get_node("Box")
	completed = 0
	failed = 0
	saw_hold_walk = false
	left_hold_seconds = 0.0
	right_hold_seconds = 0.0
	worker.feeding_completed.connect(func(): completed += 1)
	worker.feeding_failed.connect(func(_reason): failed += 1)
	await physics_frame

func until_transfer() -> void:
	for tick in 1500:
		await physics_frame
		saw_hold_walk = saw_hold_walk or worker.sprite.animation == &"hold_walk"
		if worker.carrying_box and not worker.is_moving():
			check(worker.sprite.animation == &"hold_idle" and worker.carried_box.visible, "Pauses show carried box and Hold Idle")
			if worker.sprite.flip_h:
				left_hold_seconds += worker.get_physics_process_delta_time()
			else:
				right_hold_seconds += worker.get_physics_process_delta_time()
		check(game.is_cell_walkable(game.world_to_cell(worker.global_position)), "Worker stays on floor")
		if source.feeding or not worker.is_feeding():
			return
	check(false, "Task must terminate within bounded time")

func finish_machine() -> void:
	check(source.feeding and source.capacity == 0, "Transfer starts existing machine animation without early inventory")
	check(not worker.carrying_box and worker.carried_box_node == null and not worker.carried_box.visible, "Cargo transfers exactly once")
	check(not box.visible and not game.get_node("Worker").can_pickup(box), "Player cannot also pick the consumed box")
	check(not worker.cancel_feeding(), "Committed transfer cannot be cancelled")
	source._process(0.5)
	check(source.capacity == 0 and completed == 0, "Half-fed box has no inventory or completion")
	source._process(0.5)
	for tick in 3:
		await physics_frame
	check(source.capacity == 10 and completed == 1 and not worker.is_feeding(), "Exactly one completed task and ten cells")
	check(worker.sprite.animation == &"idle" and not worker.is_moving(), "Idle after completion")
	for tick in 20:
		await physics_frame
		source._process(0.1)
	check(source.capacity == 10 and completed == 1, "No loop or duplicate credit")
	check(not worker.start_feeding(box, source), "Consumed box cannot be resubmitted")
	check(source.capacity == 10, "Resubmission cannot create inventory")

func _run() -> void:
	Engine.physics_ticks_per_second = 120
	Engine.time_scale = 4.0
	await setup()
	check(worker.start_feeding(box, source), "Start once from actual inlet")
	check(not worker.start_feeding(box, source) and failed == 0, "Duplicate request leaves original task running")
	await until_transfer()
	var task = worker.get_node("FeedingTask")
	var tolerance := worker.get_physics_process_delta_time() * 2.0
	check(left_hold_seconds >= task.pickup_pause_seconds - tolerance, "Pickup stays visible before turning")
	check(right_hold_seconds >= task.turn_pause_seconds - tolerance, "Turn stays visible before feeding")
	check(not worker.sprite.flip_h and worker.global_position.distance_to(source.delivery_position()) <= 0.5, "Faces input at correct delivery position")
	await finish_machine()
	# 远处真实箱子，完整覆盖空手寻路、持箱绕行和上料。
	await setup()
	box.position = Vector2(544, 352)
	check(worker.start_feeding(box, source), "Start distant floor pickup")
	await until_transfer()
	check(saw_hold_walk, "Distant box uses hold_walk")
	await finish_machine()
	# 玩家先拿走，工人不能复制箱子或抢玩家手里的物料。
	await setup()
	check(worker.start_feeding(box, source), "Start before player race")
	var player = game.get_node("Worker")
	player.global_position = box.pickup_approach()
	check(player.pickup_box(box), "Player retains existing pickup behavior")
	for tick in 3:
		await physics_frame
	check(not worker.is_feeding() and not worker.carrying_box and player.carrying_box, "Player-first pickup safely fails worker task")
	check(source.capacity == 0 and failed == 1, "No phantom feeding on race")
	# 取消已拾取任务保留原箱引用；再提交可以继续，不能丢失或复制箱子。
	await setup()
	box.position = Vector2(544, 352)
	check(worker.start_feeding(box, source), "Start for cancellation")
	for tick in 900:
		await physics_frame
		if worker.carrying_box:
			break
	check(worker.carrying_box and worker.cancel_feeding(), "Cancel while carrying")
	check(worker.carried_box_node == box and not box.visible and source.capacity == 0, "Cancellation preserves owned box")
	check(worker.start_feeding(box, source), "Explicit retry resumes owned box")
	await until_transfer()
	await finish_machine()
	# 上料格在取箱前被封堵，不能穿机器或隔空投料。
	await setup()
	box.position = Vector2(544, 352)
	check(worker.start_feeding(box, source), "Start before delivery blockage")
	for tick in 900:
		await physics_frame
		if worker.carrying_box:
			break
	game._set_building(Vector2i(0, 4), game.Building.BELT)
	for tick in 90:
		await physics_frame
		if not worker.is_feeding():
			break
	check(not worker.is_feeding() and worker.carried_box_node == box and not box.visible, "Blocked delivery preserves held box and stops task")
	check(source.capacity == 0 and not source.feeding, "No remote transfer through obstruction")
	game._clear_building(Vector2i(0, 4))
	check(worker.start_feeding(box, source), "Retry after clearing delivery route")
	await until_transfer()
	await finish_machine()
	await setup()
	game._set_building(Vector2i(0, 4), game.Building.BELT)
	check(not worker.start_feeding(box, source), "Blocked inlet rejected")
	check(box.visible and source.capacity == 0 and not worker.is_feeding(), "Failed route preserves box and inventory")
	await setup()
	source.feeding = true
	check(not worker.start_feeding(box, source) and box.visible, "Busy source rejects without taking box")
	source.feeding = false
	box.set_meta("box_kind", "battery_crate")
	check(not worker.start_feeding(box, source) and box.visible, "Finished goods cannot feed source")
	# 可选的一次性自动入口，必须等 Main 完成寻路初始化后才提交。
	game.queue_free()
	await process_frame
	game = load("res://Main.tscn").instantiate()
	game.dialogue_test_enabled = false
	worker = game.get_node("AutoWorker")
	check(not worker.auto_feed_once, "Workshop waits for story unlock")
	worker.unlock_auto_work()
	worker.auto_feed_once = true # 仅验证保留的显式一次性入口。
	root.add_child(game)
	game.get_node("TickTimer").stop()
	source = game.get_node("BuildingLayer/SourceMachine")
	box = game.get_node("Box")
	for tick in 900:
		await physics_frame
		if source.capacity == 10:
			break
	for tick in 3:
		await physics_frame
	check(source.capacity == 10 and not worker.is_feeding() and not box.visible, "Opt-in scene startup completes once")
	game.queue_free()
	await process_frame
	print("AutoWorker feeding: %d failures" % failures)
	quit(1 if failures else 0)
