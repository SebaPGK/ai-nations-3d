extends Node3D

## Colony Showcase scene demonstrating furnished blueprints (operational + planned cyan
## hologram + constructing amber hologram) surrounded by planetary biome terrain.

@onready var colony_root: Node3D = $ColonyRoot
@onready var hud_label: Label = $HUD/TitleLabel


func _ready() -> void:
	var registry := AssetRegistry.new()
	var mode_text: String = "Synty POLYGON Sci-Fi Worlds" if registry.has_synty_assets() else "Procedural Fallback"
	hud_label.text = "Aurelia (Claude) — Furnished Blueprints & Hologram Preview [%s]" % mode_text

	# Furnished operational buildings + 1 planned cyan blueprint + 1 constructing amber blueprint
	var placements: Array = [
		["command_tower", Vector3(0.0, 0.0, -34.0), 0.0, "operational"],
		["comms_array", Vector3(22.0, 0.0, -36.0), -20.0, "operational"],
		["pod_hab_large", Vector3(-34.0, 0.0, -14.0), 25.0, "operational"],
		["pod_hab_small", Vector3(-36.0, 0.0, 8.0), 45.0, "operational"],
		["hydro_silo", Vector3(32.0, 0.0, -10.0), -15.0, "operational"],
		["generator", Vector3(-24.0, 0.0, 26.0), 90.0, "operational"],
		["wind_turbine", Vector3(-44.0, 0.0, -32.0), 25.0, "operational"],
		["cantina_hub", Vector3(0.0, 0.0, 2.0), 0.0, "operational"],
		["market_vendor", Vector3(16.0, 0.0, 8.0), -35.0, "operational"],
		["landing_pad", Vector3(38.0, 0.0, 30.0), 0.0, "operational"],
		# AI Leader blueprint previews:
		["research_lab", Vector3(-22.0, 0.0, -36.0), 15.0, "planned"],
		["ore_refinery", Vector3(10.0, 0.0, 28.0), -15.0, "constructing"],
	]

	for item: Array in placements:
		var bp: StructureBlueprint = registry.spawn_blueprint(str(item[0]), str(item[3]))
		bp.position = item[1]
		bp.rotation_degrees.y = float(item[2])
		colony_root.add_child(bp)

	# Parked dropship on the landing pad + rover in the central plaza
	var dropship: Node3D = registry.spawn_vehicle("dropship")
	dropship.position = Vector3(38.0, 2.8, 30.0)
	dropship.rotation_degrees.y = -45.0
	colony_root.add_child(dropship)

	var buggy: Node3D = registry.spawn_vehicle("buggy")
	buggy.position = Vector3(-11.0, 0.0, 18.0)
	buggy.rotation_degrees.y = 35.0
	colony_root.add_child(buggy)

	# Embodied leader + colonists around the furnished cantina & plaza
	var leader: Node3D = registry.spawn_leader("planet_claude")
	leader.position = Vector3(0.0, 0.0, -10.0)
	colony_root.add_child(leader)

	for i: int in range(6):
		var cit: Node3D = registry.spawn_citizen(i)
		var angle: float = float(i) * TAU / 6.0
		cit.position = Vector3(cos(angle) * 8.0, 0.0, 14.0 + sin(angle) * 5.0)
		cit.rotation_degrees.y = rad_to_deg(-angle)
		colony_root.add_child(cit)

	# Planetary biome cliffs, crystals, flora, and alien ruins framing the colony
	for i: int in range(8):
		var ang: float = float(i) * TAU / 8.0
		var cliff: Node3D = registry.spawn_environment("cliff_large" if i % 2 == 0 else "rock_large_a")
		cliff.position = Vector3(cos(ang) * 96.0, 0.0, sin(ang) * 96.0)
		cliff.rotation_degrees.y = rad_to_deg(-ang) + 90.0
		colony_root.add_child(cliff)

	var props: Array = [
		["crystal", Vector3(-52.0, 2.0, -8.0)],
		["plant_bulb", Vector3(-18.0, 0.0, -22.0)],
		["plant_fern", Vector3(18.0, 0.0, -20.0)],
		["plant_coral", Vector3(24.0, 0.0, -26.0)],
		["alien_ruin", Vector3(54.0, 0.0, -28.0)],
	]
	for p: Array in props:
		var prop_node: Node3D = registry.spawn_environment(str(p[0]))
		prop_node.position = p[1]
		colony_root.add_child(prop_node)
