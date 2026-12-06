extends SceneTree
## Import, placement and visibility regression; --capture also checks the game camera.
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func capture(filename: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://tests/.runtime/" + filename)
func run() -> void:
	var world = load("res://scenes/main/HD2DVisualTest.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await process_frame
	var welder = world.get_node("SpotWelder3DTest")
	# Keep the player clear of the output so captures expose both belt items.
	world.get_node("Player3DTest").position = Vector3(5.6, 0.04, -2)
	await physics_frame
	await process_frame
	welder.set_physics_process(false)
	welder.get_node("OutputDock").set_physics_process(false)
	var belts = [welder.input_belt, welder.output_belt]
	for belt in belts:
		belt.set_physics_process(false)
		check(not belt.visual.visible, "Empty belt hides the model")
		check(belt.try_insert(belt.accepted_kind, "visual-check"), "Insert model")
		check(not belt.try_insert(belt.accepted_kind, "duplicate"), "Occupied belt rejects duplicates")
		var meshes = belt.visual.find_children("*", "MeshInstance3D", true, false)
		if belt.visual is MeshInstance3D:
			meshes.append(belt.visual)
		check(meshes.size() == 1, "Asset contains exactly one mesh and no unrelated scene geometry")
		check(belt.visual.find_children("*", "Sprite3D", true, false).is_empty(), "No sprite fallback")
		for mesh in meshes:
			var bounds: AABB = mesh.mesh.get_aabb()
			var local: Transform3D = belt.visual.global_transform.affine_inverse() * mesh.global_transform
			bounds = local * bounds
			check(absf(bounds.position.y) < 0.001, "Origin rests on the bottom")
			check(bounds.size.y > 0.2 and bounds.size.y < 0.36, "Correct imported upright height")
			check(bounds.size.x < 0.33 and bounds.size.z < 0.26, "Footprint fits belt")
			for point in [belt.start, belt.end]:
				var placed := AABB(bounds.position + point, bounds.size)
				check(placed.position.y > 0.5575 and placed.position.y < 0.568, "Clears belt slats without floating")
				check(placed.position.x >= -1.375 and placed.end.x <= 1.375, "Stays on belt at both endpoints")
				check(placed.position.z > -0.2807 and placed.end.z < 0.3693, "Clears side rails")
		belt._physics_process(belt.travel_time)
		check(belt.is_at_end() and belt.visual.visible, "Blocked item remains visible at endpoint")
		check(belt.visual.position.is_equal_approx(belt.end), "Model follows transport")
	if "--capture" in OS.get_cmdline_user_args():
		world.set_screenshot_mode(true)
		await capture("production_items_game.png")
		var camera = world.get_node("Camera3D")
		var direction: Vector3 = camera.global_basis.z
		camera.global_position = welder.global_position + Vector3(0, 0.6, 0) + direction * 5.5
		await capture("production_items_close.png")
		for belt in belts:
			belt.visual.position = belt.start
		await capture("production_items_start.png")
	for belt in belts:
		belt.remove_item()
		check(not belt.visual.visible and belt.item_kind == &"", "Removal hides and clears item")
	print("PRODUCTION ITEMS RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
