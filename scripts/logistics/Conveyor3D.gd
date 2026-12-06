extends Node3D
## A single occupied belt segment on the existing welder model. A blocked end
## keeps its item; only a successful receiver may remove it.
@export var accepted_kind: StringName = &"raw_cells"
@export var start: Vector3
@export var end: Vector3
@export var travel_time: float = 0.8
var item_kind: StringName = &""
var order_id: String = ""
var progress: float = 0.0
const CELL_MODEL: PackedScene = preload("res://assets/models/items/BatteryCell.glb")
const PACK_MODEL: PackedScene = preload("res://assets/models/items/BatteryPack.glb")
var visual: Node3D

func _ready() -> void:
	# Models are authored at belt scale, Y-up with their origin on the bottom.
	visual = (CELL_MODEL if accepted_kind == &"raw_cells" else PACK_MODEL).instantiate()
	visual.name = "ItemVisual"
	visual.hide()
	add_child(visual)

func try_insert(kind: StringName, source_order: String) -> bool:
	if item_kind != &"" or kind != accepted_kind:
		return false
	item_kind = kind
	order_id = source_order
	progress = 0.0
	visual.position = start
	visual.show()
	return true

func is_at_end() -> bool:
	return item_kind != &"" and progress >= 1.0

func remove_item() -> void:
	item_kind = &""
	order_id = ""
	progress = 0.0
	visual.hide()

func _physics_process(delta: float) -> void:
	if item_kind == &"":
		return
	progress = minf(1.0, progress + delta / maxf(0.01, travel_time))
	visual.position = start.lerp(end, progress)
