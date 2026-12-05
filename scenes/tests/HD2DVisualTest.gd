extends Node3D
## Test-only materials, collision, and background A/B controls;
## imported GLBs and production scenes stay intact.

@export var floor_material: Material
@export var wall_material: Material
@export var column_material: Material
@export_range(40.0, 90.0, 1.0) var background_depth_from_camera: float = 65.0

# Shift camera and target together to frame the workshop without changing pitch.
const CAMERA_TARGET := Vector3(5.6, 0.45, -6.711)
const INSTRUCTIONS_BASE := "HD-2D Visual Test | WASD: move | Shift: run | E: weld | N: Neon | J: Sign | B: Bg | [/]: Blur | -/=: Bright | F9: Clean"
const BLUR_STEP := 0.5
const BRIGHTNESS_STEP := 0.05

var collision_mesh_count: int = 0
var _screenshot_mode: bool = false
var _last_cam_xform := Transform3D()
var _last_cam_size: float = -1.0
var _last_cam_fov: float = -1.0
var _last_cam_proj: int = -1
var _last_vp_size := Vector2.ZERO

@onready var camera_3d: Camera3D = $Camera3D
@onready var neon_backdrop: Node3D = get_node_or_null("NeonBackdropRig")
@onready var kowloon_sign: Node3D = get_node_or_null("KowloonNeonSign3D")
@onready var cyber_background: MeshInstance3D = get_node_or_null("CyberCityBackground")
@onready var instructions_layer: CanvasLayer = get_node_or_null("Instructions")
@onready var instructions_label: Label = get_node_or_null("Instructions/Label")


func _ready() -> void:
	$XuZhixia3D.order_accepted.connect(_prepare_smart_crate_order)
	$XuZhixia3D.order_completed.connect(_complete_smart_crate_order)
	$SpotWelder3DTest/OutputDock.crate_placed.connect(_watch_output_crate)
	camera_3d.look_at(CAMERA_TARGET, Vector3.UP)
	for node in $Apartment.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var mesh_name := str(mesh_instance.name)
			if mesh_name.begins_with("Floor_"):
				mesh_instance.material_override = floor_material
			elif mesh_name.begins_with("Column_") and column_material != null:
				mesh_instance.material_override = column_material
			else:
				mesh_instance.material_override = wall_material
			# Concave static triangles preserve the continuous floor and all five doors.
			mesh_instance.create_trimesh_collision()
			collision_mesh_count += 1

	# Keep neon fill lights active while hiding temporary blockout backdrop meshes
	# so they never obscure CyberCityBackground.
	_hide_temporary_neon_backdrop_meshes()
	get_viewport().size_changed.connect(_sync_background_to_camera)
	_sync_background_to_camera()
	_update_instructions_text()

func _prepare_smart_crate_order(order: Resource) -> void:
	$SpotWelder3DTest/OutputDock.crate_capacity = order.quantity
	var crate = $SpotWelder3DTest/OutputDock.crate
	if is_instance_valid(crate):
		crate.configure(&"battery_set", order.quantity)
		_watch_output_crate(crate)

func _watch_output_crate(crate: SmartCrate) -> void:
	var callback := _refresh_crate_progress.bind(crate)
	if not crate.contents_changed.is_connected(callback):
		crate.contents_changed.connect(callback)
	_refresh_crate_progress(crate)

func _refresh_crate_progress(crate: SmartCrate) -> void:
	if $XuZhixia3D.has_accepted_order and not $XuZhixia3D.order_delivered:
		$TaskOrderHUD.set_progress(crate.quantity)

func _complete_smart_crate_order(order: Resource) -> void:
	$TaskOrderHUD.complete_order(order.reward)


func _process(_delta: float) -> void:
	if cyber_background == null or not cyber_background.visible:
		return
	var vp_size := get_viewport().get_visible_rect().size
	if (
		camera_3d.global_transform != _last_cam_xform
		or not is_equal_approx(camera_3d.size, _last_cam_size)
		or not is_equal_approx(camera_3d.fov, _last_cam_fov)
		or camera_3d.projection != _last_cam_proj
		or vp_size != _last_vp_size
	):
		_sync_background_to_camera()


func _hide_temporary_neon_backdrop_meshes() -> void:
	if neon_backdrop == null:
		return
	for node in neon_backdrop.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visible = false


func _get_background_material() -> ShaderMaterial:
	if cyber_background == null or cyber_background.mesh == null:
		return null
	var mat := cyber_background.get_active_material(0)
	return mat as ShaderMaterial


