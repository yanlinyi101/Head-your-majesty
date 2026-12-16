class_name EnergyRune
extends Area3D

signal collected(actor: CharacterActor, amount: float)

@export var energy_amount := 30.0

var _consumed := false
var _elapsed := 0.0
var _visual: Node3D

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	add_to_group("energy_runes")
	var collider := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.65
	collider.shape = sphere
	add_child(collider)
	_build_visual()

func _physics_process(_delta: float) -> void:
	if _consumed:
		return
	for body in get_overlapping_bodies():
		if body is CharacterActor and body.add_rune_energy(energy_amount):
			_consumed = true
			collected.emit(body, energy_amount)
			queue_free()
			return

func _process(delta: float) -> void:
	_elapsed += delta
	if _visual != null:
		_visual.rotation.y += delta * 1.4
		_visual.position.y = sin(_elapsed * 2.0) * 0.08

func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "RuneVisual"
	add_child(_visual)
	var gem := MeshInstance3D.new()
	var gem_mesh := SphereMesh.new()
	gem_mesh.radius = 0.26
	gem_mesh.height = 0.56
	gem.mesh = gem_mesh
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffd166")
	gold.emission_enabled = true
	gold.emission = Color("ffc247")
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gem.material_override = gold
	_visual.add_child(gem)
	var halo := MeshInstance3D.new()
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = 0.31
	halo_mesh.outer_radius = 0.37
	halo.mesh = halo_mesh
	halo.position.y = -0.06
	var teal := StandardMaterial3D.new()
	teal.albedo_color = Color("55c6b2")
	teal.emission_enabled = true
	teal.emission = Color("55c6b2")
	teal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.material_override = teal
	_visual.add_child(halo)
