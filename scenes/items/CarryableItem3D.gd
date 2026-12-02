extends StaticBody3D
## Generic single-slot carryable: replace Visual and CollisionShape3D for other goods.
signal picked_up(player: Node3D)
@export var item_kind: StringName = &"raw_cells"
@export var cell_count: int = 0
@export var order_id: String = ""
@export var display_name: String = "原料箱"
var holder: Node3D
var _ground_layer: int
var _ground_mask: int
var _ground_shadow_modes: Dictionary = {}
@onready var interaction_area: Area3D = $InteractionArea
@onready var prompt: Label3D = $PromptLabel
@onready var collider: CollisionShape3D = $CollisionShape3D

func _ready() -> void:
	_ground_layer = collision_layer
	_ground_mask = collision_mask
	add_to_group(&"hd2d_interactables")

func can_interact(player: Node3D) -> bool:
	return holder == null and interaction_area.overlaps_body(player) and player.has_method("can_pickup_item") and player.can_pickup_item(self)

func interact(player: Node3D) -> bool:
	return can_interact(player) and player.pickup_item(self)

func _process(_delta: float) -> void:
	prompt.visible = false
	if holder != null:
		return
	for body in interaction_area.get_overlapping_bodies():
		if can_interact(body):
			prompt.text = "E  拾取%s" % display_name
			if item_kind == &"raw_cells":
				prompt.text += "（%d 电芯）" % cell_count
			prompt.show()
			break

func attach_to(player: Node3D, anchor: Marker3D) -> void:
	if holder != null:
		return
	# Preserve each descendant's exact mode, including OFF and DOUBLE_SIDED.
	for geometry in find_children("*", "GeometryInstance3D", true, false):
		_ground_shadow_modes[geometry] = geometry.cast_shadow
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder = player
	collision_layer = 0
	collision_mask = 0
	interaction_area.set_deferred("monitoring", false)
	prompt.hide()
	reparent(anchor)
	transform = Transform3D.IDENTITY
	picked_up.emit(player)

func detach_to(destination: Node, placement: Transform3D) -> void:
	reparent(destination)
	global_transform = placement
	holder = null
	collision_layer = _ground_layer
	collision_mask = _ground_mask
	interaction_area.set_deferred("monitoring", true)
	for geometry in _ground_shadow_modes:
		if is_instance_valid(geometry):
			geometry.cast_shadow = _ground_shadow_modes[geometry]
	_ground_shadow_modes.clear()
