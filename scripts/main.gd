extends Node3D

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CUBE_SCENE := preload("res://scenes/cube.tscn")
const GUARDIAN_SCRIPT := preload("res://scripts/guardian.gd")
const MAX_PLAYERS := 3

var players_root: Node3D
var cubes_root: Node3D
var status_label: Label
var inventory_label: Label
var merging := false
var cube_drop_timer := 0.0
var rng := RandomNumberGenerator.new()
var discovered_cubes: Dictionary = {}
var discovered_recipes: Dictionary = {}
const SAVE_PATH := "user://progress.cfg"
const CUBE_DROP_INTERVAL := 4.0
const MAX_WORLD_CUBES := 10
const SKY_CUBE_TYPES: Array[String] = ["Earth", "Water", "Metal", "Fire", "Mud", "HotMetal", "Lava", "Steam"]

# Рецепты хранятся в одном направлении: порядок столкновения не важен.
var recipes := {
	"Earth+Water": {"result": "Mud"},
	"Fire+Metal": {"result": "HotMetal"},
	"Earth+Fire": {"result": "Lava"},
	"Fire+Water": {"result": "Steam"},
		"Metal+Mud": {"result": "InventoryCore"}
}
var cube_names := {
	"Earth": "Земля", "Water": "Вода", "Metal": "Металл",
	"Fire": "Огонь", "Mud": "Грязь", "HotMetal": "Раскалённый металл",
	"Lava": "Лава", "Steam": "Пар",
		"InventoryCore": "Ядро расширения инвентаря",
	"GuardianCore": "Ядро Стража"
}
var cube_colors := {
	"Earth": Color("#8b6845"), "Water": Color("#3d9fe8"),
	"Metal": Color("#aeb8c2"), "Fire": Color("#ef6535"),
	"Mud": Color("#65513e"), "HotMetal": Color("#f0a34a"),
	"Lava": Color("#d94a26"), "Steam": Color("#cbdce8"),
		"InventoryCore": Color("#b48cff"),
	"GuardianCore": Color("#ffcf54")
}

func _ready() -> void:
	_setup_input()
	_load_progress()
	_build_world()
	_build_hud()
	rng.randomize()
	cube_drop_timer = CUBE_DROP_INTERVAL
	var player := PLAYER_SCENE.instantiate() as CharacterBody3D
	player.name = "Player"
	players_root.add_child(player)
	player.global_position = Vector3(0, 1.25, 4)
	set_status("Стартовый остров: кубы падают с неба каждые 4 секунды. E — подобрать куб.")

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
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#244568")
	sky_material.sky_horizon_color = Color("#a9c5d8")
	sky_material.ground_bottom_color = Color("#27394b")
	sky_material.ground_horizon_color = Color("#899eaf")
	sky_material.sun_angle_max = 18.0
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.9
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.fog_enabled = true
	environment.fog_light_color = Color("#a9c0d2")
	environment.fog_density = 0.006
	environment.glow_enabled = true
	environment.glow_intensity = 0.45
	environment.glow_strength = 0.8
	environment.glow_bloom = 0.08
	world_env.environment = environment
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 64.0
	sun.light_angular_distance = 0.35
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

	# Каменная мозаика: один MultiMesh вместо 289 отдельных MeshInstance3D.
	# Это резко сокращает количество draw calls на слабых компьютерах.
	var tile_mesh := BoxMesh.new()
	tile_mesh.size = Vector3(2.08, 0.14, 2.08)
	var tile_material := ShaderMaterial.new()
	tile_material.shader = preload("res://shaders/island_stone.gdshader")
	tile_mesh.material = tile_material
	var tile_multimesh := MultiMesh.new()
	tile_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	tile_multimesh.use_colors = true
	tile_multimesh.mesh = tile_mesh
	tile_multimesh.instance_count = 17 * 17
	var tile_colors: Array[Color] = [
		Color("#8993a0"), Color("#808b98"), Color("#929ba6"), Color("#778391")
	]
	var tile_index := 0
	for x in range(-8, 9):
		for z in range(-8, 9):
			var tile_transform := Transform3D(Basis.IDENTITY, Vector3(float(x) * 2.08, 1.04, float(z) * 2.08))
			tile_multimesh.set_instance_transform(tile_index, tile_transform)
			tile_multimesh.set_instance_color(tile_index, tile_colors[posmod(x * 3 + z * 5, tile_colors.size())])
			tile_index += 1
	var tile_batch := MultiMeshInstance3D.new()
	tile_batch.name = "IslandTileBatch"
	tile_batch.multimesh = tile_multimesh
	tile_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	island.add_child(tile_batch)

	# Дополнительные выступающие плиты создают ступенчатый силуэт по краям.
	var edge_material := StandardMaterial3D.new()
	edge_material.albedo_color = Color("#707b88")
	edge_material.roughness = 1.0
	for i in range(-7, 8, 2):
		for side in [-1.0, 1.0]:
			_add_island_slab(island, Vector3(float(i) * 2.1, 0.62, side * 18.5), Vector3(2.0, 0.75, 1.8), edge_material)
			_add_island_slab(island, Vector3(side * 18.5, 0.62, float(i) * 2.1), Vector3(1.8, 0.75, 2.0), edge_material)

	# Три основные станции стартового острова.
	_add_named_station(island, Vector3(-13.0, 1.0, 12.5), "FURNACE", true, Color("#ff7138"))
	_add_named_station(island, Vector3(13.0, 1.0, 12.5), "RESEARCHER", false, Color("#55c9ef"))
	_add_named_station(island, Vector3(13.0, 1.0, -13.0), "CUBEPEDIA", false, Color("#b48cff"))

	# Кристалл и Страж находятся в северо-западной части острова.
	_add_crystal_and_guardian(island)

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


