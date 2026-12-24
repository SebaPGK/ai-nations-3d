extends Node3D

## Colony Showcase scene demonstrating the curated AI-buildable Synty sci-fi catalog.

@onready var colony_root: Node3D = $ColonyRoot
@onready var hud_label: Label = $HUD/TitleLabel


func _ready() -> void:
	var registry := AssetRegistry.new()
	var mode_text: String = "Synty POLYGON Sci-Fi Worlds" if registry.has_synty_assets() else "Procedural Fallback"
	hud_label.text = "Planet Claude (Aurelia) — Colony Asset Showcase [%s]" % mode_text

	# Curated starter colony layout (spaced cleanly for Synty's ~15-30m building footprints)
	var placements: Array = [
		["command_tower", Vector3(0.0, 0.0, -34.0), 0.0],
		["comms_array", Vector3(22.0, 0.0, -36.0), -20.0],
		["pod_hab_large", Vector3(-34.0, 0.0, -14.0), 25.0],
		["pod_hab_small", Vector3(-36.0, 0.0, 8.0), 45.0],
		["hydro_silo", Vector3(32.0, 0.0, -10.0), -15.0],
		["water_tank", Vector3(46.0, 0.0, -14.0), 0.0],
		["generator", Vector3(-24.0, 0.0, 26.0), 90.0],
		["wind_turbine", Vector3(-44.0, 0.0, -32.0), 25.0],
		["cantina_hub", Vector3(0.0, 0.0, 2.0), 0.0],
		["market_vendor", Vector3(14.0, 0.0, 10.0), -35.0],
		["landing_pad", Vector3(36.0, 0.0, 30.0), 0.0],
	]

	for item: Array in placements:
		var bld: Node3D = registry.spawn_building(str(item[0]))
		bld.position = item[1]
		bld.rotation_degrees.y = float(item[2])
		colony_root.add_child(bld)

	# Parked dropship on the landing pad + rover in the central plaza
	var dropship: Node3D = registry.spawn_vehicle("dropship")
	dropship.position = Vector3(36.0, 2.8, 30.0)
	dropship.rotation_degrees.y = -45.0
	colony_root.add_child(dropship)

	var buggy: Node3D = registry.spawn_vehicle("buggy")
	buggy.position = Vector3(-8.0, 0.0, 20.0)
	buggy.rotation_degrees.y = 35.0
	colony_root.add_child(buggy)

	# Embodied leader + colonists in the central plaza
	var leader: Node3D = registry.spawn_leader("planet_claude")
	leader.position = Vector3(0.0, 0.0, -10.0)
	colony_root.add_child(leader)

	for i: int in range(6):
		var cit: Node3D = registry.spawn_citizen(i)
		var angle: float = float(i) * TAU / 6.0
		cit.position = Vector3(cos(angle) * 7.5, 0.0, 14.0 + sin(angle) * 5.0)
		cit.rotation_degrees.y = rad_to_deg(-angle)
		colony_root.add_child(cit)

	# Biome flora & crystals around colony perimeter
	var props: Array = [
		["crystal", Vector3(-52.0, 2.0, -8.0)],
		["plant_bulb", Vector3(-20.0, 0.0, -24.0)],
		["plant_fern", Vector3(18.0, 0.0, -20.0)],
		["alien_ruin", Vector3(54.0, 0.0, -28.0)],
	]
	for p: Array in props:
		var prop_node: Node3D = registry.spawn_environment(str(p[0]))
		prop_node.position = p[1]
		colony_root.add_child(prop_node)
