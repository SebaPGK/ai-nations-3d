extends Node3D

## Main AI Nations 3D controller:
## - Connects to FastAPI WebSocket stream (ws://127.0.0.1:8000/ws/world)
## - Renders the asset-dressed 3D Solar System (3 Home Planets + 2 Explorable Moons)
## - Lets viewers click HUD buttons (or press 0..5) to land on any planet/moon's live 3D colony

@export var ws_url: String = "ws://127.0.0.1:8000/ws/world"

@onready var system_root: Node3D = $SystemRoot
@onready var colony_root: Node3D = $ColonyRoot
@onready var central_star: MeshInstance3D = $CentralStar
@onready var camera: Camera3D = $Camera3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var status_label: Label = $HUD/TopBar/StatusLabel
@onready var nav_bar: HBoxContainer = $HUD/NavBar

var _registry: AssetRegistry = AssetRegistry.new()
var _socket: WebSocketPeer = WebSocketPeer.new()
var _connected: bool = false
var _body_nodes: Dictionary = {}
var _orbit_rings: Dictionary = {}
var _latest_world: Dictionary = {}
var _active_view: String = "system"  # "system" | planet_id | moon_id

const SYSTEM_CAM_POS := Vector3(0.0, 34.0, 44.0)
const SYSTEM_CAM_TARGET := Vector3(0.0, 0.0, 0.0)
const COLONY_CAM_POS := Vector3(32.0, 44.0, 68.0)
const COLONY_CAM_TARGET := Vector3(0.0, 2.0, 0.0)

const BIOME_PRESETS := {
	"planet_claude": {
		"ground": Color(0.24, 0.36, 0.25),
		"sky": Color(0.14, 0.28, 0.44),
		"props": ["plant_bulb", "plant_fern", "crystal"],
		"title": "Aurelia (Claude) — Verdant Bio-Dome",
	},
	"planet_chatgpt": {
		"ground": Color(0.36, 0.25, 0.20),
		"sky": Color(0.30, 0.16, 0.14),
		"props": ["rock_spike", "crater", "rock_large_a"],
		"title": "Vulcanis (ChatGPT) — Industrial Forge",
	},
	"planet_gemini": {
		"ground": Color(0.26, 0.33, 0.44),
		"sky": Color(0.10, 0.18, 0.36),
		"props": ["crystal", "alien_ruin", "plant_coral"],
		"title": "Cryon (Gemini) — Crystal Research Tundra",
	},
	"moon_selene": {
		"ground": Color(0.45, 0.56, 0.66),
		"sky": Color(0.04, 0.06, 0.12),
		"props": ["crater", "crystal", "rock_large_b"],
		"title": "Selene Ice Moon — Unclaimed Water-Ice Frontier",
	},
	"moon_kestrel": {
		"ground": Color(0.30, 0.28, 0.26),
		"sky": Color(0.04, 0.04, 0.07),
		"props": ["asteroid_b", "crater", "rock_spike"],
		"title": "Kestrel Ore Asteroid — Rich Rare-Ore Outpost",
	},
}


func _ready() -> void:
	_build_nav_buttons()
	_latest_world = _build_default_preview_world()
	_sync_system_bodies(_latest_world)
	_switch_view("system")

	var err: int = _socket.connect_to_url(ws_url)
	if err != OK:
		status_label.text = "AI Nations 3D — Offline preview mode (start FastAPI on :8000)"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: Key = (event as InputEventKey).keycode
		if k == KEY_0 or k == KEY_ESCAPE:
			_switch_view("system")
		elif k == KEY_1:
			_switch_view("planet_claude")
		elif k == KEY_2:
			_switch_view("planet_chatgpt")
		elif k == KEY_3:
			_switch_view("planet_gemini")
		elif k == KEY_4:
			_switch_view("moon_selene")
		elif k == KEY_5:
			_switch_view("moon_kestrel")


func _process(_delta: float) -> void:
	_socket.poll()
	var state: int = _socket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			status_label.text = "AI Nations 3D — Connected (live world stream)"
		while _socket.get_available_packet_count() > 0:
			var raw: String = _socket.get_packet().get_string_from_utf8()
			_handle_message(raw)
	elif state == WebSocketPeer.STATE_CLOSED and _connected:
		_connected = false
		status_label.text = "AI Nations 3D — Disconnected (showing last snapshot)"


func _build_nav_buttons() -> void:
	var buttons: Array = [
		["system", "[0] Solar System"],
		["planet_claude", "[1] Claude"],
		["planet_chatgpt", "[2] ChatGPT"],
		["planet_gemini", "[3] Gemini"],
		["moon_selene", "[4] Selene Moon"],
		["moon_kestrel", "[5] Kestrel Moon"],
	]
	for item: Array in buttons:
		var btn := Button.new()
		btn.text = str(item[1])
		btn.pressed.connect(_switch_view.bind(str(item[0])))
		nav_bar.add_child(btn)


