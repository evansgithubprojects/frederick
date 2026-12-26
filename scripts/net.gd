extends Node
## Starts and ends sessions. Autoloaded as "Net".
## Solo play is a host without a network peer, so all modes share the same code.

enum Mode { SOLO, HOST, CLIENT }

const PORT := 24565
const MAX_PLAYERS := 4
## Loaded when needed. Preloading it here would be circular, because the level scripts use Net.
const LOADING_SCREEN := "res://scenes/loading_screen.tscn"

var mode := Mode.SOLO
var address := "127.0.0.1"
## Shown on the menu after a session ends unexpectedly.
var notice := ""
## True from choosing a mode until the level is ready to play. Nothing acts meanwhile.
var loading := false

var _loading_screen: CanvasLayer


func _ready() -> void:
	multiplayer.server_disconnected.connect(leave.bind("The host closed the game."))
	multiplayer.connection_failed.connect(leave.bind("Could not reach the host."))


func start(new_mode: Mode, new_address := "") -> void:
	mode = new_mode
	address = new_address
	notice = ""
	loading = true
	_loading_screen = load(LOADING_SCREEN).instantiate()
	get_tree().root.add_child(_loading_screen)
	_loading_screen.run()


## Called by the level once it is loaded, so replication always finds its nodes.
func open_session() -> Error:
	if mode == Mode.SOLO:
		return OK
	var peer := ENetMultiplayerPeer.new()
	var error: Error
	if mode == Mode.HOST:
		error = peer.create_server(PORT, MAX_PLAYERS - 1)
	else:
		error = peer.create_client(address, PORT)
	if error == OK:
		multiplayer.multiplayer_peer = peer
	return error


func leave(reason := "") -> void:
	notice = reason
	loading = false
	get_tree().paused = false
	if is_instance_valid(_loading_screen):
		_loading_screen.queue_free()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file.call_deferred("res://scenes/menu.tscn")


func local_player() -> Player:
	return get_player(multiplayer.get_unique_id())


func get_player(peer_id: int) -> Player:
	for player: Player in get_tree().get_nodes_in_group("player"):
		if player.get_multiplayer_authority() == peer_id:
			return player
	return null


## LAN addresses to share with friends.
func lan_addresses() -> PackedStringArray:
	var found := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10."):
			found.append(ip)
	return found
