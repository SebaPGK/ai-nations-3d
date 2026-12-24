# CLI visual verification harness for AI-assisted Godot 4 iteration.
# Usage (PowerShell):
#   & "C:\Users\sebas\Documents\Godot\Godot_v4.8-stable_win64_console.exe" --path client -s res://tools/screenshot_bot.gd -- res://scenes/Main.tscn frames/main.png
extends SceneTree


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var scene_path: String = args[0] if args.size() >= 1 else "res://scenes/Main.tscn"
	var out_path: String = args[1] if args.size() >= 2 else "frames/main.png"

	var packed: Resource = load(scene_path)
	if packed == null or not (packed is PackedScene):
		push_error("Failed to load scene: " + scene_path)
		quit(1)
		return

	var instance: Node = (packed as PackedScene).instantiate()
	root.add_child(instance)

	# Allow 3 frames for Compatibility renderer & materials to draw cleanly
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

	var img: Image = root.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("Captured viewport image was empty.")
		quit(1)
		return

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://frames"))
	var abs_out: String = ProjectSettings.globalize_path("res://" + out_path)
	var err: int = img.save_png(abs_out)
	if err != OK:
		push_error("Could not save PNG to " + abs_out)
		quit(1)
		return

	print("SCREENSHOT_OK: " + abs_out)
	quit(0)
