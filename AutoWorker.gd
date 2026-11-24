extends CharacterBody2D
## 外部指令驱动，不读取 Input；生产任务只调用现有机器/车间业务接口。
const GridDepth = preload("res://GridDepth.gd")
signal destination_reached
signal movement_failed(reason: String)
signal feeding_completed
signal feeding_failed(reason: String)
signal task_finished(task_type: StringName, success: bool, reason: String)

var current_task: StringName = &""
var last_task_success: bool = false
var last_task_reason: String = ""
var last_start_error: String = ""
var auto_work_unlocked: bool = false

func unlock_auto_work() -> void:
	auto_work_unlocked = true

func enable_auto_work() -> bool:
	if not auto_work_unlocked or not is_node_ready():
		return false
	$Scheduler.enable()
	return true

func disable_auto_work(immediate: bool = false) -> void:
	$Scheduler.disable()
	if immediate:
		cancel_task() # 已提交给机器的入料不能撤销；箱子仍按既有协议保管。

func is_auto_work_enabled() -> bool:
	return is_node_ready() and $Scheduler.enabled

const ARRIVAL_DISTANCE := 0.5
const WAYPOINT_DISTANCE := 0.01
const STUCK_SECONDS := 0.8

@export_range(0.0, 1000.0, 1.0) var move_speed: float = 160.0
## 可选的一次性车间入口；关闭时只由 start_feeding 显式触发。
@export var auto_feed_once: bool = false
@export var feed_box_path: NodePath = ^"../Box"
@export var feed_source_path: NodePath = ^"../BuildingLayer/SourceMachine"
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var carried_box: Sprite2D = $CarriedBox

var carrying_box: bool = false
var carried_box_node: Sprite2D
var carried_box_kind: String = "raw_material"
var _move_direction := Vector2.ZERO
var _moving: bool = false
var pathfinder: Callable
var target_position: Vector2
var last_move_error: String = ""
var _path := PackedVector2Array()
var _path_index: int = 0
var _has_target: bool = false
var _reached: bool = false
var _stuck_time: float = 0.0
var _best_distance: float = INF

func _ready() -> void:
	feeding_completed.connect(func(): _finish_task(true, ""))
	feeding_failed.connect(func(reason: String): _finish_task(false, reason))
	target_position = global_position
	_update_visuals()
	if auto_feed_once:
		call_deferred("_start_initial_feeding")

func _start_initial_feeding() -> void:
	# 等父场景完成占用表和 pathfinder 初始化后，仅尝试一次。
	if auto_work_unlocked:
		start_feeding(get_node_or_null(feed_box_path) as Sprite2D, get_node_or_null(feed_source_path) as Node2D)

## 目标为世界坐标；拒绝不可达命令时也清除旧路线。
func move_to(destination: Vector2) -> bool:
	stop_moving()
	if not is_node_ready() or not pathfinder.is_valid():
		return _fail_move("navigation_unavailable")
	if not destination.is_finite() or not _can_stand_at(destination):
		return _fail_move("blocked_destination")
	var route: PackedVector2Array = pathfinder.call(global_position, destination)
	if route.is_empty():
		return _fail_move("unreachable_destination")
	target_position = destination
	_has_target = true
	_path = route
	if global_position.distance_to(destination) <= ARRIVAL_DISTANCE:
		_finish_move()
	return true

func stop_moving() -> void:
	_path.clear()
	_path_index = 0
	_has_target = false
	_reached = false
	_stuck_time = 0.0
	_best_distance = INF
	last_move_error = ""
	target_position = global_position
	_move_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_moving = false
	if is_node_ready():
		_update_visuals()

## 接受路线后立即为 true；停止、到达或失败后为 false。
func is_moving() -> bool:
	return _has_target or not _move_direction.is_zero_approx()

func has_reached_destination() -> bool:
	return _reached

func repath() -> void:
	if _has_target:
		move_to(target_position)

func _can_stand_at(point: Vector2) -> bool:
	var feet: CollisionShape2D = $CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.transform = feet.global_transform
	query.transform.origin += point - global_position
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _fail_move(reason: String) -> bool:
	stop_moving()
	last_move_error = reason
	movement_failed.emit(reason)
	return false

func _finish_move() -> void:
	var destination := target_position
	stop_moving()
	target_position = destination
	_reached = true
	destination_reached.emit()

## 世界坐标方向；长度限制为 1，零向量停止。持续生效，直到下一条指令。
func set_move_direction(direction: Vector2) -> void:
	stop_moving()
	_move_direction = direction.limit_length(1.0)

func stop() -> void:
	stop_moving()

## 单次任务；失败/取消后已拾取的箱子仍由工人保管，可再次提交同一箱子。
func start_feeding(box: Sprite2D, source: Node2D) -> bool:
	if not _begin_task(&"loading"):
		return false
	return $FeedingTask.start(box, source)

