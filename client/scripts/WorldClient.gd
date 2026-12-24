extends Node3D

## Connects to the FastAPI WebSocket world stream and renders procedural fallback
## planets/moons (automatically upgraded once licensed Synty prefabs are wired in).

@export var ws_url: String = "ws://127.0.0.1:8000/ws/world"

@onready var system_root: Node3D = $SystemRoot
@onready var status_label: Label = $HUD/StatusLabel

var _socket: WebSocketPeer = WebSocketPeer.new()
var _body_nodes: Dictionary = {}
var _connected: bool = false


func _ready() -> void:
	_spawn_default_preview_bodies()
	var err: int = _socket.connect_to_url(ws_url)
	if err != OK:
		status_label.text = "AI Nations 3D — Offline preview mode (start backend on :8000)"


func _process(_delta: float) -> void:
	_socket.poll()
	var state: int = _socket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			status_label.text = "AI Nations 3D — Connected (waiting for world snapshot...)"
		while _socket.get_available_packet_count() > 0:
			var raw: String = _socket.get_packet().get_string_from_utf8()
			_handle_message(raw)
	elif state == WebSocketPeer.STATE_CLOSED and _connected:
		_connected = false
		status_label.text = "AI Nations 3D — Disconnected from backend"


func _handle_message(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	if msg.get("type", "") != "world_state":
		return
	var data: Dictionary = msg.get("data", {})
	var day: int = int(data.get("day", 1))
	var hour: float = float(data.get("hour", 8.0))
	var planets: Dictionary = data.get("planets", {})
	var moons: Dictionary = data.get("moons", {})
	var agents: Dictionary = data.get("agents", {})
	status_label.text = "Day %d · %02d:00 | %d Planets · %d Moons · %d Agents" % [
		day,
		int(hour),
		planets.size(),
		moons.size(),
		agents.size(),
	]
	_sync_bodies(planets, moons)


func _sync_bodies(planets: Dictionary, moons: Dictionary) -> void:
	for pid: String in planets.keys():
		var p: Dictionary = planets[pid]
		var r: float = float(p.get("orbit_radius", 20.0)) * 0.65
		var angle: float = deg_to_rad(float(p.get("orbit_angle_deg", 0.0)))
		var color: Color = Color.from_string(str(p.get("color_hex", "#88AACC")), Color.CORNFLOWER_BLUE)
		_upsert_sphere(pid, Vector3(cos(angle) * r, 0.0, sin(angle) * r), 2.1, color)

	for mid: String in moons.keys():
		var m: Dictionary = moons[mid]
		var r: float = float(m.get("orbit_radius", 24.0)) * 0.65
		var angle: float = deg_to_rad(float(m.get("orbit_angle_deg", 60.0)))
		_upsert_sphere(mid, Vector3(cos(angle) * r, 0.8, sin(angle) * r), 0.9, Color(0.75, 0.82, 0.9))


func _spawn_default_preview_bodies() -> void:
	# Ensures the 3D orbital system renders cleanly even before the backend starts.
	_upsert_sphere("planet_claude", Vector3(11.7, 0.0, 0.0), 2.1, Color("#D97757"))
	_upsert_sphere("planet_chatgpt", Vector3(-8.4, 0.0, 14.6), 2.1, Color("#10A37F"))
	_upsert_sphere("planet_gemini", Vector3(-11.0, 0.0, -19.1), 2.1, Color("#4285F4"))
	_upsert_sphere("moon_selene", Vector3(7.1, 0.8, 12.4), 0.9, Color(0.75, 0.85, 0.95))
	_upsert_sphere("moon_kestrel", Vector3(-18.8, 0.8, -5.0), 0.9, Color(0.72, 0.68, 0.62))


func _upsert_sphere(body_id: String, pos: Vector3, radius: float, color: Color) -> void:
	if not _body_nodes.has(body_id):
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = body_id
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		mesh_inst.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.65
		mesh_inst.set_surface_override_material(0, mat)
		system_root.add_child(mesh_inst)
		_body_nodes[body_id] = mesh_inst

	var node: Node3D = _body_nodes[body_id]
	node.position = pos
