extends Node3D
## Reusable 3D Spot Welder test wrapper with E-key interaction, welding light,
## short spark bursts, per-instance emission boost, and optional head motion.

enum State { IDLE, WELDING }

signal battery_produced
@export var production_enabled: bool = false
var cells: int = 0
var batch_order_id: String = ""
var output_pending: bool = false
@onready var input_belt: Node3D = get_node_or_null("InputBelt")
@onready var output_belt: Node3D = get_node_or_null("OutputBelt")

@export_group("Interaction")
@export var prompt_text: String = "E  启动点焊机"

@export_group("Welding Cycle")
@export_range(0.5, 15.0, 0.1) var weld_duration: float = 4.0
@export var spark_pulse_times: PackedFloat32Array = PackedFloat32Array([0.45, 1.65, 2.85])

@export_group("Welding Light")
@export_range(0.0, 2.0, 0.05) var idle_light_energy: float = 0.0
@export_range(0.5, 12.0, 0.1) var weld_light_energy: float = 2.8
@export_range(0.0, 3.0, 0.05) var weld_light_flicker: float = 0.65
@export_range(0.0, 4.0, 0.1) var spark_flash_boost: float = 1.4
@export_range(0.05, 1.0, 0.05) var light_ramp_up_time: float = 0.15
@export_range(0.05, 1.5, 0.05) var light_ramp_down_time: float = 0.45

@export_group("Emissive Glow")
@export_range(0.0, 5.0, 0.1) var idle_emission_energy: float = 1.0
@export_range(1.0, 10.0, 0.1) var weld_emission_energy: float = 5.0

@export_group("Head Motion")
@export var enable_head_motion: bool = true
@export_range(0.0, 0.08, 0.002) var head_stroke_distance: float = 0.048

const HEAD_PART_NAMES: Array[String] = ["Head_CopperChuck", "Head_Electrode", "Head_GlowTip"]
const GLOW_PART_NAMES: Array[String] = ["Chamber_OrangeWeldZone", "Head_GlowTip", "Header_OrangeLamp"]

var state: State = State.IDLE
var weld_elapsed: float = 0.0
var spark_burst_count: int = 0

var _bodies_in_range: Array[Node3D] = []
var _next_pulse_index: int = 0
var _spark_flash: float = 0.0
var _head_parts: Array[MeshInstance3D] = []
var _head_rest_y: Array[float] = []
var _head_tween: Tween
var _glow_materials: Array[StandardMaterial3D] = []

@onready var interaction_area: Area3D = $InteractionArea
@onready var prompt_label: Label3D = $PromptLabel
@onready var weld_point: Marker3D = $WeldPoint
@onready var weld_light: OmniLight3D = $WeldPoint/WeldLight
@onready var weld_sparks: CPUParticles3D = $WeldPoint/WeldSparks
@onready var model_root: Node3D = $Model


func _ready() -> void:
	add_to_group(&"hd2d_interactables")
	prompt_label.text = prompt_text
	interaction_area.body_entered.connect(_on_interaction_body_entered)
	interaction_area.body_exited.connect(_on_interaction_body_exited)
	_cache_model_parts()
	_apply_idle_visuals()
	_update_prompt_visibility()


func is_player_in_range() -> bool:
	return not _bodies_in_range.is_empty()


func is_welding() -> bool:
	return state == State.WELDING


func start_welding() -> bool:
	if state != State.IDLE or (production_enabled and (cells < 2 or output_pending)):
		return false
	state = State.WELDING
	weld_elapsed = 0.0
	_next_pulse_index = 0
	_spark_flash = 0.0
	_update_prompt_visibility()
	return true


func can_interact(player: Node3D) -> bool:
	return state == State.IDLE and _bodies_in_range.has(player) and not player.is_carrying() and (not production_enabled or (cells == 2 and not output_pending))

func _physics_process(_delta: float) -> void:
	if not production_enabled:
		return
	if output_pending and output_belt.try_insert(&"battery_set", batch_order_id):
		output_pending = false
		batch_order_id = ""
	if state == State.IDLE and not output_pending and cells < 2 and input_belt.is_at_end():
		if cells == 0 or batch_order_id == input_belt.order_id:
			batch_order_id = input_belt.order_id
			cells += 1
			input_belt.remove_item()
	_update_prompt_visibility()


func interact(player: Node3D) -> bool:
	return can_interact(player) and start_welding()


func _process(delta: float) -> void:
	if state != State.WELDING:
		return

	weld_elapsed += delta
	_spark_flash = maxf(0.0, _spark_flash - delta * 6.0)

	# Trigger scheduled short spark pulses (and optional head strike).
	while _next_pulse_index < spark_pulse_times.size():
		var pulse_time: float = spark_pulse_times[_next_pulse_index]
		if pulse_time >= weld_duration - 0.35:
			_next_pulse_index += 1
			continue
		var lead_time: float = 0.14 if (enable_head_motion and not _head_parts.is_empty()) else 0.0
		if weld_elapsed >= maxf(0.0, pulse_time - lead_time):
			_next_pulse_index += 1
			_run_weld_strike(lead_time)
		else:
			break

	if weld_elapsed >= weld_duration:
		_finish_welding()
		return

	_update_welding_visuals()


