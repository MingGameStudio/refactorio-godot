extends Node3D
## Reusable 3D Kowloon Building Block A neon sign wrapper.
## Duplicates only emissive GLB materials per instance so shared imports stay untouched.

@export_group("Neon State")
@export var neon_enabled: bool = true:
	set(value):
		neon_enabled = value
		if is_node_ready():
			_apply_neon_state()

@export_group("Emission")
@export_range(0.0, 3.0, 0.05) var emission_strength_scale: float = 1.0:
	set(value):
		emission_strength_scale = value
		if is_node_ready():
			_apply_neon_state()

@export_group("Local Pink Rim Light")
@export var neon_light_color: Color = Color(1.0, 0.243137, 0.647059, 1.0):
	set(value):
		neon_light_color = value
		if is_node_ready():
			_apply_neon_state()
@export_range(0.0, 6.0, 0.1) var neon_light_energy: float = 1.9:
	set(value):
		neon_light_energy = value
		if is_node_ready():
			_apply_neon_state()
@export_range(0.5, 12.0, 0.1) var neon_light_range: float = 4.5:
	set(value):
		neon_light_range = value
		if is_node_ready():
			_apply_neon_state()

var _emissive_entries: Array[Dictionary] = []

@onready var sign_model: Node3D = $SignModel
@onready var neon_light: OmniLight3D = $NeonLight
@onready var sign_anchor: Marker3D = $SignAnchor


func _ready() -> void:
	_cache_emissive_materials()
	_apply_neon_state()


func set_neon_enabled(enabled: bool) -> void:
	neon_enabled = enabled


func is_neon_enabled() -> bool:
	return neon_enabled


func _cache_emissive_materials() -> void:
	_emissive_entries.clear()
	var duplicated_by_source := {}
	for node in sign_model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for surf in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(surf) as StandardMaterial3D
			if mat == null or not mat.emission_enabled:
				continue
			var unique_mat: StandardMaterial3D
			if duplicated_by_source.has(mat):
				unique_mat = duplicated_by_source[mat]
			else:
				unique_mat = mat.duplicate() as StandardMaterial3D
				duplicated_by_source[mat] = unique_mat
				var profile := _resolve_linear_safe_neon_profile(mat)
				_emissive_entries.append({
					"mat": unique_mat,
					"base_energy": profile["energy"],
					"base_emission": profile["emission"],
					"base_albedo": profile["albedo"],
				})
			mi.set_surface_override_material(surf, unique_mat)


func _resolve_linear_safe_neon_profile(source_mat: StandardMaterial3D) -> Dictionary:
	# Preserve GLB emissive material assignment while keeping vibrant pink saturation
	# under Linear tonemapping (without global glow clipping RGB channels to white).
	match source_mat.resource_name:
		"M_Neon_HotPink":
			return {
				"albedo": Color(0.95, 0.08, 0.50, 1.0),
				"emission": Color(1.0, 0.06, 0.48, 1.0),
				"energy": 1.65,
			}
		"M_Neon_Text":
			return {
				"albedo": Color(1.0, 0.84, 0.94, 1.0),
				"emission": Color(1.0, 0.78, 0.92, 1.0),
				"energy": 1.15,
			}
		"M_Neon_Text_Sub":
			return {
				"albedo": Color(1.0, 0.46, 0.78, 1.0),
				"emission": Color(1.0, 0.36, 0.74, 1.0),
				"energy": 1.35,
			}
		_:
			return {
				"albedo": source_mat.albedo_color,
				"emission": source_mat.emission,
				"energy": source_mat.emission_energy_multiplier,
			}


func _apply_neon_state() -> void:
	for entry in _emissive_entries:
		var mat: StandardMaterial3D = entry["mat"]
		var base_energy: float = entry["base_energy"]
		var base_emission: Color = entry["base_emission"]
		var base_albedo: Color = entry["base_albedo"]
		if neon_enabled:
			mat.emission_enabled = true
			mat.emission = base_emission
			mat.emission_energy_multiplier = maxf(0.0, base_energy * emission_strength_scale)
			mat.albedo_color = base_albedo
		else:
			mat.emission_enabled = false
			mat.emission_energy_multiplier = 0.0
			# Dim glass tube appearance when powered off
			mat.albedo_color = base_albedo * Color(0.28, 0.24, 0.30, 1.0)

	if neon_light != null:
		neon_light.light_color = neon_light_color
		neon_light.omni_range = neon_light_range
		neon_light.light_energy = neon_light_energy if neon_enabled else 0.0
		neon_light.visible = neon_enabled and neon_light_energy > 0.005
