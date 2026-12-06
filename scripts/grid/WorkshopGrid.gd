class_name WorkshopGrid
extends Node
## World-aligned logical XZ grid. No physics, placement or gameplay side effects.
signal cell_changed(cell: Vector2i)
signal grid_rebuilt
enum CellType { VOID, FLOOR, EDGE, BLOCKED }

@export var grid_origin := Vector3(-5.95, 0.0, -13.6)
@export_range(0.01, 10.0, 0.01) var cell_size: float = 0.85
@export var grid_size := Vector2i(27, 17)
## Optional world-XZ floor outline. Empty means all cells are FLOOR.
@export var floor_outline := PackedVector2Array()
@export var debug_visible: bool = false
@export var debug_key: Key = KEY_G

var _types: Dictionary = {}
## Sparse columns: Vector2i -> {nonnegative layer index: stable owner StringName}.
## Layers are logical slots, not fixed world heights or a stacking simulation.
var _columns: Dictionary = {}

func _ready() -> void:
	rebuild_cell_types()
	var debug := Node3D.new()
	debug.name = "DebugView"
	debug.set_script(preload("res://scripts/grid/WorkshopGridDebug.gd"))
	add_child(debug)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == debug_key:
		set_debug_visible(not debug_visible)
		get_viewport().set_input_as_handled()

func set_debug_visible(value: bool) -> void:
	debug_visible = value
	if has_node("DebugView"):
		$DebugView.set_enabled(value)

func is_configuration_valid() -> bool:
	return cell_size > 0.0 and is_finite(cell_size) and grid_size.x > 0 and grid_size.y > 0 and grid_origin.is_finite()

## Runtime reconfiguration is rejected while reservations exist.
func configure(origin: Vector3, size: float, extent: Vector2i) -> bool:
	if not _columns.is_empty() or not origin.is_finite() or not is_finite(size) or size <= 0.0 or extent.x <= 0 or extent.y <= 0:
		return false
	grid_origin = origin
	cell_size = size
	grid_size = extent
	rebuild_cell_types()
	return true

## floor(), not truncation: points before the origin return negative cells.
## Bounds are half-open: minimum included, maximum excluded. Y is ignored.
func world_to_cell(world_position: Vector3) -> Vector2i:
	if not is_configuration_valid() or not world_position.is_finite():
		return Vector2i(-1, -1)
	var offset := (world_position - grid_origin) / cell_size
	# Vector3 stores float32: restore exact grout coordinates after subtraction.
	if absf(offset.x - roundf(offset.x)) < 0.00001:
		offset.x = roundf(offset.x)
	if absf(offset.z - roundf(offset.z)) < 0.00001:
		offset.z = roundf(offset.z)
	return Vector2i(floori(offset.x), floori(offset.z))

func cell_to_world(cell: Vector2i, height_offset: float = 0.0) -> Vector3:
	return grid_origin + Vector3((cell.x + 0.5) * cell_size, height_offset, (cell.y + 0.5) * cell_size)

func get_cell_center(cell: Vector2i, height_offset: float = 0.0) -> Vector3:
	return cell_to_world(cell, height_offset)

func get_cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(grid_origin.x, grid_origin.z) + Vector2(cell) * cell_size, Vector2.ONE * cell_size)

func contains_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y

func contains_world(position: Vector3) -> bool:
	if not is_configuration_valid() or not position.is_finite():
		return false
	var end := grid_origin + Vector3(grid_size.x * cell_size, 0, grid_size.y * cell_size)
	return position.x >= grid_origin.x and position.z >= grid_origin.z and (
		position.x < end.x and position.z < end.z)

func get_cell_type(cell: Vector2i) -> CellType:
	return _types.get(cell, CellType.VOID) if contains_cell(cell) else CellType.VOID

func set_cell_type(cell: Vector2i, type: CellType) -> bool:
	if not contains_cell(cell) or type < CellType.VOID or type > CellType.BLOCKED:
		return false
	if is_occupied(cell) and type != CellType.FLOOR:
		return false
	_types[cell] = type
	cell_changed.emit(cell)
	return true

## FLOOR describes floor coverage, not physical walkability under machinery.
func can_occupy(cell: Vector2i, layer: int = 0) -> bool:
	return layer >= 0 and get_cell_type(cell) == CellType.FLOOR and not is_occupied(cell, layer)

## layer=-1 queries the entire column; nonnegative values query one layer.
func is_occupied(cell: Vector2i, layer: int = -1) -> bool:
	if not contains_cell(cell) or not _columns.has(cell):
		return false
	return not _columns[cell].is_empty() if layer == -1 else _columns[cell].has(layer)

func get_occupant(cell: Vector2i, layer: int = 0) -> StringName:
	return _columns.get(cell, {}).get(layer, &"")

func get_column(cell: Vector2i) -> Dictionary:
	return _columns.get(cell, {}).duplicate(true)

func occupy(cell: Vector2i, owner_id: StringName, layer: int = 0) -> bool:
	if owner_id == &"" or not can_occupy(cell, layer):
		return false
	if not _columns.has(cell):
		_columns[cell] = {}
	_columns[cell][layer] = owner_id
	cell_changed.emit(cell)
	return true

func release(cell: Vector2i, owner_id: StringName, layer: int = 0) -> bool:
	if owner_id == &"" or get_occupant(cell, layer) != owner_id:
		return false
	_columns[cell].erase(layer)
	if _columns[cell].is_empty():
		_columns.erase(cell)
	cell_changed.emit(cell)
	return true

func clear_occupancy() -> void:
	var cells := _columns.keys()
	_columns.clear()
	for cell in cells:
		cell_changed.emit(cell)

## Explicit reset of classification; never discard occupied columns.
func rebuild_cell_types() -> bool:
	if not is_configuration_valid() or not _columns.is_empty():
		return false
	_types.clear()
	for z in grid_size.y:
		for x in grid_size.x:
			var cell := Vector2i(x, z)
			_types[cell] = _classify(cell)
	grid_rebuilt.emit()
	return true

func _classify(cell: Vector2i) -> CellType:
	if floor_outline.is_empty():
		return CellType.FLOOR
	var rect := get_cell_rect(cell)
	var corners := PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0),
		rect.end, rect.position + Vector2(0, rect.size.y)])
	var area := 0.0
	for polygon in Geometry2D.intersect_polygons(corners, floor_outline):
		var signed_area := 0.0
		for i in polygon.size():
			signed_area += polygon[i].cross(polygon[(i + 1) % polygon.size()])
		area += absf(signed_area) * 0.5
	if area < 0.00001:
		return CellType.VOID
	return CellType.FLOOR if absf(area - cell_size * cell_size) < 0.0001 else CellType.EDGE
