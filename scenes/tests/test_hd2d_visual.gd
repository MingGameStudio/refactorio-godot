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
	check(sprite.sprite_frames.get_frame_count(&"idle") == 1 and sprite.sprite_frames.get_frame_count(&"walk") == 4, "Original Idle and Walk frames reused")
	check(is_equal_approx(sprite.pixel_size * 262.0, 1.9), "Sprite canvas height is 1.9 m")
	check(sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED and not sprite.no_depth_test, "Camera-facing billboard and wall depth occlusion enabled")
	var collider: CollisionShape3D = player.get_node("CollisionShape3D")
	check(is_equal_approx(collider.shape.height, 1.9) and is_equal_approx(collider.shape.radius, 0.26125), "Capsule resized proportionally to 1.9 m")
	check(is_equal_approx(collider.position.y - collider.shape.height * 0.5, 0.0), "Capsule feet remain at floor baseline")
	check(is_equal_approx(sprite.position.y - 0.95, 0.0), "Sprite feet remain anchored")
	check(world.find_children("*", "Camera3D", true, false).size() == 1, "Only the original camera remains")
	var camera: Camera3D = world.get_node("Camera3D")
	check(camera.position.is_equal_approx(Vector3(5.6, 16.4, 13.6)) and camera.projection == Camera3D.PROJECTION_PERSPECTIVE and is_equal_approx(camera.fov, 35.0), "Symmetrical perspective camera settings configured")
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
	# Drive the actual capsule through each opening, both directions. No teleport across walls.
	player.set_physics_process(false)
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
	player.set_physics_process(true)
	await place(Vector3(5.6, 0.05, -3.5))
	if "--capture" in OS.get_cmdline_user_args():
		await frames(15)
		# Force a frame even when a validation window was launched hidden.
		RenderingServer.force_draw()
		var capture_path := "res://scenes/tests/.runtime/hd2d_preview.png"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/tests/.runtime"))
		check(root.get_texture().get_image().save_png(capture_path) == OK, "Rendered preview saved")
		await place(Vector3(5.6, 0.05, -0.4))
		RenderingServer.force_draw()
		check(root.get_texture().get_image().save_png("res://scenes/tests/.runtime/hd2d_occlusion.png") == OK, "Front-wall occlusion preview saved")
	print("HD2D RESULT: ", failures, " failures")
	quit(0 if failures == 0 else 1)
