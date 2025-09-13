extends Node

const APP_ID := "3521140"
var STEAM_ID := 0
var STEAM_USERNAME := ""

const PACKET_READ_LIMIT := 32
const LOBBY_MEMBERS_MAX := 10
const CHANNEL := 0
const EVERYONE := 0

var is_host := false
var lobby_id := 0
var lobby_members := []

signal _on_steam_connected(status:bool)

## init
func _init() -> void:
	OS.set_environment("SteamAppID", APP_ID)
	OS.set_environment("SteamGameID", APP_ID)


## ready
func _ready() -> void:
	SteamInit()
	Steam.lobby_created.connect(_on_lobby_created)
	Steam.lobby_joined.connect(_on_lobby_joined)
	Steam.p2p_session_request.connect(_on_p2p_session_request)
	Steam.lobby_match_list.connect(_on_lobby_match_list)


## _process
func _process(delta: float) -> void:
	Steam.run_callbacks()
	if (lobby_id <= 0): return
	ReadAllP2PPackets()


# SteamInit
func SteamInit():
	Steam.steamInit()
	var is_running := Steam.isSteamRunning()
	
	if (is_running == false):
		printerr("ERROR: Steam Not Running!")
		return
	
	print("Steam Connected!")
	STEAM_ID = Steam.getSteamID()
	STEAM_USERNAME = Steam.getFriendPersonaName(STEAM_ID) 
	
	print("Steam ID: " , STEAM_ID)
	print("Steam Username: " , STEAM_USERNAME)
	Steam.getPlayerAvatar()
	_on_steam_connected.emit(true)


## CreateLobby
## Call to invoke creating a new steam lobby players can join
func CreateLobby():
	if (lobby_id == 0):
		is_host = true
		Steam.createLobby(Steam.LOBBY_TYPE_PUBLIC, LOBBY_MEMBERS_MAX)


## _on_lobby_created
## Callback for when a lobby was created by Steam Networking
func _on_lobby_created(connect:int, this_lobby_id:int):
	if (connect == 1):
		lobby_id = this_lobby_id
		Steam.setLobbyJoinable(lobby_id, true)
		Steam.setLobbyData(lobby_id, "name", str(STEAM_USERNAME, "'s lobby"))
		var set_relay := Steam.allowP2PPacketRelay(true)
		print("Lobby created: ", str(lobby_id))
		return
	print("connect wasnt 1: ", str(connect))


## JoinLobby
## Call to join a lobby
func JoinLobby(this_lobby_id:int):
	Steam.joinLobby(this_lobby_id)


func _on_lobby_joined(this_lobby_id:int, _permissions:int, _locked:bool, res:int):
	if (res == Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS):
		lobby_id = this_lobby_id
		GetLobbyMembers()
		MakeP2PHandshake()
		print("Joined Lobby ", str(lobby_id))
		return
	print("Lobby join response was not SUCCESS")


## GetLobbyMembers
func GetLobbyMembers() -> Array:
	lobby_members.clear()
	var num_lobby_members := Steam.getNumLobbyMembers(lobby_id)
	
	for member in range(0,num_lobby_members):
		var _steam_id := Steam.getLobbyMemberByIndex(lobby_id, member)
		var _username := Steam.getFriendPersonaName(_steam_id)
		lobby_members.append({
			"steam_id":_steam_id,
			"steam_name":_username
		})
		
	return lobby_members


## GetLobbies
func GetLobbies():
	Steam.requestLobbyList()
	AchievementUnlock("ACH_FIRSTGAME")


## _on_lobby_match_list
func _on_lobby_match_list(lobby_ids:Array) -> Array[Dictionary]:
	var lobbies : Array[Dictionary]
	for id in lobby_ids:
		var lobby := {
			"lobby_id" : id,
			"owner_id" : Steam.getLobbyOwner(id),
			"owner_name": Steam.getFriendPersonaName(Steam.getLobbyOwner(id)),
			"lobby_name": Steam.getLobbyData(id, "name"),
			"player_count" : Steam.getNumLobbyMembers(id)
		}
		lobbies.append(lobby)
	print(lobbies)
	return lobbies


## GetUser
func GetUser() -> Dictionary:
	var user = {
		"id": STEAM_ID,
		"username": STEAM_USERNAME,
		"level": Steam.getFriendSteamLevel(STEAM_ID)
	}
	return user


## AchievementUnlock
func AchievementUnlock(achievement_name:String):
	var status = Steam.getAchievement(achievement_name)
	if (status["achieved"]):
		print("Already unlocked")
		return
	print("Achievement unlocked! ", achievement_name)
	Steam.setAchievement(achievement_name)

## SendP2PPacket
func SendP2PPacket(target:int, packet_data:Dictionary, send_type:int=0):
	var data : PackedByteArray
	data.append_array(var_to_bytes(packet_data))
	
	if (target == EVERYONE):
		for member in lobby_members:
			if (lobby_members.size() <= 1): return
			if (member["steam_id"] == STEAM_ID): return
			Steam.sendP2PPacket(member["steam_id"], data, send_type, CHANNEL)
	else:
		Steam.sendP2PPacket(target, data, send_type, CHANNEL)


## _on_p2p_session_request
func _on_p2p_session_request(remote_id:int):
	var requester := Steam.getFriendPersonaName(remote_id)
	Steam.acceptP2PSessionWithUser(remote_id)


## ReadAllP2PPackets
func ReadAllP2PPackets(read_count:int=0):
	if (read_count >= PACKET_READ_LIMIT): return
	if (Steam.getAvailableP2PPacketSize(CHANNEL) <= 0): return
	ReadP2PPacket()
	ReadAllP2PPackets(read_count+1)


## ReadP2PPacket
func ReadP2PPacket():
	var packet_size := Steam.getAvailableP2PPacketSize(CHANNEL)
	if (packet_size <= 0): return
	
	var packet := Steam.readP2PPacket(packet_size, CHANNEL)
	var packet_sender : int = packet["remote_steam_id"]
	var packet_code : PackedByteArray = packet["data"]
	var readable_data : Dictionary = bytes_to_var(packet_code)
	
	if (readable_data.has("message")):
		match(readable_data["message"]):
			"handshake":
				print("player ", readable_data["username"], " has joined!")
				GetLobbyMembers()


## MakeP2PHandshake
func MakeP2PHandshake():
	SendP2PPacket(EVERYONE,{
		"message": "handshake", 
		"steam_id": STEAM_ID, 
		"username": STEAM_USERNAME
	})
