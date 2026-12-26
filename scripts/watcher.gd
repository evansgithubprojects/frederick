class_name Watcher
extends CharacterBody3D
## Shared senses and behaviour for guards and townsfolk. Simulated on the server only;
## other peers receive the synced variables below.
## They listen in every state, so noise can always redirect them.
##
## PATROL -> LOOK (stop and stare at a noise or at contraband)
##        -> INVESTIGATE (walk over and search)
##        -> ALERT (contraband confirmed; subclasses decide what to do)
##
## `suspicion` is a meter from 0 to 1, shown as a "?" that fills up. Only the sight of
## contraband fills it. A full meter means ALERT. Noise makes them come and look, no more.

## Only guards use PRONE and CHATTING. PRONE and DRUGGED mean lying on the ground, and CHATTING
## means caught up in a conversation. They notice nothing in any of these.
enum State { PATROL, LOOK, INVESTIGATE, ALERT, PRONE, DRUGGED, CHATTING }

enum Crime { DRUGGING, HORSE_THEFT }

const INVESTIGATE_SUSPICION := 0.6
## A glimpse that filled less than this is shrugged off.
const GLIMPSE_SUSPICION := 0.3
## Contraband this close is recognised at once, unless the player sneaks.
const INSTANT_RANGE := 3.0
## Seconds to fill the meter up close and at the end of the sight range.
const NEAR_FILL_TIME := 0.4
const FAR_FILL_TIME := 3.0
const SNEAK_FILL_FACTOR := 2.0
## After losing sight, the meter holds this long and then drains.
const HOLD_TIME := 1.0
const DRAIN_RATE := 0.35
const LOOK_TIME := 1.2
## Long enough for a teammate to reach the spot and act innocent.
const SEARCH_TIME := 6.0
const INVESTIGATE_TIMEOUT := 20.0
## An innocent player this close to the searched spot explains it away.
const SEARCH_RADIUS := 4.0
## While checking a disturbance, innocent players are recognised across at least this angle.
## Contraband is only noticed inside the visible cone.
const RECOGNISE_DEGREES := 64.0
const EYE := Vector3(0.0, 1.5, 0.0)
const CONE_SEGMENTS := 20
## The cone casts many rays, so it is redrawn only every few physics ticks and near the camera.
const CONE_TICKS := 3
const CONE_DRAW_DISTANCE := 60.0
## A moving target gets a new path when it has gone this far, or after this many seconds.
const REPATH_DISTANCE := 0.5
const REPATH_TIME := 0.2

@export var patrol: PackedVector3Array
@export var pause_time := 1.5
@export var patrol_speed := 2.0
@export var investigate_speed := 3.0
@export var sight_range := 8.0
@export var sight_degrees := 64.0
@export var alert_sight_range := 13.0
@export var alert_sight_degrees := 160.0
## Townsfolk glance at noises but do not go looking for the cause.
@export var investigates := true

# Synced from the server.
var state := State.PATROL
var suspicion := 0.0
var net_position := Vector3.ZERO
var net_yaw := 0.0

## The place that drew attention.
var focus := Vector3.ZERO

var _state_time := 0.0
## Seconds left on the ground.
var _down_time := 0.0
var _search_time := 0.0
## True once an innocent player was seen at the current disturbance.
var _explained := false
## True if a noise, not only a glimpse, drew attention.
var _heard := false
var _unseen_time := 0.0
var _home: Vector3
var _home_yaw: float
var _waypoint := 0
var _pause := 0.0
var _path_age := 0.0
var _cone_ticks := 0
var _cone_state := -1
var _cone_mesh := ImmediateMesh.new()
var _cone_material := StandardMaterial3D.new()

@onready var _agent: NavigationAgent3D = $NavigationAgent3D
@onready var _cone: MeshInstance3D = $Cone


## Alerts every watcher in range. Call on the server. `maker` is the player who gave themselves
## away, or null for noises that could be anyone.
static func make_noise(tree: SceneTree, point: Vector3, radius: float, maker: Player = null) -> void:
	tree.call_group("watchers", "hear", point, radius, maker)


