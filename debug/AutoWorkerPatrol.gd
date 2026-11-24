extends Node
## 仅调试场景启用：从现有节点计算 A/B/C，不触发任何生产操作。
@export var enabled: bool = false
@export var pause_seconds: float = 0.75

var _worker: CharacterBody2D
var _targets := PackedVector2Array()
var _index: int = 0
var _waiting: bool = false
var _elapsed: float = 0.0

static func destinations(game: Node2D) -> PackedVector2Array:
	var welders: Array = game.get_welding_machines()
	if welders.is_empty():
		return PackedVector2Array()
	var cell: float = game.CELL
	return PackedVector2Array([
		game.get_node("Box").pickup_approach(),
		welders[0].to_global(Vector2(cell * 0.5, cell * 1.5)),
		game.get_node("BuildingLayer/SinkMachine").to_global(Vector2(cell * 0.5, -cell * 0.5)),
	])

func _ready() -> void:
	set_physics_process(false)
	if enabled and OS.is_debug_build():
		call_deferred("_start")

func _start() -> void:
	var game := get_parent() as Node2D
	_worker = game.get_node("AutoWorker")
	_targets = destinations(game)
	if _targets.size() != 3:
		push_warning("AutoWorker debug: missing patrol destinations")
		return
	for i in _targets.size():
		var label := Label.new()
		label.text = ["A 原料口", "B 点焊机旁", "C 装箱台旁"][i]
		label.position = game.to_local(_targets[i]) + Vector2(-24, 8)
		label.z_index = 100
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		game.add_child(label)
	set_physics_process(true)
	_move_next()

func _move_next() -> void:
	_elapsed = 0.0
	_waiting = false
	if _index >= _targets.size():
		print("AutoWorker debug: A/B/C completed")
		set_physics_process(false)
		return
	print("AutoWorker debug: moving to ", ["A", "B", "C"][_index], " ", _targets[_index])
	if not _worker.move_to(_targets[_index]):
		_abort()

func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _waiting:
		if _elapsed >= pause_seconds:
			_index += 1
			_move_next()
	elif _worker.has_reached_destination():
		print("AutoWorker debug: reached ", ["A", "B", "C"][_index])
		_waiting = true
		_elapsed = 0.0
	elif not _worker.is_moving() or _elapsed > 30.0:
		_abort()

func _abort() -> void:
	push_warning("AutoWorker debug: stopped at target %d (%s)" % [_index, _worker.last_move_error])
	_worker.stop_moving()
	set_physics_process(false)