func _update_welding_visuals() -> void:
	var envelope: float = 1.0
	if light_ramp_up_time > 0.0 and weld_elapsed < light_ramp_up_time:
		envelope = clampf(weld_elapsed / light_ramp_up_time, 0.0, 1.0)
	var remaining: float = weld_duration - weld_elapsed
	if light_ramp_down_time > 0.0 and remaining < light_ramp_down_time:
		envelope = minf(envelope, clampf(remaining / light_ramp_down_time, 0.0, 1.0))

	var flicker_wave: float = (
		sin(weld_elapsed * 29.0) * 0.5
		+ sin(weld_elapsed * 67.0) * 0.32
		+ sin(weld_elapsed * 113.0) * 0.18
	)
	var target_energy: float = lerpf(
		idle_light_energy,
		maxf(0.0, weld_light_energy + flicker_wave * weld_light_flicker + _spark_flash),
		envelope
	)
	weld_light.light_energy = target_energy
	weld_light.visible = target_energy > 0.005

	var glow_energy: float = lerpf(
		idle_emission_energy,
		weld_emission_energy + flicker_wave * 0.6 + _spark_flash * 0.8,
		envelope
	)
	_set_glow_emission(glow_energy)


func _run_weld_strike(lead_time: float) -> void:
	if enable_head_motion and not _head_parts.is_empty():
		if _head_tween != null and _head_tween.is_valid():
			_head_tween.kill()
		_head_tween = create_tween()
		var down_duration: float = maxf(0.05, lead_time)
		for i in range(_head_parts.size()):
			var tw := _head_tween.parallel() if i > 0 else _head_tween
			tw.tween_property(
				_head_parts[i],
				"position:y",
				_head_rest_y[i] - head_stroke_distance,
				down_duration
			).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_head_tween.tween_callback(_fire_spark_burst)
		_head_tween.tween_interval(0.12)
		for i in range(_head_parts.size()):
			var tw := _head_tween.parallel() if i > 0 else _head_tween
			tw.tween_property(
				_head_parts[i],
				"position:y",
				_head_rest_y[i],
				0.22
			).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_fire_spark_burst()


func _fire_spark_burst() -> void:
	if state != State.WELDING:
		return
	spark_burst_count += 1
	_spark_flash = spark_flash_boost
	weld_sparks.emitting = false
	weld_sparks.restart()
	weld_sparks.emitting = true


func _finish_welding() -> void:
	if production_enabled and state == State.WELDING:
		cells -= 2
		output_pending = true
		battery_produced.emit()
	state = State.IDLE
	weld_elapsed = 0.0
	_spark_flash = 0.0
	_reset_head_motion()
	_apply_idle_visuals()
	_update_prompt_visibility()


func _reset_head_motion() -> void:
	if _head_tween != null and _head_tween.is_valid():
		_head_tween.kill()
		_head_tween = null
	for i in range(_head_parts.size()):
		_head_parts[i].position.y = _head_rest_y[i]


func _apply_idle_visuals() -> void:
	weld_light.light_energy = idle_light_energy
	weld_light.visible = idle_light_energy > 0.005
	weld_sparks.emitting = false
	_set_glow_emission(idle_emission_energy)


func _set_glow_emission(energy: float) -> void:
	for mat in _glow_materials:
		mat.emission_energy_multiplier = maxf(0.0, energy)


func _cache_model_parts() -> void:
	_head_parts.clear()
	_head_rest_y.clear()
	_glow_materials.clear()

	for part_name in HEAD_PART_NAMES:
		var node := model_root.find_child(part_name, true, false) as MeshInstance3D
		if node != null:
			_head_parts.append(node)
			_head_rest_y.append(node.position.y)

	# Duplicate emissive materials per instance so the imported GLB stays untouched.
	for glow_name in GLOW_PART_NAMES:
		var node := model_root.find_child(glow_name, true, false) as MeshInstance3D
		if node == null or node.mesh == null or node.mesh.get_surface_count() == 0:
			continue
		var source_mat := node.get_active_material(0) as StandardMaterial3D
		if source_mat == null:
			continue
		var unique_mat := source_mat.duplicate() as StandardMaterial3D
		unique_mat.emission_enabled = true
		node.set_surface_override_material(0, unique_mat)
		_glow_materials.append(unique_mat)


func _update_prompt_visibility() -> void:
	prompt_label.visible = state == State.IDLE and is_player_in_range()
	if production_enabled:
		prompt_label.text = "出口堵塞，请取走成品箱" if output_pending else ("E  点焊电池组" if cells == 2 else "等待电芯 %d/2" % cells)


func _on_interaction_body_entered(body: Node3D) -> void:
	if not (body is CharacterBody3D):
		return
	if not _bodies_in_range.has(body):
		_bodies_in_range.append(body)
	_update_prompt_visibility()


func _on_interaction_body_exited(body: Node3D) -> void:
	_bodies_in_range.erase(body)
	_update_prompt_visibility()
