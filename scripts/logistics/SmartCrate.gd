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
@export_range(0.05, 1.0, 0.01) var deployment_duration: float = 0.22
var _deployment_tween: Tween
var _extension: float = 0.0
var _pickup_pending: bool = false
var _moving_parts: Array[Node3D] = []
var _closed_positions: Array[Vector3] = []
const PART_TRAVEL := [0.70, 0.70, 0.28, 0.70]

func _ready() -> void:
	super._ready()
	# Each deployed box has its own collision height, matching its moving lid.
	collider.shape = collider.shape.duplicate()
	var model := get_node("Visual/Model")
	for part_name in ["LidAssembly", "UpperSleeve", "LowerSleeve", "TransferPlatform"]:
		var part := model.find_child(part_name, true, false) as Node3D
		_moving_parts.append(part)
		_closed_positions.append(part.position)

func set_deployed(deployed: bool) -> void:
	# Interrupting a tween preserves the current pose, including during reparenting.
	if _deployment_tween != null:
		_deployment_tween.kill()
	var target := 1.0 if deployed else 0.0
	_deployment_tween = create_tween()
	_deployment_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_deployment_tween.tween_method(_apply_extension, _extension, target,
		maxf(0.01, deployment_duration * absf(target - _extension)))

func _apply_extension(value: float) -> void:
	_extension = value
	var height := 0.5112 + 0.42 * value
	(collider.shape as BoxShape3D).size.y = height
	collider.position.y = height * 0.5
	for i in _moving_parts.size():
		_moving_parts[i].position = _closed_positions[i] + Vector3.UP * PART_TRAVEL[i] * value

func is_step_surface_ready() -> bool:
	return holder == null and not _pickup_pending and collision_layer != 0 and (
		_deployment_tween == null or not _deployment_tween.is_running())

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

func can_interact(player: Node3D) -> bool:
	return not _pickup_pending and super.can_interact(player)

func prepare_pickup(player: Node3D) -> bool:
	if _extension <= 0.0:
		return false
	_pickup_pending = true
	set_deployed(false)
	_deployment_tween.finished.connect(_finish_pickup.bind(player), CONNECT_ONE_SHOT)
	return true

func _finish_pickup(player: Node3D) -> void:
	_pickup_pending = false
	# Recheck distance, obstructions and free hands after the closing animation.
	if is_instance_valid(player) and player.pickup_item(self):
		return
	if is_instance_valid(dock):
		set_deployed(true)

func attach_to(player: Node3D, anchor: Marker3D) -> void:
	if holder != null:
		return
	if is_instance_valid(dock):
		dock.crate = null
		dock = null
	set_deployed(false)
	super.attach_to(player, anchor)

func _physics_process(_delta: float) -> void:
	if _pickup_pending or holder != null or not is_instance_valid(dock) or _extension < 1.0:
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
