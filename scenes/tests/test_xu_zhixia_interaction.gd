extends SceneTree
## Run with --headless --path . --script res://scenes/tests/test_xu_zhixia_interaction.gd

var interaction_count: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func settle() -> void:
	for i in 10:
		await physics_frame
		await process_frame

func press_e(echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	event.echo = echo
	root.push_input(event)
	event = InputEventKey.new()
	event.physical_keycode = KEY_E
	root.push_input(event)

func run() -> void:
	var world = load("res://scenes/tests/HD2DVisualTest.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var player = world.get_node("Player3DTest")
	var npc = world.get_node("XuZhixia3D")
	var welder = world.get_node("SpotWelder3DTest")
	var hud = world.get_node("TaskOrderHUD")
	var required: int = npc.available_order.quantity
	check(required == 3, "Current battery order data requires three packs")
	npc.interacted.connect(func(): interaction_count += 1)
	await settle()
	check(not hud.visible, "Order HUD is hidden before acceptance")
	check(not npc.prompt_label.visible, "NPC prompt starts hidden outside range")
	press_e()
	check(interaction_count == 0, "E outside NPC range does not emit its signal")
	player.position = npc.position + Vector3(1.0, 0.05, 0)
	player.velocity = Vector3.ZERO
	await settle()
	check(npc.prompt_label.visible and npc.can_interact(player), "Player entering independent Area3D shows prompt")
	check(not npc.is_processing_unhandled_input(), "NPC does not handle global input")
	press_e()
	check(interaction_count == 1, "Physical E emits exactly one interacted signal")
	check(npc.order_ui.is_open and not npc.has_accepted_order, "First E opens without accepting")
	check(npc.order_ui._labels["Description"].text == npc.available_order.description(), "Offer description uses the configured order quantity")
	var before: Vector3 = player.position
	Input.action_press("move_right")
	await settle()
	Input.action_release("move_right")
	check(player.position.distance_to(before) < 0.02, "Modal blocks player movement")
	press_e(true)
	check(interaction_count == 1, "Key repeat does not emit another signal")
	check(not npc.has_accepted_order, "Key repeat does not accept order")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	check(not npc.order_ui.is_open and npc.task_marker.visible and player.interaction_modal == null, "ESC cancels, preserves marker and unlocks player")
	check(not hud.visible, "Cancelling the offer keeps the HUD hidden")
	# Put the welder's interaction zone over the NPC's zone, but farther away.
	welder.position = npc.position + Vector3(0, 0, -1.28)
	await settle()
	welder.state = 0
	welder.cells = 2 # Both targets must be eligible to test nearest-target selection.
	check(welder.can_interact(player), "Overlapping-target setup reaches both targets")
	press_e()
	check(interaction_count == 2 and not welder.is_welding(), "One E chooses only the nearer NPC")
	if "--capture" in OS.get_cmdline_user_args():
		welder.position = Vector3(4.5, 0, -4.8)
		welder._finish_welding()
		await settle()
		world.set_screenshot_mode(true)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://scenes/tests/.runtime/task_order_preview.png")
	var accepted_count := [0]
	npc.order_accepted.connect(func(_order): accepted_count[0] += 1)
	press_e()
	check(npc.has_accepted_order and not npc.order_ui.is_open and not npc.task_marker.visible, "Second E accepts and hides task marker")
	check(accepted_count[0] == 1 and player.interaction_modal == null, "Acceptance emits once and releases modal")
	check(hud.visible and hud.progress_label.text == "0 / %d" % required and hud.cells.get_child_count() == required, "Accepted order shows HUD with the configured number of empty cells")
	for cell in hud.cells.get_children():
		check(cell.value == 0, "Initial progress cell is empty")
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://scenes/tests/.runtime/task_order_hud_0.png")
	hud.set_progress(2)
	check(hud.progress_label.text == "2 / %d" % required and hud.cells.get_child(1).value == 1 and hud.cells.get_child(2).value == 0, "Progress fills exactly two cells")
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://scenes/tests/.runtime/task_order_hud_2.png")
	hud.set_progress(99)
	check(hud.progress == required and hud.cells.get_child(required - 1).value == 1, "Progress clamps to order quantity")
	hud.set_progress(-1)
	check(hud.progress == 0 and hud.cells.get_child(0).value == 0, "Negative progress clamps to zero")
	var hud_data = npc.available_order.duplicate()
	hud_data.quantity = 8
	hud_data.title = "测试订单"
	hud_data.reward = 240
	hud.set_order(hud_data)
	check(hud.cells.get_child_count() == 8 and hud.get_node("Panel/Title").text == "测试订单" and hud.get_node("Panel/Reward").text == "$240", "HUD updates order data and creates the requested number of cells")
	hud_data.quantity = 3
	hud.refresh_order()
	check(hud.cells.get_child_count() == 3 and hud.progress_label.text == "0 / 3", "Refreshing data removes surplus cells")
	hud_data.quantity = 0
	hud.refresh_order()
	check(hud.progress_label.text == "0 / 0" and not hud.cells.get_child(0).visible, "Zero quantity is safe")
	hud.clear_order()
	check(not hud.visible and hud.order == null, "HUD can clear an order")
	hud.set_order(npc.available_order)
	npc.order_ui.accept()
	check(accepted_count[0] == 1, "Closed modal cannot accept twice")
	check(not npc.can_interact(player), "Accepted order cannot be offered again")
	player.position = Vector3(8, 0.05, -2)
	player.velocity = Vector3.ZERO
	await settle()
	check(not npc.prompt_label.visible, "Leaving range hides prompt")
	press_e()
	check(interaction_count == 2, "E after leaving does not emit signal")
	# Reuse the UI with another order, exercising data binding and mouse buttons.
	var modal = load("res://scenes/ui/task_order/TaskOrderUI.tscn").instantiate()
	world.add_child(modal)
	var data = npc.available_order.duplicate()
	data.order_id = "042"
	data.title = "替换电池"
	data.quantity = 12
	data.reward = 250
	modal.open_order(data, player)
	check(modal._labels["Title"].text == "替换电池" and modal._labels["Description"].text == "生产 12 组电池" and modal._labels["Reward"].text == "$250", "Order title, quantity and reward bind dynamically")
	modal._cancel.pressed.emit()
	check(not modal.is_open and player.interaction_modal == null, "Cancel button closes modal")
	modal.open_order(data, player)
	var button_accepts := [0]
	modal.accepted.connect(func(_data): button_accepts[0] += 1)
	modal._accept.pressed.emit()
	check(button_accepts[0] == 1 and not modal.is_open, "Accept button emits acceptance and closes modal")
	print("XU ZHIXIA INTERACTION RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
