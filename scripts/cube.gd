extends RigidBody3D
class_name GameCube

@export var cube_kind := "Earth"
@export var cube_display_name := "Куб"
@export var cube_color := Color.WHITE

var carried := false
var merge_locked := false
var stored_collision_layer := 1
var stored_collision_mask := 1

func _ready() -> void:
	name = "Cube_" + cube_kind
	mass = 1.0
	gravity_scale = 1.0
	linear_damp = 0.35
	angular_damp = 0.8
	continuous_cd = true
	max_contacts_reported = 4
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(_on_body_entered)
	_build_shape()

func _build_shape() -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.85, 0.85, 0.85)
	mesh_instance.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/cube_material.gdshader")
	material.set_shader_parameter("base_color", cube_color)
	var glow_color := cube_color.lightened(0.25)
	material.set_shader_parameter("glow_color", glow_color)
	var glow_strength := 0.16
	if cube_kind == "Fire" or cube_kind == "Lava" or cube_kind == "HotMetal":
		glow_strength = 1.15
	elif cube_kind == "Steam":
		glow_strength = 0.28
	elif cube_kind == "GuardianCore" or cube_kind == "InventoryCore":
		glow_strength = 0.75
	material.set_shader_parameter("glow_strength", glow_strength)
	material.set_shader_parameter("edge_strength", 0.55)
	mesh_instance.material_override = material
	add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.85, 0.85, 0.85)
	collision.shape = box
	add_child(collision)

	var label := Label3D.new()
	label.text = cube_display_name
	label.position.y = 0.62
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 24
	label.modulate = Color("#17202a")
	add_child(label)

func set_carried(value: bool, hand: Node3D = null) -> void:
	carried = value
	freeze = value
	sleeping = false
	if value and hand != null:
		reparent(hand)
		position = Vector3.ZERO
		rotation = Vector3.ZERO
	else:
		var root := get_tree().current_scene
		var cube_root := root.get_node_or_null("Cubes") if root != null else null
		if cube_root != null and get_parent() != cube_root:
			reparent(cube_root)
		freeze = false
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO

func begin_merge() -> void:
	merge_locked = true
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func _on_body_entered(body: Node) -> void:
	if carried or merge_locked:
		return
	if not body is GameCube:
		return
	var other := body as GameCube
	if other.carried or other.merge_locked:
		return
	var root := get_tree().current_scene
	if root != null and root.has_method("try_combine"):
		root.call_deferred("try_combine", self, other)
