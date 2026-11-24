extends SceneTree
var failures := 0
var game: Node2D
var worker: CharacterBody2D
var machine: Node2D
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
	game = load("res://Main.tscn").instantiate()
	game.get_node("AutoWorker").auto_feed_once = false
	game.dialogue_test_enabled = false
	root.add_child(game)
	game.get_node("TickTimer").stop()
	worker = game.get_node("AutoWorker")
	machine = game.get_welding_machines()[0]
	results.clear()
	worker.task_finished.connect(func(kind, ok, reason): results.append([kind, ok, reason]))
	await physics_frame

func finish_task() -> void:
	for tick in 1500:
		await physics_frame
		if not worker.is_busy():
			return
	check(false, "Task terminates within bounded time")

func until_carrying() -> void:
	for tick in 900:
		await physics_frame
		if worker.carrying_box or not worker.is_busy():
			return
	check(false, "Pickup terminates")

func make_crate() -> Sprite2D:
	# 单元测试夹具通过真实装箱入口建立来源；完整生产另由 pipeline 测试覆盖。
	for i in 5:
		game._packing_machine.accept_battery()
	game._packing_machine.try_pack(game)
	return game.packed_boxes[-1]

func ready_welder() -> void:
	machine.accept_cell()
	machine.accept_cell()

