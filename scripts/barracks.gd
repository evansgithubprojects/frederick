class_name Barracks
extends Node3D
## Where guards take breaks. Guards inside together talk, and tell each other which outfits
## they know. Guards who see the poster board learn every outfit on it.
## Off limits for players: guards treat anyone they see inside as a criminal.
## Runs on the server only. Children named Spot are places to stand.

## Width and depth in metres.
@export var size := Vector2(6.0, 6.0)
@export var visit_interval_min := 45.0
@export var visit_interval_max := 75.0

const PAIR_CHANCE := 0.6
## Guards must be together this long before word spreads.
const TALK_TIME := 3.0

var _next_visit := 0.0
var _talk_time := 0.0

@onready var board: PosterBoard = $PosterBoard


func _ready() -> void:
	add_to_group("barracks")
	_plan_next_visit()


static func find(tree: SceneTree) -> Barracks:
	return tree.get_first_node_in_group("barracks")


func reset() -> void:
	board.posters = []
	_talk_time = 0.0
	_plan_next_visit()


func contains(point: Vector3) -> bool:
	var local := to_local(point)
	return absf(local.x) < size.x / 2.0 and absf(local.z) < size.y / 2.0


## True while a guard on a break is still on the way, so the others wait for them.
func is_expecting() -> bool:
	return _guards().any(func(guard): return guard.is_visiting() and not contains(guard.global_position))


## Every guard and the board forget an outfit.
func forget(key: String) -> void:
	board.remove(key)
	for guard in _guards():
		guard.forget(key)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or Game.over or Net.loading:
		return
	_next_visit -= delta
	if _next_visit <= 0.0:
		_plan_next_visit()
		send_visitors(2 if randf() < PAIR_CHANCE else 1)

	var inside := _guards().filter(func(guard):
		return contains(guard.global_position) and not guard.is_unaware())
	for guard: Guard in inside:
		if not board.posters.is_empty() and guard.has_clear_view(board.face_point()):
			for key in board.posters:
				guard.learn(key)
	_talk(inside, delta)


func _plan_next_visit() -> void:
	_next_visit = randf_range(visit_interval_min, visit_interval_max)


## One entrance always stays guarded, so at most one guard who watches an entrance goes.
func send_visitors(count: int) -> void:
	if _guards().any(func(guard): return guard.is_visiting()):
		return
	var spots := find_children("Spot*", "Marker3D", false)
	var free := _guards().filter(func(guard): return guard.can_take_break())
	free.shuffle()
	var sent := 0
	var entrance_unwatched := false
	for guard: Guard in free:
		if sent >= mini(count, spots.size()) or (guard.watches_entrance and entrance_unwatched):
			continue
		entrance_unwatched = entrance_unwatched or guard.watches_entrance
		guard.take_break(spots[sent].global_position)
		sent += 1


func _talk(inside: Array, delta: float) -> void:
	var talkers := inside.filter(func(guard): return guard.state == Watcher.State.PATROL)
	var talking := talkers.size() >= 2
	for guard in _guards():
		guard.talking = talking and guard in talkers
	if not talking:
		_talk_time = 0.0
		return
	_talk_time += delta
	if _talk_time < TALK_TIME:
		return
	_talk_time = 0.0
	var spread := {}
	for guard: Guard in talkers:
		for other: Guard in talkers:
			for key in other.known:
				if guard.learn(key):
					spread[key] = true
	for key: String in spread:
		var player := Net.get_player(key.get_slice(":", 0).to_int())
		if player:
			Game.tell(player, "Guards in the barracks are talking about you.")


func _guards() -> Array[Node]:
	return get_tree().get_nodes_in_group("guards")
