extends Node3D

## Main AI Nations 3D interactive controller:
## - Streams live WorldState + BudgetGovernor telemetry over ws://127.0.0.1:8000/ws/world
## - Renders asset-dressed 3D Solar System + interactive Biome Colonies with walking citizens
## - Provides in-game buttons (Step +4h, Run AI Leader Turn, Inject Crisis) + Orbit/Zoom camera

@export var api_base_url: String = "http://127.0.0.1:8000"
@export var ws_url: String = "ws://127.0.0.1:8000/ws/world"

@onready var system_root: Node3D = $SystemRoot
@onready var colony_root: Node3D = $ColonyRoot
@onready var central_star: MeshInstance3D = $CentralStar
@onready var camera: Camera3D = $Camera3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var action_http: HTTPRequest = $ActionHttp
@onready var status_label: Label = $HUD/TopBar/StatusLabel
@onready var nav_bar: HBoxContainer = $HUD/NavBar
@onready var action_bar: HBoxContainer = $HUD/ActionBar
@onready var inspector_title: Label = $HUD/InspectorPanel/VBox/InspectorTitle
@onready var stats_label: Label = $HUD/InspectorPanel/VBox/StatsLabel
@onready var reasoning_label: Label = $HUD/InspectorPanel/VBox/ReasoningLabel
@onready var speech_label: Label = $HUD/InspectorPanel/VBox/SpeechLabel
@onready var budget_label: Label = $HUD/InspectorPanel/VBox/BudgetLabel
@onready var feedback_label: Label = $HUD/InspectorPanel/VBox/ActionFeedback

var _registry: AssetRegistry = AssetRegistry.new()
var _socket: WebSocketPeer = WebSocketPeer.new()
var _connected: bool = false
var _body_nodes: Dictionary = {}
var _orbit_rings: Dictionary = {}
var _latest_world: Dictionary = {}
var _latest_budget: Dictionary = {}
var _active_view: String = "system"
var _last_colony_signature: String = ""
var _colony_avatars: Dictionary = {}
var _http_busy: bool = false

# Orbit camera state
var _cam_target: Vector3 = Vector3.ZERO
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.62
var _cam_distance: float = 56.0
var _orbit_dragging: bool = false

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
	_configure_endpoints()
	action_http.request_completed.connect(_on_action_http_completed)
	_build_nav_buttons()
	_build_action_buttons()
	_latest_world = _build_default_preview_world()
	_sync_system_bodies(_latest_world)
	_switch_view("system")

	var err: int = _socket.connect_to_url(ws_url)
	if err != OK:
		status_label.text = "AI Nations 3D — Offline preview mode (backend unreachable)"


func _configure_endpoints() -> void:
	if not OS.has_feature("web"):
		return
	var origin: String = str(JavaScriptBridge.eval("window.location.origin"))
	var host: String = str(JavaScriptBridge.eval("window.location.host"))
	var proto: String = str(JavaScriptBridge.eval("window.location.protocol"))
	if not origin.is_empty() and origin != "null":
		api_base_url = origin
	if not host.is_empty() and host != "null":
		var ws_scheme: String = "wss" if proto == "https:" else "ws"
		ws_url = "%s://%s/ws/world" % [ws_scheme, host]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbit_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_distance = maxf(18.0, _cam_distance - 5.0)
			_apply_orbit_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_distance = minf(120.0, _cam_distance + 5.0)
			_apply_orbit_camera()
	elif event is InputEventMouseMotion and _orbit_dragging:
		var mm := event as InputEventMouseMotion
		_cam_yaw -= mm.relative.x * 0.006
		_cam_pitch = clampf(_cam_pitch + mm.relative.y * 0.005, 0.22, 1.35)
		_apply_orbit_camera()
	elif event is InputEventKey and event.pressed and not event.echo:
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
		elif k == KEY_R:
			_reset_camera_for_view(_active_view)


func _process(delta: float) -> void:
	# Smooth keyboard orbit with Q/E
	if Input.is_key_pressed(KEY_Q):
		_cam_yaw += delta * 1.1
		_apply_orbit_camera()
	elif Input.is_key_pressed(KEY_E):
		_cam_yaw -= delta * 1.1
		_apply_orbit_camera()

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


func _build_action_buttons() -> void:
	var actions: Array = [
		["Step +4h", _on_step_pressed],
		["Run AI Leader Turn", _on_leader_turn_pressed],
		["Crisis: Famine", _on_crisis_pressed.bind("famine")],
		["Crisis: Revolt", _on_crisis_pressed.bind("revolt")],
	]
	for item: Array in actions:
		var btn := Button.new()
		btn.text = str(item[0])
		btn.pressed.connect(item[1])
		action_bar.add_child(btn)


