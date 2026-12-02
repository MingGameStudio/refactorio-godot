extends CharacterBody3D
## Isolated HD-2D experiment. The production Worker controller is never instantiated.

@export var move_speed: float = 2.0
@export var run_speed: float = 3.5
@export var interact_action: StringName = &"hd2d_interact"
var interaction_modal: Node = null
# Keep visual scale separate from the body transform so movement and physics
# retain their world-space units. Y stretch compensates the elevated camera.
@export_range(0.5, 2.0, 0.01) var visual_scale: float = 1.2
@export_range(1.0, 1.5, 0.01) var vertical_stretch: float = 1.25
const CHARACTER_HEIGHT: float = 1.44
const WALL_CLEARANCE: float = 0.01
@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D
@onready var contact_shadow: MeshInstance3D = $ContactShadow

func _ready() -> void:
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
	if not is_zero_approx(input.x):
		sprite.flip_h = input.x < 0.0
	var horizontal_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if horizontal_speed <= 0.05:
		sprite.play(&"idle")
	else:
		sprite.play(&"run" if running else &"walk")
