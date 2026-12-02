extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func frames(count: int = 12) -> void:
	for i in count:
		await physics_frame
		await process_frame
func press_e() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	root.push_input(event)
	event = InputEventKey.new()
	event.physical_keycode = KEY_E
	root.push_input(event)
func capture(path: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://scenes/tests/.runtime/" + path)
func run() -> void:
	var world = load("res://scenes/tests/HD2DVisualTest.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var player = world.get_node("Player3DTest")
	var npc = world.get_node("XuZhixia3D")
	var delivery = world.get_node("RawMaterialDelivery3D")
	await frames()
	check(delivery.get_node("Supplies").get_child_count() == 0, "No supplies before acceptance")
	player.position = npc.position + Vector3(1.0, 0.05, 0)
	await frames()
	press_e()
	check(delivery.get_node("Supplies").get_child_count() == 0, "Opening offer does not deliver")
	press_e()
	await frames()
	check(delivery.get_node("Supplies").get_child_count() == 1, "Accepting supplies one crate")
	var crate = delivery.get_node("Supplies").get_child(0)
	# Nested geometry with different original modes must restore independently.
	for mode in [0, 2, 3]:
		var probe := MeshInstance3D.new()
		probe.cast_shadow = mode
		crate.get_node("Visual/Model").add_child(probe)
	var original_shadows: Dictionary = {}
	for geometry in crate.find_children("*", "GeometryInstance3D", true, false):
		original_shadows[geometry] = geometry.cast_shadow
	check(crate.cell_count == npc.available_order.quantity * 2 and crate.cell_count == 6, "Order quantity determines cell payload")
	delivery.supply_order(npc.available_order.duplicate())
	check(delivery.get_node("Supplies").get_child_count() == 1, "Duplicate order signal does not resupply")
	world.set_screenshot_mode(true)
	await capture("delivery_crate.png")
	player.position = crate.global_position + Vector3(-0.86, 0.04, 0)
	player.velocity = Vector3.ZERO
	await frames()
	check(crate.can_interact(player), "Nearby crate is eligible")
	press_e()
	await frames()
	check(player.carried_item == crate and crate.get_parent() == player.carry_anchor, "E reparents entire crate to CarryAnchor")
	crate.attach_to(player, player.carry_anchor)
	for geometry in original_shadows:
		check(geometry.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "All carried geometry stops casting shadows")
	check(crate.cell_count == 6 and crate.collision_layer == 0 and not crate.interaction_area.monitoring, "Payload retained and ground collisions/detection disabled")
	check(not player.carried_collision.disabled, "Player owns a carried collision proxy")
	check(player.sprite.animation == &"hold_idle", "Stationary carry uses HoldIdle")
	check(world.get_node("TaskOrderHUD").progress == 0, "Picking up raw material is not production progress")
	delivery.supply_order(npc.available_order)
	check(delivery.get_node("Supplies").get_child_count() == 0, "Pickup never replenishes this order")
	player.position = Vector3(5.6, 0.04, -2)
	await frames()
	var camera = world.get_node("Camera3D")
	camera.position = player.position + Vector3(0, 4.5, 6)
	camera.look_at(player.position + Vector3.UP, Vector3.UP)
	camera.fov = 24
	await capture("carry_idle_right.png")
	Input.action_press("move_right")
	await frames(8)
	check(player.sprite.animation == &"hold_walk", "Movement selects HoldWalk")
	await capture("carry_walk.png")
	Input.action_press("hd2d_run")
	await frames(8)
	check(player.sprite.animation == &"hold_run", "Shift selects HoldRun")
	await capture("carry_run.png")
	Input.action_release("move_right")
	Input.action_release("hd2d_run")
	Input.action_press("move_left")
	await frames(6)
	Input.action_release("move_left")
	await frames()
	check(player.sprite.flip_h and player.carry_anchor.position.x < 0, "Left facing mirrors carry anchor without negative mesh scale")
	await capture("carry_idle_left.png")
	var other = load("res://scenes/items/RawMaterialCrate3D.tscn").instantiate()
	world.add_child(other)
	other.position = player.position + Vector3(1,0,0)
	await frames()
	check(not player.can_pickup_item(other), "Cannot carry two objects")
	other.queue_free()
	# Move toward the right wall with the box in front and verify clearance.
	player.position = Vector3(9.5, 0.04, -2)
	Input.action_press("move_right")
	Input.action_press("hd2d_run")
	await frames(45)
	Input.action_release("move_right")
	Input.action_release("hd2d_run")
	check(player.position.x < 10.6 and player.is_on_floor(), "Carried proxy stops crate at workshop wall without lifting player")
	var released = player.release_carried_item(world, Transform3D(Basis.IDENTITY, Vector3(5.6,0,-2)))
	await frames()
	check(released == crate and not player.is_carrying() and crate.collision_layer == 1 and player.sprite.animation == &"idle", "Generic release restores world collision and normal animation")
	for geometry in original_shadows:
		check(geometry.cast_shadow == original_shadows[geometry], "Release restores original per-node shadow mode")
	crate.attach_to(player, player.carry_anchor)
	crate.detach_to(world, Transform3D(Basis.IDENTITY, Vector3(5.6,0,-2)))
	for geometry in original_shadows:
		check(geometry.cast_shadow == original_shadows[geometry], "Repeated carry cycle preserves original shadow mode")
	player.position = Vector3(-0.8, 0.04, -5)
	crate.position = Vector3(0.6, 0, -5)
	await frames()
	check(not player.can_pickup_item(crate), "Wall prevents pickup through it")
	var custom_order = npc.available_order.duplicate()
	custom_order.order_id = "other"
	custom_order.quantity = 7
	delivery.supply_order(custom_order)
	check(delivery.get_node("Supplies").get_child(0).cell_count == 14, "Another order uses its own quantity")
	print("HD2D CARRY RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
