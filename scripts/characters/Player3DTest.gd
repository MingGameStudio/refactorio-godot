extends CharacterBody3D
## Isolated HD-2D experiment. The production Worker controller is never instantiated.

@export var move_speed: float = 2.0
@export var run_speed: float = 3.5
@export var interact_action: StringName = &"hd2d_interact"
@export_group("Auto Step-up")
@export_range(0.0, 1.5, 0.01) var max_step_height: float = 1.0
@export_range(0.1, 12.0, 0.1) var step_up_speed: float = 12.0
@export_range(0.15, 0.4, 0.01) var step_duration: float = 0.22
@export_range(0.1, 0.3, 0.01) var run_step_duration: float = 0.16
@export_range(0.1, 12.0, 0.1) var step_down_speed: float = 3.0
@export_group("")
var _step_crate: SmartCrate
var _step_height: float = 0.0
var _step_direction := Vector3.ZERO
var _step_time: float = 0.0
var _step_start := Vector3.ZERO
var _step_target := Vector3.ZERO
var _step_duration: float = 0.22
var interaction_modal: Node = null
signal carrying_changed(item: Node3D)
@export var carry_animation_frames: SpriteFrames
@export_range(0.0, 0.3, 0.01) var carry_run_lowering: float = 0.10
var carried_item: Node3D
var credits: int = 0
var _carry_rest := Transform3D.IDENTITY
@onready var carry_anchor: Marker3D = $CarryAnchor
@onready var carried_collision: CollisionShape3D = $CarriedCollision
# Keep visual scale separate from the body transform so movement and physics
# retain their world-space units. Y stretch compensates the elevated camera.
@export_range(0.5, 2.0, 0.01) var visual_scale: float = 1.2
@export_range(1.0, 1.5, 0.01) var vertical_stretch: float = 1.25
const CHARACTER_HEIGHT: float = 1.44
const WALL_CLEARANCE: float = 0.01
@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D
@onready var contact_shadow: MeshInstance3D = $ContactShadow

func _ready() -> void:
	add_to_group(&"hd2d_players")
	assert(sprite.sprite_frames != null, "Worker animation SpriteFrames must be assigned")
	var frame_height: float = sprite.sprite_frames.get_frame_texture(&"idle", 0).get_height()
	sprite.pixel_size = CHARACTER_HEIGHT * visual_scale / frame_height
	sprite.scale = Vector3(1.0, vertical_stretch, 1.0)
	var visual_height := CHARACTER_HEIGHT * visual_scale * vertical_stretch
	sprite.position.y = visual_height * 0.5
	# A fully camera-facing quad tilts into walls under the elevated camera.
	# Keep it upright, with real depth testing so foreground walls still occlude it.
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	var max_width: float = 0.0
	for animation in sprite.sprite_frames.get_animation_names():
		for frame in sprite.sprite_frames.get_frame_count(animation):
			max_width = maxf(max_width, sprite.sprite_frames.get_frame_texture(animation, frame).get_width())
	var collider: CollisionShape3D = $CollisionShape3D
	var capsule := CapsuleShape3D.new()
	capsule.height = visual_height
	capsule.radius = max_width * sprite.pixel_size * 0.5 + WALL_CLEARANCE
	collider.shape = capsule
	collider.position.y = visual_height * 0.5
	contact_shadow.top_level = true
	contact_shadow.hide()
	_carry_rest = carry_anchor.transform
	# Keep shared resources and the normal wall-clearance calculation unchanged.
	if carry_animation_frames != null:
		sprite.sprite_frames = sprite.sprite_frames.duplicate()
		for animation in carry_animation_frames.get_animation_names():
			sprite.sprite_frames.add_animation(animation)
			sprite.sprite_frames.set_animation_speed(animation, carry_animation_frames.get_animation_speed(animation))
			sprite.sprite_frames.set_animation_loop(animation, true)
			for i in carry_animation_frames.get_frame_count(animation):
				sprite.sprite_frames.add_frame(animation, carry_animation_frames.get_frame_texture(animation, i))
	sprite.play(&"idle")

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(interaction_modal):
		interaction_modal.handle_input(event)
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed(interact_action) or event.is_echo():
		return
	var nearest: Node3D = null
	var nearest_distance: float = INF
	for candidate in get_tree().get_nodes_in_group(&"hd2d_interactables"):
		if not candidate.can_interact(self):
			continue
		var distance := global_position.distance_squared_to(candidate.global_position)
		if distance < nearest_distance:
			nearest = candidate
			nearest_distance = distance
	if nearest != null and nearest.interact(self):
		get_viewport().set_input_as_handled()

