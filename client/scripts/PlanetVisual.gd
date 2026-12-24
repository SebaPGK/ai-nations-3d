class_name PlanetVisual
extends Node3D

## Asset-dressed 3D Planet or Moon diorama for the Solar System view.
## Combines a stylized planet core + atmospheric glow + miniature Synty colony/ring/ship assets.

var body_id: String = ""
var is_moon: bool = false
var _spin_pivot: Node3D
var _orbit_pivot: Node3D
var _spin_speed: float = 0.22
var _ship_speed: float = 0.75


func setup_planet(
	registry: AssetRegistry,
	pid: String,
	label_text: String,
	radius: float,
	color: Color,
) -> void:
	body_id = pid
	is_moon = false

	_spin_pivot = Node3D.new()
	_spin_pivot.name = "SpinPivot"
	add_child(_spin_pivot)

	_orbit_pivot = Node3D.new()
	_orbit_pivot.name = "OrbitPivot"
	add_child(_orbit_pivot)

	# Core sphere with biome tint
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 28
	sphere.rings = 16
	core.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.72
	mat.metallic = 0.08
	core.set_surface_override_material(0, mat)
	_spin_pivot.add_child(core)

	# Translucent atmospheric rim shell
	var atmo := MeshInstance3D.new()
	var atmo_sphere := SphereMesh.new()
	atmo_sphere.radius = radius * 1.12
	atmo_sphere.height = radius * 2.24
	atmo.mesh = atmo_sphere
	var atmo_mat := StandardMaterial3D.new()
	atmo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	atmo_mat.albedo_color = Color(color.r, color.g, color.b, 0.16)
	atmo_mat.emission_enabled = true
	atmo_mat.emission = color
	atmo_mat.emission_energy_multiplier = 0.5
	atmo_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	atmo.set_surface_override_material(0, atmo_mat)
	add_child(atmo)

	# Dress each home planet with distinct Synty clouds, orbital rocks, mini colony & ship
	if pid == "planet_claude":
		_add_scaled_env(registry, "cloud_ring_a", _spin_pivot, Vector3.ZERO, 0.085)
		_add_scaled_building(registry, "command_tower", _spin_pivot, Vector3(0.0, radius * 0.92, 0.0), 0.075)
		_add_scaled_env(registry, "plant_bulb", _spin_pivot, Vector3(radius * 0.55, radius * 0.75, 0.0), 0.14)
		_add_orbiting_ship(registry, "dropship", radius * 1.7, 0.08)
	elif pid == "planet_chatgpt":
		_add_scaled_env(registry, "floating_rocks_a", _orbit_pivot, Vector3.ZERO, 0.12)
		_add_scaled_building(registry, "ore_refinery", _spin_pivot, Vector3(0.0, radius * 0.92, 0.0), 0.065)
		_add_scaled_building(registry, "comms_array", _spin_pivot, Vector3(-radius * 0.45, radius * 0.80, 0.2), 0.07)
		_add_orbiting_ship(registry, "rocket", radius * 1.75, 0.065)
	else:
		_add_scaled_env(registry, "cloud_ring_b", _spin_pivot, Vector3.ZERO, 0.085)
		_add_scaled_building(registry, "research_lab", _spin_pivot, Vector3(0.0, radius * 0.92, 0.0), 0.085)
		_add_scaled_env(registry, "crystal", _spin_pivot, Vector3(radius * 0.55, radius * 0.78, 0.0), 0.16)
		_add_orbiting_ship(registry, "trade_tug", radius * 1.65, 0.10)

	_add_label(label_text, radius + 3.4, color.lightened(0.5))


func setup_moon(
	registry: AssetRegistry,
	mid: String,
	label_text: String,
	radius: float,
	resource_type: String,
) -> void:
	body_id = mid
	is_moon = true
	_spin_speed = 0.35

	_spin_pivot = Node3D.new()
	_spin_pivot.name = "SpinPivot"
	add_child(_spin_pivot)

	_orbit_pivot = Node3D.new()
	_orbit_pivot.name = "OrbitPivot"
	add_child(_orbit_pivot)

	if resource_type == "rare_ore" and registry.has_synty_assets():
		# Kestrel Ore Asteroid uses actual 3D Synty asteroid meshes
		_add_scaled_env(registry, "asteroid_a", _spin_pivot, Vector3.ZERO, 0.24)
		_add_scaled_env(registry, "asteroid_b", _orbit_pivot, Vector3(radius * 1.8, 0.4, 0.0), 0.10)
		_add_label(label_text, radius + 1.9, Color(0.92, 0.84, 0.72))
	else:
		# Selene Ice Moon: icy sphere + glowing crystals
		var core := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		core.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.68, 0.86, 0.98)
		mat.roughness = 0.45
		core.set_surface_override_material(0, mat)
		_spin_pivot.add_child(core)
		_add_scaled_env(registry, "crystal", _spin_pivot, Vector3(0.0, radius * 0.9, 0.0), 0.16)
		_add_scaled_env(registry, "crystal", _spin_pivot, Vector3(radius * 0.75, 0.2, 0.0), 0.11)
		_add_label(label_text, radius + 1.6, Color(0.76, 0.92, 1.0))


func _process(delta: float) -> void:
	if _spin_pivot != null:
		_spin_pivot.rotate_y(_spin_speed * delta)
	if _orbit_pivot != null:
		_orbit_pivot.rotate_y(_ship_speed * delta)


func _add_scaled_env(
	registry: AssetRegistry,
	env_id: String,
	parent_node: Node3D,
	offset: Vector3,
	sc: float,
) -> void:
	var n: Node3D = registry.spawn_environment(env_id)
	n.position = offset
	n.scale = Vector3.ONE * sc
	parent_node.add_child(n)


func _add_scaled_building(
	registry: AssetRegistry,
	bld_id: String,
	parent_node: Node3D,
	offset: Vector3,
	sc: float,
) -> void:
	var n: Node3D = registry.spawn_building(bld_id)
	n.position = offset
	n.scale = Vector3.ONE * sc
	parent_node.add_child(n)


func _add_orbiting_ship(
	registry: AssetRegistry,
	vehicle_id: String,
	dist: float,
	sc: float,
) -> void:
	var ship: Node3D = registry.spawn_vehicle(vehicle_id)
	ship.position = Vector3(dist, 0.35, 0.0)
	ship.rotation_degrees = Vector3(0.0, 0.0, -12.0)
	ship.scale = Vector3.ONE * sc
	_orbit_pivot.add_child(ship)


func _add_label(text: String, y_offset: float, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = Vector3(0.0, y_offset, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.pixel_size = 0.016
	lbl.font_size = 96
	lbl.outline_size = 20
	lbl.modulate = color
	add_child(lbl)
