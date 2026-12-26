class_name Horse
extends Node3D
## A horse that players and guards can ride. While ridden it follows its rider on every
## machine, so it never lags behind. Left alone, it finds its own way back to its stall.
## Horses are not solid, so nobody gets stuck behind one.

const ALONE_TIME := 30.0
const RETURN_SPEED := 3.0
## How far riders are lifted.
const SADDLE_HEIGHT := 0.95

# Synced from the server.
## Path of the player or guard on this horse, or empty.
var rider_path := NodePath()
var net_position := Vector3.ZERO
var net_yaw := 0.0

## Server only: a guard on the way to this horse. Other guards leave it alone.
var reserved_by: Node

var _stall := Transform3D()
var _alone_time := 0.0
var _way_home := PackedVector3Array()
var _last_position := Vector3.ZERO


func _ready() -> void:
	add_to_group("horses")
	_stall = global_transform
	net_position = global_position
	net_yaw = rotation.y
	_last_position = global_position


## The horse this player or guard is on, or null.
static func ridden_by(who: Node) -> Horse:
	# Called many times per tick, so skip free horses before doing anything else.
	for horse: Horse in who.get_tree().get_nodes_in_group("horses"):
		if not horse.rider_path.is_empty() and horse.rider_path == who.get_path():
			return horse
	return null


func rider() -> Node3D:
	return null if rider_path.is_empty() else get_node_or_null(rider_path) as Node3D


func can_be_drugged() -> bool:
	return rider_path.is_empty()


func fall_asleep(seconds: float) -> void:
	$Drugging.sleep(seconds)


func is_free_for(who: Node) -> bool:
	return not $Drugging.asleep and not $Drugging.is_held() and rider_path.is_empty() and (not is_instance_valid(reserved_by) or reserved_by == who)


func prompt(_player: Player) -> String:
	return "[E] Ride" if rider_path.is_empty() and not $Drugging.asleep else ""


## Runs on the server. Taking a horse is a crime if a guard sees it. Riding one is not.
func interact(player: Player) -> void:
	if not rider_path.is_empty() or $Drugging.asleep or $Drugging.is_held():
		return
	mount(player)
	for watcher: Watcher in get_tree().get_nodes_in_group("watchers"):
		watcher.witness_crime(player, Watcher.Crime.HORSE_THEFT)


## Server only.
func mount(who: Node) -> void:
	rider_path = who.get_path()
	reserved_by = null
	_way_home.clear()


## Server only.
func dismount() -> void:
	rider_path = NodePath()
	_alone_time = 0.0


func reset() -> void:
	dismount()
	$Drugging.wake()
	reserved_by = null
	_way_home.clear()
	global_transform = _stall


func _physics_process(delta: float) -> void:
	var on_top := rider()
	if on_top:
		global_position = on_top.global_position
	elif multiplayer.is_server():
		if not rider_path.is_empty():
			# The rider left the game.
			dismount()
		if not Net.loading and not Game.over and not $Drugging.asleep and not $Drugging.is_held():
			_go_home(delta)
	else:
		var weight := 1.0 if global_position.distance_to(net_position) > 4.0 else minf(1.0, 15.0 * delta)
		global_position = global_position.lerp(net_position, weight)
		rotation.y = lerp_angle(rotation.y, net_yaw, weight)

	var step := global_position - _last_position
	step.y = 0.0
	_last_position = global_position
	var speed := step.length() / delta
	# Riders look anywhere, but horses look where they go.
	if speed > 0.5 and speed < 40.0 and (on_top or multiplayer.is_server()):
		rotation.y = lerp_angle(rotation.y, atan2(-step.x, -step.z), minf(1.0, 9.0 * delta))
	var lying: bool = $Drugging.asleep
	$Visual.rotation.z = lerpf($Visual.rotation.z, PI / 2.0 if lying else 0.0, 0.2)
	$Visual.position.y = lerpf($Visual.position.y, 0.3 if lying else 0.0, 0.2)
	$Bubble.text = "Zz" if lying else ""
	$Visual/Model.play("idle" if speed < 0.1 else "walk" if speed < 4.0 else "run")
	if multiplayer.is_server():
		net_position = global_position
		net_yaw = rotation.y


func _go_home(delta: float) -> void:
	if global_position.distance_to(_stall.origin) < 0.2:
		_alone_time = 0.0
		_way_home.clear()
		rotation.y = lerp_angle(rotation.y, _stall.basis.get_euler().y, minf(1.0, 4.0 * delta))
		return
	_alone_time += delta
	if _alone_time < ALONE_TIME or is_instance_valid(reserved_by):
		return
	if _way_home.is_empty():
		_way_home = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, _stall.origin, true)
		_way_home.append(_stall.origin)
	var next := Vector3(_way_home[0].x, 0.0, _way_home[0].z)
	global_position = global_position.move_toward(next, RETURN_SPEED * delta)
	if global_position.distance_to(next) < 0.05:
		_way_home.remove_at(0)


func _mcp_state() -> Dictionary:
	return {"rider": rider_path, "alone": _alone_time}
