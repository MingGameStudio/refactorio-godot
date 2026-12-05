extends "res://Main.gd"
## 仅供 WorkerAutomationTest.tscn 使用；不设置任何全局剧情或解锁标记。
var _supplies: Array[Sprite2D] = []

func _ready() -> void:
	super._ready() # 复用机器、占用表、碰撞和工人 pathfinder 初始化。
	_watch_supply(_box)
	var cleanup := Timer.new()
	cleanup.wait_time = 1.0
	add_child(cleanup)
	cleanup.timeout.connect(_cleanup_consumed_supply)
	cleanup.start()
	$AutoWorker.task_finished.connect(_on_test_task_finished)
	$AutoWorker.unlock_auto_work()
	$AutoWorker.enable_auto_work()

func _watch_supply(box: Sprite2D) -> void:
	_supplies.append(box)
	box.visibility_changed.connect(_refill_supply.call_deferred)

func _refill_supply() -> void:
	if not is_instance_valid(_box) or _box.visible:
		return
	# 新箱是独立节点；旧箱继续由拾取者持有，直到正常上料消耗。
	var refill := Sprite2D.new()
	refill.set_script(_box.get_script())
	refill.texture = _box.texture
	refill.scale = _box.scale
	refill.offset = _box.offset
	refill.texture_filter = _box.texture_filter
	refill.port_cell = _box.port_cell
	refill.position = (Vector2(refill.port_cell) + Vector2.ONE * 0.5) * CELL
	refill.z_index = GridDepth.at_position(refill.position, GridDepth.BOX)
	_box.name = "TakenSupply_%d" % _box.get_instance_id()
	refill.name = "Box"
	_box = refill
	add_child(refill)
	_watch_supply(refill)

func get_pickup_boxes() -> Array[Sprite2D]:
	var result := super.get_pickup_boxes()
	for box in _supplies:
		if is_instance_valid(box) and box != _box:
			result.append(box) # 玩家放回地面的旧箱仍可拾取。
	return result

func _cleanup_consumed_supply() -> void:
	for index in range(_supplies.size() - 1, -1, -1):
		var box := _supplies[index]
		if box != _box and not box.visible and _worker.carried_box_node != box and $AutoWorker.carried_box_node != box:
			_supplies.remove_at(index)
			box.queue_free()

func _try_first_order_dialogue() -> void:
	# 只覆盖测试场景的剧情入口；发货计分、HUD 和音效仍由 Main 正常执行。
	pass

func _on_test_task_finished(kind: StringName, success: bool, reason: String) -> void:
	print("WorkerAutomationTest: ", kind, " success=", success, " reason=", reason)
