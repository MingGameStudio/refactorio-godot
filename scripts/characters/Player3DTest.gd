extends CharacterBody3D
## Isolated HD-2D experiment. The production Worker controller is never instantiated.

@export var move_speed: float = 2.0
@export var run_speed: float = 3.5
@export var interact_action: StringName = &"hd2d_interact"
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
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	_update_contact_shadow()
	var horizontal_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	var animation := "idle" if horizontal_speed <= 0.05 else ("run" if running else "walk")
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
