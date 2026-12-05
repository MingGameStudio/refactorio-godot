class_name SmartCrate
extends "res://scripts/logistics/CarryableItem3D.gd"
## One material type per crate. Transfers return the quantity actually moved.
signal contents_changed
@export var capacity: int = 6:
	set(value):
		capacity = maxi(maxi(1, value), quantity)
@export var quantity: int = 0:
	set(value):
		quantity = clampi(value, 0, capacity)
		contents_changed.emit()
# Compatibility for existing raw-material callers.
var cell_count: int:
	get: return quantity if item_kind == &"raw_cells" else 0
	set(value): quantity = value
var dock: Node3D

func configure(kind: StringName, limit: int, count: int = 0) -> bool:
	if not is_empty() or limit <= 0 or count < 0 or count > limit or kind == &"":
		return false
	item_kind = kind
	capacity = limit
	quantity = count
	return true

func is_empty() -> bool:
	return quantity == 0

func is_full() -> bool:
	return quantity >= capacity

func add_material(kind: StringName, count: int = 1) -> int:
	if kind != item_kind or count <= 0:
		return 0
	var added := mini(count, capacity - quantity)
	quantity += added
	return added

func take_material(kind: StringName, count: int = 1) -> int:
	if kind != item_kind or count <= 0:
		return 0
	var taken := mini(count, quantity)
	quantity -= taken
	return taken

func pickup_prompt() -> String:
	var material := "电芯" if item_kind == &"raw_cells" else "电池组"
	return "E  拾取智能物流箱（%s %d/%d）" % [material, quantity, capacity]

func attach_to(player: Node3D, anchor: Marker3D) -> void:
	if holder != null:
		return
	if is_instance_valid(dock):
		dock.crate = null
		dock = null
	super.attach_to(player, anchor)

func _physics_process(_delta: float) -> void:
	if holder != null or not is_instance_valid(dock):
		return
	var belt = dock.belt
	if dock.is_input:
		if not is_empty() and belt.try_insert(item_kind, order_id):
			take_material(item_kind)
	elif belt.is_at_end() and belt.item_kind == item_kind and not is_full():
		if not order_id.is_empty() and order_id != belt.order_id:
			return
		order_id = belt.order_id
		if add_material(belt.item_kind) == 1:
			belt.remove_item()
