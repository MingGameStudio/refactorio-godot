extends CharacterBody3D
## Isolated HD-2D experiment. The production Worker controller is never instantiated.

@export var move_speed: float = 3.0
const CHARACTER_HEIGHT: float = 1.9
@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D
@onready var contact_shadow: MeshInstance3D = $ContactShadow

func _ready() -> void:
	# Read the original scene's resource, without running any of its gameplay nodes.
	var source: PackedScene = load("res://Worker.tscn")
	var state: SceneState = source.get_state()
	for node_index in range(state.get_node_count()):
		if state.get_node_name(node_index) != &"AnimatedSprite2D":
			continue
		for property_index in range(state.get_node_property_count(node_index)):
			if state.get_node_property_name(node_index, property_index) == &"sprite_frames":
				sprite.sprite_frames = state.get_node_property_value(node_index, property_index)
	assert(sprite.sprite_frames != null, "Worker SpriteFrames could not be found")
	var frame_height: float = sprite.sprite_frames.get_frame_texture(&"walk", 0).get_height()
	sprite.pixel_size = CHARACTER_HEIGHT / frame_height
	sprite.position.y = CHARACTER_HEIGHT * 0.5
	contact_shadow.top_level = true
	contact_shadow.hide()
	sprite.play(&"idle")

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
	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	_update_contact_shadow()
	if not is_zero_approx(input.x):
		sprite.flip_h = input.x < 0.0
	var horizontal_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	sprite.play(&"walk" if horizontal_speed > 0.05 else &"idle")

