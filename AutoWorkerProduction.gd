extends Node
## 两个有限任务，共用工人的任务锁与导航；这里不修改生产库存或发货分数。
const Welder = preload("res://WeldingMachine.gd")
enum Step { IDLE, WELD, PICKUP, AFTER_PICKUP, SHIP, BEFORE_SHIP }
var _step: Step = Step.IDLE
var _machine: Node2D
var _box: Sprite2D
var _goal := Vector2.ZERO
var _elapsed: float = 0.0
@onready var _worker = get_parent()
@onready var _game = get_parent().get_parent()

func _ready() -> void:
	set_physics_process(false)

func start_welding(machine: Node2D) -> bool:
	if _worker.carrying_box:
		return _finish(false, "carrying_box")
	if machine == null:
		var machines: Array = _game.get_welding_machines()
		if not machines.is_empty():
			machine = machines[0]
	_machine = machine
	var reason := _welding_error()
	if not reason.is_empty():
		return _finish(false, reason)
	_step = Step.WELD
	return _move(_machine.interaction_position())

func _welding_error() -> String:
	if not is_instance_valid(_machine) or _machine.is_queued_for_deletion() or not _machine.is_inside_tree() or not _machine is Welder:
		return "invalid_machine"
	if _machine.processing:
		return "machine_busy"
	if _machine.output_pending:
		return "output_blocked"
	if not _machine.can_begin_operation(_worker):
		return "insufficient_material"
	return ""

func start_shipping(box: Sprite2D) -> bool:
	if _worker.carrying_box:
		if box != null and box != _worker.carried_box_node:
			return _finish(false, "already_carrying")
		box = _worker.carried_box_node
		if not _game.is_registered_packed_box(box) or _worker.carried_box_kind != "battery_crate":
			return _finish(false, "invalid_cargo")
		_box = box
		return _move_to_port()
	if box == null:
		for candidate in _game.packed_boxes:
			if _game.is_registered_packed_box(candidate) and candidate.is_visible_in_tree():
				box = candidate
				break
	if not _game.is_registered_packed_box(box) or not box.is_visible_in_tree():
		return _finish(false, "no_finished_box")
	_box = box
	_step = Step.PICKUP
	_elapsed = 0.0
	set_physics_process(true)
	for point in box.pickup_approaches():
		_goal = point
		if _worker.move_to(point):
			return true
	return _finish(false, "pickup_unreachable")

func _move(point: Vector2) -> bool:
	_goal = point
	_elapsed = 0.0
	set_physics_process(true)
	if not _worker.move_to(point):
		return _finish(false, "destination_unreachable")
	return true

func _move_to_port() -> bool:
	var port := _game.get_node_or_null("WorkshopWalls/OutletApproach") as Node2D
	if not is_instance_valid(port):
		return _finish(false, "port_unavailable")
	_step = Step.SHIP
	return _move(port.global_position)

func cancel() -> bool:
	if _step == Step.IDLE:
		return false
	_finish(false, "cancelled")
	return true

func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 30.0:
		_finish(false, "movement_timeout")
		return
	if _step == Step.WELD:
		var reason := _welding_error()
		if not reason.is_empty():
			_finish(false, reason)
			return
		if not _machine.interaction_position().is_equal_approx(_goal):
			_move(_machine.interaction_position())
			return
	else:
		if not _game.is_registered_packed_box(_box):
			_finish(false, "box_unavailable")
			return
		if _step == Step.PICKUP:
			if not _box.is_visible_in_tree():
				_finish(false, "box_unavailable")
				return
		elif not _worker.carrying_box or _worker.carried_box_node != _box:
			_finish(false, "cargo_lost")
			return
	if _step == Step.AFTER_PICKUP:
		if _worker.is_moving() or not _worker.global_position.is_equal_approx(_goal):
			_finish(false, "movement_interrupted")
		elif _elapsed >= _worker.get_node("FeedingTask").pickup_pause_seconds:
			_move_to_port()
		return
	if _step in [Step.SHIP, Step.BEFORE_SHIP]:
		var port := _game.get_node_or_null("WorkshopWalls/OutletApproach") as Node2D
		if not is_instance_valid(port):
			_finish(false, "port_unavailable")
			return
		if not port.global_position.is_equal_approx(_goal):
			_move_to_port()
			return
	if not _worker.target_position.is_equal_approx(_goal):
		_finish(false, "movement_interrupted")
		return
	if _worker.is_moving():
		return
	if not _worker.has_reached_destination():
		_finish(false, "movement_failed")
		return
	match _step:
		Step.WELD:
			_worker.face_toward(_machine.to_global(Vector2(32, 32)))
			if not _machine.try_begin_operation(_worker):
				_finish(false, "welding_rejected")
			else:
				_finish(true, "") # 加工继续由机器负责，不等待、不缩短时间。
		Step.PICKUP:
			if not _worker.pickup_box(_box):
				_finish(false, "pickup_failed")
				return
			_step = Step.AFTER_PICKUP
			_goal = _worker.global_position
			_elapsed = 0.0
		Step.SHIP:
			_worker.face_toward(_goal + Vector2.RIGHT * _game.CELL)
			_step = Step.BEFORE_SHIP
			_elapsed = 0.0
		Step.BEFORE_SHIP:
			if _elapsed >= _worker.get_node("FeedingTask").turn_pause_seconds:
				if not _game.ship_carried_box(_worker):
					_finish(false, "shipping_rejected")
				else:
					_finish(true, "")

func _finish(success: bool, reason: String) -> bool:
	_worker.stop_moving()
	_step = Step.IDLE
	_machine = null
	_box = null
	_elapsed = 0.0
	set_physics_process(false)
	_worker._finish_task(success, reason)
	return success