func _run() -> void:
	Engine.time_scale = 4.0
	await setup()
	check(not worker.start_welding_task(machine) and worker.last_task_reason == "insufficient_material", "Missing cells rejected")
	check(not worker.is_busy() and results.size() == 1, "Rejected task has one result and releases lock")
	ready_welder()
	machine.output_pending = true
	check(not worker.start_welding_task(machine) and worker.last_task_reason == "output_blocked", "Pending output blocks restart")
	machine.output_pending = false
	check(worker.start_welding_task(machine), "Ready machine accepts task")
	var count := results.size()
	check(not worker.start_loading_task() and not worker.start_shipping_task(), "Welding locks other tasks")
	check(worker.last_start_error == "busy" and results.size() == count, "Busy rejection does not finish running task")
	await finish_task()
	check(worker.last_task_success and machine.processing and machine.cells == 2 and machine.elapsed < 3.0, "Task ends at startup without skipping processing")
	check(worker.sprite.animation == &"idle" and not worker.is_moving(), "Worker is free after startup")
	check(machine.get_node("PulseSound").playing, "Normal welding sound starts")
	check(not worker.start_welding_task(machine) and worker.last_task_reason == "machine_busy", "Cannot trigger running machine again")
	check(worker.move_to(Vector2(480, 96)), "Worker may leave while welding")
	await setup()
	ready_welder()
	check(worker.start_welding_task(machine), "Start race with player")
	var player = game.get_node("Worker")
	player.global_position = machine.interaction_position()
	check(game.welding_interaction._begin_welding(machine), "Player uses shared welding entry")
	await finish_task()
	check(not worker.last_task_success and worker.last_task_reason == "machine_busy", "Player-first start stops worker without retrigger")
	await setup()
	ready_welder()
	game._set_building(game.world_to_cell(machine.interaction_position()), game.Building.BELT)
	check(not worker.start_welding_task(machine), "Blocked InteractionPoint rejected")
	await setup()
	ready_welder()
	check(worker.start_welding_task(machine), "Start before machine removal")
	machine.queue_free()
	await finish_task()
	check(not worker.last_task_success and worker.last_task_reason == "invalid_machine", "Removed machine fails safely")
	await setup()
	for i in 4:
		game._packing_machine.accept_battery()
	game._packing_machine.try_pack(game)
	check(not worker.start_shipping_task() and game.score == 0, "Four batteries are not a crate")
	game._packing_machine.battery_count = 0
	var box := make_crate()
	check(worker.start_shipping_task(), "Registered completed crate accepted")
	check(not worker.start_welding_task(machine) and not worker.start_loading_task(), "Shipping locks other tasks")
	await until_carrying()
	check(worker.carried_box_node == box and not box.visible and game.score == 0, "Real box owned but not yet scored")
	check(not game.get_node("Worker").can_pickup(box), "Player cannot also pick worker's box")
	check(worker.cancel_task() and worker.carrying_box and worker.carried_box_node == box, "Cancellation retains valid cargo")
	check(worker.start_shipping_task(), "Resume owned crate without picking again")
	await finish_task()
	check(worker.last_task_success and game.score == 1 and game.packed_boxes.is_empty(), "Shared shipment commits once")
	check(not worker.carrying_box and worker.sprite.animation == &"idle", "Shipping clears carried visual")
	check(game.dialogue_ui.is_active and game.get_node("Worker").dialogue_locked, "Auto shipment invokes original first-order dialogue")
	check(game.get_node("ShipmentSound").playing and game.get_node("UI/ScoreLabel").text.begins_with("得分: 1"), "Shipment sound and HUD retained")
	check(game.get_node("UI/OrderHUD/Panel/DeliveryCount").text == "1/1" and game.get_node("UI/OrderHUD/Panel/PackingCount").text == "5/5", "Visible order HUD completes from AutoWorker shipment")
	check(not game.ship_carried_box(worker) and not game._ship_carried_box() and game.score == 1, "Same-frame repeated/player delivery cannot score twice")
	await setup()
	box = make_crate()
	check(worker.start_shipping_task(), "Start shipping race")
	player = game.get_node("Worker")
	player.global_position = box.pickup_approaches()[0]
	check(player.pickup_box(box), "Player may claim box first")
	await finish_task()
	check(not worker.last_task_success and player.carried_box_node == box and not worker.carrying_box, "Race keeps single owner")
	await setup()
	box = make_crate()
	var port_cell: Vector2i = game.world_to_cell(game.get_node("WorkshopWalls/OutletApproach").global_position)
	game._set_building(port_cell, game.Building.BELT)
	check(worker.start_shipping_task(), "Can pick from alternative side when port blocked")
	await finish_task()
	check(not worker.last_task_success and worker.carried_box_node == box and game.score == 0, "Unreachable port preserves crate")
	game._clear_building(port_cell)
	check(worker.start_shipping_task(), "Can resume after port clears")
	await finish_task()
	check(worker.last_task_success and game.score == 1, "Recovered shipment succeeds")
	await setup()
	box = make_crate()
	check(worker.start_shipping_task(), "Start before port reception is blocked")
	for tick in 900:
		await physics_frame
		if worker.get_node("ProductionTask")._step == worker.get_node("ProductionTask").Step.BEFORE_SHIP:
			break
	game._set_building(port_cell, game.Building.BELT)
	await finish_task()
	check(not worker.last_task_success and worker.carried_box_node == box and game.score == 0, "Port blocked just before commit cannot consume cargo")
	await setup()
	check(worker.start_loading_task(), "Loading uses unified lifecycle")
	check(not worker.start_welding_task() and not worker.start_shipping_task(), "Loading locks both new tasks")
	check(worker.cancel_task() and not worker.is_busy() and results[-1][0] == &"loading", "Loading cancellation emits unified result")
	game.queue_free()
	await process_frame
	game = load("res://debug/AutoWorkerTasks.tscn").instantiate()
	root.add_child(game)
	worker = game.get_node("AutoWorker")
	var debug = game.get_node("TaskDebug")
	debug.run_integration()
	debug._cancel()
	debug.run_integration()
	check(debug.integration_running and not worker.is_busy(), "Cancelled integration cannot restart before old coroutine exits")
	for tick in 10:
		await physics_frame
	check(not debug.integration_running and not worker.is_busy(), "Cancelled debug flow exits without another task")
	game.queue_free()
	await process_frame
	print("AutoWorker production tasks: %d failures" % failures)
	quit(1 if failures else 0)