func _ready() -> void:
	_home = global_position
	_home_yaw = rotation.y
	net_position = global_position
	net_yaw = rotation.y
	# Spread the redraws of different watchers over different ticks.
	_cone_ticks = get_index() % CONE_TICKS
	_cone_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cone.mesh = _cone_mesh


func _physics_process(delta: float) -> void:
	var before := global_position
	if multiplayer.is_server():
		velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - 20.0 * delta, 0.0)
		if not Game.over and not Net.loading:
			_think(delta)
		move_and_slide()
		net_position = global_position
		net_yaw = rotation.y
	else:
		var weight := minf(1.0, 15.0 * delta)
		if global_position.distance_to(net_position) > 4.0:
			weight = 1.0
		global_position = global_position.lerp(net_position, weight)
		rotation.y = lerp_angle(rotation.y, net_yaw, weight)
	_update_visuals(global_position.distance_to(before) / delta)


func reset() -> void:
	global_position = _home
	rotation.y = _home_yaw
	_waypoint = 0
	$Drugging.wake()
	calm_down()


func calm_down() -> void:
	suspicion = 0.0
	_enter(State.PATROL)


func can_be_drugged() -> bool:
	return not is_down()


func fall_asleep(seconds: float) -> void:
	suspicion = 0.0
	_fall(State.DRUGGED, seconds)


func _fall(new_state: State, seconds: float) -> void:
	_enter(new_state)
	_down_time = seconds


func is_down() -> bool:
	return state == State.PRONE or state == State.DRUGGED


## True while they see and hear nothing.
func is_unaware() -> bool:
	return is_down() or state == State.CHATTING


func hear(point: Vector3, radius: float, _maker: Player = null) -> void:
	if is_unaware() or Game.over or Net.loading or not _can_hear(point, radius):
		return
	if state != State.ALERT:
		if point.distance_to(focus) > SEARCH_RADIUS:
			_explained = false
		focus = point
	if state == State.PATROL:
		_enter(State.LOOK)
	_heard = true


func _can_hear(point: Vector3, radius: float) -> bool:
	# Walls muffle sound.
	if not _raycast(global_position + EYE, point + EYE).is_empty():
		radius *= 0.6
	return _flat_distance(point) <= radius


## Overridden: a player commits a crime somewhere, so check can_see() first. Drugging calls
## this every tick while it lasts.
func witness_crime(_player: Player, _crime: Crime) -> void:
	pass


## Skips the suspicion meter, for crimes that leave no doubt.
func _raise_alarm(player: Player) -> void:
	focus = player.global_position
	suspicion = 1.0
	_enter(State.ALERT)
	_on_alerted(player)


## Overridden: act on confirmed contraband.
func _on_alerted(_suspect: Player) -> void:
	pass


## Overridden: runs every tick while alert.
func _alert_tick(_suspect: Player, _delta: float) -> void:
	calm_down()


