extends Node3D

## Main AI Nations 3D interactive & broadcast controller:
## - Streams live WorldState + BudgetGovernor telemetry over WebSockets (auto-detects WebGL host)
## - Renders atmosphere-lit 3D Solar System + Biome Colonies with Synty ground, plaza & walking citizens
## - Drives 16:9 YouTube Live & 9:16 TikTok Vertical Broadcast HUD + Auto-Director Camera

@export var api_base_url: String = "http://127.0.0.1:8000"
@export var ws_url: String = "ws://127.0.0.1:8000/ws/world"

@onready var system_root: Node3D = $SystemRoot
@onready var colony_root: Node3D = $ColonyRoot
@onready var central_star: MeshInstance3D = $CentralStar
@onready var camera: Camera3D = $Camera3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var action_http: HTTPRequest = $ActionHttp
@onready var hud_layer: CanvasLayer = $HUD

var _hud: BroadcastHUD
var _registry: AssetRegistry = AssetRegistry.new()
var _socket: WebSocketPeer = WebSocketPeer.new()
var _connected: bool = false
var _body_nodes: Dictionary = {}
var _orbit_rings: Dictionary = {}
var _latest_world: Dictionary = {}
var _latest_budget: Dictionary = {}
var _latest_autonomy: Dictionary = {}
var _active_view: String = "system"
var _last_colony_signature: String = ""
var _colony_avatars: Dictionary = {}
var _http_busy: bool = false

# Event diffing state so the Live Feed updates automatically from WorldState changes
var _known_building_ids: Dictionary = {}
var _known_speeches: Dictionary = {}
var _known_moon_owners: Dictionary = {}

# Smooth Orbit + Auto-Director Camera state
var _cam_target: Vector3 = Vector3.ZERO
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.62
var _cam_distance: float = 56.0
var _target_yaw: float = 0.0
var _target_pitch: float = 0.62
var _target_distance: float = 56.0
var _orbit_dragging: bool = false

var _broadcast_mode: bool = false
var _vertical_mode: bool = false
var _auto_director: bool = false
var _director_timer: float = 0.0
var _director_index: int = 0
const DIRECTOR_SEQUENCE := ["planet_gemini", "planet_claude", "planet_chatgpt", "system"]
const DIRECTOR_SHOT_SECONDS := 18.0

const SYNTY_TRIPLANAR_EXP := "res://Assets/Synty/PolygonSciFiWorlds/Materials/Environment/PolygonSciFiWorlds_Env_Triplanar_Exp_01_mat.tres"
const SYNTY_TRIPLANAR_CORP := "res://Assets/Synty/PolygonSciFiWorlds/Materials/Environment/PolygonSciFiWorlds_Env_Triplanar_Corp_01_mat.tres"

const BIOME_PRESETS := {
	"planet_claude": {
		"ground": Color(0.24, 0.37, 0.27),
		"sky_top": Color(0.06, 0.17, 0.31),
		"sky_horizon": Color(0.28, 0.48, 0.56),
		"fog": Color(0.22, 0.38, 0.44),
		"use_triplanar": "corp",
		"props": ["plant_bulb", "plant_fern", "crystal"],
		"title": "Aurelia (Claude) — Verdant Bio-Dome",
	},
	"planet_chatgpt": {
		"ground": Color(0.36, 0.23, 0.18),
		"sky_top": Color(0.14, 0.06, 0.08),
		"sky_horizon": Color(0.44, 0.22, 0.15),
		"fog": Color(0.34, 0.18, 0.14),
		"use_triplanar": "exp",
		"props": ["rock_spike", "crater", "rock_large_a"],
		"title": "Vulcanis (ChatGPT) — Industrial Forge",
	},
	"planet_gemini": {
		"ground": Color(0.36, 0.47, 0.59),
		"sky_top": Color(0.03, 0.07, 0.16),
		"sky_horizon": Color(0.24, 0.38, 0.54),
		"fog": Color(0.26, 0.40, 0.54),
		"use_triplanar": "none",
		"props": ["crystal", "alien_ruin", "plant_coral"],
		"title": "Cryon (Gemini) — Crystal Research Tundra",
	},
	"moon_selene": {
		"ground": Color(0.56, 0.68, 0.78),
		"sky_top": Color(0.01, 0.02, 0.05),
		"sky_horizon": Color(0.08, 0.14, 0.24),
		"fog": Color(0.10, 0.16, 0.26),
		"use_triplanar": "none",
		"props": ["crater", "crystal", "rock_large_b"],
		"title": "Selene Ice Moon — Unclaimed Frontier",
	},
	"moon_kestrel": {
		"ground": Color(0.29, 0.26, 0.24),
		"sky_top": Color(0.01, 0.01, 0.03),
		"sky_horizon": Color(0.12, 0.09, 0.08),
		"fog": Color(0.12, 0.10, 0.09),
		"use_triplanar": "exp",
		"props": ["asteroid_b", "crater", "rock_spike"],
		"title": "Kestrel Ore Asteroid — Rare-Ore Outpost",
	},
}


