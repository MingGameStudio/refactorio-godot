extends Node3D
## Test-only materials and collision; imported GLB and production scenes stay intact.

@export var floor_material: StandardMaterial3D
@export var wall_material: StandardMaterial3D

const CAMERA_TARGET := Vector3(5.6, 0.8, -6.1)
var collision_mesh_count: int = 0

func _ready() -> void:
	$Camera3D.look_at(CAMERA_TARGET, Vector3.UP)
	for node in $Apartment.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			mesh_instance.material_override = floor_material if str(mesh_instance.name).begins_with("Floor_") else wall_material
			# Concave static triangles preserve the continuous floor and all five doors.
			mesh_instance.create_trimesh_collision()
			collision_mesh_count += 1
