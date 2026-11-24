extends Node
## 独立调试入口，只提交一次任务；不补箱、不重试、不循环。
@export var demonstrate_carry_walk: bool = false

func _ready() -> void:
	call_deferred("_start")

func _start() -> void:
	var game = get_parent()
	var worker = game.get_node("AutoWorker")
	if demonstrate_carry_walk:
		# 仅调试：将现有原料箱移到设备排下方的空地，便于观察持箱绕行。
		game.get_node("Box").position = Vector2(544, 352)
	worker.feeding_completed.connect(func(): print("AutoWorker feeding: completed once"))
	worker.feeding_failed.connect(func(reason: String): push_warning("AutoWorker feeding: " + reason))
	worker.start_feeding(game.get_node("Box"), game.get_node("BuildingLayer/SourceMachine"))
