extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func frames(count: int = 8) -> void:
	for i in count:
		await physics_frame
		await process_frame
func press_e() -> void:
	var event := InputEventAction.new()
	event.action = &"hd2d_interact"
	event.pressed = true
	root.push_input(event)
	event = InputEventAction.new()
	event.action = &"hd2d_interact"
	root.push_input(event)
func wait_for(condition: Callable, message: String) -> void:
	for i in 240:
		if condition.call():
			return
		await frames(1)
	check(false, message)

func run() -> void:
	var sample = load("res://scenes/logistics/SmartCrate.tscn").instantiate()
	check(sample.is_empty() and sample.configure(&"raw_cells", 6), "Empty crate can be configured")
	check(sample.add_material(&"battery_set", 1) == 0 and sample.add_material(&"raw_cells", -1) == 0, "Reject wrong type and negative additions")
	check(sample.add_material(&"raw_cells", 9) == 6 and sample.is_full(), "Capacity clamps overflow and reports actual transfer")
	check(not sample.configure(&"battery_set", 3), "Cannot reconfigure occupied crate")
	sample.capacity = 2
	check(sample.capacity == 6, "Reducing capacity cannot destroy stock")
	check(sample.take_material(&"battery_set", 3) == 0 and sample.take_material(&"raw_cells", -1) == 0, "Reject wrong type and negative removals")
	check(sample.take_material(&"raw_cells", 20) == 6 and sample.is_empty(), "Removal clamps to stock")
	check(sample.configure(&"battery_set", 3), "Same empty crate can store finished goods")
	sample.free()
	var world = load("res://scenes/main/HD2DVisualTest.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var player = world.get_node("Player3DTest")
	var npc = world.get_node("XuZhixia3D")
	var welder = world.get_node("SpotWelder3DTest")
	var inlet = welder.get_node("InputDock")
	var outlet = welder.get_node("OutputDock")
	var output = outlet.crate
	var delivery = world.get_node("RawMaterialDelivery3D")
	var hud = world.get_node("TaskOrderHUD")
	welder.weld_duration = 0.1
	welder.input_belt.travel_time = 0.05
	welder.output_belt.travel_time = 0.05
	await frames()
	check(output is SmartCrate and output.is_empty() and output.capacity == 3, "An empty output crate is present before acceptance")
	await create_timer(0.3).timeout
	check_pose(output, true)
	# Closing stays at the dock; pickup occurs only after the animation.
	player.global_position = outlet.global_position + Vector3(0, 0.05, 0.8)
	await frames()
	check(player.pickup_item(output), "Request pickup of deployed crate")
	check(not player.is_carrying() and outlet.crate == output, "Closing crate remains docked")
	check(not player.pickup_item(output), "Repeated pickup is rejected while closing")
	await create_timer(0.06).timeout
	var lid = output.get_node("Visual/Model").find_child("LidAssembly", true, false)
	check(lid.position.y > 0.0 and lid.position.y < 0.69, "Crate closes in place")
	check(not player.is_carrying(), "Player waits for closing")
	await create_timer(0.3).timeout
	check(player.carried_item == output and outlet.crate == null, "Closed crate attaches automatically")
	check_pose(output, false)
	outlet.register_crate(player.release_carried_item(outlet, outlet.global_transform))
	await create_timer(0.3).timeout
	# Walking away while closing cancels pickup and restores transfer readiness.
	check(player.pickup_item(output), "Request pickup before walking away")
	player.global_position += Vector3(0, 0, 4)
	await create_timer(0.6).timeout
	check(not player.is_carrying() and outlet.crate == output, "Distant player cannot pick up after closing")
	check_pose(output, true)
	check(not welder.start_welding(), "No free production without cells")
	player.global_position = outlet.global_position + Vector3(0, 0.05, 0.8)
	await frames()
	press_e()
	await create_timer(0.3).timeout
	check(player.carried_item == output, "Empty output crate can be picked up before acceptance")
	player.position = npc.position + Vector3(1, 0.05, 0)
	await frames()
	press_e()
	press_e()
	await frames()
	var raw = delivery.get_node("Supplies").get_child(0)
	check(raw.quantity == 6 and raw.is_full(), "Acceptance supplies exactly six cells")
	delivery.supply_order(npc.available_order)
	check(delivery.get_node("Supplies").get_child_count() == 1, "Repeated acceptance cannot duplicate material")
	player.global_position = outlet.global_position + Vector3(0, 0.05, 0.95)
	await frames()
	press_e()
	check(outlet.crate == output, "Pre-acceptance crate can be returned after accepting")
	player.global_position = raw.global_position + Vector3(-0.86, 0.05, 0)
	await frames()
	press_e()
	check(player.carried_item == raw, "E picks up the raw SmartCrate")
	player.global_position = inlet.global_position + Vector3(0, 0.05, 0.95)
	await frames()
	check(inlet.can_interact(player), "Input endpoint is reachable while carrying")
	press_e()
	check(not player.is_carrying() and inlet.crate == raw, "E places the same crate at the input")
	check_pose(raw, false)
	await frames(1)
	check(raw.quantity == 6, "Input waits for deployment before feeding")
	await wait_for(func(): return welder.cells == 2 and welder.input_belt.is_at_end(), "Input fills machine and backs up")
	var remaining: int = raw.quantity
	await frames(30)
	check(remaining == 3 and raw.quantity == remaining, "Blocked belt pauses loading without losing material")
	# Removing a docked crate pauses it; replacing resumes the same inventory.
	# Grid alignment brings the inlet 2 cm nearer the housing. Approach from
	# its outer side so the right-hand carried proxy clears the machine.
	player.global_position = inlet.global_position + Vector3(-0.08, 0.05, 0.8)
	await frames()
	press_e()
	await create_timer(0.3).timeout
	check(player.carried_item == raw and inlet.crate == null and raw.dock == null, "Picking up detaches the dock")
	await frames()
	check(raw.quantity == remaining, "Held crate does not feed")
	press_e()
	check(inlet.crate == raw, "E can replace a partially used crate")
	await frames()
	for batch in 3:
		await wait_for(func(): return welder.cells == 2 and not welder.output_pending, "Next recipe becomes available")
		player.global_position = welder.to_global(Vector3(0, 0.05, 1.5))
		await frames()
		press_e()
		check(welder.is_welding(), "E starts a real welding cycle")
		await wait_for(func(): return output.quantity == batch + 1, "Finished pack travels to output crate")
		check(hud.progress == batch + 1, "Packing updates order progress")
	check(raw.is_empty() and output.is_full() and output.quantity == 3, "Six cells become exactly three packed batteries")
	check(not welder.start_welding(), "Exhausted supply cannot produce more")
	# Full/missing receivers leave the belt's product in place.
	check(welder.output_belt.try_insert(&"battery_set", npc.available_order.order_id), "Inject extra product to exercise full receiver")
	await frames(12)
	check(output.quantity == 3 and welder.output_belt.is_at_end(), "Full crate rejects excess without deleting it")
	player.global_position = outlet.global_position + Vector3(0, 0.05, 0.8)
	await frames()
	press_e()
	await create_timer(0.3).timeout
	check(player.carried_item == output and outlet.crate == null, "E picks up full output crate")
	await frames(12)
	check(welder.output_belt.is_at_end(), "Absent receiver keeps belt blocked")
	await create_timer(0.3).timeout
	check_pose(output, false)
	player.global_position = npc.global_position + Vector3(0, 0.05, 1)
	await frames()
	output.order_id = "wrong"
	check(not npc.interact(player), "Wrong order cannot be delivered")
	output.order_id = npc.available_order.order_id
	output.take_material(&"battery_set")
	check(not npc.interact(player), "Partial crate cannot be delivered")
	output.add_material(&"battery_set")
	press_e()
	check(npc.order_delivered and player.credits == npc.available_order.reward and not player.is_carrying(), "E delivers full crate and grants reward")
	press_e()
	check(player.credits == npc.available_order.reward, "Repeated E cannot grant reward twice")
	check(hud.progress_label.text == "已交付", "HUD confirms delivery")
	# Exercise backpressure all the way into the welder with a blocked output.
	welder.cells = 2
	welder.batch_order_id = npc.available_order.order_id
	check(welder.start_welding(), "Welder can finish one recipe while its belt is occupied")
	await wait_for(func(): return welder.output_pending, "Completed product waits inside blocked welder")
	await frames(12)
	check(welder.output_pending and not welder.start_welding(), "Pending output is retained and blocks another cycle")
	welder.output_belt.remove_item()
	await wait_for(func(): return not welder.output_pending, "Clearing belt releases pending product")
	# Reuse the emptied input box as the output box: role follows placement.
	player.global_position = inlet.global_position + Vector3(-0.08, 0.05, 0.8)
	await frames()
	press_e()
	await create_timer(0.3).timeout
	check(player.carried_item == raw, "Empty input crate remains reusable")
	player.global_position = outlet.global_position + Vector3(0, 0.05, 0.95)
	await frames()
	press_e()
	check(outlet.crate == raw and raw.item_kind == &"battery_set" and raw.capacity == 3, "Same empty input crate adopts output role and capacity")
	await wait_for(func(): return raw.quantity == 1, "Reused crate receives waiting output")
	await frames()
	print("SMART CRATE RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)

func check_pose(crate: Node3D, deployed: bool) -> void:
	var names := ["LidAssembly", "UpperSleeve", "LowerSleeve", "TransferPlatform"]
	var travel := [0.70, 0.70, 0.28, 0.70]
	for i in names.size():
		var part = crate.get_node("Visual/Model").find_child(names[i], true, false)
		check(part != null, "Model includes moving part: " + names[i])
		if part != null:
			var expected: Vector3 = Vector3.UP * travel[i] if deployed else Vector3.ZERO
			check(part.position.is_equal_approx(expected), names[i] + " reaches the requested pose")
			check(part.rotation.is_equal_approx(Vector3.ZERO), names[i] + " stays horizontal")



