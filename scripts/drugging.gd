class_name Drugging
extends Node
## Lets players put the parent to sleep with a Drugged Rag. Add scenes/drugging.tscn as a child
## named "Drugging" to anything that breathes. The parent needs two methods:
##   can_be_drugged() -> bool      false while it is out of reach or already down
##   fall_asleep(seconds)          runs on the server
## Parents without a sleeping state of their own can call sleep() and read `asleep`.

const REACH := 1.5
## How long the player holds the rag. The victim stands still meanwhile.
const HOLD_TIME := 1.0
## A player counts as behind the victim within this angle.
const BEHIND_DEGREES := 120.0

## Those who watch out for smugglers must be surprised from behind.
@export var from_behind := false
## What the player is told when it works.
@export var success_text := "Fast asleep."

## Synced from the server.
var asleep := false

# Server only. Physics processing is only on while one of these two is going on.
var attacker: Player
var _slot := 0
var _held_time := 0.0
var _sleep_time := 0.0

@onready var _victim: Node3D = get_parent()


func _ready() -> void:
	add_to_group("druggable")
	set_physics_process(false)


## Finds who the player would drug from where they stand. Teammates only if nobody else is near.
static func find_victim(player: Player) -> Drugging:
	var best: Drugging = null
	var best_distance := INF
	for drugging: Drugging in player.get_tree().get_nodes_in_group("druggable"):
		if not drugging.can_be_drugged_by(player):
			continue
		var distance := drugging._distance_to(player) + (100.0 if drugging._victim is Player else 0.0)
		if distance < best_distance:
			best = drugging
			best_distance = distance
	return best


## `extra` widens the reach to absorb network delay.
func can_be_drugged_by(player: Player, extra := 0.0) -> bool:
	return _victim != player and not is_held() and not asleep and not player.jailed \
		and _distance_to(player) < REACH + extra \
		and (not from_behind or _is_behind(player.global_position)) and _victim.can_be_drugged()


func is_held() -> bool:
	return attacker != null


## Holds the victim still. The rag is only used up if the player sees it through.
func start(player: Player, slot: int) -> void:
	attacker = player
	_slot = slot
	_held_time = 0.0
	set_physics_process(true)


func sleep(seconds: float) -> void:
	asleep = true
	_sleep_time = seconds
	set_physics_process(true)


func wake() -> void:
	asleep = false
	attacker = null


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or Game.over:
		return
	if asleep:
		_sleep_time -= delta
		asleep = _sleep_time > 0.0
	if attacker != null:
		_hold(delta)
	set_physics_process(asleep or attacker != null)


func _hold(delta: float) -> void:
	if not is_instance_valid(attacker) or attacker.jailed or _distance_to(attacker) > REACH * 2.0 \
			or not _victim.can_be_drugged():
		attacker = null
		return
	for watcher: Watcher in get_tree().get_nodes_in_group("watchers"):
		if watcher != _victim:
			watcher.witness_crime(attacker, Watcher.Crime.DRUGGING)
	_held_time += delta
	if _held_time < HOLD_TIME:
		return
	var player := attacker
	attacker = null
	var rag := player.take_gear(_slot, "drugged_rag")
	if not rag.is_empty():
		Game.tell(player, success_text)
		_victim.fall_asleep(Game.item_level(rag))


func _distance_to(player: Player) -> float:
	var offset := player.global_position - _victim.global_position
	return Vector2(offset.x, offset.z).length()


func _is_behind(point: Vector3) -> bool:
	var offset := point - _victim.global_position
	offset.y = 0.0
	return _victim.global_basis.z.angle_to(offset) < deg_to_rad(BEHIND_DEGREES) / 2.0
