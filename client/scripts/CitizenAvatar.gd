class_name CitizenAvatar
extends Node3D

## Embodied walking Synty agent (Leader or Citizen) with smooth anchor patrol,
## subtle walk-bob animation, nameplate, and floating 3D speech bubble.

var agent_id: String = ""
var is_leader: bool = false
var waypoints: Array[Vector3] = []

var _visual: Node3D
var _name_label: Label3D
var _speech_label: Label3D
var _target: Vector3 = Vector3.ZERO
var _wait_timer: float = 0.0
var _walk_phase: float = 0.0
var _walk_speed: float = 2.6
var _rng := RandomNumberGenerator.new()


func setup(
	visual_node: Node3D,
	id_str: String,
	display_name: String,
	role_text: String,
	leader_flag: bool,
	colony_waypoints: Array[Vector3],
) -> void:
	agent_id = id_str
	is_leader = leader_flag
	waypoints = colony_waypoints
	_rng.seed = hash(id_str)
	_walk_speed = 2.2 if leader_flag else _rng.randf_range(2.3, 3.2)

	_visual = visual_node
	add_child(_visual)

	_name_label = Label3D.new()
	_name_label.text = "%s\n[%s]" % [display_name, role_text]
	_name_label.position = Vector3(0.0, 2.55, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.pixel_size = 0.0085
	_name_label.font_size = 52
	_name_label.outline_size = 12
	_name_label.modulate = Color(1.0, 0.88, 0.35) if leader_flag else Color(0.82, 0.92, 1.0)
	add_child(_name_label)

	_speech_label = Label3D.new()
	_speech_label.position = Vector3(0.0, 3.25, 0.0)
	_speech_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_speech_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_speech_label.pixel_size = 0.009
	_speech_label.font_size = 48
	_speech_label.outline_size = 12
	_speech_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech_label.width = 480.0
	_speech_label.modulate = Color(0.55, 0.96, 1.0) if leader_flag else Color(1.0, 0.95, 0.72)
	_speech_label.visible = false
	add_child(_speech_label)

	_pick_next_target()


func set_speech(text: String) -> void:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		_speech_label.visible = false
		return
	if trimmed.length() > 110:
		trimmed = trimmed.substr(0, 107) + "..."
	_speech_label.text = "\"%s\"" % trimmed
	_speech_label.visible = true


func update_needs_callout(hunger: float, approval: float, leader_speech: String) -> void:
	if is_leader:
		set_speech(leader_speech)
		return
	if hunger < 28.0:
		set_speech("Starving! Where is the food?")
	elif approval < 32.0:
		set_speech("Taxes and morale are brutal!")
	elif approval > 80.0:
		set_speech("This colony is thriving!")
	else:
		set_speech("")


func _process(delta: float) -> void:
	if waypoints.is_empty():
		return

	if _wait_timer > 0.0:
		_wait_timer -= delta
		if _visual != null:
			_visual.position.y = lerpf(_visual.position.y, 0.0, minf(1.0, delta * 8.0))
		return

	var to_target: Vector3 = _target - position
	to_target.y = 0.0
	var dist: float = to_target.length()
	if dist < 0.8:
		_wait_timer = _rng.randf_range(2.0, 4.8)
		_pick_next_target()
		return

	var dir: Vector3 = to_target / dist
	position += dir * _walk_speed * delta
	var target_yaw: float = atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 6.0))

	_walk_phase += delta * 9.5
	if _visual != null:
		_visual.position.y = absf(sin(_walk_phase)) * 0.14


func _pick_next_target() -> void:
	if waypoints.is_empty():
		_target = position
		return
	var pick: Vector3 = waypoints[_rng.randi_range(0, waypoints.size() - 1)]
	var jitter := Vector3(_rng.randf_range(-2.2, 2.2), 0.0, _rng.randf_range(-2.2, 2.2))
	_target = pick + jitter
