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
	environment.fog_enabled = true
	environment.fog_light_color = Color("#a9b8c8")
	environment.fog_density = 0.009
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.15
	add_child(sun)

	# Основа острова — массивная квадратная каменная платформа.
	var island := StaticBody3D.new()
	island.name = "Island"
	var ground_mesh := MeshInstance3D.new()
	var ground_box := BoxMesh.new()
	ground_box.size = Vector3(36.0, 2.0, 36.0)
	ground_mesh.mesh = ground_box
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color("#626d7a")
	ground_mat.roughness = 1.0
	ground_mesh.material_override = ground_mat
	island.add_child(ground_mesh)
	var ground_collision := CollisionShape3D.new()
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(36.0, 2.0, 36.0)
	ground_collision.shape = ground_shape
	island.add_child(ground_collision)
	add_child(island)

	# Каменная мозаика на верхней поверхности.
	var tile_materials: Array[StandardMaterial3D] = []
	for color_value in ["#8993a0", "#808b98", "#929ba6", "#778391"]:
		var tile_material := StandardMaterial3D.new()
		tile_material.albedo_color = Color(color_value)
		tile_material.roughness = 1.0
		tile_materials.append(tile_material)
	for x in range(-8, 9):
		for z in range(-8, 9):
			var tile := MeshInstance3D.new()
			var tile_mesh := BoxMesh.new()
			tile_mesh.size = Vector3(2.08, 0.14, 2.08)
			tile.mesh = tile_mesh
			tile.position = Vector3(float(x) * 2.08, 1.04, float(z) * 2.08)
			tile.material_override = tile_materials[posmod(x * 3 + z * 5, tile_materials.size())]
			island.add_child(tile)

	# Дополнительные выступающие плиты создают ступенчатый силуэт по краям.
	var edge_material := StandardMaterial3D.new()
	edge_material.albedo_color = Color("#707b88")
	edge_material.roughness = 1.0
	for i in range(-7, 8, 2):
		for side in [-1.0, 1.0]:
			_add_island_slab(island, Vector3(float(i) * 2.1, 0.62, side * 18.5), Vector3(2.0, 0.75, 1.8), edge_material)
			_add_island_slab(island, Vector3(side * 18.5, 0.62, float(i) * 2.1), Vector3(1.8, 0.75, 2.0), edge_material)

	# Две небольшие технологические станции на противоположных углах.
	_add_industrial_station(island, Vector3(-13.0, 1.0, 12.5), true)
	_add_industrial_station(island, Vector3(12.5, 1.0, -13.0), false)

	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	cubes_root = Node3D.new()
	cubes_root.name = "Cubes"
	add_child(cubes_root)

func _add_island_slab(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> void:
	var slab := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	slab.mesh = mesh
	slab.position = at
	slab.material_override = material
	parent.add_child(slab)

func _add_industrial_station(parent: Node3D, at: Vector3, has_furnace: bool) -> void:
	var station := Node3D.new()
	station.position = at
	parent.add_child(station)

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#343e49")
	dark.metallic = 0.55
	dark.roughness = 0.72
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#687582")
	steel.metallic = 0.35
	steel.roughness = 0.8
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#ff7138")
	glow.emission_enabled = true
	glow.emission = Color("#ff4b1f")
	glow.emission_energy_multiplier = 1.8

	_add_station_box(station, Vector3(0, 0.25, 0), Vector3(3.0, 0.5, 2.2), dark)
	_add_station_box(station, Vector3(0, 1.0, 0), Vector3(2.2, 1.1, 1.7), steel)
	_add_station_box(station, Vector3(0, 1.0, 0.91), Vector3(1.15, 0.65, 0.08), glow if has_furnace else dark)
	_add_station_box(station, Vector3(-0.95, 1.8, -0.45), Vector3(0.55, 0.65, 0.55), dark)
	_add_station_box(station, Vector3(0.0, 1.85, -0.45), Vector3(0.55, 0.8, 0.55), dark)
	_add_station_box(station, Vector3(0.95, 1.8, -0.45), Vector3(0.55, 0.65, 0.55), dark)
	if has_furnace:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 1.0, 1.25)
		light.light_color = Color("#ff7138")
		light.light_energy = 1.1
		light.omni_range = 5.0
		station.add_child(light)

func _add_station_box(parent: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	part.mesh = mesh
	part.position = at
	part.material_override = material
	parent.add_child(part)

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
	controls.text = "WASD — движение | Shift — рывок | Space — прыжок\nКолесо мыши — приблизить / отдалить камеру\nE — взять / положить | F — сменить руку | Q — бросить\nG — убрать куб в инвентарь | R — использовать ядро расширения\n1–6 — достать куб"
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
		{"kind": "Earth", "position": Vector3(-5, 2.0, -2)},
		{"kind": "Water", "position": Vector3(-2, 2.0, -5)},
		{"kind": "Metal", "position": Vector3(4, 2.0, -1)},
		{"kind": "Fire", "position": Vector3(6, 2.0, -5)},
		{"kind": "Earth", "position": Vector3(-8, 2.0, 5)},
		{"kind": "Water", "position": Vector3(2, 2.0, 7)},
		{"kind": "Metal", "position": Vector3(9, 2.0, 4)},
		{"kind": "Fire", "position": Vector3(-10, 2.0, -7)},
		{"kind": "Earth", "position": Vector3(11, 2.0, -8)},
		{"kind": "Water", "position": Vector3(-1, 2.0, 11)},
		{"kind": "Metal", "position": Vector3(7, 2.0, 10)},
		{"kind": "Fire", "position": Vector3(-6, 2.0, 9)},
		{"kind": "Earth", "position": Vector3(0, 2.0, -10)},
		{"kind": "Water", "position": Vector3(10, 2.0, 0)},
		{"kind": "Metal", "position": Vector3(-11, 2.0, 1)},
		{"kind": "Fire", "position": Vector3(3, 2.0, -12)},
		{"kind": "Earth", "position": Vector3(13, 2.0, 7)},
		{"kind": "Water", "position": Vector3(-13, 2.0, -3)},
		{"kind": "Metal", "position": Vector3(1, 2.0, 2)},
		{"kind": "Fire", "position": Vector3(-3, 2.0, -8)},
		{"kind": "Earth", "position": Vector3(8, 2.0, -11)},
		{"kind": "Water", "position": Vector3(-9, 2.0, -11)},
		{"kind": "Metal", "position": Vector3(12, 2.0, 11)},
		{"kind": "Fire", "position": Vector3(-12, 2.0, 10)},
		{"kind": "Earth", "position": Vector3(5, 2.0, 5)},
		{"kind": "Water", "position": Vector3(-5, 2.0, 3)},
		{"kind": "Metal", "position": Vector3(0, 2.0, 13)},
		{"kind": "Fire", "position": Vector3(13, 2.0, -3)},
		{"kind": "Earth", "position": Vector3(-2, 2.0, 0)},
		{"kind": "Water", "position": Vector3(3, 2.0, -8)}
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
