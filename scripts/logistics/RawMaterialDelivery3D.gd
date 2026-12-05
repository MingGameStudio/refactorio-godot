extends Node3D
## One accepted order ID -> one supply, even after its crate is picked up/freed.
signal materials_delivered(crate: Node3D)
@export var crate_scene: PackedScene = preload("res://scenes/logistics/SmartCrate.tscn")
var supplied_orders: Dictionary = {}

func supply_order(order: Resource) -> void:
	if order == null or order.order_id.is_empty() or supplied_orders.has(order.order_id):
		return
	var count: int = order.required_cell_count()
	if count <= 0:
		return
	var crate = crate_scene.instantiate()
	crate.order_id = order.order_id
	if not crate.configure(&"raw_cells", count, count):
		crate.free()
		return
	supplied_orders[order.order_id] = true
	$Supplies.add_child(crate)
	crate.global_transform = $SpawnPoint.global_transform
	materials_delivered.emit(crate)