func _sync_background_to_camera() -> void:
	if cyber_background == null or camera_3d == null:
		return
	var quad := cyber_background.mesh as QuadMesh
	if quad == null:
		return

	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var vp_aspect: float = vp_size.x / vp_size.y

	var safe_depth: float = clampf(background_depth_from_camera, 42.0, camera_3d.far - 5.0)
	var view_w: float
	var view_h: float
	if camera_3d.projection == Camera3D.PROJECTION_ORTHOGONAL:
		if camera_3d.keep_aspect == Camera3D.KEEP_HEIGHT:
			view_h = camera_3d.size
			view_w = view_h * vp_aspect
		else:
			view_w = camera_3d.size
			view_h = view_w / vp_aspect
	else:
		view_h = 2.0 * safe_depth * tan(deg_to_rad(camera_3d.fov * 0.5))
		view_w = view_h * vp_aspect

	var tex_aspect: float = 1672.0 / 941.0
	var shader_mat := _get_background_material()
	if shader_mat != null:
		var tex := shader_mat.get_shader_parameter(&"background_texture") as Texture2D
		if tex != null and tex.get_height() > 0:
			tex_aspect = float(tex.get_width()) / float(tex.get_height())

	# Cover full viewport while preserving original texture aspect ratio (no stretching or black bars).
	var quad_w: float
	var quad_h: float
	if vp_aspect >= tex_aspect:
		quad_w = view_w * 1.02
		quad_h = quad_w / tex_aspect
	else:
		quad_h = view_h * 1.02
		quad_w = quad_h * tex_aspect
	quad.size = Vector2(quad_w, quad_h)

	# Place plane perpendicular to Camera3D, safely behind all foreground buildings and within far clip.
	var cam_forward: Vector3 = -camera_3d.global_basis.z
	cyber_background.global_basis = camera_3d.global_basis
	cyber_background.global_position = camera_3d.global_position + cam_forward * safe_depth

	_last_cam_xform = camera_3d.global_transform
	_last_cam_size = camera_3d.size
	_last_cam_fov = camera_3d.fov
	_last_cam_proj = camera_3d.projection
	_last_vp_size = vp_size


func is_neon_enabled() -> bool:
	return neon_backdrop != null and neon_backdrop.visible


func set_neon_enabled(enabled: bool) -> void:
	if neon_backdrop == null:
		return
	neon_backdrop.visible = enabled
	_update_instructions_text()


func is_sign_enabled() -> bool:
	return kowloon_sign != null and kowloon_sign.is_neon_enabled()


func set_sign_enabled(enabled: bool) -> void:
	if kowloon_sign == null:
		return
	kowloon_sign.set_neon_enabled(enabled)
	_update_instructions_text()


func is_background_enabled() -> bool:
	return cyber_background != null and cyber_background.visible


func set_background_enabled(enabled: bool) -> void:
	if cyber_background == null:
		return
	cyber_background.visible = enabled
	if enabled:
		_sync_background_to_camera()
	_update_instructions_text()


func get_background_blur() -> float:
	var mat := _get_background_material()
	return float(mat.get_shader_parameter(&"blur_strength")) if mat != null else 0.0


func set_background_blur(value: float) -> void:
	var mat := _get_background_material()
	if mat == null:
		return
	mat.set_shader_parameter(&"blur_strength", clampf(value, 0.0, 5.0))
	_update_instructions_text()


func get_background_brightness() -> float:
	var mat := _get_background_material()
	return float(mat.get_shader_parameter(&"brightness")) if mat != null else 0.75


func set_background_brightness(value: float) -> void:
	var mat := _get_background_material()
	if mat == null:
		return
	mat.set_shader_parameter(&"brightness", clampf(value, 0.4, 1.2))
	_update_instructions_text()


func is_screenshot_mode() -> bool:
	return _screenshot_mode


func set_screenshot_mode(enabled: bool) -> void:
	_screenshot_mode = enabled
	if instructions_layer != null:
		instructions_layer.visible = not enabled
	elif instructions_label != null:
		instructions_label.visible = not enabled


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F9:
			set_screenshot_mode(not is_screenshot_mode())
			get_viewport().set_input_as_handled()
		KEY_N:
			set_neon_enabled(not is_neon_enabled())
			get_viewport().set_input_as_handled()
		KEY_J:
			set_sign_enabled(not is_sign_enabled())
			get_viewport().set_input_as_handled()
		KEY_B:
			set_background_enabled(not is_background_enabled())
			get_viewport().set_input_as_handled()
		KEY_BRACKETLEFT:
			set_background_blur(get_background_blur() - BLUR_STEP)
			get_viewport().set_input_as_handled()
		KEY_BRACKETRIGHT:
			set_background_blur(get_background_blur() + BLUR_STEP)
			get_viewport().set_input_as_handled()
		KEY_MINUS:
			set_background_brightness(get_background_brightness() - BRIGHTNESS_STEP)
			get_viewport().set_input_as_handled()
		KEY_EQUAL:
			set_background_brightness(get_background_brightness() + BRIGHTNESS_STEP)
			get_viewport().set_input_as_handled()


func _update_instructions_text() -> void:
	if instructions_label == null:
		return
	var neon_text := "ON" if is_neon_enabled() else "OFF"
	var sign_text := "ON" if is_sign_enabled() else "OFF"
	var bg_text := "ON" if is_background_enabled() else "OFF"
	instructions_label.text = "%s\nNeon: %s | Sign: %s | Background: %s | Blur: %.1f | Brightness: %.2f" % [
		INSTRUCTIONS_BASE,
		neon_text,
		sign_text,
		bg_text,
		get_background_blur(),
		get_background_brightness(),
	]
