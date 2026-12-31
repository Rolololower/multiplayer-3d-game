extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CUBE_SCENE := preload("res://scenes/cube.tscn")
const MAX_PLAYERS := 3

var players_root: Node3D
var cubes_root: Node3D
var status_label: Label
var inventory_label: Label
var merging := false

# Рецепты хранятся в одном направлении: порядок столкновения не важен.
var recipes := {
	"Earth+Water": {"result": "Mud"},
	"Fire+Metal": {"result": "HotMetal"},
	"Fire+Earth": {"result": "Lava"},
	"Fire+Water": {"result": "Steam"},
		"Metal+Mud": {"result": "InventoryCore"}
}
var cube_names := {
	"Earth": "Земля", "Water": "Вода", "Metal": "Металл",
	"Fire": "Огонь", "Mud": "Грязь", "HotMetal": "Раскалённый металл",
	"Lava": "Лава", "Steam": "Пар",
		"InventoryCore": "Ядро расширения инвентаря"
}
var cube_colors := {
	"Earth": Color("#8b6845"), "Water": Color("#3d9fe8"),
	"Metal": Color("#aeb8c2"), "Fire": Color("#ef6535"),
	"Mud": Color("#65513e"), "HotMetal": Color("#f0a34a"),
	"Lava": Color("#d94a26"), "Steam": Color("#cbdce8"),
		"InventoryCore": Color("#b48cff")
}

func _ready() -> void:
	_setup_input()
	_build_world()
	_build_hud()
	_spawn_starting_cubes()
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	player.name = "Player"
	players_root.add_child(player)
	player.global_position = Vector3(0, 1.25, 4)
	set_status("Подберите куб клавишей E. Нажмите F, чтобы переключить руку, и подберите второй.")

func _setup_input() -> void:
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_right", KEY_D)
	_add_key_action("jump", KEY_SPACE)
	_add_key_action("dash", KEY_SHIFT)
	_add_key_action("interact", KEY_E)
	_add_key_action("drop", KEY_Q)
	_add_key_action("switch_hand", KEY_F)
	_add_key_action("store_inventory", KEY_G)
	_add_key_action("use_special_cube", KEY_R)
	_add_key_action("inventory_slot_1", KEY_1)
	_add_key_action("inventory_slot_2", KEY_2)
	_add_key_action("inventory_slot_3", KEY_3)
	_add_key_action("inventory_slot_4", KEY_4)
	_add_key_action("inventory_slot_5", KEY_5)
	_add_key_action("inventory_slot_6", KEY_6)

func _add_key_action(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)

func _build_world() -> void:
	var world_env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.8
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.25
	add_child(sun)

	var island := StaticBody3D.new()
	island.name = "Island"
	var ground_mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 18.0
	cylinder.bottom_radius = 19.0
	cylinder.height = 2.0
	ground_mesh.mesh = cylinder
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color("#65945c")
	ground_mat.roughness = 1.0
	ground_mesh.material_override = ground_mat
	island.add_child(ground_mesh)
	var ground_collision := CollisionShape3D.new()
	var ground_shape := CylinderShape3D.new()
	ground_shape.radius = 18.5
	ground_shape.height = 2.0
	ground_collision.shape = ground_shape
	island.add_child(ground_collision)
	add_child(island)

	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	cubes_root = Node3D.new()
	cubes_root.name = "Cubes"
	add_child(cubes_root)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	panel.custom_minimum_size = Vector2(430, 0)
	layer.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)
	var title := Label.new()
	title.text = "CUBE ISLAND — ПРОТОТИП"
	title.add_theme_font_size_override("font_size", 20)
	layout.add_child(title)
	var controls := Label.new()
	controls.text = "WASD — движение | Shift — рывок | Space — прыжок\nE — взять / положить | F — сменить руку | Q — бросить\nG — убрать куб в инвентарь | R — использовать ядро расширения\n1–6 — достать куб"
	layout.add_child(controls)
	inventory_label = Label.new()
	inventory_label.text = "Инвентарь (1/6): 1: — | 2: 🔒 | 3: 🔒 | 4: 🔒 | 5: 🔒 | 6: 🔒"
	inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(inventory_label)
	status_label = Label.new()
	status_label.text = "Загрузка..."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status_label)

func _spawn_starting_cubes() -> void:
	var starts: Array[Dictionary] = [
		{"kind": "Earth", "position": Vector3(-4, 2.0, 0)},
		{"kind": "Water", "position": Vector3(-1, 2.0, -2)},
		{"kind": "Metal", "position": Vector3(3, 2.0, 0)},
		{"kind": "Fire", "position": Vector3(5, 2.0, -3)},
		{"kind": "Earth", "position": Vector3(0, 2.0, -6)},
		{"kind": "Water", "position": Vector3(3, 2.0, -7)}
	]
	for item in starts:
		spawn_cube(str(item["kind"]), item["position"])

func spawn_cube(kind: String, at_position: Vector3) -> GameCube:
	var cube := CUBE_SCENE.instantiate() as GameCube
	cube.cube_kind = kind
	cube.cube_display_name = str(cube_names.get(kind, kind))
	cube.cube_color = cube_colors.get(kind, Color.WHITE)
	cubes_root.add_child(cube)
	cube.global_position = at_position
	cube.set_meta("game_root", self)
	return cube

func try_combine(first: GameCube, second: GameCube) -> void:
	if merging or not is_instance_valid(first) or not is_instance_valid(second):
		return
	if first == second or first.is_queued_for_deletion() or second.is_queued_for_deletion():
		return
	if first.carried or second.carried:
		return
	if first.get_parent() != cubes_root or second.get_parent() != cubes_root:
		return

	var kinds: Array[String] = [first.cube_kind, second.cube_kind]
	kinds.sort()
	var recipe_key := "%s+%s" % [kinds[0], kinds[1]]
	if not recipes.has(recipe_key):
		return

	merging = true
	first.begin_merge()
	second.begin_merge()
	var result_kind: String = str(recipes[recipe_key]["result"])
	var result_position := (first.global_position + second.global_position) * 0.5
	var inherited_velocity := (first.linear_velocity + second.linear_velocity) * 0.25
	first.queue_free()
	second.queue_free()
	var result_cube := spawn_cube(result_kind, result_position + Vector3.UP * 0.35)
	result_cube.linear_velocity = inherited_velocity
	set_status("Получено: %s! Кубы объединились." % cube_names.get(result_kind, result_kind))
	merging = false

func set_inventory_status(message: String) -> void:
	if is_instance_valid(inventory_label):
		inventory_label.text = message

func set_status(message: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = message
