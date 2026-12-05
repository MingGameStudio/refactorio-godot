extends SceneTree
## Run with --headless --path . --script res://scenes/tests/test_hd2d_visual.gd
## Omit --headless and append -- --capture for a rendered preview.

var failures: int = 0
var world: Node3D
var player: CharacterBody3D

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
	else:
		print("PASS: ", message)

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame
		await process_frame

func place(at: Vector3) -> void:
	player.position = at
	player.velocity = Vector3.ZERO
	await frames(20)

func run() -> void:
	var scene: PackedScene = load("res://scenes/tests/HD2DVisualTest.tscn")
	check(scene != null, "Visual test scene loads")
	world = scene.instantiate()
	root.add_child(world)
	current_scene = world
	player = world.get_node("Player3DTest")
	await frames(30)
	var sprite: AnimatedSprite3D = player.get_node("AnimatedSprite3D")
	check(world.collision_mesh_count == 41, "All 41 building meshes have static collision")
	check(player.is_on_floor() and absf(player.position.y) < 0.015, "Player feet rest on floor Y=0")
	check(sprite.sprite_frames.get_frame_count(&"idle") == 11 and sprite.sprite_frames.get_frame_count(&"walk") == 11, "New Idle and Walk each contain all 11 frames")
	check(is_equal_approx(sprite.pixel_size * 680.0, 1.728), "Sprite is uniformly enlarged by 20 percent before vertical compensation")
	check(sprite.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y and not sprite.no_depth_test, "Upright billboard and wall depth occlusion enabled")
	var collider: CollisionShape3D = player.get_node("CollisionShape3D")
	check(is_equal_approx(collider.shape.height, 2.16) and collider.shape.radius < 0.5, "Capsule height matches sprite and fits doorways")
	check(is_equal_approx(collider.position.y - collider.shape.height * 0.5, 0.0), "Capsule feet remain at floor baseline")
	check(is_equal_approx(sprite.position.y - sprite.pixel_size * 680.0 * sprite.scale.y * 0.5, 0.0), "Sprite feet remain anchored")
	for animation in [&"idle", &"walk", &"run"]:
		for frame in sprite.sprite_frames.get_frame_count(animation):
			var half_width: float = sprite.sprite_frames.get_frame_texture(animation, frame).get_width() * sprite.pixel_size * 0.5
			check(half_width + 0.009 <= collider.shape.radius, "Collider covers full sprite width: %s frame %d" % [animation, frame])
	check(world.find_children("*", "Camera3D", true, false).size() == 1, "Only the original camera remains")
	var camera: Camera3D = world.get_node("Camera3D")
	check(camera.position.is_equal_approx(Vector3(5.6, 16.0, 13.289)) and camera.projection == Camera3D.PROJECTION_PERSPECTIVE and is_equal_approx(camera.fov, 30.2), "Tighter workshop framing retains the original camera pitch")
	check(is_equal_approx(sprite.scale.y, 1.25) and absf(sprite.scale.y * camera.global_basis.y.dot(Vector3.UP) - 1.0) < 0.02, "Y stretch compensates camera foreshortening within two percent")
	var shadow: MeshInstance3D = player.get_node("ContactShadow")
	check(shadow.visible and absf(shadow.global_position.y - 0.008) < 0.002, "Contact shadow lies on floor")
	player.position.y = 0.7
	await frames(1)
	check(absf(shadow.global_position.y - 0.008) < 0.002, "Shadow stays on ground while body is elevated")
	await frames(30)
	var start := player.position
	Input.action_press("move_right")
	await frames(20)
	check(player.position.x > start.x + 0.3 and sprite.animation == &"walk" and not sprite.flip_h, "D moves right with Walk")
	Input.action_release("move_right")
	Input.action_press("move_left")
	await frames(20)
	check(sprite.flip_h, "A mirrors the existing side-facing animation")
	Input.action_release("move_left")
	await frames(3)
	check(sprite.animation == &"idle", "Release returns to Idle")
	for position in [Vector3(-2.6, 0.05, -3.5), Vector3(5.6, 0.05, -3.5), Vector3(13.8, 0.05, -3.5), Vector3(3, 0.05, -10), Vector3(9.2, 0.05, -10), Vector3(13.8, 0.05, -10)]:
		await place(position)
		check(player.is_on_floor() and absf(player.position.y) < 0.015, "Walkable floor at " + str(position))
	check(sprite.sprite_frames.get_frame_count(&"run") == 6 and sprite.sprite_frames.get_animation_loop(&"run"), "All six Run frames loop")
	var shift := InputEventKey.new()
	shift.physical_keycode = KEY_SHIFT
	shift.pressed = true
	check(InputMap.event_is_action(shift, "hd2d_run"), "Physical Shift maps to Run")
	await place(Vector3(3.0, 0.005, -2.0))
	Input.action_press("hd2d_run")
	await frames(3)
	check(sprite.animation == &"idle", "Shift alone stays Idle")
	Input.action_press("move_right")
	await frames(10)
	check(sprite.animation == &"run" and is_equal_approx(player.velocity.x, 3.5), "Hold Shift moves at Run speed")
	Input.action_release("hd2d_run")
	await frames(3)
	check(sprite.animation == &"walk" and is_equal_approx(player.velocity.x, 2.0), "Release Shift immediately restores Walk speed")
	Input.action_release("move_right")
	Input.action_press("hd2d_run")
	Input.action_press("move_left")
	Input.action_press("move_down")
	await frames(5)
	check(sprite.animation == &"run" and sprite.flip_h and absf(Vector2(player.velocity.x, player.velocity.z).length() - 3.5) < 0.01, "Diagonal Run keeps speed and left-facing animation")
	Input.action_release("move_left")
	Input.action_release("move_down")
	await frames(3)
	check(sprite.animation == &"idle", "Stopping movement while Shift is held restores Idle")
	await place(Vector3(0.65, 0.005, -5.0))
	Input.action_press("move_left")
	await frames(20)
	check(player.position.x >= 0.1 + collider.shape.radius - 0.003 and sprite.animation == &"idle", "Running into wall stops safely without running in place")
	Input.action_release("move_left")
	Input.action_release("hd2d_run")
	# Drive the actual capsule through each opening, both directions. No teleport across walls.
	player.set_physics_process(false)
	# Reproduce both missing conveyor colliders at walking and running speed.
	var welder: Node3D = world.get_node("SpotWelder3DTest")
	var radius: float = collider.shape.radius
	for speed in [player.move_speed, player.run_speed]:
		for side in [-1.0, 1.0]:
			var approaches := [
				[Vector3(side * (1.41 + radius + 0.35), 0.005, 0.045), Vector3(-side, 0, 0), Vector3(side * 1.41, 0, 0.045), Vector3(side, 0, 0)],
				[Vector3(side * 1.2, 0.005, 0.495 + radius + 0.35), Vector3.FORWARD, Vector3(side * 1.2, 0, 0.495), Vector3.BACK],
				[Vector3(side * 1.2, 0.005, -0.405 - radius - 0.35), Vector3.BACK, Vector3(side * 1.2, 0, -0.405), Vector3.FORWARD],
			]
			for approach in approaches:
				player.global_position = welder.to_global(approach[0])
				player.velocity = Vector3.ZERO
				for i in range(35):
					await physics_frame
					player.velocity = approach[1] * speed + Vector3.DOWN
					player.move_and_slide()
				var local_position: Vector3 = welder.to_local(player.global_position)
				var gap: float = (local_position - approach[2]).dot(approach[3])
				check(gap >= radius - 0.003, "Conveyor blocks full player width: side %s speed %s direction %s" % [side, speed, approach[1]])
				check(absf(local_position.y) < 0.015, "Player cannot climb onto conveyor")
	# Confirm the front interaction point is still accessible with the wider footprint.
	player.global_position = welder.to_global(Vector3(0, 0.005, 1.5))
	player.velocity = Vector3.ZERO
	await frames(3)
	check(welder.is_player_in_range(), "Front welding interaction remains accessible")
	welder.cells = 2 # Seed the production recipe for this interaction-only test.
	var interact := InputEventAction.new()
	interact.action = &"hd2d_interact"
	interact.pressed = true
	player._unhandled_input(interact)
	check(welder.is_welding(), "Welding still starts from the front")
	var openings := [
		[Vector3(0, 0.005, -3.1), Vector3.RIGHT],
		[Vector3(11.2, 0.005, -3.1), Vector3.RIGHT],
		[Vector3(2.5, 0.005, -7.2), Vector3.FORWARD],
		[Vector3(8.4, 0.005, -7.2), Vector3.FORWARD],
		[Vector3(13.8, 0.005, -7.2), Vector3.FORWARD],
	]
	for opening in openings:
		for sign_value in [-1.0, 1.0]:
			var direction: Vector3 = opening[1] * sign_value
			player.position = opening[0] - direction
			for i in range(45):
				await physics_frame
				player.velocity = direction * 3.0 + Vector3.DOWN
				player.move_and_slide()
			check((player.position - opening[0]).dot(direction) > 0.8, "Doorway pass " + str(opening[0]) + " direction " + str(sign_value))
	player.position = Vector3(0.6, 0.005, -5.0)
	for i in range(30):
		await physics_frame
		player.velocity = Vector3(-3, -1, 0)
		player.move_and_slide()
	check(player.position.x >= 0.35, "Solid wall blocks the capsule")
	# Reproduce the screenshots: approach rear/side walls and a projecting column.
	# Check visual clearance, not just whether the body's centre stopped.
	var wall_cases := [
		[Vector3(1.2, 0.005, -5.0), Vector3.LEFT, Vector3(0.1, 0, -5.0), Vector3.RIGHT],
		[Vector3(10.0, 0.005, -5.0), Vector3.RIGHT, Vector3(11.1, 0, -5.0), Vector3.LEFT],
		[Vector3(1.2, 0.005, -6.0), Vector3.FORWARD, Vector3(1.2, 0, -7.1), Vector3.BACK],
		[Vector3(5.5, 0.005, -6.0), Vector3.FORWARD, Vector3(5.5, 0, -7.025), Vector3.BACK],
		[Vector3(4.0, 0.005, -1.2), Vector3.BACK, Vector3(4.0, 0, -0.1), Vector3.FORWARD],
		[Vector3(1.2, 0.005, -6.0), Vector3(-1, 0, -1).normalized(), Vector3(0.1, 0, -7.1), Vector3.RIGHT],
	]
	for wall_case in wall_cases:
		player.position = wall_case[0]
		for i in range(45):
			await physics_frame
			player.velocity = wall_case[1] * 3.0 + Vector3.DOWN
			player.move_and_slide()
		var clearance: float = (player.position - wall_case[2]).dot(wall_case[3])
		check(clearance >= collider.shape.radius - 0.003, "Wall/column keeps full visual clearance at " + str(wall_case[0]))
		check(absf(player.position.y) < 0.015, "Wall contact keeps feet grounded")
	player.set_physics_process(true)
	await place(Vector3(5.6, 0.05, -3.5))
	if "--capture" in OS.get_cmdline_user_args():
		await frames(15)
		# Force a frame even when a validation window was launched hidden.
		RenderingServer.force_draw()
		var capture_path := "res://scenes/tests/.runtime/hd2d_preview.png"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/tests/.runtime"))
		check(root.get_texture().get_image().save_png(capture_path) == OK, "Rendered preview saved")
		player.set_physics_process(false)
		sprite.play(&"run")
		sprite.set_frame_and_progress(3, 0.0)
		sprite.pause()
		await frames(2)
		RenderingServer.force_draw()
		check(root.get_texture().get_image().save_png("res://scenes/tests/.runtime/hd2d_run.png") == OK, "Run pose preview saved")
		player.set_physics_process(true)
		for shot in [["rear_wall", Vector3(1.2, 0.005, -6.605)], ["side_wall", Vector3(0.595, 0.005, -5.0)], ["column", Vector3(5.5, 0.005, -6.53)]]:
			await place(shot[1])
			RenderingServer.force_draw()
			check(root.get_texture().get_image().save_png("res://scenes/tests/.runtime/hd2d_%s.png" % shot[0]) == OK, "Wall contact preview: " + shot[0])
		await place(Vector3(5.6, 0.05, -0.595))
		RenderingServer.force_draw()
		check(root.get_texture().get_image().save_png("res://scenes/tests/.runtime/hd2d_occlusion.png") == OK, "Front-wall occlusion preview saved")
	print("HD2D RESULT: ", failures, " failures")
	quit(0 if failures == 0 else 1)