func _update_contact_shadow() -> void:
	# Project onto real ground independently of the player's vertical position.
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.2, global_position + Vector3.DOWN * 4.0, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	contact_shadow.visible = not hit.is_empty() and hit.normal.dot(Vector3.UP) > 0.5
	if contact_shadow.visible:
		var normal: Vector3 = hit.normal
		contact_shadow.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), hit.position + normal * 0.008)
		if hit.collider is SmartCrate:
			# Keep the soft footprint within the lid instead of drawing a floating
			# plane past its edges. Ground projection keeps the original full size.
			var crate: SmartCrate = hit.collider
			var local_hit := crate.collider.to_local(hit.position)
			var half_size: Vector3 = (crate.collider.shape as BoxShape3D).size * 0.5
			var shadow_size: Vector2 = (contact_shadow.mesh as PlaneMesh).size
			var fit := Vector3(
				clampf(2.0 * (half_size.x - absf(local_hit.x)) / shadow_size.x, 0.001, 1.0),
				1.0,
				clampf(2.0 * (half_size.z - absf(local_hit.z)) / shadow_size.y, 0.001, 1.0))
			contact_shadow.global_basis = crate.global_basis.scaled_local(fit)

func _support_ray(at: Vector3, above: float, below: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * above,
		at - Vector3.UP * below, collision_mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)

func _try_start_step(direction: Vector3, delta: float, speed: float) -> void:
	if max_step_height <= 0.0 or direction.is_zero_approx() or not is_on_floor():
		return
	var contact := KinematicCollision3D.new()
	if not test_move(global_transform, direction * (speed * delta + 0.025), contact):
		return
	var crate := contact.get_collider() as SmartCrate
	if crate == null or not crate.is_step_surface_ready():
		return
	var radius: float = $CollisionShape3D.shape.radius
	var reach := direction * (radius + speed * delta + 0.04)
	var hit := _support_ray(global_position + reach, max_step_height + 0.02, 0.02)
	if hit.is_empty() or hit.collider != crate or hit.normal.dot(up_direction) < 0.99:
		return
	var rise: float = hit.position.y - global_position.y
	if rise <= 0.025 or rise > max_step_height:
		return
	# Sweep the entire body (including its carried proxy) up and over the edge.
	# Neither a ray alone nor disabling the crate collision is sufficient here.
	var lift := Vector3.UP * (rise + safe_margin * 2.0)
	if test_move(global_transform, lift):
		return
	var raised := global_transform
	raised.origin += lift
	if test_move(raised, reach):
		return
	_step_crate = crate
	_step_height = hit.position.y + safe_margin * 2.0
	_step_direction = direction
	_step_time = 0.0
	_step_start = global_position
	_step_target = global_position + reach
	_step_target.y = _step_height
	# Ease the lift early to clear the capsule's rounded toe while advancing.
	# Slower Inspector ascent limits can intentionally lengthen the stride.
	var duration := run_step_duration if Input.is_action_pressed("hd2d_run") else step_duration
	_step_duration = maxf(duration, 2.0 * rise / step_up_speed)

func _cancel_step() -> void:
	_step_crate = null
	_step_time = 0.0
	# The climb is controlled motion, not a jump impulse to retain on release.
	velocity.y = minf(velocity.y, 0.0)

func _update_step_velocity(direction: Vector3, delta: float) -> bool:
	if not is_instance_valid(_step_crate):
		if _step_time > 0.0:
			_cancel_step()
		return false
	_step_time += delta
	# Releasing/reversing WASD, removing the support, or a blocked approach
	# immediately returns control to gravity; never leave an invisible platform.
	if direction.dot(_step_direction) < 0.5 or not _step_crate.is_step_surface_ready() or _step_time > _step_duration + 0.15:
		_cancel_step()
		return false
	var ahead := _support_ray(global_position + direction * ($CollisionShape3D.shape.radius + 0.06),
		max_step_height + 0.03, 0.03)
	var beneath := _support_ray(global_position, 0.02, 0.04)
	if not beneath.is_empty() and beneath.collider == _step_crate and global_position.y >= _step_height - 0.01:
		_cancel_step()
		return false
	if ahead.is_empty() or ahead.collider != _step_crate:
		_cancel_step()
		return false
	var phase := clampf(_step_time / _step_duration, 0.0, 1.0)
	var next := _step_start.lerp(_step_target, phase)
	next.y = lerpf(_step_start.y, _step_height, 1.0 - (1.0 - phase) * (1.0 - phase))
	# Move the real body diagonally using normal collision response. Never
	# teleport onto the lid or temporarily disable collisions with the crate.
	var motion := (next - global_position) / delta
	var horizontal := Vector2(motion.x, motion.z).limit_length(6.0)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	velocity.y = clampf(motion.y, 0.0, step_up_speed)
	return true

