extends Marker3D
signal crate_placed(value: SmartCrate)
## Placement marker only: no feeder/packer model or inventory. SmartCrate owns
## the automatic transfer, with direction determined by this belt endpoint.
@export var is_input: bool = true
@export var belt_path: NodePath
@export var interaction_radius: float = 1.3
@export var crate_capacity: int = 6
var crate: SmartCrate
@onready var belt: Node3D = get_node(belt_path)
@onready var prompt: Label3D = $PromptLabel

func _ready() -> void:
	add_to_group(&"hd2d_interactables")
	for child in get_children():
		if child is SmartCrate:
			register_crate(child)

func register_crate(value: SmartCrate) -> void:
	crate = value
	crate.dock = self
	crate.set_deployed(true)
	crate_placed.emit(crate)

func can_interact(player: Node3D) -> bool:
	if is_instance_valid(crate) or not player.is_carrying() or is_instance_valid(player.interaction_modal):
		return false
	var held = player.carried_item
	if not held is SmartCrate or (not held.is_empty() and held.item_kind != belt.accepted_kind):
		return false
	if player.global_position.distance_squared_to(global_position) > interaction_radius * interaction_radius:
		return false
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 0.4, global_position + Vector3.UP * 0.2, 1, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func interact(player: Node3D) -> bool:
	if not can_interact(player):
		return false
	if player.carried_item.is_empty():
		player.carried_item.configure(belt.accepted_kind, crate_capacity)
		player.carried_item.order_id = ""
	register_crate(player.release_carried_item(self, global_transform))
	return true

func _process(_delta: float) -> void:
	prompt.hide()
	for player in get_tree().get_nodes_in_group(&"hd2d_players"):
		if can_interact(player):
			prompt.text = "E  放置智能物流箱（自动上料）" if is_input else "E  放置智能物流箱（自动装箱）"
			prompt.show()