func _on_step_pressed() -> void:
	_post_action("/api/step?dt_hours=4", "Stepping colony +4h (economy & construction)...")


func _on_leader_turn_pressed() -> void:
	var pid: String = _active_planet_or_default()
	_post_action("/api/leader-turn/" + pid, "Running AI leader turn for " + pid + "...")


func _on_crisis_pressed(crisis_type: String) -> void:
	var pid: String = _active_planet_or_default()
	_post_action("/api/crisis/" + pid + "/" + crisis_type, "Injecting " + crisis_type + " on " + pid + "...")


func _active_planet_or_default() -> String:
	if _active_view.begins_with("planet_"):
		return _active_view
	return "planet_gemini"


func _post_action(path: String, pending_msg: String) -> void:
	if _http_busy:
		feedback_label.text = "Request already in flight — waiting for AI leader..."
		return
	_http_busy = true
	feedback_label.text = pending_msg
	var err: int = action_http.request(
		api_base_url + path,
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		"{}",
	)
	if err != OK:
		_http_busy = false
		feedback_label.text = "HTTP error (backend unreachable at %s)" % api_base_url


func _on_action_http_completed(
	_result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
) -> void:
	_http_busy = false
	if response_code >= 200 and response_code < 300:
		feedback_label.text = "Action complete (HTTP %d) — live world updated!" % response_code
	else:
		var snippet: String = body.get_string_from_utf8().substr(0, 110)
		feedback_label.text = "HTTP %d: %s" % [response_code, snippet]