func _handle_message(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	if msg.get("type", "") != "world_state":
		return
	_latest_world = msg.get("data", {})
	_update_status_header()
	_sync_system_bodies(_latest_world)
	if _active_view != "system":
		_render_colony_surface(_active_view)


func _update_status_header() -> void:
	var day: int = int(_latest_world.get("day", 1))
	var hour: float = float(_latest_world.get("hour", 8.0))
	var planets: Dictionary = _latest_world.get("planets", {})
	var moons: Dictionary = _latest_world.get("moons", {})
	var agents: Dictionary = _latest_world.get("agents", {})
	var view_name: String = "Solar System"
	if _active_view != "system" and BIOME_PRESETS.has(_active_view):
		view_name = str(BIOME_PRESETS[_active_view]["title"])
	status_label.text = "Day %d · %02d:00 | %s | %d Planets · %d Moons · %d Agents" % [
		day,
		int(hour),
		view_name,
		planets.size(),
		moons.size(),
		agents.size(),
	]


func _switch_view(target_id: String) -> void:
	_active_view = target_id
	var is_system: bool = (target_id == "system")
	system_root.visible = is_system
	central_star.visible = is_system
	colony_root.visible = not is_system

	if is_system:
		world_env.environment.background_color = Color(0.03, 0.04, 0.09, 1.0)
		camera.look_at_from_position(SYSTEM_CAM_POS, SYSTEM_CAM_TARGET, Vector3.UP)
	else:
		_render_colony_surface(target_id)
		camera.look_at_from_position(COLONY_CAM_POS, COLONY_CAM_TARGET, Vector3.UP)
	_update_status_header()


func _sync_system_bodies(data: Dictionary) -> void:
	var planets: Dictionary = data.get("planets", {})
	for pid: String in planets.keys():
		var p: Dictionary = planets[pid]
		var r: float = float(p.get("orbit_radius", 20.0)) * 0.68
		var angle: float = deg_to_rad(float(p.get("orbit_angle_deg", 0.0)))
		var color: Color = Color.from_string(str(p.get("color_hex", "#88AACC")), Color.CORNFLOWER_BLUE)
		_ensure_orbit_ring(pid, r, Color(color.r, color.g, color.b, 0.25))
		if not _body_nodes.has(pid):
			var pv := PlanetVisual.new()
			pv.name = pid
			pv.setup_planet(_registry, pid, str(p.get("name", pid)), 2.5, color)
			system_root.add_child(pv)
			_body_nodes[pid] = pv
		(_body_nodes[pid] as Node3D).position = Vector3(cos(angle) * r, 0.0, sin(angle) * r)

	var moons: Dictionary = data.get("moons", {})
	for mid: String in moons.keys():
		var m: Dictionary = moons[mid]
		var r: float = float(m.get("orbit_radius", 24.0)) * 0.68
		var angle: float = deg_to_rad(float(m.get("orbit_angle_deg", 60.0)))
		_ensure_orbit_ring(mid, r, Color(0.6, 0.7, 0.85, 0.16))
		if not _body_nodes.has(mid):
			var mv := PlanetVisual.new()
			mv.name = mid
			mv.setup_moon(_registry, mid, str(m.get("name", mid)), 1.15, str(m.get("resource_type", "water_ice")))
			system_root.add_child(mv)
			_body_nodes[mid] = mv
		(_body_nodes[mid] as Node3D).position = Vector3(cos(angle) * r, 1.2, sin(angle) * r)


func _ensure_orbit_ring(body_id: String, radius: float, color: Color) -> void:
	if _orbit_rings.has(body_id):
		return
	var ring := MeshInstance3D.new()
	ring.name = "Orbit_" + body_id
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.06
	torus.outer_radius = radius + 0.06
	torus.rings = 64
	torus.ring_segments = 6
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	ring.material_override = mat
	system_root.add_child(ring)
	_orbit_rings[body_id] = ring


func _render_colony_surface(body_id: String) -> void:
	for child: Node in colony_root.get_children():
		child.queue_free()

	var preset: Dictionary = BIOME_PRESETS.get(body_id, BIOME_PRESETS["planet_claude"])
	world_env.environment.background_color = preset["sky"]

	# Biome ground pad
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(220.0, 220.0)
	ground.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = preset["ground"]
	gmat.roughness = 0.92
	ground.set_surface_override_material(0, gmat)
	colony_root.add_child(ground)

	# Perimeter biome cliffs & flora ring
	var prop_ids: Array = preset["props"]
	for i: int in range(8):
		var ang: float = float(i) * TAU / 8.0
		var cliff: Node3D = _registry.spawn_environment("cliff_large" if i % 2 == 0 else "rock_large_a")
		cliff.position = Vector3(cos(ang) * 96.0, 0.0, sin(ang) * 96.0)
		cliff.rotation_degrees.y = rad_to_deg(-ang) + 90.0
		colony_root.add_child(cliff)

		var deco: Node3D = _registry.spawn_environment(str(prop_ids[i % prop_ids.size()]))
		deco.position = Vector3(cos(ang + 0.35) * 52.0, 0.0, sin(ang + 0.35) * 52.0)
		colony_root.add_child(deco)

	# Spawn furnished blueprints for home planets (or expedition marker for moons)
	var planets: Dictionary = _latest_world.get("planets", {})
	if planets.has(body_id):
		var planet: Dictionary = planets[body_id]
		for bld_var: Variant in planet.get("buildings", []):
			if typeof(bld_var) != TYPE_DICTIONARY:
				continue
			var bld: Dictionary = bld_var
			var bp: StructureBlueprint = _registry.spawn_blueprint(
				str(bld.get("catalog_id", "pod_hab_small")),
				str(bld.get("status", "operational")),
			)
			var pos: Dictionary = bld.get("position", {})
			bp.position = Vector3(float(pos.get("x", 0.0)), float(pos.get("y", 0.0)), float(pos.get("z", 0.0)))
			bp.rotation_degrees.y = float(bld.get("rotation_y_deg", 0.0))
			colony_root.add_child(bp)

		# Spawn leader + colonists
		var leader: Node3D = _registry.spawn_leader(body_id)
		leader.position = Vector3(0.0, 0.0, -8.0)
		colony_root.add_child(leader)

		for i: int in range(6):
			var cit: Node3D = _registry.spawn_citizen(i)
			var a: float = float(i) * TAU / 6.0
			cit.position = Vector3(cos(a) * 8.0, 0.0, 8.0 + sin(a) * 6.0)
			colony_root.add_child(cit)

		var ship: Node3D = _registry.spawn_vehicle("dropship")
		ship.position = Vector3(36.0, 2.8, 30.0)
		ship.rotation_degrees.y = -45.0
		colony_root.add_child(ship)
	else:
		# Unclaimed moon frontier outpost preview
		var rover: Node3D = _registry.spawn_vehicle("buggy")
		rover.position = Vector3(-6.0, 0.0, 6.0)
		colony_root.add_child(rover)
		var planned_pad: StructureBlueprint = _registry.spawn_blueprint("landing_pad", "planned")
		planned_pad.position = Vector3(12.0, 0.0, -6.0)
		colony_root.add_child(planned_pad)


func _build_default_preview_world() -> Dictionary:
	var starter_buildings := [
		{"catalog_id": "command_tower", "position": {"x": 0.0, "y": 0.0, "z": -34.0}, "rotation_y_deg": 0.0, "status": "operational"},
		{"catalog_id": "pod_hab_large", "position": {"x": -34.0, "y": 0.0, "z": -12.0}, "rotation_y_deg": 25.0, "status": "operational"},
		{"catalog_id": "hydro_silo", "position": {"x": 32.0, "y": 0.0, "z": -10.0}, "rotation_y_deg": -15.0, "status": "operational"},
		{"catalog_id": "cantina_hub", "position": {"x": 0.0, "y": 0.0, "z": 4.0}, "rotation_y_deg": 0.0, "status": "operational"},
		{"catalog_id": "generator", "position": {"x": -24.0, "y": 0.0, "z": 24.0}, "rotation_y_deg": 90.0, "status": "operational"},
		{"catalog_id": "landing_pad", "position": {"x": 36.0, "y": 0.0, "z": 30.0}, "rotation_y_deg": 0.0, "status": "operational"},
		{"catalog_id": "research_lab", "position": {"x": -32.0, "y": 0.0, "z": -34.0}, "rotation_y_deg": 20.0, "status": "planned"},
	]
	return {
		"day": 1,
		"hour": 8.0,
		"planets": {
			"planet_claude": {"name": "Aurelia (Claude)", "color_hex": "#D97757", "orbit_radius": 18.0, "orbit_angle_deg": 0.0, "buildings": starter_buildings},
			"planet_chatgpt": {"name": "Vulcanis (ChatGPT)", "color_hex": "#10A37F", "orbit_radius": 26.0, "orbit_angle_deg": 120.0, "buildings": starter_buildings},
			"planet_gemini": {"name": "Cryon (Gemini)", "color_hex": "#4285F4", "orbit_radius": 34.0, "orbit_angle_deg": 240.0, "buildings": starter_buildings},
		},
		"moons": {
			"moon_selene": {"name": "Selene Ice Moon", "resource_type": "water_ice", "orbit_radius": 22.0, "orbit_angle_deg": 60.0},
			"moon_kestrel": {"name": "Kestrel Ore Asteroid", "resource_type": "rare_ore", "orbit_radius": 30.0, "orbit_angle_deg": 195.0},
		},
		"agents": {},
	}
