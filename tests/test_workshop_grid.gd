extends SceneTree
const Grid = preload("res://scripts/grid/WorkshopGrid.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func toggle() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_G
	event.pressed = true
	root.push_input(event)
	event = InputEventKey.new()
	event.physical_keycode = KEY_G
	root.push_input(event)
func run() -> void:
	var world = load("res://scenes/main/HD2DVisualTest.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await process_frame
	var grid = world.get_node("WorkshopGrid")
	var welder = world.get_node("SpotWelder3DTest")
	var delivery = world.get_node("RawMaterialDelivery3D")
	for anchor in [welder.get_node("InputDock"), welder.get_node("OutputDock"), delivery, delivery.get_node("SpawnPoint"), welder.get_node("OutputDock/SmartCrate")]:
		var position: Vector3 = anchor.global_position
		var center: Vector3 = grid.get_cell_center(grid.world_to_cell(position))
		check(Vector2(position.x, position.z).distance_to(Vector2(center.x, center.z)) < 0.00001, "Logistics anchor centered on tile: " + str(anchor.name))
		check(grid.get_cell_type(grid.world_to_cell(position)) == Grid.CellType.FLOOR, "Logistics anchor lies on complete floor tile")
	var pad_size: Vector3 = delivery.get_node("Pad").mesh.size
	check(is_equal_approx(pad_size.x, grid.cell_size) and is_equal_approx(pad_size.z, grid.cell_size), "Delivery platform occupies exactly one tile")
	check(welder.position.is_equal_approx(Vector3(4.675, 0, -4.8)), "Welder only shifts slightly right")
	var material = load("res://assets/materials/workshop/WorkshopFloor.tres")
	check(is_equal_approx(grid.cell_size, material.get_shader_parameter("tile_size")), "Logical spacing equals actual floor shader tile size")
	check(is_equal_approx(grid.grid_origin.x / grid.cell_size, -7.0) and is_equal_approx(grid.grid_origin.z / grid.cell_size, -16.0), "Origin lies on world-space grout intersections")
	var floor_mesh = world.get_node("Apartment").find_child("Floor_1700_ContinuousSlab", true, false)
	var bounds: AABB = floor_mesh.global_transform * floor_mesh.get_aabb()
	check(bounds.position.is_equal_approx(Vector3(-5.3, -0.2, -13.5)) and bounds.size.is_equal_approx(Vector3(21.8, 0.2, 13.6)), "Audited slab world bounds unchanged")
	check(is_zero_approx(bounds.end.y - grid.grid_origin.y), "Grid rests on actual slab top")
	var vertices: PackedVector3Array = floor_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for point in grid.floor_outline:
		var found := false
		for vertex in vertices:
			var at: Vector3 = floor_mesh.global_transform * vertex
			if at.distance_to(Vector3(point.x, 0, point.y)) < 0.0001:
				found = true
		check(found, "Floor mask corner matches model vertex: " + str(point))
	for z in grid.grid_size.y:
		for x in grid.grid_size.x:
			var cell := Vector2i(x, z)
			var center: Vector3 = grid.get_cell_center(cell)
			check(grid.world_to_cell(center) == cell, "All cell centers round trip")
			check(grid.world_to_cell(center + Vector3.UP * 5) == cell, "XZ cell independent of stack height")
			var tile := Vector2i(floori(center.x / 0.85), floori(center.z / 0.85))
			check(tile == cell + Vector2i(-7, -16), "Cell corresponds one-to-one with shader tile")
			var corner: Vector2 = grid.get_cell_rect(cell).position
			check(grid.world_to_cell(Vector3(corner.x, 0, corner.y)) == cell, "Exact grout intersection maps to positive-side cell")
			check(grid.world_to_cell(Vector3(corner.x - 0.0001, 0, corner.y - 0.0001)) == cell - Vector2i.ONE, "Points just before grout remain in previous cell")
	check(grid.world_to_cell(grid.grid_origin - Vector3(0.001, 0, 0.001)) == Vector2i(-1, -1), "Negative coordinates use floor rather than truncation")
	check(grid.contains_world(grid.grid_origin), "Minimum boundary included")
	check(not grid.contains_world(grid.grid_origin + Vector3(grid.grid_size.x * grid.cell_size, 0, 0)), "Maximum X boundary excluded")
	check(not grid.contains_world(grid.grid_origin + Vector3(0, 0, grid.grid_size.y * grid.cell_size)), "Maximum Z boundary excluded")
	var end: Vector3 = grid.grid_origin + Vector3(grid.grid_size.x * grid.cell_size, 0, grid.grid_size.y * grid.cell_size)
	check(grid.world_to_cell(end) == grid.grid_size, "Maximum corner converts to out-of-bounds coordinates")
	check(not grid.contains_cell(Vector2i(-1, 0)) and not grid.contains_cell(grid.grid_size), "Out of range cell rejected")
	check(grid.get_cell_type(grid.world_to_cell(Vector3(-3, 0, -10))) == Grid.CellType.VOID, "Concave missing part of slab is VOID")
	check(grid.get_cell_type(Vector2i(0, 12)) == Grid.CellType.EDGE, "Partial outer tile classified as EDGE")
	var cell: Vector2i = grid.world_to_cell(Vector3(5.6, 0, -3))
	check(grid.get_cell_type(cell) == Grid.CellType.FLOOR, "Workshop full tile is FLOOR")
	check(grid.occupy(cell, &"crate_a", 0) and grid.occupy(cell, &"crate_b", 2), "Independent layer slots in same column")
	check(grid.is_occupied(cell) and grid.is_occupied(cell, 2) and not grid.is_occupied(cell, 1), "Column and layer occupancy queries")
	check(not grid.occupy(cell, &"other", 0), "Never overwrite another owner")
	check(not grid.release(cell, &"other", 0), "Wrong owner cannot release slot")
	check(not grid.occupy(Vector2i(-1, 0), &"a") and not grid.occupy(cell, &"a", -1), "Reject invalid cell and layer")
	check(not grid.occupy(Vector2i(0, 12), &"a"), "Partial edge tiles are not reservable")
	var copy: Dictionary = grid.get_column(cell)
	copy.clear()
	check(grid.get_occupant(cell, 2) == &"crate_b", "Returned column is an isolated snapshot")
	check(not grid.configure(Vector3.ZERO, 1, Vector2i(2, 2)), "Reconfiguration cannot discard occupied data")
	check(not grid.set_cell_type(cell, Grid.CellType.BLOCKED), "Cannot block occupied column")
	check(grid.release(cell, &"crate_a", 0) and grid.is_occupied(cell, 2), "Removing one layer preserves the others")
	grid.clear_occupancy()
	check(grid.set_cell_type(cell, Grid.CellType.BLOCKED) and not grid.can_occupy(cell), "Cell type controls reservation eligibility")
	grid.rebuild_cell_types()
	var objects := [world.get_node("SpotWelder3DTest"), world.get_node("RawMaterialDelivery3D"), world.get_node("SpotWelder3DTest/OutputDock/SmartCrate")]
	var transforms: Array[Transform3D] = []
	for object in objects:
		transforms.append(object.global_transform)
	check(not grid.debug_visible and not grid.get_node("DebugView").visible, "Debug hidden by default")
	toggle()
	await process_frame
	check(grid.debug_visible and grid.get_node("DebugView").visible, "G shows debug overlay")
	check(grid.find_children("*", "CollisionObject3D", true, false).is_empty(), "Grid introduces no physics bodies")
	if "--capture" in OS.get_cmdline_user_args():
		delivery.supply_order(world.get_node("XuZhixia3D").available_order)
		var raw = delivery.get_node("Supplies").get_child(0)
		check(raw.global_position.is_equal_approx(delivery.get_node("SpawnPoint").global_position), "Spawned supply inherits aligned anchor")
		world.get_node("Player3DTest").position = Vector3(5.6, 0.04, -2.4)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tests/.runtime/workshop_grid.png")
	toggle()
	await process_frame
	check(not grid.debug_visible and not grid.get_node("DebugView").is_processing(), "G hides and stops debug processing")
	for i in objects.size():
		check(objects[i].global_transform == transforms[i], "Debug and data APIs never reposition gameplay objects")
	var standalone = Grid.new()
	check(standalone.configure(Vector3(2, 3, -4), 1.25, Vector2i(3, 2)), "Grid configuration works without workshop scene")
	check(standalone.get_cell_center(Vector2i(1, 1), 0.5).is_equal_approx(Vector3(3.875, 3.5, -2.125)), "Center query supports explicit height offsets")
	check(not standalone.configure(Vector3.ZERO, 0, Vector2i(2, 2)), "Reject zero cell size")
	standalone.free()
	print("WORKSHOP GRID RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