func _enter(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	_search_time = 0.0
	_explained = false
	_heard = false


func _think(delta: float) -> void:
	if $Drugging.is_held():
		return
	_state_time += delta
	if is_down():
		_down_time -= delta
		if _down_time <= 0.0:
			_on_got_up(state)
		return
	var suspect := _visible_suspect()
	if state == State.ALERT:
		_alert_tick(suspect, delta)
		return

	if suspect:
		focus = suspect.global_position
		_unseen_time = 0.0
		suspicion += delta / _fill_time(suspect)
		if suspicion >= 1.0:
			suspicion = 1.0
			_enter(State.ALERT)
			_on_alerted(suspect)
			return
	else:
		_unseen_time += delta
		if _unseen_time > HOLD_TIME:
			suspicion = maxf(0.0, suspicion - DRAIN_RATE * delta)

	match state:
		State.PATROL:
			if suspect:
				_enter(State.LOOK)
			else:
				_patrol(delta)
		State.LOOK:
			_look(suspect, delta)
		State.INVESTIGATE:
			_investigate(suspect, delta)


## Overridden: back on their feet after being PRONE or DRUGGED.
func _on_got_up(_was: State) -> void:
	calm_down()


func _look(suspect: Player, delta: float) -> void:
	_face(focus - global_position, delta)
	# Remember it, because someone running past can be gone before the look ends.
	_explained = suspect == null and (_explained or _sees_harmless_cause())
	if suspect:
		if investigates and suspicion > INVESTIGATE_SUSPICION:
			_enter(State.INVESTIGATE)
	elif _state_time > LOOK_TIME and _unseen_time > HOLD_TIME:
		if _explained:
			calm_down()
		else:
			var worth_checking := _heard or suspicion > GLIMPSE_SUSPICION
			_enter(State.INVESTIGATE if investigates and worth_checking else State.PATROL)


func _investigate(suspect: Player, delta: float) -> void:
	if suspect == null and _sees_harmless_cause():
		_on_dismissed()
		calm_down()
	elif _state_time > INVESTIGATE_TIMEOUT:
		_enter(State.PATROL)
	elif _flat_distance(focus) > 1.2:
		_search_time = 0.0
		_move_to(focus, investigate_speed, delta)
	else:
		if _flat_distance(focus) > 0.3:
			_face(focus - global_position, delta)
		if suspect:
			return
		_search_time += delta
		if _search_time > SEARCH_TIME:
			_enter(State.PATROL)


## Overridden: an innocent player explained away what was being investigated.
func _on_dismissed() -> void:
	pass


## True when a player with nothing illegal is seen at the spot that drew attention.
func _sees_harmless_cause() -> bool:
	for player: Player in get_tree().get_nodes_in_group("player"):
		if not _is_suspect(player) \
				and _in_view(player, sight_range, maxf(sight_degrees, RECOGNISE_DEGREES)) \
				and player.global_position.distance_to(focus) < SEARCH_RADIUS:
			return true
	return false


## Seconds of staring needed to be sure. Distance and sneaking slow it, a fuller pack speeds it up.
func _fill_time(suspect: Player) -> float:
	var distance := _flat_distance(suspect.global_position)
	if distance < INSTANT_RANGE and not suspect.sneaking:
		return 0.001
	var time := lerpf(NEAR_FILL_TIME, FAR_FILL_TIME, minf(1.0, distance / sight_range))
	time /= 0.6 + suspect.contraband_load() / 10.0
	return time * (SNEAK_FILL_FACTOR if suspect.sneaking else 1.0)


## Overridden: guards also suspect players they are after.
func _is_suspect(player: Player) -> bool:
	return player.contraband_load() > 0


func _visible_suspect() -> Player:
	var best: Player = null
	for player: Player in get_tree().get_nodes_in_group("player"):
		if _is_suspect(player) and can_see(player):
			if best == null or _flat_distance(player.global_position) < _flat_distance(best.global_position):
				best = player
	return best


func can_see(player: Player) -> bool:
	if is_unaware():
		return false
	if state == State.ALERT:
		return _in_view(player, alert_sight_range, alert_sight_degrees)
	return _in_view(player, sight_range, sight_degrees)


## Ignores walls.
func _is_point_in_cone(point: Vector3) -> bool:
	if state == State.ALERT:
		return _is_in_arc(point, alert_sight_range, alert_sight_degrees)
	return _is_in_arc(point, sight_range, sight_degrees)


func _is_in_arc(point: Vector3, view_range: float, degrees: float) -> bool:
	var offset := point - global_position
	offset.y = 0.0
	if offset.length() > view_range:
		return false
	return offset.length() <= 0.5 or (-global_basis.z).angle_to(offset) <= deg_to_rad(degrees) / 2.0


func _in_view(player: Player, view_range: float, degrees: float) -> bool:
	if not _is_in_arc(player.global_position, view_range, degrees):
		return false
	var target := player.global_position + Vector3.UP * (0.6 if player.sneaking else 1.3)
	return _raycast(global_position + EYE, target).is_empty()


func _patrol(delta: float) -> void:
	if patrol.size() < 2:
		_stand_watch(delta)
	elif _pause > 0.0:
		_pause -= delta
	elif _flat_distance(patrol[_waypoint]) < 0.6:
		_waypoint = (_waypoint + 1) % patrol.size()
		_pause = pause_time
	else:
		_move_to(patrol[_waypoint], patrol_speed, delta)


func _stand_watch(delta: float) -> void:
	if _flat_distance(_home) > 0.5:
		_move_to(_home, patrol_speed, delta)
		return
	_turn_to(_home_yaw, 5.0, delta)


func _move_to(target: Vector3, speed: float, delta: float) -> void:
	_path_age += delta
	var moved := _agent.target_position.distance_to(target)
	if moved > REPATH_DISTANCE or (moved > 0.01 and _path_age > REPATH_TIME):
		_agent.target_position = target
		_path_age = 0.0
	var direction := _agent.get_next_path_position() - global_position
	direction.y = 0.0
	if direction.length() < 0.05:
		return
	direction = _steer(direction.normalized(), delta)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	_face(direction, delta)


## Overridden: adjust the walking direction, for example to avoid something.
func _steer(direction: Vector3, _delta: float) -> Vector3:
	return direction


func _face(direction: Vector3, delta: float) -> void:
	_turn_to(atan2(-direction.x, -direction.z), 7.0, delta)


## Eases towards an angle, no faster than _max_turn_speed().
func _turn_to(yaw: float, ease_rate: float, delta: float) -> void:
	var limit := _max_turn_speed() * delta
	rotation.y += clampf(angle_difference(rotation.y, yaw) * minf(1.0, ease_rate * delta), -limit, limit)


## Overridden: in radians per second.
func _max_turn_speed() -> float:
	return INF


func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


## Tests world geometry only (collision layer 1).
func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(query)


## Overridden: text above the head while alert.
func alert_text() -> String:
	return "!"


func _update_visuals(speed: float) -> void:
	$Visual.rotation.x = lerpf($Visual.rotation.x, PI / 2.0 if is_down() else 0.0, 0.2)
	$Visual/Model.play("idle" if speed < 0.1 else "walk" if speed < 3.5 else "run")
	var color: Color = [Color(1.0, 0.95, 0.7), Color(1.0, 0.85, 0.2), Color(1.0, 0.5, 0.1), Color(1.0, 0.1, 0.1),
		Color.WHITE, Color.WHITE, Color.WHITE][state]
	color = color.lerp(Color(1.0, 0.1, 0.1), suspicion)
	color.a = 0.3
	_cone_material.albedo_color = color

	_cone_ticks -= 1
	if _cone_ticks <= 0 or _cone_state != state:
		_cone_ticks = CONE_TICKS
		_cone_state = state
		_draw_cone()


func _draw_cone() -> void:
	var camera := get_viewport().get_camera_3d()
	_cone.visible = camera != null and not is_unaware() and camera.global_position.distance_to(global_position) < CONE_DRAW_DISTANCE
	if not _cone.visible:
		return
	var view_range := alert_sight_range if state == State.ALERT else sight_range
	var half_angle := deg_to_rad(alert_sight_degrees if state == State.ALERT else sight_degrees) / 2.0
	_cone_mesh.clear_surfaces()
	_cone_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _cone_material)
	var previous := Vector3.ZERO
	for i in CONE_SEGMENTS + 1:
		var angle := lerpf(-half_angle, half_angle, float(i) / CONE_SEGMENTS)
		var local := Vector3(-sin(angle), 0.0, -cos(angle)) * view_range
		var from := global_position + EYE
		var hit := _raycast(from, from + global_basis * local)
		if hit:
			local = local.normalized() * from.distance_to(hit.position)
		if i > 0:
			_cone_mesh.surface_add_vertex(Vector3.ZERO)
			_cone_mesh.surface_add_vertex(previous)
			_cone_mesh.surface_add_vertex(local)
		previous = local
	_cone_mesh.surface_end()


func _mcp_state() -> Dictionary:
	return {"state": State.keys()[state], "suspicion": suspicion, "focus": focus}