func _handle_message(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	if msg.get("type", "") != "world_state":
		return
	_latest_world = msg.get("data", {})
	if msg.has("budget") and typeof(msg["budget"]) == TYPE_DICTIONARY:
		_latest_budget = msg["budget"]
	_update_status_header()
	_update_inspector_panel()
	_sync_system_bodies(_latest_world)
	if _active_view != "system":
		_sync_colony_surface(_active_view)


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


func _update_inspector_panel() -> void:
	# Budget gauge
	if not _latest_budget.is_empty():
		budget_label.text = "BudgetGovernor [%s]\nDaily: $%.4f / $%.2f · Calls: %d" % [
			str(_latest_budget.get("mode", "active")).to_upper(),
			float(_latest_budget.get("daily_spend_usd", 0.0)),
			float(_latest_budget.get("daily_cap_usd", 0.60)),
			int(_latest_budget.get("calls_today", 0)),
		]

	var pid: String = _active_view
	var planets: Dictionary = _latest_world.get("planets", {})
	if not planets.has(pid):
		inspector_title.text = "Solar System Overview"
		stats_label.text = "Press [1] Claude, [2] ChatGPT, or [3] Gemini to inspect colonies, watch walking citizens, and trigger live AI leader turns."
		reasoning_label.text = "(Select a home planet to read its leader's inner monologue)"
		speech_label.text = "(Select a home planet to read broadcasts)"
		return

	var p: Dictionary = planets[pid]
	var agents: Dictionary = _latest_world.get("agents", {})
	var c_count: int = 0
	var s_hunger: float = 0.0
	var s_social: float = 0.0
	var s_approval: float = 0.0
	var leader_speech: String = ""
	var leader_reasoning: String = ""

	for a_var: Variant in agents.values():
		if typeof(a_var) != TYPE_DICTIONARY:
			continue
		var a: Dictionary = a_var
		if str(a.get("planet_id", "")) != pid:
			continue
		if str(a.get("role", "")) == "leader":
			leader_speech = str(a.get("last_speech", ""))
			leader_reasoning = str(a.get("last_reasoning", ""))
		else:
			c_count += 1
			s_hunger += float(a.get("hunger", 80.0))
			s_social += float(a.get("social", 75.0))
			s_approval += float(a.get("approval", 70.0))

	var denom: float = float(maxi(1, c_count))
	inspector_title.text = str(p.get("name", pid))
	stats_label.text = (
		"Treasury: %.0f cr | Tax: %.0f%%\n"
		+ "Food: %d | Ore: %d | Energy: %d\n"
		+ "Structures: %d | Colonists: %d\n"
		+ "Avg Hunger: %.0f | Social: %.0f | Approval: %.0f%%"
	) % [
		float(p.get("treasury", 0.0)),
		float(p.get("tax_rate", 0.15)) * 100.0,
		int(p.get("food_stock", 0)),
		int(p.get("ore_stock", 0)),
		int(p.get("energy_stock", 0)),
		(p.get("buildings", []) as Array).size(),
		c_count,
		s_hunger / denom,
		s_social / denom,
		s_approval / denom,
	]
	reasoning_label.text = leader_reasoning if not leader_reasoning.is_empty() else "(No turn run yet — click 'Run AI Leader Turn')"
	speech_label.text = "\"%s\"" % leader_speech if not leader_speech.is_empty() else "(No public broadcast yet)"


func _switch_view(target_id: String) -> void:
	_active_view = target_id
	_last_colony_signature = ""
	var is_system: bool = (target_id == "system")
	system_root.visible = is_system
	central_star.visible = is_system
	colony_root.visible = not is_system

	_reset_camera_for_view(target_id)
	if is_system:
		world_env.environment.background_color = Color(0.03, 0.04, 0.09, 1.0)
	else:
		_sync_colony_surface(target_id)
	_update_status_header()
	_update_inspector_panel()


func _reset_camera_for_view(view_id: String) -> void:
	if view_id == "system":
		_cam_target = Vector3(6.5, 0.0, 0.0)
		_cam_yaw = 0.0
		_cam_pitch = 0.66
		_cam_distance = 58.0
	else:
		_cam_target = Vector3(4.0, 2.0, 0.0)
		_cam_yaw = 0.42
		_cam_pitch = 0.56
		_cam_distance = 86.0
	_apply_orbit_camera()


func _apply_orbit_camera() -> void:
	var horiz: float = cos(_cam_pitch) * _cam_distance
	var pos := _cam_target + Vector3(
		sin(_cam_yaw) * horiz,
		sin(_cam_pitch) * _cam_distance,
		cos(_cam_yaw) * horiz,
	)
	camera.look_at_from_position(pos, _cam_target, Vector3.UP)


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


func _colony_building_signature(body_id: String) -> String:
	var planets: Dictionary = _latest_world.get("planets", {})
	if not planets.has(body_id):
		return body_id + ":moon"
	var parts: PackedStringArray = PackedStringArray([body_id])
	for bld_var: Variant in (planets[body_id].get("buildings", []) as Array):
		if typeof(bld_var) == TYPE_DICTIONARY:
			var b: Dictionary = bld_var
			parts.append("%s:%s" % [str(b.get("id", "")), str(b.get("status", ""))])
	return "|".join(parts)


func _sync_colony_surface(body_id: String) -> void:
	var sig: String = _colony_building_signature(body_id)
	if sig != _last_colony_signature:
		_last_colony_signature = sig
		_rebuild_colony_surface(body_id)
	_refresh_avatar_bubbles(body_id)


func _rebuild_colony_surface(body_id: String) -> void:
	for child: Node in colony_root.get_children():
		child.queue_free()
	_colony_avatars.clear()

	var preset: Dictionary = BIOME_PRESETS.get(body_id, BIOME_PRESETS["planet_claude"])
	world_env.environment.background_color = preset["sky"]

	# Biome ground pad
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240.0, 240.0)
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
		deco.position = Vector3(cos(ang + 0.35) * 56.0, 0.0, sin(ang + 0.35) * 56.0)
		colony_root.add_child(deco)

	var planets: Dictionary = _latest_world.get("planets", {})
	if planets.has(body_id):
		var planet: Dictionary = planets[body_id]
		var waypoints: Array[Vector3] = [Vector3(0.0, 0.0, 0.0)]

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
			if str(bld.get("status", "operational")) == "operational":
				waypoints.append(bp.position + Vector3(0.0, 0.0, 7.5))

		# Spawn walking embodied leader + colonists
		var agents: Dictionary = _latest_world.get("agents", {})
		var cit_idx: int = 0
		var spawned_any: bool = false
		for aid: String in agents.keys():
			var a: Dictionary = agents[aid]
			if str(a.get("planet_id", "")) != body_id:
				continue
			spawned_any = true
			var is_ldr: bool = str(a.get("role", "")) == "leader"
			var mesh_node: Node3D = _registry.spawn_leader(body_id) if is_ldr else _registry.spawn_citizen(cit_idx)
			var avatar := CitizenAvatar.new()
			avatar.name = "avatar_" + aid
			if is_ldr:
				avatar.position = Vector3(0.0, 0.0, -10.0)
			else:
				var ang_c: float = float(cit_idx) * TAU / 6.0
				avatar.position = Vector3(cos(ang_c) * 9.0, 0.0, 10.0 + sin(ang_c) * 7.0)
				cit_idx += 1
			avatar.setup(mesh_node, aid, str(a.get("name", aid)), str(a.get("profession", "Colonist")), is_ldr, waypoints)
			colony_root.add_child(avatar)
			_colony_avatars[aid] = avatar

		if not spawned_any:
			var fallback_ldr := CitizenAvatar.new()
			fallback_ldr.position = Vector3(0.0, 0.0, -10.0)
			fallback_ldr.setup(_registry.spawn_leader(body_id), "preview_ldr", "Planetary Leader", "Leader", true, waypoints)
			colony_root.add_child(fallback_ldr)

		var ship: Node3D = _registry.spawn_vehicle("dropship")
		ship.position = Vector3(36.0, 2.8, 30.0)
		ship.rotation_degrees.y = -45.0
		colony_root.add_child(ship)
	else:
		var rover: Node3D = _registry.spawn_vehicle("buggy")
		rover.position = Vector3(-6.0, 0.0, 6.0)
		colony_root.add_child(rover)
		var planned_pad: StructureBlueprint = _registry.spawn_blueprint("landing_pad", "planned")
		planned_pad.position = Vector3(12.0, 0.0, -6.0)
		colony_root.add_child(planned_pad)


