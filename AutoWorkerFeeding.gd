extends Node
## 只协调一次取箱和上料；不产生物料、不选择任务、不循环重试。
const SourceMachine = preload("res://SourceMachine.gd")
enum Step { IDLE, PICKUP, AFTER_PICKUP, DELIVER, BEFORE_FEED, WAIT_FOR_MACHINE }

@export_range(0.0, 2.0, 0.05) var pickup_pause_seconds: float = 0.45
@export_range(0.0, 2.0, 0.05) var turn_pause_seconds: float = 0.35

var last_error: String = ""
var _step: Step = Step.IDLE
var _box: Sprite2D
var _source: Node2D
var _goal := Vector2.ZERO
var _elapsed: float = 0.0
@onready var _worker = get_parent()

func _ready() -> void:
	set_physics_process(false)

func is_active() -> bool:
	return _step != Step.IDLE

func start(box: Sprite2D, source: Node2D) -> bool:
	# 重复调用不覆盖正在执行的任务，也不发出旧任务失败信号。
	if is_active():
		return false
	last_error = ""
	if not is_instance_valid(source) or not source is SourceMachine:
		return _fail("invalid_source")
	if not is_instance_valid(box) or str(box.get_meta("box_kind", "raw_material")) != "raw_material":
		return _fail("invalid_box")
	if source.feeding:
		return _fail("source_busy")
	if _worker.carrying_box:
		if _worker.carried_box_node != box or _worker.carried_box_kind != "raw_material":
			return _fail("already_carrying")
	elif not box.is_visible_in_tree():
		return _fail("box_unavailable")
	_box = box
	_source = source
	_elapsed = 0.0
	set_physics_process(true)
	if _worker.carrying_box:
		return _move_to_delivery()
	_step = Step.PICKUP
	var points := PackedVector2Array()
	if box.has_method("pickup_approaches"):
		points = box.pickup_approaches()
	elif box.has_method("is_port_pickup") and box.is_port_pickup():
		points.append(box.pickup_approach())
	else:
		var side := -1.0 if _worker.global_position.x <= box.global_position.x else 1.0
		points.append(box.global_position + Vector2(side * 32.0, 0.0))
		points.append(box.global_position - Vector2(side * 32.0, 0.0))
	for point in points:
		_goal = point
		if _worker.move_to(point):
			return true
	return _fail("pickup_unreachable")

func cancel() -> bool:
	# 箱子交给机器后不能撤销已提交的上料，等待机器完成即可。
	if not is_active() or _step == Step.WAIT_FOR_MACHINE:
		return false
	_fail("cancelled")
	return true

func _move_to_delivery() -> bool:
	_step = Step.DELIVER
	_elapsed = 0.0
	_goal = _source.delivery_position()
	if not _worker.move_to(_goal):
		return _fail("delivery_unreachable")
	return true

func _physics_process(delta: float) -> void:
	_elapsed += delta
	if not is_instance_valid(_source) or not _source.is_inside_tree():
		_fail("source_removed")
		return
	if _step == Step.WAIT_FOR_MACHINE:
		if not _source.feeding:
			_clear()
			_worker.feeding_completed.emit()
		elif _elapsed > _source.FEED_SECONDS + 2.0:
			_fail("feeding_timeout")
		return
	if not is_instance_valid(_box) or not _box.is_inside_tree():
		_fail("box_removed")
		return
	if _step == Step.PICKUP and not _box.is_visible_in_tree():
		_fail("box_unavailable")
		return
	if _elapsed > 30.0:
		_fail("movement_timeout")
		return
	if _step != Step.PICKUP:
		if not _worker.carrying_box or _worker.carried_box_node != _box:
			_fail("cargo_lost")
			return
	if _step == Step.AFTER_PICKUP:
		# 保持刚取箱的朝向与 Hold Idle，让拿取和转身分开可见。
		if _worker.is_moving() or not _worker.global_position.is_equal_approx(_goal):
			_fail("movement_interrupted")
		elif _elapsed >= pickup_pause_seconds:
			_move_to_delivery()
		return
	if _step in [Step.DELIVER, Step.BEFORE_FEED]:
		var updated_goal: Vector2 = _source.delivery_position()
		if not updated_goal.is_equal_approx(_goal):
			_move_to_delivery()
			return
	# 外部停止或改目标会终止本任务，不在其他位置远程取料/投料。
	if not _worker.target_position.is_equal_approx(_goal):
		_fail("movement_interrupted")
		return
	if _worker.is_moving():
		return
	if not _worker.has_reached_destination():
		_fail("movement_failed")
		return
	if _step == Step.PICKUP:
		if not _worker.pickup_box(_box):
			_fail("pickup_failed")
			return
		_step = Step.AFTER_PICKUP
		_goal = _worker.global_position
		_elapsed = 0.0
	elif _step == Step.DELIVER:
		_worker.face_toward(_source.input_position())
		_step = Step.BEFORE_FEED
		_elapsed = 0.0
	elif _step == Step.BEFORE_FEED and _elapsed >= turn_pause_seconds:
		if not _source.accept_box(_worker):
			_fail("delivery_rejected")
			return
		_step = Step.WAIT_FOR_MACHINE
		_elapsed = 0.0

func _clear() -> void:
	_step = Step.IDLE
	_box = null
	_source = null
	_elapsed = 0.0
	set_physics_process(false)

func _fail(reason: String) -> bool:
	_worker.stop_moving()
	_clear()
	last_error = reason
	_worker.feeding_failed.emit(reason)
	return false
