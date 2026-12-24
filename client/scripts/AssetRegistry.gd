class_name AssetRegistry
extends RefCounted

## Loads res://data/building_catalog.json and instantiates licensed Synty prefabs
## when available locally, or clean procedural fallback meshes when cloned without Synty.

const CATALOG_PATH := "res://data/building_catalog.json"

var _catalog: Dictionary = {}
var _buildings_by_id: Dictionary = {}


func _init() -> void:
	_load_catalog()


func _load_catalog() -> void:
	if not FileAccess.file_exists(CATALOG_PATH):
		push_warning("AssetRegistry: missing catalog at " + CATALOG_PATH)
		return
	var text: String = FileAccess.get_file_as_string(CATALOG_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("AssetRegistry: invalid JSON in " + CATALOG_PATH)
		return
	_catalog = parsed
	for bld: Variant in _catalog.get("buildings", []):
		if typeof(bld) == TYPE_DICTIONARY and bld.has("id"):
			_buildings_by_id[str(bld["id"])] = bld


func get_building_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in _buildings_by_id.keys():
		ids.append(str(key))
	return ids


func get_building_spec(building_id: String) -> Dictionary:
	return _buildings_by_id.get(building_id, {})


func spawn_blueprint(building_id: String, status: String = "operational") -> StructureBlueprint:
	var bp := StructureBlueprint.new()
	bp.name = "bp_" + building_id
	bp.setup(self, building_id, status)
	return bp


func spawn_building(building_id: String) -> Node3D:
	var spec: Dictionary = _buildings_by_id.get(building_id, {})
	var scene_path: String = str(spec.get("godot_scene", ""))
	var inst: Node3D = _try_instantiate(scene_path)
	if inst != null:
		inst.name = building_id
		return inst
	return _make_fallback_box(building_id, spec.get("fallback", {}))


func spawn_prop(prop_id: String) -> Node3D:
	var props: Dictionary = _catalog.get("props", {})
	var inst: Node3D = _try_instantiate(str(props.get(prop_id, "")))
	if inst != null:
		inst.name = prop_id
		return inst
	return _make_fallback_box(prop_id, {"size": [1.0, 1.0, 1.0], "color": "#ADB5BD"})


func spawn_vehicle(vehicle_id: String) -> Node3D:
	var vehicles: Dictionary = _catalog.get("vehicles", {})
	var inst: Node3D = _try_instantiate(str(vehicles.get(vehicle_id, "")))
	if inst != null:
		inst.name = vehicle_id
		return inst
	return _make_fallback_box(vehicle_id, {"size": [4.0, 2.0, 6.0], "color": "#CED4DA"})


func spawn_leader(planet_id: String) -> Node3D:
	var leaders: Dictionary = _catalog.get("leaders", {})
	var inst: Node3D = _try_instantiate(str(leaders.get(planet_id, "")))
	if inst != null:
		inst.name = "leader_" + planet_id
		return inst
	return _make_fallback_capsule("leader_" + planet_id, Color("#FFD43B"))


func spawn_citizen(archetype_index: int) -> Node3D:
	var list: Array = _catalog.get("citizens", [])
	if list.size() > 0:
		var path: String = str(list[archetype_index % list.size()])
		var inst: Node3D = _try_instantiate(path)
		if inst != null:
			inst.name = "citizen_%d" % archetype_index
			return inst
	return _make_fallback_capsule("citizen_%d" % archetype_index, Color("#74C0FC"))


func spawn_environment(prop_id: String) -> Node3D:
	var env_map: Dictionary = _catalog.get("environment", {})
	var inst: Node3D = _try_instantiate(str(env_map.get(prop_id, "")))
	if inst != null:
		inst.name = prop_id
		return inst
	return _make_fallback_box(prop_id, {"size": [2.0, 2.0, 2.0], "color": "#495057"})


func has_synty_assets() -> bool:
	var spec: Dictionary = _buildings_by_id.get("command_tower", {})
	return ResourceLoader.exists(str(spec.get("godot_scene", "")))


func _try_instantiate(scene_path: String) -> Node3D:
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return null
	var res: Resource = load(scene_path)
	if res is PackedScene:
		var node: Node = (res as PackedScene).instantiate()
		if node is Node3D:
			return node as Node3D
	return null


func _make_fallback_box(node_name: String, fallback: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	var sz: Array = fallback.get("size", [4.0, 4.0, 4.0])
	box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
	mesh_inst.mesh = box
	mesh_inst.position.y = box.size.y * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.from_string(str(fallback.get("color", "#88AACC")), Color.CORNFLOWER_BLUE)
	mesh_inst.set_surface_override_material(0, mat)
	root.add_child(mesh_inst)
	return root


func _make_fallback_capsule(node_name: String, color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var mesh_inst := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.8
	mesh_inst.mesh = cap
	mesh_inst.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh_inst.set_surface_override_material(0, mat)
	root.add_child(mesh_inst)
	return root
