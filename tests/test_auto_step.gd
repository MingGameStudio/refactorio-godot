extends SceneTree
var failures := 0
var world: Node3D
var player: CharacterBody3D
var crate: SmartCrate
var walk_stride_time: float = 0.0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame
func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	world.add_child(body)
	body.position = at
	return body
func reset_player() -> void:
	Input.action_release("move_right")
	Input.action_release("hd2d_run")
	player._step_crate = null
	player.position = Vector3(-1.5, 0.02, 0)
	player.velocity = Vector3.ZERO
	await frames(15)
func cross_crate(running: bool, top: float) -> void:
	await reset_player()
	if running:
		Input.action_press("hd2d_run")
	Input.action_press("move_right")
	var reached := false
	var previous: float = player.position.y
	var previous_x: float = player.position.x
	var stride_frames := 0
	var forward_rise := 0.0
	var measured := false
	for i in 180:
		await frames(1)
		var change: float = player.position.y - previous
		check(change < player.step_up_speed / 60.0 + 0.015, "No sudden upward teleport")
		check(change > -player.step_down_speed / 60.0 - 0.025, "Descent stays bounded")
		if not measured and (stride_frames > 0 or change > 0.002):
			stride_frames += 1
			if change > 0.002:
				forward_rise += maxf(0.0, player.position.x - previous_x)
			if player.position.x > -0.36 and player.position.y >= top - 0.01:
				measured = true
				var duration := stride_frames / 60.0
				print("STRIDE running=%s height=%.3f duration=%.3f forward_during_rise=%.3f" % [running, top, duration, forward_rise])
				check(duration >= 0.13 and duration <= 0.27, "Complete diagonal stride in about 0.15–0.25 seconds")
				check(forward_rise > 0.2, "Advance while rising instead of lifting in place")
				if running:
					check(duration < walk_stride_time, "Running stride is faster than walking")
				elif top < 0.6:
					walk_stride_time = duration
		previous = player.position.y
		previous_x = player.position.x
		if absf(player.position.x) < 0.12 and absf(player.position.y - top) < 0.025:
			reached = true
			check(player.sprite.animation == (&"run" if running else &"walk"), "Reuse moving animation on lid")
			Input.action_release("move_right")
			await frames(20)
			check(player.is_on_floor() and absf(player.position.y - top) < 0.025, "Stable grounded lid without oscillation")
			check(absf(player.contact_shadow.global_position.y - top - 0.008) < 0.015, "Shadow follows actual lid")
			check(player.contact_shadow.global_basis.x.length() < 0.88, "Lid shadow stays within box width")
			check(not player.can_pickup_item(crate), "Cannot remove the support under own feet")
			Input.action_press("move_right")
		if player.position.x > 1.5:
			break
	Input.action_release("move_right")
	Input.action_release("hd2d_run")
	await frames(35)
	check(reached, "WASD reaches crate top")
	check(measured, "Stride reaches supported landing")
	check(player.position.x > 1.5 and player.is_on_floor() and absf(player.position.y) < 0.015, "Leave edge and land naturally")
	check(absf(player.contact_shadow.global_position.y - 0.008) < 0.01, "Shadow returns to ground")
func run() -> void:
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	box(Vector3(0, -0.1, 0), Vector3(30, 0.2, 30))
	crate = load("res://scenes/logistics/SmartCrate.tscn").instantiate()
	world.add_child(crate)
	player = load("res://scenes/characters/Player3DTest.tscn").instantiate()
	world.add_child(player)
	await cross_crate(false, 0.5115)
	await cross_crate(true, 0.5115)
	# Approach from W/S and diagonally; no dependence on the X-facing sprite.
	for approach in [Vector2(0, -1), Vector2(0, 1), Vector2(1, 1).normalized()]:
		await reset_player()
		player.position = Vector3(-approach.x * 1.5, 0.02, -approach.y * 1.5)
		await frames(10)
		var horizontal := "move_right" if approach.x > 0 else "move_left"
		var vertical := "move_down" if approach.y > 0 else "move_up"
		if approach.x != 0:
			Input.action_press(horizontal)
		Input.action_press(vertical)
		var on_top := false
		for i in 100:
			await frames(1)
			if player.position.y > 0.50 and Vector2(player.position.x, player.position.z).length() < 0.14:
				on_top = true
				break
		Input.action_release(horizontal)
		Input.action_release(vertical)
		check(on_top, "W/S/diagonal approach reaches lid")
	crate.set_deployed(true)
	await frames(25)
	await cross_crate(false, 0.9312)
	await cross_crate(true, 0.9312)
	player.max_step_height = 0.3
	await reset_player()
	Input.action_press("move_right")
	await frames(90)
	Input.action_release("move_right")
	check(player.position.x < -0.5 and player.position.y < 0.04, "Reject crate higher than configured limit")
	player.max_step_height = 1.0
	crate.set_deployed(false)
	await frames(25)
	var ceiling := box(Vector3(0, 2.4, 0), Vector3(3, 0.1, 2))
	await reset_player()
	Input.action_press("move_right")
	await frames(90)
	Input.action_release("move_right")
	check(player.position.x < -0.5 and player.position.y < 0.04, "Reject insufficient head clearance")
	ceiling.queue_free()
	await reset_player()
	Input.action_press("move_right")
	for i in 90:
		await frames(1)
		if player.position.y > 0.15:
			break
	Input.action_release("move_right")
	var stopped_height: float = player.position.y
	await frames(3)
	check(player.position.y <= stopped_height + 0.005, "Cancellation does not preserve upward launch velocity")
	await frames(70)
	check(not is_instance_valid(player._step_crate) and player.is_on_floor(), "Release during ascent never leaves floating player")
	await reset_player()
	Input.action_press("move_right")
	for i in 90:
		await frames(1)
		if player.position.y > 0.15:
			break
	Input.action_release("move_right")
	Input.action_press("move_left")
	await frames(45)
	Input.action_release("move_left")
	check(player.is_on_floor() and player.position.y < 0.015, "Reversing during ascent returns to ground")
	await reset_player()
	Input.action_press("move_right")
	for i in 90:
		await frames(1)
		if player.position.y > 0.15:
			break
	crate.position.z = 5
	await frames(45)
	Input.action_release("move_right")
	check(not is_instance_valid(player._step_crate) and player.is_on_floor(), "Removed support cancels climb")
	# A same-height generic obstacle is not an eligible logistics box.
	crate.position.z = 5
	box(Vector3(0, 0.26, 0), Vector3(0.744, 0.52, 0.59))
	await reset_player()
	Input.action_press("move_right")
	await frames(90)
	Input.action_release("move_right")
	check(player.position.x < -0.5 and player.position.y < 0.04, "Do not climb arbitrary machines or walls")
	print("AUTO STEP RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
