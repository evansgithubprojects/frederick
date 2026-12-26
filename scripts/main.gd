extends Node3D
## The level. Opens the session, then the server spawns one Player per peer.

const PLAYER := preload("res://scenes/player.tscn")
## Just outside the door of the alchemy shop. Everyone starts, restarts and returns from the
## dungeon here.
const SPAWN := Vector3(-8.4, 0.0, -25.5)
## Lines players up along the shop wall, away from the yard, so they do not overlap.
const SPAWN_SPACING := Vector3(0.0, 0.0, -1.5)

@onready var _spawner: MultiplayerSpawner = $PlayerSpawner


func _ready() -> void:
	_spawner.spawn_function = _create_player
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	var error := Net.open_session()
	if error != OK:
		Net.leave("Could not start the session: %s" % error_string(error))
		return
	if not multiplayer.is_server():
		return
	Game.reset()
	_spawn_player(1)
	$World.setup()


## True once guards can find their way. Clients leave that to the host.
func is_prepared() -> bool:
	return not multiplayer.is_server() or $World.is_baked()


## Called when the loading screen lifts.
func begin_play() -> void:
	Game.say("Slip out past the guards, gather ingredients, and sneak them back to the cauldron.")


func _process(_delta: float) -> void:
	var player := Net.local_player()
	var underground: bool = $Warmup.underground or (player != null and player.jailed)
	$Moon.visible = not underground
	$Camera/Snow.visible = not underground


func _unhandled_input(event: InputEvent) -> void:
	if Game.over and multiplayer.is_server() and event.is_action_pressed("restart"):
		restart()


func restart() -> void:
	Game.reset()
	get_tree().call_group("player", "reset")
	get_tree().call_group("watchers", "reset")
	get_tree().call_group("plants", "reset")
	PlacementSystem.find(get_tree()).clear()
	ItemDrops.find(get_tree()).clear()
	BallSpawner.find(get_tree()).clear()
	Barracks.find(get_tree()).reset()
	get_tree().call_group("smelters", "reset")
	get_tree().call_group("horses", "reset")
	$Buyer.reset()


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_spawn_player(id)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	get_tree().call_group("stations", "drop_session", id)
	var player := Net.get_player(id)
	if player:
		for outfit in Player.OUTFIT_NAMES.size():
			Barracks.find(get_tree()).forget(player.wanted_key(outfit))
		player.queue_free()


func _spawn_player(id: int) -> void:
	var used := get_tree().get_nodes_in_group("player").map(func(p): return p.slot)
	var slot := 0
	while slot in used:
		slot += 1
	_spawner.spawn({"id": id, "slot": slot})


## Runs on every peer for each player.
func _create_player(data: Dictionary) -> Node:
	var player: Player = PLAYER.instantiate()
	player.name = str(data.id)
	player.slot = data.slot
	player.spawn_point = SPAWN + SPAWN_SPACING * data.slot
	player.set_multiplayer_authority(data.id)
	player.get_node("ServerSync").set_multiplayer_authority(1)
	player.get_node("Drugging").set_multiplayer_authority(1)
	return player
