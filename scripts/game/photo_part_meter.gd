extends SubViewport

const ID_SHADER := preload("res://shaders/photo_part_id.gdshader")
const SLOTS := CharacterLoadout.SLOTS
# Avoid near-black sRGB rounding on the Compatibility renderer.
const FIRST_INK := 60
# Keep all 30 part IDs in the red byte, with room for sRGB rounding.
const INK_STEP := 6

var _camera: Camera3D
var _inks := {}
var _instances: Array[RID] = []

func configure(print_view: SubViewport) -> void:
	world_3d = print_view.world_3d
	size = print_view.size
	_camera = print_view.get_camera_3d().duplicate() as Camera3D
	_camera.set_cull_mask_value(20, false)
	# Ordinary surfaces still write their own depth and occlude the ID ink.
	# Black fog reaches full strength before the near clip plane.
	var backdrop := Environment.new()
	backdrop.background_mode = Environment.BG_COLOR
	backdrop.background_color = Color.BLACK
	backdrop.fog_enabled = true
	backdrop.fog_mode = Environment.FOG_MODE_DEPTH
	backdrop.fog_depth_begin = 0.0
	backdrop.fog_depth_end = _camera.near * 0.5
	backdrop.fog_density = 1.0
	backdrop.fog_light_color = Color.BLACK
	_camera.environment = backdrop
	add_child(_camera)

func expose(print_camera: Camera3D, parts_by_actor: Array[Dictionary]) -> void:
	_camera.global_transform = print_camera.global_transform
	for i in parts_by_actor.size():
		var parts := parts_by_actor[i]
		for mesh: MeshInstance3D in parts:
			var slot := SLOTS.find(parts[mesh])
			if slot < 0:
				continue
			var id := i * SLOTS.size() + slot
			# Share the original mesh, skin and pose. The photograph and player
			# cameras keep their normal materials throughout exposure.
			var copy := RenderingServer.instance_create2(mesh.mesh.get_rid(), world_3d.scenario)
			_instances.append(copy)
			RenderingServer.instance_set_transform(copy, mesh.global_transform)
			RenderingServer.instance_geometry_set_cast_shadows_setting(copy, RenderingServer.SHADOW_CASTING_SETTING_OFF)
			var skin := mesh.get_skin_reference()
			if skin != null:
				RenderingServer.instance_attach_skeleton(copy, skin.get_skeleton())
			for shape in mesh.get_blend_shape_count():
				RenderingServer.instance_set_blend_shape_weight(copy, shape, mesh.get_blend_shape_value(shape))
			for surface in mesh.mesh.get_surface_count():
				var original := mesh.get_active_material(surface) as BaseMaterial3D
				var two_sided := original != null and original.cull_mode == BaseMaterial3D.CULL_DISABLED
				var key := Vector2i(id, int(two_sided))
				if not _inks.has(key):
					var ink := ShaderMaterial.new()
					ink.shader = ID_SHADER
					ink.set_shader_parameter("ink", Color.from_rgba8(FIRST_INK + id * INK_STEP, 0, 255))
					ink.set_shader_parameter("double_sided", two_sided)
					_inks[key] = ink
				RenderingServer.instance_set_surface_override_material(copy, surface, _inks[key].get_rid())
	render_target_update_mode = SubViewport.UPDATE_ONCE

func read_points(actor_count: int) -> PackedInt32Array:
	clear_exposure()
	var image := get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var pixels := image.get_data().to_int32_array()
	var points := PackedInt32Array()
	points.resize(actor_count)
	for i in actor_count:
		for slot in SLOTS.size():
			var red := FIRST_INK + (i * SLOTS.size() + slot) * INK_STEP
			# Packed little-endian RGBA8: opaque ink, blue 255, green 0.
			# Allow one byte of red rounding on different sRGB render paths.
			var ink := -65536 + red
			var visible_ink := pixels.has(ink) or pixels.has(ink - 1) or pixels.has(ink + 1)
			if slot == 0 and not visible_ink:
				break
			if visible_ink:
				points[i] += 5 if slot == 0 else 1
	return points

func clear_exposure() -> void:
	for instance in _instances:
		RenderingServer.free_rid(instance)
	_instances.clear()

func _exit_tree() -> void:
	clear_exposure()
