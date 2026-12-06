extends Node3D
## Debug only: no collision shapes, input capture or changes to scene objects.
const TYPE_NAMES := ["VOID", "FLOOR", "EDGE", "BLOCKED"]
const TYPE_COLORS := [Color(0.4, 0.4, 0.4, 0.35), Color(0.15, 0.95, 1.0, 0.7),
	Color(1.0, 0.7, 0.15, 0.85), Color(1.0, 0.2, 0.3, 0.85)]
var grid: Node
var _geometry: Node3D
var _hud: CanvasLayer
var _status: Label
var _hover: MeshInstance3D
var _dirty := true
var _hover_cell := Vector2i(-1, -1)

func _ready() -> void:
	grid = get_parent()
	top_level = true
	global_transform = Transform3D.IDENTITY
	grid.cell_changed.connect(_on_cell_changed)
	grid.grid_rebuilt.connect(_on_grid_rebuilt)
	_geometry = Node3D.new()
	add_child(_geometry)
	_hud = CanvasLayer.new()
	_hud.layer = 30
	add_child(_hud)
	_status = Label.new()
	_status.position = Vector2(16, 16)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_theme_font_size_override("font_size", 18)
	_status.add_theme_color_override("font_color", Color(0.7, 1, 1))
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 5)
	_hud.add_child(_status)
	_hover = MeshInstance3D.new()
	_hover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hover)
	set_enabled(grid.debug_visible)

func set_enabled(enabled: bool) -> void:
	visible = enabled
	_hud.visible = enabled
	set_process(enabled)
	if enabled and _dirty:
		_rebuild()

func _on_cell_changed(_cell: Vector2i) -> void:
	_dirty = true

func _on_grid_rebuilt() -> void:
	_dirty = true

func _material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _line(mesh: ImmediateMesh, a: Vector3, b: Vector3, color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(a)
	mesh.surface_add_vertex(b)

func _outline(mesh: ImmediateMesh, rect: Rect2, height: float, color: Color) -> void:
	var a := Vector3(rect.position.x, height, rect.position.y)
	var b := Vector3(rect.end.x, height, rect.position.y)
	var c := Vector3(rect.end.x, height, rect.end.y)
	var d := Vector3(rect.position.x, height, rect.end.y)
	_line(mesh, a, b, color)
	_line(mesh, b, c, color)
	_line(mesh, c, d, color)
	_line(mesh, d, a, color)

func _rebuild() -> void:
	for child in _geometry.get_children():
		_geometry.remove_child(child)
		child.queue_free()
	_dirty = false
	_hover_cell = Vector2i(-1, -1)
	if not grid.is_configuration_valid():
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, _material())
	var height: float = grid.grid_origin.y + 0.012
	for z in grid.grid_size.y:
		for x in grid.grid_size.x:
			var cell := Vector2i(x, z)
			var type: int = grid.get_cell_type(cell)
			var occupied: bool = grid.is_occupied(cell)
			var color: Color = Color(1, 0.35, 0.9) if occupied else TYPE_COLORS[type]
			_outline(mesh, grid.get_cell_rect(cell), height, color)
			if type == 0:
				continue
			var label := Label3D.new()
			label.text = "%d,%d" % [x, z]
			if occupied:
				label.text += "\nL:" + str(grid.get_column(cell).keys())
			label.font_size = 24
			label.pixel_size = 0.006
			label.outline_size = 4
			label.modulate = color
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = false
			label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_geometry.add_child(label)
			label.position = grid.get_cell_center(cell) + Vector3.UP * 0.03
	var extent := Rect2(Vector2(grid.grid_origin.x, grid.grid_origin.z), Vector2(grid.grid_size) * grid.cell_size)
	_outline(mesh, extent, height + 0.002, Color(1, 0.25, 0.15))
	mesh.surface_end()
	var lines := MeshInstance3D.new()
	lines.mesh = mesh
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_geometry.add_child(lines)

func _process(_delta: float) -> void:
	if _dirty:
		_rebuild()
	_status.text = "WorkshopGrid [%s]  tile %.2fm  %s\nCyan: floor | Gold: edge | Grey: void | Red: blocked/bounds | Pink: occupied" % [
		OS.get_keycode_string(grid.debug_key), grid.cell_size, grid.grid_size]
	var camera := get_viewport().get_camera_3d()
	_hover.hide()
	if camera == null or not grid.is_configuration_valid():
		return
	var mouse := get_viewport().get_mouse_position()
	var point: Variant = Plane(Vector3.UP, grid.grid_origin.y).intersects_ray(
		camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if point == null:
		return
	var cell: Vector2i = grid.world_to_cell(point)
	_status.text += "\nXZ (%.2f, %.2f)  cell %s  %s  layers %s" % [
		point.x, point.z, cell, TYPE_NAMES[grid.get_cell_type(cell)] if grid.contains_cell(cell) else "OUTSIDE", grid.get_column(cell)]
	if not grid.contains_cell(cell):
		return
	if cell == _hover_cell:
		_hover.show()
		return
	_hover_cell = cell
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, _material())
	_outline(mesh, grid.get_cell_rect(cell).grow(-0.015), grid.grid_origin.y + 0.025, Color.WHITE)
	mesh.surface_end()
	_hover.mesh = mesh
	_hover.show()