func _add_named_station(parent: Node3D, at: Vector3, station_name: String, has_furnace: bool, accent: Color) -> void:
	var station := Node3D.new()
	station.position = at
	parent.add_child(station)
	_add_industrial_station(station, Vector3.ZERO, has_furnace)
	var station_body := StaticBody3D.new()
	station_body.name = station_name.capitalize() + "Interaction"
	station_body.collision_layer = 2
	station_body.collision_mask = 0
	station_body.set_meta("station_type", station_name.to_lower())
	station_body.position = Vector3(0, 1.0, 0)
	var station_collision := CollisionShape3D.new()
	var station_shape := BoxShape3D.new()
	station_shape.size = Vector3(3.0, 2.0, 2.2)
	station_collision.shape = station_shape
	station_body.add_child(station_collision)
	station.add_child(station_body)
	var sign := Label3D.new()
	sign.text = station_name
	sign.font_size = 32
	sign.pixel_size = 0.008
	sign.position = Vector3(0, 3.0, 0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = accent
	station.add_child(sign)

func _add_crystal_and_guardian(parent: Node3D) -> void:
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color("#75d9ff")
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color("#299dff")
	crystal_mat.emission_energy_multiplier = 1.4
	crystal_mat.metallic = 0.25
	var crystal := MeshInstance3D.new()
	var crystal_mesh := PrismMesh.new()
	crystal_mesh.size = Vector3(2.4, 4.8, 2.4)
	crystal.mesh = crystal_mesh
	crystal.position = Vector3(-10.0, 3.4, -10.0)
	var crystal_shader := ShaderMaterial.new()
	crystal_shader.shader = preload("res://shaders/crystal.gdshader")
	crystal.material_override = crystal_shader
	parent.add_child(crystal)
	var crystal_light := OmniLight3D.new()
	crystal_light.position = Vector3(-10.0, 3.5, -10.0)
	crystal_light.light_color = Color("#4bbdff")
	crystal_light.light_energy = 1.15
	crystal_light.omni_range = 7.0
	parent.add_child(crystal_light)

	var guardian := CharacterBody3D.new()
	guardian.set_script(GUARDIAN_SCRIPT)
	guardian.position = Vector3(-13.0, 1.0, -13.0)
	parent.add_child(guardian)

func _process(delta: float) -> void:
	cube_drop_timer -= delta
	if cube_drop_timer > 0.0:
		return
	cube_drop_timer = CUBE_DROP_INTERVAL
	if cubes_root == null or cubes_root.get_child_count() >= MAX_WORLD_CUBES:
		return
	var kind := SKY_CUBE_TYPES[rng.randi_range(0, SKY_CUBE_TYPES.size() - 1)]
	var drop_x := rng.randf_range(-13.0, 13.0)
	var drop_z := rng.randf_range(-13.0, 13.0)
	var drop_position := Vector3(drop_x, 13.0, drop_z)
	var cube := spawn_cube(kind, drop_position)
	cube.linear_velocity = Vector3(rng.randf_range(-0.6, 0.6), -1.0, rng.randf_range(-0.6, 0.6))
	set_status("С неба упал куб: %s. На острове: %d/%d." % [cube_names.get(kind, kind), cubes_root.get_child_count(), MAX_WORLD_CUBES])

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
	title.text = "SPAWN ISLAND"
	title.add_theme_font_size_override("font_size", 20)
	layout.add_child(title)
	var controls := Label.new()
	controls.text = "WASD — движение | Shift — рывок | Space — прыжок\nКолесо мыши — приблизить / отдалить камеру\nE — взять / положить | F — сменить руку | Q — бросить\nКуб падает каждые 4 сек. Максимум на острове: 10\nG — инвентарь | R — использовать ядро | 1–6 — слоты"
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
	# Стартовые кубы теперь поступают с неба по таймеру.
	return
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


func interact_station(station_type: String, player: Node) -> void:
	match station_type:
		"furnace":
			_use_furnace(player)
		"researcher":
			_use_researcher(player)
		"cubepedia":
			_show_cubepedia()
		_:
			set_status("Эта станция пока не работает.")

func _use_furnace(player: Node) -> void:
	var first := player.get("left_cube") as GameCube
	var second := player.get("right_cube") as GameCube
	if not is_instance_valid(first) or not is_instance_valid(second):
		set_status("Для печи нужны два куба — по одному в каждой руке.")
		return
	var kinds: Array[String] = [first.cube_kind, second.cube_kind]
	kinds.sort()
	var recipe_key := "%s+%s" % [kinds[0], kinds[1]]
	if not recipes.has(recipe_key):
		set_status("Печь не знает, как обработать эту пару. Попробуй другую комбинацию.")
		return
	var result_kind := str(recipes[recipe_key]["result"])
	player.set("left_cube", null)
	player.set("right_cube", null)
	first.begin_merge()
	second.begin_merge()
	first.queue_free()
	second.queue_free()
	var output := spawn_cube(result_kind, Vector3(-13.0, 3.0, 15.0))
	output.linear_velocity = Vector3.UP * 1.5
	_register_discovery(result_kind, recipe_key)
	set_status("Печь обработала кубы: получено «%s»." % cube_names.get(result_kind, result_kind))

func _use_researcher(player: Node) -> void:
	var active_hand := int(player.get("active_hand"))
	var held := (player.get("right_cube") if active_hand == 1 else player.get("left_cube")) as GameCube
	if not is_instance_valid(held):
		set_status("Исследователь: возьми куб в активную руку и нажми E рядом со станцией.")
		return
	_register_discovery(held.cube_kind)
	set_status("Исследован куб «%s». Теперь он записан в Cubepedia." % cube_names.get(held.cube_kind, held.cube_kind))

func _register_discovery(kind: String, recipe_key: String = "") -> void:
	discovered_cubes[kind] = true
	if not recipe_key.is_empty():
		discovered_recipes[recipe_key] = true
	_save_progress()

func _load_progress() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	var saved_cubes: Array = config.get_value("discoveries", "cubes", [])
	for kind in saved_cubes:
		discovered_cubes[str(kind)] = true
	var saved_recipes: Array = config.get_value("discoveries", "recipes", [])
	for recipe_key in saved_recipes:
		discovered_recipes[str(recipe_key)] = true

func _save_progress() -> void:
	var config := ConfigFile.new()
	config.set_value("discoveries", "cubes", discovered_cubes.keys())
	config.set_value("discoveries", "recipes", discovered_recipes.keys())
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("Не удалось сохранить прогресс: %s" % error_string(error))


func _show_cubepedia() -> void:
	var cube_list: Array[String] = []
	for kind in discovered_cubes.keys():
		cube_list.append(str(cube_names.get(kind, kind)))
	cube_list.sort()
	var recipe_list: Array[String] = []
	for key in discovered_recipes.keys():
		recipe_list.append(str(key).replace("+", " + "))
	recipe_list.sort()
	var cubes_text := ", ".join(cube_list) if not cube_list.is_empty() else "пока пусто"
	var recipes_text := ", ".join(recipe_list) if not recipe_list.is_empty() else "пока нет открытых рецептов"
	set_status("CUBEPEDIA | Кубы: %s | Рецепты: %s" % [cubes_text, recipes_text])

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
	_register_discovery(result_kind, recipe_key)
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
