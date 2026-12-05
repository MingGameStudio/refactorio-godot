extends "res://scripts/characters/Player3DTest.gd"
## Stationary HD-2D NPC. Inherits sprite sizing, collider, and ground shadow.
## Publishes and settles the accepted order using the carried SmartCrate.

@export_range(0.1, 0.5, 0.01) var body_collision_radius: float = 0.22
signal interacted
signal order_accepted(order: Resource)
signal order_completed(order: Resource)
var order_delivered: bool = false
@export var available_order: Resource = preload("res://scenes/ui/task_order/BatteryOrder.tres")
var has_accepted_order: bool = false
var order_ui: CanvasLayer

@onready var interaction_area: Area3D = $InteractionArea
@onready var prompt_label: Label3D = $PromptLabel

const TASK_MARKER_HEIGHT_RATIO: float = 0.22
const TASK_MARKER_GAP_RATIO: float = 0.08
const TASK_MARKER_AMPLITUDE_RATIO: float = 0.03
const TASK_MARKER_PERIOD: float = 1.5

var _task_marker_time: float = 0.0
var _task_marker_base_y: float
var _task_marker_amplitude: float
@onready var task_marker: Sprite3D = $TaskMarker

func _ready() -> void:
	super._ready()
	remove_from_group(&"hd2d_players")
	# This NPC shares the visual base, but only the player handles E input.
	set_process_unhandled_input(false)
	add_to_group(&"hd2d_interactables")
	interaction_area.body_entered.connect(_on_interaction_range_changed)
	interaction_area.body_exited.connect(_on_interaction_range_changed)
	prompt_label.hide()
	order_ui = preload("res://scenes/ui/task_order/TaskOrderUI.tscn").instantiate()
	add_child(order_ui)
	order_ui.accepted.connect(_on_order_accepted)
	order_ui.cancelled.connect(_refresh_prompt)
	# Resize a private mesh: the ground projection resets the shadow transform.
	var shadow_mesh := contact_shadow.mesh.duplicate() as PlaneMesh
	shadow_mesh.size *= visual_scale / 1.2
	contact_shadow.mesh = shadow_mesh
	# Use the torso/feet footprint for close approaches, rather than the full
	# animation width (hair and arms). Keep the player's wall clearance intact.
	var collider: CollisionShape3D = $CollisionShape3D
	(collider.shape as CapsuleShape3D).radius = body_collision_radius
	var visual_height := CHARACTER_HEIGHT * visual_scale * vertical_stretch
	var marker_height := visual_height * TASK_MARKER_HEIGHT_RATIO
	task_marker.pixel_size = marker_height / task_marker.texture.get_height()
	_task_marker_base_y = visual_height * (1.0 + TASK_MARKER_GAP_RATIO) + marker_height * 0.5
	_task_marker_amplitude = visual_height * TASK_MARKER_AMPLITUDE_RATIO
	task_marker.position.y = _task_marker_base_y

func _process(delta: float) -> void:
	_refresh_prompt()
	# Only translate the sibling marker; Idle frames and sprite mirroring cannot
	# affect it. Wrapping time keeps the sine continuous during long sessions.
	_task_marker_time = fposmod(_task_marker_time + delta, TASK_MARKER_PERIOD)
	task_marker.position.y = _task_marker_base_y + sin(_task_marker_time * TAU / TASK_MARKER_PERIOD) * _task_marker_amplitude

func can_interact(player: Node3D) -> bool:
	return not order_ui.is_open and interaction_area.overlaps_body(player) and (not has_accepted_order or can_deliver(player))

func can_deliver(player: Node3D) -> bool:
	if not has_accepted_order or order_delivered or not player.is_carrying():
		return false
	var crate = player.carried_item
	return crate is SmartCrate and crate.item_kind == &"battery_set" and crate.order_id == available_order.order_id and crate.quantity == available_order.quantity and crate.is_full()

func interact(player: Node3D) -> bool:
	if not can_interact(player):
		return false
	if can_deliver(player):
		order_delivered = true
		var crate = player.release_carried_item(get_parent(), player.global_transform)
		crate.take_material(&"battery_set", available_order.quantity)
		crate.queue_free()
		player.credits += available_order.reward
		order_completed.emit(available_order)
		_refresh_prompt()
		return true
	interacted.emit()
	print("Interacted with Xu Zhixia")
	order_ui.open_order(available_order, player)
	_refresh_prompt()
	return true

func _on_interaction_range_changed(_body: Node3D) -> void:
	_refresh_prompt()

func _refresh_prompt() -> void:
	prompt_label.visible = not has_accepted_order and not order_ui.is_open and interaction_area.has_overlapping_bodies()
	if has_accepted_order:
		for body in interaction_area.get_overlapping_bodies():
			if body.has_method("is_carrying") and can_deliver(body):
				prompt_label.text = "E  交付订单（奖励 $%d）" % available_order.reward
				prompt_label.show()

func _on_order_accepted(order: Resource) -> void:
	has_accepted_order = true
	task_marker.hide()
	_refresh_prompt()
	order_accepted.emit(order)

func _physics_process(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	_update_contact_shadow()
