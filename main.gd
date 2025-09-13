extends Node2D

signal thread_closed

enum MENU_ITEM {
	OPEN,
	QUIT
}

func _ready() -> void:
	SteamGlobal._on_steam_connected.connect(UpdateHUD)
	
	get_tree().set_auto_accept_quit(false)
	get_window().close_requested.connect(_on_close_requested)
	var si : StatusIndicator = StatusIndicator.new()
	si.icon = load("res://icon.svg")
	si.tooltip = "Game Launcher"
	si.pressed.connect(_on_icon_pressed)
	add_child(si)
	
	var menu : PopupMenu = PopupMenu.new()
	add_child(menu)
	menu.add_item("Open", MENU_ITEM.OPEN)
	menu.add_item("Quit", MENU_ITEM.QUIT)
	si.menu = menu.get_path()
	menu.id_pressed.connect(_on_menu_item_pressed)
	var window = get_viewport().get_window()
	window.mode = Window.MODE_WINDOWED 
	
	UpdateHUD(Steam.isSteamRunning())
	Steam.avatar_loaded.connect(_on_loaded_avatar)
	thread_closed.connect(_on_thread_closed)
	

func _on_menu_item_pressed(id:MENU_ITEM):
	match(id):
		## OPEN
		MENU_ITEM.OPEN: 
			var window = get_viewport().get_window()
			window.mode = Window.MODE_WINDOWED
		
		## CLOSE
		MENU_ITEM.QUIT: 
			_on_close_requested()

func CloseGame():
	if thread and thread.has_method("wait_to_finish"):
		thread.wait_to_finish()
	get_tree().quit()
	
func HideQuitMenu():
	%QuitLauncher.hide()

func _on_close_requested() -> void:
	var window = get_viewport().get_window()
	window.mode = Window.MODE_WINDOWED
	if thread and thread.is_alive():
		%QuitLauncher.show()
	else:
		CloseGame()

func _on_icon_pressed(btn:int, pos):
	if btn == MOUSE_BUTTON_LEFT:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		get_window().show()


var thread: Thread
func Play():
	if thread and thread.has_method("is_started") and thread.is_started():
		return
	
	%btnPlay.disabled = true
	%btnPlay.text = "Running..."
	var window = get_viewport().get_window()
	window.mode = Window.MODE_MINIMIZED 
	thread = Thread.new()
	thread.start(_thread_function)
	_print_processes()
	
func _on_thread_closed():
	%btnPlay.text = "Play"
	%btnPlay.disabled = false

@export var game_path:=""
func _thread_function():
	var command = "cmd"
	var args = [
		"/C",
		"cd /d ", game_path ," && vector0.exe"
	]
	var result = OS.execute(command, args, [])

	if result == OK:
		print("Game closed")
		if thread and thread.has_method("wait_to_finish"):
			thread.wait_to_finish()
			thread = null
	else:
		print("Failed to launch")
		
	call_deferred("_on_thread_closed")

func _exit_tree() -> void:
	if thread and thread.has_method("wait_to_finish"):
		thread.wait_to_finish()
	var error = OS.execute("taskkill", ["/F", "/IM", "vector0.exe"], [], true)
	
func _print_processes():
	var output = []
	OS.execute("tasklist", [], output, true)
	for line in output:
		if line.to_lower().find("vector0.exe") != -1:
			print("Found process line: ", line)

func OpenSteamOverlay():
	Steam.activateGameOverlay()


func CreateLobby():
	SteamGlobal.CreateLobby()


func JoinLobby():
	var id := int(%lblLobbyID.text)
	SteamGlobal.JoinLobby(id)


func GetLobbies():
	SteamGlobal.GetLobbies()


func UpdateHUD(status:bool):
	if (status == false):
		return
		
	var user = SteamGlobal.GetUser()
	
	%lblSteamStatus.text = "Connected to Steam"
	%lblUsername.text = user.username
	%lblLevel.text = str("Lvl: ", user.level)


func _on_loaded_avatar(user_id: int, avatar_size: int, avatar_buffer: PackedByteArray) -> void:
	var avatar_image: Image = Image.create_from_data(avatar_size, avatar_size, false, Image.FORMAT_RGBA8, avatar_buffer)

	if avatar_size > 128:
		avatar_image.resize(128, 128, Image.INTERPOLATE_LANCZOS)

	var avatar_texture: ImageTexture = ImageTexture.create_from_image(avatar_image)
	%Avatar.texture_normal = avatar_texture
