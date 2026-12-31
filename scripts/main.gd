extends Node3D

const PORT := 7000
const MAX_PLAYERS := 10
const PLAYER_SCENE := preload("res://scenes/player.tscn")

var players_root: Node3D
var status_label: Label
var ip_input: LineEdit
var connect_button: Button

func _ready() -> void:
	_setup_input()
	_build_world()
	_build_ui()
	if OS.get_cmdline_user_args().has("--server") or "--server" in OS.get_cmdline_args():
		_start_server()

func _setup_input() -> void:
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_right", KEY_D)
	_add_key_action("jump", KEY_SPACE)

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
	environment.ambient_light_energy = 0.65
	world_env.environment = environment
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -25, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var floor_body := StaticBody3D.new()
	floor_body.name = "Ground"
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100, 100)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.16, 0.22, 0.19)
	floor_mesh.material_override = floor_mat
	floor_body.add_child(floor_mesh)
	var floor_collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 0.2, 100)
	floor_collision.shape = box
	floor_collision.position.y = -0.1
	floor_body.add_child(floor_collision)
	add_child(floor_body)
	players_root = Node3D.new()
	players_root.name = "Players"
	add_child(players_root)
	var camera := Camera3D.new()
	camera.name = "LobbyCamera"
	camera.position = Vector3(0, 9, 12)
	camera.rotation_degrees = Vector3(-32, 0, 0)
	camera.current = true
	add_child(camera)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(330, 0)
	layer.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)
	var title := Label.new()
	title.text = "3D МУЛЬТИПЛЕЕР"
	title.add_theme_font_size_override("font_size", 22)
	layout.add_child(title)
	var help := Label.new()
	help.text = "Подключение к серверу (до 10 игроков)"
	layout.add_child(help)
	ip_input = LineEdit.new()
	ip_input.placeholder_text = "IP сервера (например, 127.0.0.1)"
	ip_input.text = "127.0.0.1"
	layout.add_child(ip_input)
	connect_button = Button.new()
	connect_button.text = "Подключиться"
	connect_button.pressed.connect(_on_connect_pressed)
	layout.add_child(connect_button)
	status_label = Label.new()
	status_label.text = "Введите IP сервера и нажмите «Подключиться»."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status_label)
	var controls := Label.new()
	controls.text = "WASD — движение, ПРОБЕЛ — прыжок"
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(controls)

func _start_server() -> void:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(PORT, MAX_PLAYERS)
	if error != OK:
		push_error("Не удалось запустить сервер: %s" % error_string(error))
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("Dedicated server listening on UDP port %d" % PORT)

func _on_connect_pressed() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	var peer := ENetMultiplayerPeer.new()
	var address := ip_input.text.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	var error := peer.create_client(address, PORT)
	if error != OK:
		status_label.text = "Ошибка подключения: %s" % error_string(error)
		return
	multiplayer.multiplayer_peer = peer
	connect_button.disabled = true
	status_label.text = "Подключаемся к %s:%d..." % [address, PORT]
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _on_connected_to_server() -> void:
	status_label.text = "Подключено! Ожидаем появления персонажа."
	connect_button.disabled = false

func _on_connection_failed() -> void:
	status_label.text = "Не удалось подключиться. Проверьте IP и UDP-порт 7000."
	connect_button.disabled = false

func _on_server_disconnected() -> void:
	status_label.text = "Соединение с сервером потеряно."
	connect_button.disabled = false

func _on_peer_connected(id: int) -> void:
	print("Peer connected: ", id)
	# Tell the newly joined client about everyone already in the session.
	for existing_id in multiplayer.get_peers():
		rpc_id(id, "spawn_player", existing_id)
	# Then announce the new player to every peer, including the server.
	rpc("spawn_player", id)

func _on_peer_disconnected(id: int) -> void:
	print("Peer disconnected: ", id)
	rpc("remove_player", id)

@rpc("authority", "call_local", "reliable")
func spawn_player(id: int) -> void:
	if players_root.has_node("Player_%d" % id):
		return
	var player := PLAYER_SCENE.instantiate()
	player.setup(id, id == multiplayer.get_unique_id())
	player.position = Vector3(float((id % 5) * 2 - 4), 0.1, float((int(id / 5)) * 2 - 4))
	players_root.add_child(player)

@rpc("authority", "call_local", "reliable")
func remove_player(id: int) -> void:
	var node := players_root.get_node_or_null("Player_%d" % id)
	if node:
		node.queue_free()