func _ready() -> void:
	_configure_endpoints_and_flags()
	_configure_graphics_profile()
	action_http.request_completed.connect(_on_action_http_completed)

	_hud = BroadcastHUD.new()
	hud_layer.add_child(_hud)
	_hud.view_requested.connect(_on_user_select_view)
	_hud.step_requested.connect(_on_step_pressed)
	_hud.leader_turn_requested.connect(_on_leader_turn_pressed)
	_hud.crisis_requested.connect(_on_crisis_pressed)
	_hud.broadcast_toggled.connect(func(v: bool) -> void: _broadcast_mode = v)
	_hud.vertical_toggled.connect(func(v: bool) -> void: _vertical_mode = v)
	_hud.auto_director_toggled.connect(func(v: bool) -> void:
		_auto_director = v
		_director_timer = 0.0
		_refresh_hud()
	)
	_hud.auto_sim_toggled.connect(func(enable: bool) -> void:
		var path: String = "/api/autonomy/start" if enable else "/api/autonomy/stop"
		var msg: String = "Starting autonomous broadcast loop..." if enable else "Pausing autonomous broadcast loop..."
		_post_action(path, msg)
	)

	# Auto-detect portrait viewport for TikTok/mobile embeds
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.y > vp_size.x:
		_vertical_mode = true

	_hud.set_modes(_broadcast_mode, _vertical_mode, _auto_director)

	_latest_world = _build_default_preview_world()
	_seed_event_diff_baseline(_latest_world)
	_sync_system_bodies(_latest_world)
	_switch_view("planet_gemini" if _broadcast_mode else "system")

	var err: int = _socket.connect_to_url(ws_url)
	if err != OK:
		_hud.set_feedback("Offline preview mode (backend unreachable)")


func _configure_endpoints_and_flags() -> void:
	# Support CLI preview flags (e.g. --broadcast --vertical --view=planet_gemini)
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--broadcast":
			_broadcast_mode = true
		elif arg == "--vertical":
			_vertical_mode = true
		elif arg == "--auto":
			_auto_director = true

	if not OS.has_feature("web"):
		return
	var origin: String = str(JavaScriptBridge.eval("window.location.origin"))
	var host: String = str(JavaScriptBridge.eval("window.location.host"))
	var proto: String = str(JavaScriptBridge.eval("window.location.protocol"))
	var search: String = str(JavaScriptBridge.eval("window.location.search"))
	if not origin.is_empty() and origin != "null":
		api_base_url = origin
	if not host.is_empty() and host != "null":
		var ws_scheme: String = "wss" if proto == "https:" else "ws"
		ws_url = "%s://%s/ws/world" % [ws_scheme, host]
	if search.contains("broadcast=1"):
		_broadcast_mode = true
		_auto_director = true
	if search.contains("layout=vertical") or search.contains("tiktok=1"):
		_vertical_mode = true
	if search.contains("auto=1"):
		_auto_director = true


