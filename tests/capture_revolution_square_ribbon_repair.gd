extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const OUT_DIR := "res://artifacts/revolution-square-ribbon-repair-2026-11-27"

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Ribbon repair capture requires a graphical Godot display.")
		quit(1)
		return
	var size := Vector2i(1280, 720)
	DisplayServer.window_set_size(size)
	get_root().size = size
	var main: Node3D = TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.get_node("HUD").visible = false
	main.get_node("PartPicks/PickPanel").visible = false
	for node_name in ["Player", "Bot", "ally_1", "bot_2", "KingHead"]:
		var node := main.get_node_or_null(node_name) as Node3D
		if node != null:
			node.visible = false
	var output_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_dir)
	var overview := Camera3D.new()
	overview.name = "RibbonRepairOverviewCamera"
	main.add_child(overview)
	overview.global_position = Vector3(0.0, 22.0, 43.0)
	overview.look_at(Vector3(0.0, 1.0, 12.0), Vector3.UP)
	overview.current = true
	await _save_frame(output_dir, "overview-with-ribbon-supports-1280x720.png")
	var detail := Camera3D.new()
	detail.name = "RibbonRepairDetailCamera"
	main.add_child(detail)
	detail.global_position = Vector3(0.0, 7.0, 25.0)
	detail.look_at(Vector3(0.0, 1.6, 15.5), Vector3.UP)
	detail.current = true
	await _save_frame(output_dir, "side-feston-supports-1280x720.png")
	var apron := Camera3D.new()
	apron.name = "RibbonRepairApronCamera"
	main.add_child(apron)
	apron.global_position = Vector3(0.0, 5.0, 48.0)
	apron.look_at(Vector3(0.0, 0.2, 41.4), Vector3.UP)
	apron.current = true
	await _save_frame(output_dir, "apron-tie-supports-1280x720.png")
	main.free()
	quit(0)

func _save_frame(output_dir: String, filename: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s" % [output_dir, filename]
	if get_root().get_texture().get_image().save_png(path) != OK:
		push_error("Failed to save ribbon repair frame: %s" % path)
		quit(1)
	else:
		print("CAPTURED ", path)
