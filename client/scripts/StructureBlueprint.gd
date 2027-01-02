class_name StructureBlueprint
extends Node3D

## Placeable furnished colony structure blueprint.
## Renders the main building + curated furniture/props + interaction anchors,
## and supports glowing hologram preview states ("planned" | "constructing" | "operational").

var catalog_id: String = ""
var display_name: String = ""
var footprint_radius: float = 8.0
var status: String = "operational"
var anchors: Dictionary = {}

var _structure_root: Node3D
var _props_root: Node3D
var _footprint_ring: MeshInstance3D
var _status_label: Label3D


func setup(registry: AssetRegistry, building_id: String, initial_status: String = "operational") -> void:
	catalog_id = building_id
	var spec: Dictionary = registry.get_building_spec(building_id)
	display_name = str(spec.get("name", building_id))
	footprint_radius = float(spec.get("footprint_radius", 8.0))
	anchors = spec.get("anchors", {})

	_structure_root = Node3D.new()
	_structure_root.name = "Structure"
	add_child(_structure_root)

	_props_root = Node3D.new()
	_props_root.name = "FurnishedProps"
	add_child(_props_root)

	var main_mesh: Node3D = registry.spawn_building(building_id)
	_structure_root.add_child(main_mesh)

	# Spawn all curated furniture, consoles, planters, lights, and barriers for this blueprint
	var prop_list: Array = spec.get("props", [])
	for item: Variant in prop_list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = item
		var prop_node: Node3D = registry.spawn_prop(str(p.get("prop_id", "")))
		var pos_arr: Array = p.get("pos", [0.0, 0.0, 0.0])
		prop_node.position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		prop_node.rotation_degrees.y = float(p.get("rot_y", 0.0))
		var sc: float = float(p.get("scale", 1.0))
		prop_node.scale = Vector3.ONE * sc
		_props_root.add_child(prop_node)

	_create_footprint_ring()
	_create_status_label()
	set_construction_status(initial_status)


func set_construction_status(new_status: String) -> void:
	status = new_status
	if status == "operational":
		_clear_hologram_override(self)
		_props_root.visible = true
		_footprint_ring.visible = false
		_status_label.visible = false
	elif status == "constructing":
		var amber := _make_hologram_material(Color(1.0, 0.62, 0.12, 0.24), Color(1.0, 0.55, 0.1))
		_apply_hologram_override(_structure_root, amber)
		_props_root.visible = false
		_set_ring_color(Color(1.0, 0.68, 0.15, 0.85))
		_footprint_ring.visible = true
		_status_label.text = "BUILDING: " + display_name
		_status_label.modulate = Color(1.0, 0.82, 0.35)
		_status_label.visible = true
	else:
		# "planned" blueprint hologram proposed by an AI Leader
		var cyan := _make_hologram_material(Color(0.22, 0.85, 1.0, 0.28), Color(0.15, 0.8, 1.0))
		_apply_hologram_override(_structure_root, cyan)
		_props_root.visible = false
		_set_ring_color(Color(0.22, 0.85, 1.0, 0.9))
		_footprint_ring.visible = true
		_status_label.text = "BLUEPRINT: " + display_name
		_status_label.modulate = Color(0.5, 0.95, 1.0)
		_status_label.visible = true


func get_anchor_world_pos(anchor_name: String) -> Vector3:
	if anchors.has(anchor_name):
		var a: Array = anchors[anchor_name]
		return to_global(Vector3(float(a[0]), float(a[1]), float(a[2])))
	return to_global(Vector3(0.0, 0.0, footprint_radius))


func _create_footprint_ring() -> void:
	_footprint_ring = MeshInstance3D.new()
	_footprint_ring.name = "FootprintRing"
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(1.0, footprint_radius - 0.35)
	torus.outer_radius = footprint_radius
	torus.rings = 32
	torus.ring_segments = 8
	_footprint_ring.mesh = torus
	_footprint_ring.position.y = 0.18
	add_child(_footprint_ring)


func _create_status_label() -> void:
	_status_label = Label3D.new()
	_status_label.name = "BlueprintLabel"
	_status_label.position = Vector3(0.0, 12.5, 0.0)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.font = SciFiTheme.font_display_semi()
	_status_label.pixel_size = 0.011
	_status_label.font_size = 64
	_status_label.outline_size = 14
	add_child(_status_label)


func _set_ring_color(color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	_footprint_ring.material_override = mat


func _make_hologram_material(albedo: Color, emission: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat


func _apply_hologram_override(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child: Node in node.get_children():
		_apply_hologram_override(child, mat)


func _clear_hologram_override(node: Node) -> void:
	if node is MeshInstance3D and node != _footprint_ring:
		(node as MeshInstance3D).material_override = null
	for child: Node in node.get_children():
		_clear_hologram_override(child)