func _configure_graphics_profile() -> void:
	# Keep subtle glow on Desktop; dial down slightly in WebGL for smooth 60 FPS on laptops
	if OS.has_feature("web") and world_env != null and world_env.environment != null:
		world_env.environment.glow_bloom = 0.04
		world_env.environment.glow_intensity = 0.30


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbit_dragging = mb.pressed
			if mb.pressed and _auto_director:
				_set_auto_director(false)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_distance = maxf(18.0, _target_distance - 5.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_distance = minf(118.0, _target_distance + 5.0)
	elif event is InputEventMouseMotion and _orbit_dragging:
		var mm := event as InputEventMouseMotion
		_target_yaw -= mm.relative.x * 0.006
		_target_pitch = clampf(_target_pitch + mm.relative.y * 0.005, 0.22, 1.32)
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: Key = (event as InputEventKey).keycode
		if k == KEY_0 or k == KEY_ESCAPE:
			_on_user_select_view("system")
		elif k == KEY_1:
			_on_user_select_view("planet_claude")
		elif k == KEY_2:
			_on_user_select_view("planet_chatgpt")
		elif k == KEY_3:
			_on_user_select_view("planet_gemini")
		elif k == KEY_4:
			_on_user_select_view("moon_selene")
		elif k == KEY_5:
			_on_user_select_view("moon_kestrel")
		elif k == KEY_R:
			_reset_camera_for_view(_active_view)
		elif k == KEY_H:
			hud_layer.visible = not hud_layer.visible
		elif k == KEY_B:
			_broadcast_mode = not _broadcast_mode
			if _broadcast_mode:
				_auto_director = true
			_hud.set_modes(_broadcast_mode, _vertical_mode, _auto_director)
			_refresh_hud()
		elif k == KEY_V:
			_vertical_mode = not _vertical_mode
			_hud.set_modes(_broadcast_mode, _vertical_mode, _auto_director)
			_refresh_hud()
		elif k == KEY_A:
			_set_auto_director(not _auto_director)


func _process(delta: float) -> void:
	# Smooth keyboard orbit with Q/E
	if Input.is_key_pressed(KEY_Q):
		_target_yaw += delta * 1.15
	elif Input.is_key_pressed(KEY_E):
		_target_yaw -= delta * 1.15

	# Auto-Director gentle cinematic orbit & shot cycling
	if _auto_director and not _orbit_dragging:
		_target_yaw += delta * 0.11
		_director_timer += delta
		if _director_timer >= DIRECTOR_SHOT_SECONDS:
			_director_timer = 0.0
			_director_index = (_director_index + 1) % DIRECTOR_SEQUENCE.size()
			_switch_view(DIRECTOR_SEQUENCE[_director_index])

	# Smooth camera interpolation
	var smooth: float = minf(1.0, delta * 7.5)
	_cam_yaw = lerpf(_cam_yaw, _target_yaw, smooth)
	_cam_pitch = lerpf(_cam_pitch, _target_pitch, smooth)
	_cam_distance = lerpf(_cam_distance, _target_distance, smooth)
	_apply_orbit_camera()

	_socket.poll()
	var state: int = _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			_hud.set_feedback("Connected — live WebSocket telemetry stream")
			_hud.push_event("SYSTEM", "Connected to live simulation server")
		while _socket.get_available_packet_count() > 0:
			var raw: String = _socket.get_packet().get_string_from_utf8()
			_handle_message(raw)
	elif state == WebSocketPeer.STATE_CLOSED and _connected:
		_connected = false
		_hud.set_feedback("Disconnected — showing last live snapshot")


func _set_auto_director(enabled: bool) -> void:
	_auto_director = enabled
	_director_timer = 0.0
	_hud.set_modes(_broadcast_mode, _vertical_mode, _auto_director)
	_refresh_hud()


func _on_user_select_view(target_id: String) -> void:
	if _auto_director:
		_set_auto_director(false)
	_switch_view(target_id)


func _on_step_pressed() -> void:
	_post_action("/api/step?dt_hours=4", "Stepping simulation +4h (economy & construction)...")


func _on_leader_turn_pressed() -> void:
	var pid: String = _active_planet_or_default()
	_post_action("/api/leader-turn/" + pid, "Running AI leader turn for " + pid + "...")


func _on_crisis_pressed(crisis_type: String) -> void:
	var pid: String = _active_planet_or_default()
	_hud.push_event("CRISIS", "%s triggered on %s" % [crisis_type.capitalize(), _short_planet(pid)])
	_post_action("/api/crisis/" + pid + "/" + crisis_type, "Injecting " + crisis_type + " on " + pid + "...")


func _active_planet_or_default() -> String:
	if _active_view.begins_with("planet_"):
		return _active_view
	return "planet_gemini"


func _post_action(path: String, pending_msg: String) -> void:
	if _http_busy:
		_hud.set_feedback("Request already in flight — waiting for AI leader...")
		return
	_http_busy = true
	_hud.set_feedback(pending_msg)
	var err: int = action_http.request(
		api_base_url + path,
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		"{}",
	)
	if err != OK:
		_http_busy = false
		_hud.set_feedback("HTTP error (backend unreachable at %s)" % api_base_url)


func _on_action_http_completed(
	_result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
) -> void:
	_http_busy = false
	if response_code >= 200 and response_code < 300:
		_hud.set_feedback("Action complete (HTTP %d) — live world updated" % response_code)
	else:
		var snippet: String = body.get_string_from_utf8().substr(0, 96)
		_hud.set_feedback("HTTP %d: %s" % [response_code, snippet])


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
	if msg.has("autonomy") and typeof(msg["autonomy"]) == TYPE_DICTIONARY:
		_latest_autonomy = msg["autonomy"]
		_hud.set_auto_sim_running(bool(_latest_autonomy.get("running", false)))
	if _latest_world.has("events") and typeof(_latest_world["events"]) == TYPE_ARRAY:
		_hud.sync_backend_events(_latest_world["events"] as Array)

	var spotlight_pid: String = _detect_world_events(_latest_world)
	_sync_system_bodies(_latest_world)

	# Auto-Director immediately cuts to any planet with breaking AI action!
	if _auto_director and not spotlight_pid.is_empty() and spotlight_pid != _active_view:
		_director_timer = 0.0
		_switch_view(spotlight_pid)
	elif _active_view != "system":
		_sync_colony_surface(_active_view)

	_refresh_hud()


func _seed_event_diff_baseline(world: Dictionary) -> void:
	var planets: Dictionary = world.get("planets", {})
	for pid: String in planets.keys():
		for b_var: Variant in (planets[pid].get("buildings", []) as Array):
			if typeof(b_var) == TYPE_DICTIONARY:
				var b: Dictionary = b_var
				_known_building_ids[str(b.get("id", ""))] = str(b.get("status", "operational"))
	var agents: Dictionary = world.get("agents", {})
	for aid: String in agents.keys():
		var a: Dictionary = agents[aid]
		if str(a.get("role", "")) == "leader":
			_known_speeches[aid] = str(a.get("last_speech", ""))
	var moons: Dictionary = world.get("moons", {})
	for mid: String in moons.keys():
		_known_moon_owners[mid] = str(moons[mid].get("claimed_by_planet_id", ""))


func _detect_world_events(world: Dictionary) -> String:
	var spotlight: String = ""
	var planets: Dictionary = world.get("planets", {})
	for pid: String in planets.keys():
		var pname: String = _short_planet(pid)
		for b_var: Variant in (planets[pid].get("buildings", []) as Array):
			if typeof(b_var) != TYPE_DICTIONARY:
				continue
			var b: Dictionary = b_var
			var bid: String = str(b.get("id", ""))
			var status: String = str(b.get("status", "operational"))
			var spec: Dictionary = _registry.get_building_spec(str(b.get("catalog_id", "")))
			var bname: String = str(spec.get("name", b.get("catalog_id", "Structure")))
			if not _known_building_ids.has(bid):
				_known_building_ids[bid] = status
				if not bid.begins_with("preview_") and status == "planned":
					_hud.push_event("BUILD", "%s ordered %s" % [pname, bname])
					spotlight = pid
			elif str(_known_building_ids[bid]) != status:
				_known_building_ids[bid] = status
				if status == "operational":
					_hud.push_event("BUILD", "%s completed %s" % [pname, bname])
					spotlight = pid

	var agents: Dictionary = world.get("agents", {})
	for aid: String in agents.keys():
		var a: Dictionary = agents[aid]
		if str(a.get("role", "")) != "leader":
			continue
		var speech: String = str(a.get("last_speech", "")).strip_edges()
		if not speech.is_empty() and str(_known_speeches.get(aid, "")) != speech:
			_known_speeches[aid] = speech
			var pid: String = str(a.get("planet_id", ""))
			_hud.push_event("SPEECH", "%s addressed colony" % _short_planet(pid))
			spotlight = pid

	var moons: Dictionary = world.get("moons", {})
	for mid: String in moons.keys():
		var owner_id: String = str(moons[mid].get("claimed_by_planet_id", ""))
		if not owner_id.is_empty() and str(_known_moon_owners.get(mid, "")) != owner_id:
			_known_moon_owners[mid] = owner_id
			_hud.push_event("MOON", "%s claimed %s" % [_short_planet(owner_id), str(moons[mid].get("name", mid))])
			spotlight = owner_id

	return spotlight


func _short_planet(pid: String) -> String:
	match pid:
		"planet_claude":
			return "Claude"
		"planet_chatgpt":
			return "ChatGPT"
		"planet_gemini":
			return "Gemini"
		_:
			return pid


func _refresh_hud() -> void:
	if _hud == null:
		return
	var view_title: String = "Solar System"
	if _active_view != "system" and BIOME_PRESETS.has(_active_view):
		view_title = str(BIOME_PRESETS[_active_view]["title"])
	var next_label: String = "AUTO-DIRECTOR ACTIVE" if _auto_director else "INTERACTIVE MODE"
	if bool(_latest_autonomy.get("running", false)):
		var next_pid: String = _short_planet(str(_latest_autonomy.get("next_planet_id", "planet_claude"))).to_upper()
		var secs: int = int(_latest_autonomy.get("seconds_until_next", 0))
		next_label = "NEXT AI TURN: %s IN %02d:%02d" % [next_pid, secs / 60, secs % 60]
	_hud.update_state(_latest_world, _latest_budget, _active_view, view_title, next_label)


func _switch_view(target_id: String) -> void:
	_active_view = target_id
	_last_colony_signature = ""
	var is_system: bool = (target_id == "system")
	system_root.visible = is_system
	central_star.visible = is_system
	colony_root.visible = not is_system

	_reset_camera_for_view(target_id)
	if is_system:
		_apply_sky_and_fog(
			Color(0.015, 0.025, 0.06),
			Color(0.05, 0.09, 0.17),
			Color(0.05, 0.09, 0.17),
			false,
		)
	else:
		_sync_colony_surface(target_id)
	_refresh_hud()


func _apply_sky_and_fog(sky_top: Color, sky_horizon: Color, fog_col: Color, enable_fog: bool) -> void:
	if world_env == null or world_env.environment == null:
		return
	var env: Environment = world_env.environment
	env.fog_enabled = enable_fog
	env.fog_light_color = fog_col
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var psky := env.sky.sky_material as ProceduralSkyMaterial
		psky.sky_top_color = sky_top
		psky.sky_horizon_color = sky_horizon
		psky.ground_horizon_color = sky_horizon.darkened(0.25)
		psky.ground_bottom_color = sky_top.darkened(0.35)


func _reset_camera_for_view(view_id: String) -> void:
	if view_id == "system":
		_cam_target = Vector3(0.0, 0.0, 0.0)
		_target_yaw = 0.25
		_target_pitch = 0.66
		_target_distance = 58.0
	else:
		_cam_target = Vector3(0.0, 2.5, -2.0)
		_target_yaw = 0.44
		_target_pitch = 0.50
		_target_distance = 72.0
	_cam_yaw = _target_yaw
	_cam_pitch = _target_pitch
	_cam_distance = _target_distance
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
		_ensure_orbit_ring(pid, r, Color(color.r, color.g, color.b, 0.28))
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
		_ensure_orbit_ring(mid, r, Color(0.6, 0.72, 0.88, 0.16))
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
	_refresh_avatar_bubbles()


func _rebuild_colony_surface(body_id: String) -> void:
	for child: Node in colony_root.get_children():
		child.queue_free()
	_colony_avatars.clear()

	var preset: Dictionary = BIOME_PRESETS.get(body_id, BIOME_PRESETS["planet_gemini"])
	_apply_sky_and_fog(preset["sky_top"], preset["sky_horizon"], preset["fog"], true)

	# Textured / Biome Ground Pad
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(360.0, 360.0)
	plane.subdivide_width = 16
	plane.subdivide_depth = 16
	ground.mesh = plane
	var applied_synty_mat: bool = false
	var tri_kind: String = str(preset.get("use_triplanar", "none"))
	var tri_path: String = SYNTY_TRIPLANAR_CORP if tri_kind == "corp" else (SYNTY_TRIPLANAR_EXP if tri_kind == "exp" else "")
	if not tri_path.is_empty() and ResourceLoader.exists(tri_path):
		var loaded_mat: Material = load(tri_path) as Material
		if loaded_mat != null:
			ground.set_surface_override_material(0, loaded_mat)
			applied_synty_mat = true
	if not applied_synty_mat:
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = preset["ground"]
		gmat.roughness = 0.88
		gmat.metallic = 0.04
		ground.set_surface_override_material(0, gmat)
	colony_root.add_child(ground)

	# Central Sci-Fi Colony Plaza Deck + Glowing Perimeter Trim
	_build_colony_plaza(SciFiTheme.planet_accent(body_id))

	# Dramatic Perimeter Biome Cliffs, Rocks & Crystals Ring
	var prop_ids: Array = preset["props"]
	for i: int in range(12):
		var ang: float = float(i) * TAU / 12.0
		var cliff: Node3D = _registry.spawn_environment("cliff_large" if i % 2 == 0 else "rock_large_a")
		var radius_c: float = 76.0 if i % 2 == 0 else 66.0
		cliff.position = Vector3(cos(ang) * radius_c, 0.0, sin(ang) * radius_c)
		cliff.rotation_degrees.y = rad_to_deg(-ang) + 90.0
		colony_root.add_child(cliff)

		var deco: Node3D = _registry.spawn_environment(str(prop_ids[i % prop_ids.size()]))
		var radius_d: float = 48.0 + float(i % 3) * 6.0
		deco.position = Vector3(cos(ang + 0.28) * radius_d, 0.0, sin(ang + 0.28) * radius_d)
		colony_root.add_child(deco)

	var planets: Dictionary = _latest_world.get("planets", {})
	if planets.has(body_id):
		var planet: Dictionary = planets[body_id]
		var waypoints: Array[Vector3] = [
			Vector3(0.0, 0.0, 0.0),
			Vector3(8.0, 0.0, 6.0),
			Vector3(-8.0, 0.0, -5.0),
		]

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
				avatar.position = Vector3(0.0, 0.08, -7.0)
			else:
				var ang_c: float = float(cit_idx) * TAU / 6.0
				avatar.position = Vector3(cos(ang_c) * 8.5, 0.08, 7.5 + sin(ang_c) * 6.0)
				cit_idx += 1
			avatar.setup(mesh_node, aid, str(a.get("name", aid)), str(a.get("profession", "Colonist")), is_ldr, waypoints)
			colony_root.add_child(avatar)
			_colony_avatars[aid] = avatar

		if not spawned_any:
			var fallback_ldr := CitizenAvatar.new()
			fallback_ldr.position = Vector3(0.0, 0.08, -7.0)
			fallback_ldr.setup(_registry.spawn_leader(body_id), "preview_ldr", "Archon Leader", "Planetary Leader", true, waypoints)
			colony_root.add_child(fallback_ldr)

		var ship: Node3D = _registry.spawn_vehicle("dropship")
		ship.position = Vector3(36.0, 2.8, 30.0)
		ship.rotation_degrees.y = -45.0
		colony_root.add_child(ship)

		var rover: Node3D = _registry.spawn_vehicle("buggy")
		rover.position = Vector3(-16.0, 0.0, 14.0)
		rover.rotation_degrees.y = 32.0
		colony_root.add_child(rover)
	else:
		var rover: Node3D = _registry.spawn_vehicle("buggy")
		rover.position = Vector3(-6.0, 0.0, 6.0)
		colony_root.add_child(rover)
		var planned_pad: StructureBlueprint = _registry.spawn_blueprint("landing_pad", "planned")
		planned_pad.position = Vector3(12.0, 0.0, -6.0)
		colony_root.add_child(planned_pad)


func _build_colony_plaza(accent: Color) -> void:
	# Raised metallic central plaza slab
	var pad := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(26.0, 0.14, 24.0)
	pad.mesh = box
	pad.position = Vector3(0.0, 0.07, 1.0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.24, 0.28, 0.34)
	pmat.roughness = 0.62
	pmat.metallic = 0.30
	pad.material_override = pmat
	colony_root.add_child(pad)

	# Glowing sci-fi perimeter trim strips around plaza
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = accent
	trim_mat.emission_enabled = true
	trim_mat.emission = accent
	trim_mat.emission_energy_multiplier = 1.65

	var edges := [
		[Vector3(0.0, 0.15, -11.0), Vector3(26.2, 0.06, 0.28)],
		[Vector3(0.0, 0.15, 13.0), Vector3(26.2, 0.06, 0.28)],
		[Vector3(-13.0, 0.15, 1.0), Vector3(0.28, 0.06, 24.2)],
		[Vector3(13.0, 0.15, 1.0), Vector3(0.28, 0.06, 24.2)],
	]
	for e: Array in edges:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = e[1] as Vector3
		bar.mesh = bm
		bar.position = e[0] as Vector3
		bar.material_override = trim_mat
		colony_root.add_child(bar)

	# Walkway spokes leading toward main starter structures
	var spokes := [
		[Vector3(0.0, 0.04, -22.0), Vector3(4.5, 0.08, 22.0)],
		[Vector3(-22.0, 0.04, -4.0), Vector3(18.0, 0.08, 4.2)],
		[Vector3(21.0, 0.04, -4.0), Vector3(18.0, 0.08, 4.2)],
	]
	for sp: Array in spokes:
		var walkway := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = sp[1] as Vector3
		walkway.mesh = wm
		walkway.position = sp[0] as Vector3
		walkway.material_override = pmat
		colony_root.add_child(walkway)


func _refresh_avatar_bubbles() -> void:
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
		{"id": "preview_7", "catalog_id": "research_lab", "position": {"x": 18.0, "y": 0.0, "z": 16.0}, "rotation_y_deg": -20.0, "status": "planned"},
	]
	return {
		"day": 1,
		"hour": 8.0,
		"planets": {
			"planet_claude": {"name": "Aurelia (Claude)", "color_hex": "#D97757", "orbit_radius": 18.0, "orbit_angle_deg": 0.0, "treasury": 1140.0, "tax_rate": 0.15, "food_stock": 80, "ore_stock": 30, "energy_stock": 50, "buildings": starter_buildings},
			"planet_chatgpt": {"name": "Vulcanis (ChatGPT)", "color_hex": "#10A37F", "orbit_radius": 26.0, "orbit_angle_deg": 120.0, "treasury": 1090.0, "tax_rate": 0.18, "food_stock": 45, "ore_stock": 85, "energy_stock": 55, "buildings": starter_buildings},
			"planet_gemini": {"name": "Cryon (Gemini)", "color_hex": "#4285F4", "orbit_radius": 34.0, "orbit_angle_deg": 240.0, "treasury": 1050.0, "tax_rate": 0.14, "food_stock": 55, "ore_stock": 45, "energy_stock": 90, "buildings": starter_buildings},
		},
		"moons": {
			"moon_selene": {"name": "Selene Ice Moon", "resource_type": "water_ice", "orbit_radius": 22.0, "orbit_angle_deg": 60.0},
			"moon_kestrel": {"name": "Kestrel Ore Asteroid", "resource_type": "rare_ore", "orbit_radius": 30.0, "orbit_angle_deg": 195.0},
		},
		"agents": {
			"preview_gemini_ldr": {"planet_id": "planet_gemini", "role": "leader", "name": "Archon Gemini", "profession": "Planetary Leader", "last_speech": "Cutting taxes to 10% and expanding hydroponics immediately.", "last_reasoning": "Food reserves are dipping; ordering Hydroponics Bio-Silo and lowering taxes to lift colony morale."},
		},
	}
