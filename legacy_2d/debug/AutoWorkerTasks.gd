extends Node
## 独立开发入口；有限五次点焊集成演示，不作为正式调度器挂入 Main。
signal integration_finished(success: bool, reason: String)
var integration_running: bool = false
var _integration_cancelled: bool = false
var _status: Label
@onready var game = get_parent()
@onready var worker = get_parent().get_node("AutoWorker")

func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var panel := VBoxContainer.new()
	panel.position = Vector2(280, 8)
	layer.add_child(panel)
	var row := HBoxContainer.new()
	panel.add_child(row)
	for entry in [["A 自动上料", _load_once], ["B 自动点焊", _weld_once], ["C 自动发货", _ship_once], ["完整流程（一次）", run_integration], ["取消当前任务", _cancel]]:
		var button := Button.new()
		button.text = entry[0]
		button.pressed.connect(entry[1])
		row.add_child(button)
	_status = Label.new()
	_status.text = "先上料；点焊需 2 电芯，发货需已装箱的 5 个电池组。"
	panel.add_child(_status)
	worker.task_finished.connect(_on_task_finished)

func _on_task_finished(kind: StringName, success: bool, reason: String) -> void:
	_status.text = "%s: %s %s" % [kind, "完成" if success else "失败", reason]
	print("AutoWorker task: ", kind, " success=", success, " reason=", reason)

func _load_once() -> void:
	if not integration_running:
		worker.start_loading_task()

func _weld_once() -> void:
	if not integration_running:
		worker.start_welding_task()

func _ship_once() -> void:
	if not integration_running:
		worker.start_shipping_task()

func _cancel() -> void:
	# 等待旧协程退出前保持运行锁，防止快速取消/重启产生两条测试流程。
	_integration_cancelled = true
	worker.cancel_task()

func _wait_until(predicate: Callable) -> bool:
	for attempt in 1200:
		if not integration_running or _integration_cancelled:
			return false
		if predicate.call():
			return true
		await get_tree().create_timer(0.1, false).timeout
	return false

func _wait_task() -> bool:
	return await _wait_until(func(): return not worker.is_busy()) and worker.last_task_success

func run_integration() -> void:
	if integration_running or worker.is_busy():
		return
	integration_running = true
	_integration_cancelled = false
	if not worker.start_loading_task() or not await _wait_task():
		_end(false, "loading_failed")
		return
	var machines: Array = game.get_welding_machines()
	if machines.is_empty():
		_end(false, "no_welder")
		return
	var machine: Node2D = machines[0]
	# 2 电芯 -> 1 电池组；5 组才装箱。等待真实 Tick、物理加工与装箱。
	for batch in game.get_node("BuildingLayer/SinkMachine").BATCH_SIZE:
		if not await _wait_until(func(): return is_instance_valid(machine) and machine.can_begin_operation(worker)):
			_end(false, "waiting_for_material_timeout")
			return
		if not worker.start_welding_task(machine) or not await _wait_task():
			_end(false, "welding_failed")
			return
	if not await _wait_until(func(): return not game.packed_boxes.is_empty()):
		_end(false, "packing_timeout")
		return
	if not worker.start_shipping_task() or not await _wait_task():
		_end(false, "shipping_failed")
		return
	_end(true, "")

func _end(success: bool, reason: String) -> void:
	integration_running = false
	_status.text = "完整流程完成" if success else "完整流程停止：" + reason
	print("AutoWorker integration: ", success, " ", reason)
	integration_finished.emit(success, reason)
