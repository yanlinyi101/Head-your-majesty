extends SceneTree
## Render the production animal head meshes into transparent HUD portraits.
##
## Run from the project root with Godot 4.6.2:
##   godot --rendering-method gl_compatibility --rendering-driver opengl3 --path . --script res://tools/render_hud_portraits.gd
##
## The script intentionally follows AnimalHead.set_visual(): it copies the
## source mesh and all surface materials into an unattached MeshInstance3D.
## This keeps the portrait to the real Cat_Head/Eagle_Head mesh and avoids
## trying to evaluate a full character skeleton in a UI render.

const SIZE := Vector2i(256, 256)
var _failed := false
const MODELS := {
	"cat": {
		"path": "res://assets/characters/blue-golden-cat.glb",
		"mesh": "Cat_Head",
		"scale": 1.28,
		"out": "res://assets/ui/paper-theater/cat.png",
		"preview": "res://artifacts/paper-hud-2026-11-25/portraits/cat.png",
	},
	"eagle": {
		"path": "res://assets/characters/bald-eagle.glb",
		"mesh": "Eagle_Head",
		"scale": 1.05,
		"out": "res://assets/ui/paper-theater/eagle.png",
		"preview": "res://artifacts/paper-hud-2026-11-25/portraits/eagle.png",
	},
}

func _initialize() -> void:
	if OS.has_feature("headless"):
		push_error("Portrait rendering needs a graphical Godot renderer; omit --headless and use gl_compatibility/opengl3.")
		quit(1)
		return
	call_deferred("_render_all")

func _render_all() -> void:
	for portrait_name in MODELS:
		await _render_one(portrait_name, MODELS[portrait_name])
	quit(1 if _failed else 0)

func _render_one(portrait_name: String, config: Dictionary) -> void:
	var viewport := SubViewport.new()
	viewport.name = portrait_name + "PortraitViewport"
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)

	var world := Node3D.new()
	world.name = portrait_name + "PortraitWorld"
	viewport.add_child(world)
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e8eef0")
	environment.ambient_light_energy = 0.55
	world_environment.environment = environment
	world.add_child(world_environment)

	var source_model := load(config["path"]).instantiate() as Node3D
	var source_mesh := source_model.find_child(config["mesh"], true, false) as MeshInstance3D
	if source_mesh == null or source_mesh.mesh == null:
		push_error("Portrait mesh not found: %s / %s" % [config["path"], config["mesh"]])
		_failed = true
		source_model.queue_free()
		viewport.queue_free()
		return

	# Match AnimalHead.set_visual(): copy the mesh/materials and center by AABB.
	var portrait_mesh := MeshInstance3D.new()
	portrait_mesh.name = config["mesh"]
	portrait_mesh.mesh = source_mesh.mesh
	portrait_mesh.material_override = source_mesh.material_override
	for surface in source_mesh.mesh.get_surface_count():
		portrait_mesh.set_surface_override_material(surface, source_mesh.get_surface_override_material(surface))
	var bounds := source_mesh.mesh.get_aabb()
	portrait_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(portrait_mesh)

	# Keep the model's authored proportions while giving the HUD a little air.
	var longest: float = max(bounds.size.x, max(bounds.size.y, bounds.size.z))
	if longest > 0.001:
		portrait_mesh.scale = Vector3.ONE * (float(config["scale"]) / longest)
	portrait_mesh.position = -(bounds.position + bounds.size * 0.5) * portrait_mesh.scale.x

	var camera := Camera3D.new()
	camera.name = "PortraitCamera"
	# The imported animals face -Z, so the viewer sits just off the front axis.
	camera.position = Vector3(-0.34, 0.10, -3.55)
	camera.look_at_from_position(camera.position, Vector3(0.0, 0.0, 0.0), Vector3.UP)
	camera.fov = 27.0
	world.add_child(camera)
	camera.current = true

	var key := DirectionalLight3D.new()
	key.name = "WarmKey"
	key.light_color = Color("#fff7e8")
	key.light_energy = 1.65
	key.rotation_degrees = Vector3(-28.0, -24.0, 0.0)
	world.add_child(key)
	var fill := OmniLight3D.new()
	fill.name = "SoftFill"
	fill.light_color = Color("#dbe9ef")
	fill.light_energy = 0.62
	fill.omni_range = 6.0
	fill.position = Vector3(-1.4, 0.8, -2.0)
	world.add_child(fill)
	var rim := OmniLight3D.new()
	rim.name = "GoldRim"
	rim.light_color = Color("#f2c56e")
	rim.light_energy = 0.18
	rim.omni_range = 5.0
	rim.position = Vector3(1.3, 0.5, -1.4)
	world.add_child(rim)

	# Give the renderer time to import the material and draw transparent pixels.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image == null:
		push_error("No rendered texture returned for %s" % portrait_name)
		_failed = true
		source_model.queue_free()
		viewport.queue_free()
		return
	image.convert(Image.FORMAT_RGBA8)
	var output_path: String = config["out"]
	var preview_path: String = config["preview"]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_path.get_base_dir()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(preview_path.get_base_dir()))
	var output_error := image.save_png(output_path)
	var preview_error := image.save_png(preview_path)
	if output_error != OK or preview_error != OK:
		push_error("Failed to save %s portrait (output=%s preview=%s)" % [portrait_name, output_error, preview_error])
		_failed = true
	var used_rect := image.get_used_rect()
	if used_rect == Rect2i() or image.get_pixel(0, 0).a > 0.01 or image.get_pixel(SIZE.x - 1, 0).a > 0.01:
		push_error("Portrait %s failed transparent bounds check: %s" % [portrait_name, used_rect])
		_failed = true
	print("Rendered %s portrait: %s and %s (used rect %s)" % [portrait_name, output_path, preview_path, used_rect])

	source_model.queue_free()
	viewport.queue_free()