func _refresh_avatar_bubbles(body_id: String) -> void:
	var agents: Dictionary = _latest_world.get("agents", {})
	for aid: String in _colony_avatars.keys():
		if not agents.has(aid):
			continue
		var a: Dictionary = agents[aid]
		var av: CitizenAvatar = _colony_avatars[aid]
		av.update_needs_callout(
			float(a.get("hunger", 80.0)),
			float(a.get("approval", 70.0)),
			str(a.get("last_speech", "")),
		)


func _build_default_preview_world() -> Dictionary:
	var starter_buildings := [
		{"id": "preview_1", "catalog_id": "command_tower", "position": {"x": 0.0, "y": 0.0, "z": -34.0}, "rotation_y_deg": 0.0, "status": "operational"},
		{"id": "preview_2", "catalog_id": "pod_hab_large", "position": {"x": -34.0, "y": 0.0, "z": -12.0}, "rotation_y_deg": 25.0, "status": "operational"},
		{"id": "preview_3", "catalog_id": "hydro_silo", "position": {"x": 32.0, "y": 0.0, "z": -10.0}, "rotation_y_deg": -15.0, "status": "operational"},
		{"id": "preview_4", "catalog_id": "cantina_hub", "position": {"x": 0.0, "y": 0.0, "z": 4.0}, "rotation_y_deg": 0.0, "status": "operational"},
		{"id": "preview_5", "catalog_id": "generator", "position": {"x": -24.0, "y": 0.0, "z": 24.0}, "rotation_y_deg": 90.0, "status": "operational"},
		{"id": "preview_6", "catalog_id": "landing_pad", "position": {"x": 36.0, "y": 0.0, "z": 30.0}, "rotation_y_deg": 0.0, "status": "operational"},
		{"id": "preview_7", "catalog_id": "research_lab", "position": {"x": -24.0, "y": 0.0, "z": -36.0}, "rotation_y_deg": 15.0, "status": "planned"},
	]
	return {
		"day": 1,
		"hour": 8.0,
		"planets": {
			"planet_claude": {"name": "Aurelia (Claude)", "color_hex": "#D97757", "orbit_radius": 18.0, "orbit_angle_deg": 0.0, "treasury": 1000.0, "tax_rate": 0.15, "food_stock": 80, "ore_stock": 30, "energy_stock": 50, "buildings": starter_buildings},
			"planet_chatgpt": {"name": "Vulcanis (ChatGPT)", "color_hex": "#10A37F", "orbit_radius": 26.0, "orbit_angle_deg": 120.0, "treasury": 1100.0, "tax_rate": 0.18, "food_stock": 45, "ore_stock": 85, "energy_stock": 55, "buildings": starter_buildings},
			"planet_gemini": {"name": "Cryon (Gemini)", "color_hex": "#4285F4", "orbit_radius": 34.0, "orbit_angle_deg": 240.0, "treasury": 1050.0, "tax_rate": 0.14, "food_stock": 55, "ore_stock": 45, "energy_stock": 90, "buildings": starter_buildings},
		},
		"moons": {
			"moon_selene": {"name": "Selene Ice Moon", "resource_type": "water_ice", "orbit_radius": 22.0, "orbit_angle_deg": 60.0},
			"moon_kestrel": {"name": "Kestrel Ore Asteroid", "resource_type": "rare_ore", "orbit_radius": 30.0, "orbit_angle_deg": 195.0},
		},
		"agents": {},
	}
