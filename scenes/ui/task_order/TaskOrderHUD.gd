extends CanvasLayer
## Static artwork and default preview cells are authored in TaskOrderHUD.tscn.
## Only additional cells for a different order quantity are created at runtime.
var order: Resource
var progress: int = 0

@onready var panel: Control = $Panel
@onready var cells: HBoxContainer = $Panel/ProgressCells
@onready var progress_label: Label = $Panel/ProgressText
@onready var _cell_template: TextureProgressBar = $Panel/ProgressCells/Cell1

func _ready() -> void:
	hide()
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var ratio := minf(viewport_size.x / 1664.0, viewport_size.y / 945.0)
	panel.scale = Vector2.ONE * ratio
	panel.position = Vector2(20, 20) * ratio

func set_order(data: Resource) -> void:
	order = data
	progress = 0
	refresh_order()
	visible = order != null

func refresh_order() -> void:
	if order == null:
		hide()
		return
	$Panel/OrderID.text = "订单 " + order.order_id
	$Panel/Title.text = order.title
	$Panel/ItemIcon.texture = order.icon
	$Panel/Reward.text = "$%d" % order.reward
	var target: int = maxi(0, order.quantity)
	# Keep the authored first cell as a reusable template, even for zero quantity.
	while cells.get_child_count() > maxi(1, target):
		var last := cells.get_child(cells.get_child_count() - 1)
		cells.remove_child(last)
		last.queue_free()
	while cells.get_child_count() < target:
		cells.add_child(_cell_template.duplicate())
	var gap := minf(4.0, 78.0 / maxf(1.0, target))
	cells.add_theme_constant_override("separation", int(gap))
	for cell in cells.get_children():
		cell.visible = target > 0
		cell.custom_minimum_size.x = maxf(1.0, (156.0 - int(gap) * (target - 1)) / maxf(1.0, target))
	set_progress(progress)

func set_progress(value: int) -> void:
	if order == null:
		return
	var target: int = maxi(0, order.quantity)
	progress = clampi(value, 0, target)
	progress_label.text = "%d / %d" % [progress, target]
	for i in cells.get_child_count():
		cells.get_child(i).value = 1.0 if i < progress else 0.0

func clear_order() -> void:
	order = null
	progress = 0
	hide()

func complete_order(reward: int) -> void:
	set_progress(order.quantity)
	progress_label.text = "已交付"
	$Panel/Reward.text = "+$%d 已到账" % reward
