extends Node
## 低频观察器；仅挑选任务，不修改物料、库存、机器或订单。
const PRIORITY: Array[StringName] = [&"shipping", &"welding", &"loading"]
const CHECK_SECONDS := 0.4
var enabled: bool = false
var last_wait_reason: String = "disabled"
var _timer: Timer
var _failures: Dictionary = {}
var _active: Dictionary = {}
var _last_loading_source_id: int = 0
@onready var _worker = get_parent()
@onready var _game = get_parent().get_parent()

func _ready() -> void:
	_timer = Timer.new()
	_timer.wait_time = CHECK_SECONDS
	add_child(_timer)
	_timer.timeout.connect(_check)
	_worker.task_finished.connect(_on_task_finished)

func enable() -> void:
	if enabled:
		return
	enabled = true
	last_wait_reason = "waiting"
	_timer.start() # 不同步派发，避免任务信号重入。

func disable() -> void:
	enabled = false
	_timer.stop()
	last_wait_reason = "disabled"

## 仅供外部修复未登记的物理障碍后显式调用；开关自动模式不清除失败记忆。
func clear_failures() -> void:
	_failures.clear()

func _id(node) -> int:
	return node.get_instance_id() if is_instance_valid(node) else 0

func _valid(node) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion()

func _snapshot(candidate: Dictionary) -> Array:
	var box = candidate.get("box")
	var machine = candidate.get("machine")
	var port = _game.get_node_or_null("WorkshopWalls/OutletApproach")
	# 仅记录相关离散状态；不记录动画、计时、工人途中位置和传送带每帧进度。
	var cells: Array = _game.occupancy.get_occupied_cells()
	var result: Array = [cells, _id(_worker.carried_box_node), _worker.carried_box_kind]
	if _valid(box):
		result.append([_id(box), box.global_position, box.visible, box.get_meta("box_kind", "raw_material"), box.get_meta("battery_count", 0)])
	if _valid(machine):
		if candidate.kind == &"welding":
			result.append([_id(machine), machine.global_position, machine.cells, machine.processing, machine.output_pending])
		else:
			result.append([_id(machine), machine.global_position, machine.capacity == 0, machine.feeding])
	if candidate.kind == &"shipping" and _valid(port):
		result.append([_id(port), port.global_position])
	return result

func _candidate(kind: StringName, box: Sprite2D = null, machine: Node2D = null) -> Dictionary:
	return {"kind": kind, "box": box, "machine": machine, "key": "%s:%d:%d" % [kind, _id(box), _id(machine)]}

func _route(from: Vector2, to: Vector2) -> bool:
	return _worker.pathfinder.is_valid() and _worker._can_stand_at(to) and not _worker.pathfinder.call(from, to).is_empty()

func _shipping(box: Sprite2D, owned: bool) -> Dictionary:
	var port = _game.get_node_or_null("WorkshopWalls/OutletApproach")
	if not _valid(port) or not _game.is_registered_packed_box(box):
		return {}
	if owned:
		if _route(_worker.global_position, port.global_position):
			return _candidate(&"shipping", box)
	elif box.is_visible_in_tree():
		for point in box.pickup_approaches():
			if _route(_worker.global_position, point) and _route(point, port.global_position):
				return _candidate(&"shipping", box)
	return {}

func _loading(box: Sprite2D, owned: bool) -> Dictionary:
	var sources: Array = _game.get_source_machines()
	var start := 0
	for index in sources.size():
		if _id(sources[index]) == _last_loading_source_id:
			start = index + 1
	# 同优先级轮流上料，避免持续补给时靠前的机器饿死后续产线。
	for offset in sources.size():
		var source = sources[(start + offset) % sources.size()]
		var candidate := _loading_at(box, owned, source)
		if _allowed(candidate):
			return candidate
	return {}

func _loading_at(box: Sprite2D, owned: bool, source: Node2D) -> Dictionary:
	if not _valid(source) or not _valid(box) or source.feeding or source.capacity > 0:
		return {}
	if str(box.get_meta("box_kind", "raw_material")) != "raw_material":
		return {}
	var destination: Vector2 = source.delivery_position()
	if owned:
		if _route(_worker.global_position, destination):
			return _candidate(&"loading", box, source)
	elif box.is_visible_in_tree():
		var points := PackedVector2Array()
		if box.has_method("is_port_pickup") and box.is_port_pickup():
			points.append(box.pickup_approach())
		else:
			points.append(box.global_position + Vector2(-32, 0))
			points.append(box.global_position + Vector2(32, 0))
		for point in points:
			if _route(_worker.global_position, point) and _route(point, destination):
				return _candidate(&"loading", box, source)
	return {}

func _allowed(candidate: Dictionary) -> bool:
	if candidate.is_empty():
		return false
	if _failures.get(candidate.key, []) == _snapshot(candidate):
		last_wait_reason = "waiting_for_change_after_failure"
		return false
	return true

func _check() -> void:
	if not enabled or not _worker.auto_work_unlocked or _worker.is_busy() or _worker.is_moving():
		return
	if _game.dialogue_ui.is_active:
		last_wait_reason = "dialogue"
		return
	last_wait_reason = "no_executable_task"
	# 持箱时只恢复当前箱子的交付，不参与空手任务优先级竞争。
	if _worker.carrying_box:
		var held: Dictionary = _shipping(_worker.carried_box_node, true) if _worker.carried_box_kind == "battery_crate" else _loading(_worker.carried_box_node, true)
		if _allowed(held):
			_dispatch(held)
		else:
			last_wait_reason = "holding_cargo_waiting" if held.is_empty() else last_wait_reason
		return
	for kind in PRIORITY:
		var candidates: Array[Dictionary] = []
		match kind:
			&"shipping":
				for box in _game.packed_boxes:
					candidates.append(_shipping(box, false))
			&"welding":
				for machine in _game.get_welding_machines():
					if _valid(machine) and machine.can_begin_operation(_worker) and _route(_worker.global_position, machine.interaction_position()):
						candidates.append(_candidate(kind, null, machine))
			&"loading":
				candidates.append(_loading(_worker.get_node_or_null(_worker.feed_box_path), false))
		for candidate in candidates:
			if _allowed(candidate):
				_dispatch(candidate)
				return

func _dispatch(candidate: Dictionary) -> void:
	_active = candidate
	last_wait_reason = "working"
	match candidate.kind:
		&"shipping": _worker.start_shipping_task(candidate.box)
		&"welding": _worker.start_welding_task(candidate.machine)
		&"loading":
			if _worker.start_loading_task(candidate.box, candidate.machine):
				_last_loading_source_id = _id(candidate.machine)

func _on_task_finished(_kind: StringName, success: bool, reason: String) -> void:
	if _active.is_empty():
		return # Debug 手动任务不登记为自动失败。
	if not success:
		_failures[_active.key] = _snapshot(_active)
		last_wait_reason = reason
	else:
		_failures.erase(_active.key)
	_active = {}
	# 由下一次 Timer 检查决定，不在完成信号内同步启动另一个任务。
