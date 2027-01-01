extends RigidBody3D
class_name GameCube

@export var cube_kind := "Earth"
@export var cube_display_name := "Куб"
@export var cube_color := Color.WHITE

var carried := false
var merge_locked := false
var thrown_by_player := false

func _ready() -> void:
	name = "Cube_" + cube_kind
	mass = 1.0
	gravity_scale = 1.0
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(_on_body_entered)
	_build_shape()

func _build_shape() -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.85, 0.85, 0.85)
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = cube_color
	material.roughness = 0.65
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

func mark_thrown_by_player() -> void:
	thrown_by_player = true

func begin_merge() -> void:
	merge_locked = true
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func _on_body_entered(body: Node) -> void:
	if carried or merge_locked:
		return
	if thrown_by_player and body.has_method("take_damage") and linear_velocity.length() >= 2.0:
		thrown_by_player = false
		body.call("take_damage", 20.0)
		return
	if not body is GameCube:
		return
	var other := body as GameCube
	if other.carried or other.merge_locked:
		return
	var root := get_tree().current_scene
	if root != null and root.has_method("try_combine"):
		root.call_deferred("try_combine", self, other)