func start_loading_task(box: Sprite2D = null, source: Node2D = null) -> bool:
	if box == null:
		box = carried_box_node if carrying_box else get_node_or_null(feed_box_path)
	if source == null:
		source = get_node_or_null(feed_source_path)
	return start_feeding(box, source)

func start_welding_task(machine: Node2D = null) -> bool:
	if not _begin_task(&"welding"):
		return false
	return $ProductionTask.start_welding(machine)

func start_shipping_task(box: Sprite2D = null) -> bool:
	if not _begin_task(&"shipping"):
		return false
	return $ProductionTask.start_shipping(box)

func is_busy() -> bool:
	return current_task != &""

func cancel_task() -> bool:
	if current_task == &"loading":
		return cancel_feeding()
	if is_busy():
		return $ProductionTask.cancel()
	return false

func _begin_task(kind: StringName) -> bool:
	if is_busy():
		last_start_error = "busy"
		return false
	current_task = kind
	last_start_error = ""
	last_task_reason = ""
	last_task_success = false
	return true

func _finish_task(success: bool, reason: String) -> void:
	var kind := current_task
	current_task = &""
	last_task_success = success
	last_task_reason = reason
	if not success:
		last_start_error = reason
	task_finished.emit(kind, success, reason)

func cancel_feeding() -> bool:
	return $FeedingTask.cancel()

func is_feeding() -> bool:
	return $FeedingTask.is_active()

func face_toward(point: Vector2) -> void:
	var horizontal := point.x - global_position.x
	if not is_zero_approx(horizontal):
		sprite.flip_h = horizontal < 0.0
	_update_visuals()

## 与玩家相同的距离/遮挡规则，入料口使用其现有专用接口。
func can_pickup(box: Sprite2D) -> bool:
	if carrying_box or not is_instance_valid(box) or not box.is_visible_in_tree():
		return false
	var kind := str(box.get_meta("box_kind", "raw_material"))
	if kind != "raw_material":
		if kind != "battery_crate" or not get_parent().is_registered_packed_box(box):
			return false
	if box.has_method("pickup_approaches") or (box.has_method("is_port_pickup") and box.is_port_pickup()):
		return box.can_pickup_from(self)
	if global_position.distance_to(box.global_position) > 48.0:
		return false
	var ray := PhysicsRayQueryParameters2D.create(global_position, box.global_position, 1)
	if box.get_parent() is CollisionObject2D:
		ray.exclude = [box.get_parent().get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

func pickup_box(box: Sprite2D) -> bool:
	if not can_pickup(box):
		return false
	stop_moving()
	face_toward(box.global_position)
	# 同一主线程立即隐藏，玩家随后再检查 visible 时无法重复拾取。
	box.hide()
	carried_box_node = box
	carried_box_kind = str(box.get_meta("box_kind", "raw_material"))
	set_carrying_box(true)
	$PickupSound.play()
	return true

## SourceMachine.accept_box 的既有协议；库存仍只由机器增加。
func release_box() -> void:
	carried_box_node = null
	carried_box_kind = "raw_material"
	set_carrying_box(false)

## 仅控制搬箱外观，不拾取、隐藏或消耗车间中的实际箱子。
func set_carrying_box(value: bool) -> void:
	carrying_box = value
	if is_node_ready():
		_update_visuals()

func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	var before := global_position
	velocity = _move_direction * move_speed
	if _has_target:
		while _path_index < _path.size() and global_position.distance_to(_path[_path_index]) <= WAYPOINT_DISTANCE:
			_path_index += 1
			_best_distance = INF
			_stuck_time = 0.0
		if _path_index >= _path.size():
			_finish_move()
			return
		velocity = (_path[_path_index] - global_position).limit_length(maxf(move_speed, 0.0) * delta) / delta
	move_and_slide()
	var displacement := global_position - before
	_moving = displacement.length_squared() > 0.000001
	if not is_zero_approx(displacement.x):
		sprite.flip_h = displacement.x < 0.0
	if _has_target:
		if _path_index == _path.size() - 1 and global_position.distance_to(target_position) <= ARRIVAL_DISTANCE:
			_finish_move()
			return
		# 监测朝下一路点的净进展，滑墙或来回摆动也不能无限重试。
		var distance := global_position.distance_to(_path[_path_index])
		if distance < _best_distance - 0.1:
			_best_distance = distance
			_stuck_time = 0.0
		else:
			_stuck_time += delta
		if _stuck_time >= STUCK_SECONDS:
			_fail_move("stuck")
			return
	_update_visuals()

func _update_visuals() -> void:
	carried_box.visible = carrying_box
	carried_box.position.x = -22.0 if sprite.flip_h else 22.0
	var animation: StringName = &"hold_walk" if _moving else &"hold_idle"
	if not carrying_box:
		animation = &"walk" if _moving else &"idle"
	if sprite.animation != animation or not sprite.is_playing():
		sprite.play(animation)
	z_index = GridDepth.at_position(position, GridDepth.WORKER)