func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if is_instance_valid(interaction_modal):
		input = Vector2.ZERO
	var camera := get_viewport().get_camera_3d()
	var right := Vector3.RIGHT
	var forward := Vector3.FORWARD
	if camera != null:
		right = camera.global_basis.x
		right.y = 0.0
		right = right.normalized()
		forward = -camera.global_basis.z
		forward.y = 0.0
		forward = forward.normalized()
	var direction := right * input.x - forward * input.y
	if not is_zero_approx(input.x):
		var next_flip := input.x < 0.0
		if not is_carrying() or _carry_fits(carried_item, _carry_pose(next_flip)):
			sprite.flip_h = next_flip
	_update_carry_pose()
	var running := Input.is_action_pressed("hd2d_run") and not input.is_zero_approx()
	var speed := run_speed if running else move_speed
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if not is_instance_valid(_step_crate):
		_try_start_step(direction, delta, speed)
	var stepping := _update_step_velocity(direction, delta)
	if not stepping:
		velocity.y = maxf(velocity.y - 9.8 * delta, -step_down_speed) if not is_on_floor() else -0.1
	# A long floor snap teleports the last portion of a descent.
	floor_snap_length = 0.0 if stepping else 0.02
	move_and_slide()
	if stepping and is_on_ceiling():
		_cancel_step()
	_update_contact_shadow()
	var horizontal_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	var animation := "idle" if horizontal_speed <= 0.05 and not stepping else ("run" if running else "walk")
	if is_carrying():
		animation = "hold_" + animation
	sprite.play(animation)
	_update_carry_pose()

func is_carrying() -> bool:
	return is_instance_valid(carried_item) and not carried_item.is_queued_for_deletion()

func can_pickup_item(item: Node3D) -> bool:
	if carry_animation_frames == null or is_carrying() or is_instance_valid(interaction_modal):
		return false
	if not is_instance_valid(item) or item.holder != null:
		return false
	var support := _support_ray(global_position, 0.02, 0.06)
	if not support.is_empty() and support.collider == item:
		return false
	if global_position.distance_squared_to(item.global_position) > 2.25:
		return false
	# As in 2D, do not pick up through walls or machines.
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.8, item.global_position + Vector3.UP * 0.2, 1, [get_rid(), item.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func pickup_item(item: Node3D) -> bool:
	if not item.can_interact(self) or not _carry_fits(item, _carry_pose(sprite.flip_h)):
		return false
	# Some items must finish closing before they can attach to the carry anchor.
	if item.has_method("prepare_pickup") and item.prepare_pickup(self):
		return true
	carried_item = item
	carried_collision.shape = item.collider.shape.duplicate()
	item.attach_to(self, carry_anchor)
	carried_collision.disabled = false
	sprite.play(&"hold_idle")
	_update_carry_pose()
	carrying_changed.emit(item)
	return true

func release_carried_item(destination: Node, placement: Transform3D) -> Node3D:
	if not is_carrying():
		return null
	var item := carried_item
	carried_item = null
	carried_collision.disabled = true
	item.detach_to(destination, placement)
	sprite.play(&"idle")
	carrying_changed.emit(null)
	return item

func _carry_pose(flipped: bool) -> Transform3D:
	var camera := get_viewport().get_camera_3d()
	var yaw: float = 0.0
	if camera != null:
		yaw = atan2(-camera.global_basis.x.z, camera.global_basis.x.x)
	var sign_x := -1.0 if flipped else 1.0
	var offset := _carry_rest.origin
	offset.x *= sign_x
	var frame_phase := (sprite.frame + sprite.frame_progress) / maxf(1.0, sprite.sprite_frames.get_frame_count(sprite.animation))
	var amplitude := 0.006 if sprite.animation == &"hold_idle" else 0.018
	offset.y += sin(frame_phase * TAU * 2.0) * amplitude
	# The running pose leans the face forward; keep the crate below its chin.
	if sprite.animation == &"hold_run":
		offset.y -= carry_run_lowering
	var facing := Basis(Vector3.UP, yaw)
	var rotation_y := _carry_rest.basis.get_euler().y * sign_x
	return Transform3D(facing * Basis(Vector3.UP, rotation_y), facing * offset)

func _carry_fits(item: Node3D, pose: Transform3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = item.collider.shape
	query.transform = global_transform * pose * item.collider.transform
	query.collision_mask = 1
	query.exclude = [get_rid(), item.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _update_carry_pose() -> void:
	if not is_carrying():
		carried_collision.disabled = true
		return
	carry_anchor.transform = _carry_pose(sprite.flip_h)
	# A player-owned proxy blocks walls; the carried body's own collision is off.
	carried_collision.transform = carry_anchor.transform * carried_item.collider.transform
