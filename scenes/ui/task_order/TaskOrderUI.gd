extends CanvasLayer
## Reusable modal. Static presentation lives in TaskOrderUI.tscn.
## Keyboard events are forwarded by the existing player input owner.
signal accepted(order: Resource)
signal cancelled

var is_open: bool = false
var order: Resource
var _player: Node

@onready var _root: Control = $Root
@onready var _panel: Control = $Root/OrderPanel
@onready var _icon: TextureRect = $Root/OrderPanel/ItemIcon
@onready var _accept: Button = $Root/OrderPanel/Accept
@onready var _cancel: Button = $Root/OrderPanel/Cancel
@onready var _labels: Dictionary = {
	"Heading": $Root/OrderPanel/Heading,
	"OrderID": $Root/OrderPanel/OrderID,
	"Title": $Root/OrderPanel/Title,
	"Description": $Root/OrderPanel/Description,
	"RewardLabel": $Root/OrderPanel/RewardLabel,
	"Reward": $Root/OrderPanel/Reward,
}

func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()
	_root.hide()

func _layout() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var ratio := minf(viewport_size.x / 1664.0, viewport_size.y / 945.0)
	_panel.scale = Vector2.ONE * ratio
	_panel.position = Vector2((viewport_size.x - _panel.size.x * ratio) * 0.5, viewport_size.y * 0.14)

func open_order(data: Resource, player: Node) -> void:
	if is_open or player.interaction_modal != null:
		return
	order = data
	_player = player
	_player.interaction_modal = self
	_labels["Heading"].text = order.heading
	_labels["OrderID"].text = "订单 " + order.order_id
	_labels["Title"].text = order.title
	_labels["Description"].text = order.description()
	_labels["RewardLabel"].text = order.reward_label
	_labels["Reward"].text = "$%d" % order.reward
	_icon.texture = order.icon
	_accept.text = "E  " + order.accept_label
	_cancel.text = "ESC  " + order.cancel_label
	is_open = true
	_root.show()

func handle_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		cancel()
	elif event.is_action_pressed(_player.interact_action):
		accept()

func accept() -> void:
	if not is_open:
		return
	_close()
	accepted.emit(order)

func cancel() -> void:
	if not is_open:
		return
	_close()
	cancelled.emit()

func _close() -> void:
	is_open = false
	_root.hide()
	if is_instance_valid(_player) and _player.interaction_modal == self:
		_player.interaction_modal = null
	_player = null

func _exit_tree() -> void:
	if is_instance_valid(_player) and _player.interaction_modal == self:
		_player.interaction_modal = null
