class_name Guard
extends Watcher
## Confronts smugglers: chases on alert and arrests on contact, whatever the player carries.
## An innocent player seen at a searched spot sends the guard back to their post.
##
## A guard remembers the outfit of everyone they chased (`known`) and treats it as suspect from
## then on. After losing someone they walk to the barracks to hang a wanted poster.
## A drugged guard forgets everything.
##
## Some things are crimes even for players who carry nothing: being in the barracks, and
## drugging someone or taking a horse while a guard watches. Guards chase and arrest for them.
##
## On the way to somewhere that matters, guards fetch a horse if that is quicker, and smash
## placed objects if there is no way around them.
##
## Players who look innocent can keep a guard busy with small talk, see conversation.gd.

enum Errand { NONE, BREAK, POSTER }

const CHASE_SPEED := 5.5
const ERRAND_SPEED := 2.6
const CATCH_DISTANCE := 1.2
const LOSE_TIME := 3.0
## Other guards this close come to look when one raises the alarm.
const SHOUT_RADIUS := 12.0
## Known outfits are recognised this much faster than contraband.
const KNOWN_FILL_FACTOR := 0.5
const BREAK_TIME := 10.0
## Longest wait for a second guard to arrive.
const MAX_BREAK_TIME := 35.0
const HANG_TIME := 1.5
## Metal balls must be in view this long before the guard steps around them.
const REACTION_TIME := 0.7
const BALL_NOTICE_DISTANCE := 10.0
## Room a guard leaves around metal balls.
const BALL_CLEARANCE := 1.4
const FALL_NOISE_RADIUS := 6.0
const CRIME_TEXTS := {
	Crime.DRUGGING: "A guard saw you use a drugged rag.",
	Crime.HORSE_THEFT: "A guard saw you take a horse.",
}
const RIDE_SPEED := 8.0
const MOUNT_DISTANCE := 1.5
const MOUNT_TIME := 0.6
## A horse must save at least this many seconds.
const HORSE_GAIN := 2.0
const DISMOUNT_DISTANCE := 2.5
## After getting off, guards walk for a while.
const REMOUNT_PAUSE := 5.0
## A guard this far from their post or route is on the way back, not on patrol.
const OFF_ROUTE_DISTANCE := 6.0
## Seconds between looking for horses and for objects in the way.
const ROUTE_INTERVAL := 0.5
const SMASH_TIME := 1.5
const SMASH_REACH := 1.1
const SMASH_NOISE_RADIUS := 14.0
## A conversation ends when the player gets this far away.
const CHAT_DISTANCE := 5.0
## After a conversation the guard wants no other for this long.
const BORED_TIME := 20.0

## Guards on entrance duty never take a break together.
@export var watches_entrance := false
## How fast the guard turns with nothing urgent to do, in degrees per second.
@export var patrol_turn_degrees := 90.0

# Synced from the server.
## True while investigating a rat's report, so the minimap can show the area.
var reported := false
## Outfit keys, see Player.wanted_key(). Replace the array instead of editing it.
var known: Array = []
var talking := false
var has_poster := false
## True for a while after a conversation.
var bored := false

var _lost_time := 0.0
## The player being chased.
var _target: Player
## Set while raising the alarm about a crime this guard saw.
var _seen_crime := -1
var _errand := Errand.NONE
var _errand_time := 0.0
var _break_spot := Vector3.ZERO
var _poster_key := ""
## Seconds each patch of metal balls has been in view.
var _ball_views := {}
var _blocked_time := 0.0
## The player this guard is talking to.
var _talker: Player
var _bored_time := 0.0
var _route_time := 0.0
## The horse this guard is walking to.
var _wanted_horse: Horse
var _walk_time := 0.0
var _returning := false
## The placed object in the way.
var _blocker: Placeable
var _smash_time := 0.0


func _process(_delta: float) -> void:
	var player := Net.local_player()
	$Visual.position.y = Horse.SADDLE_HEIGHT if is_riding() else 0.0
	$Ring.visible = player != null and not player.jailed and player.wanted_key() in known
	$Bubble.text = "Zz" if state == State.DRUGGED else "Ow!" if state == State.PRONE \
		else "Bla bla" if state == State.CHATTING \
		else "WANTED\nposter" if has_poster and state == State.PATROL else ". . ." if talking else ""


func reset() -> void:
	known = []
	_ball_views.clear()
	_end_errand()
	_get_off()
	_forget_route()
	super()
	_returning = false
	_walk_time = 0.0
	_bored_time = 0.0
	bored = false


## Townsfolk call this when they report a smuggler.
func receive_report(point: Vector3) -> void:
	if state == State.ALERT or is_unaware():
		return
	focus = point
	suspicion = maxf(suspicion, INVESTIGATE_SUSPICION)
	_enter(State.INVESTIGATE)
	reported = true


## A guard who lost sight of a smuggler chases by ear, but does not mistake the noise of
## another player for theirs.
func hear(point: Vector3, radius: float, maker: Player = null) -> void:
	super(point, radius, maker)
	if state == State.ALERT and _lost_time > 0.0 and (maker == null or maker == _target) \
			and _can_hear(point, radius):
		focus = point


# --- Outfits ---

## Returns true if the outfit was new to this guard.
func learn(key: String) -> bool:
	if key in known:
		return false
	known = known + [key]
	return true


func forget(key: String) -> void:
	known = known.filter(func(other): return other != key)
	if _poster_key == key:
		_end_errand()


func _is_suspect(player: Player) -> bool:
	return player.wanted_key() in known or _is_trespassing(player) or super(player)


func _is_trespassing(player: Player) -> bool:
	return Barracks.find(get_tree()).contains(player.global_position)


func _fill_time(suspect: Player) -> float:
	return super(suspect) * (KNOWN_FILL_FACTOR if suspect.wanted_key() in known else 1.0)


# --- Chase ---

func _think(delta: float) -> void:
	_bored_time = maxf(0.0, _bored_time - delta)
	bored = _bored_time > 0.0
	if $Drugging.is_held():
		return
	if state == State.CHATTING:
		_chat(delta)
		return
	if not is_down():
		_watch_for_balls(delta)
	super(delta)


func _enter(new_state: State) -> void:
	if state == State.CHATTING and new_state != State.CHATTING:
		_stop_talking()
	var was := state
	super(new_state)
	reported = false
	_forget_route()
	if new_state == State.PATROL:
		_target = null
		if was != State.PATROL:
			_returning = _is_off_route()


func _on_dismissed() -> void:
	if reported:
		Game.tell_all("The guard found nobody suspicious and moved on.")


func _on_alerted(suspect: Player) -> void:
	_lost_time = 0.0
	_target = suspect
	if _errand == Errand.BREAK:
		_end_errand()
	var reason := "A guard recognised you."
	if _seen_crime >= 0:
		reason = CRIME_TEXTS[_seen_crime]
	elif suspect.wanted_key() not in known:
		reason = "A guard saw your contraband." if suspect.contraband_load() > 0 \
			else "A guard caught you in the barracks."
	_seen_crime = -1
	learn(suspect.wanted_key())
	Game.tell(suspect, reason + " Run!")
	Watcher.make_noise(get_tree(), global_position, SHOUT_RADIUS)


func witness_crime(player: Player, crime: Crime) -> void:
	if $Drugging.is_held() or not can_see(player):
		return
	if state == State.ALERT:
		learn(player.wanted_key())
		return
	_seen_crime = crime
	_raise_alarm(player)


func _alert_tick(suspect: Player, delta: float) -> void:
	# Stay on the same player while they are in sight, even if they drop what they carried.
	if is_instance_valid(_target) and not _target.jailed and can_see(_target):
		suspect = _target
	if suspect:
		_target = suspect
		learn(suspect.wanted_key())
		focus = suspect.global_position
		_lost_time = 0.0
		if _flat_distance(focus) < CATCH_DISTANCE:
			if _poster_key == suspect.wanted_key():
				_end_errand()
			suspect.arrest()
			calm_down()
			return
	else:
		_lost_time += delta
		if _lost_time > LOSE_TIME:
			_lose_target()
			return
	if _flat_distance(focus) > 0.4:
		_move_to(focus, CHASE_SPEED, delta)


## Searches the last place, then heads for the barracks with a poster.
func _lose_target() -> void:
	suspicion = 0.5
	if is_instance_valid(_target) and not _target.jailed:
		var key := _target.wanted_key()
		if key in known and key not in Barracks.find(get_tree()).board.posters:
			_errand = Errand.POSTER
			_errand_time = 0.0
			_poster_key = key
			has_poster = true
	_enter(State.INVESTIGATE)


# --- Errands. They run in place of the patrol, so guards still notice everything. ---

func is_visiting() -> bool:
	return _errand == Errand.BREAK


func can_take_break() -> bool:
	return state == State.PATROL and suspicion <= 0.0 and _errand == Errand.NONE and not $Drugging.is_held()


func take_break(spot: Vector3) -> void:
	_errand = Errand.BREAK
	_errand_time = 0.0
	_break_spot = spot


func _end_errand() -> void:
	if _errand != Errand.NONE:
		_forget_route()
		_returning = _is_off_route()
	_errand = Errand.NONE
	_errand_time = 0.0
	_poster_key = ""
	has_poster = false


## True on patrol, on duty at a post and on a break. Hanging a poster is urgent.
func _is_at_ease() -> bool:
	return state == State.PATROL and _errand != Errand.POSTER and not is_riding()


func _max_turn_speed() -> float:
	return deg_to_rad(patrol_turn_degrees) if _is_at_ease() else super()


func _move_to(target: Vector3, speed: float, delta: float) -> void:
	_walk_time = maxf(0.0, _walk_time - delta)
	_route_time -= delta
	if state == State.PATROL and _errand == Errand.NONE and _flat_distance(target) < DISMOUNT_DISTANCE:
		_returning = false
	if _route_time <= 0.0:
		_route_time = ROUTE_INTERVAL
		_plan_route(target, speed)

	if is_instance_valid(_blocker) and not _blocker.is_queued_for_deletion():
		_get_off()
		_clear_the_way(speed, delta)
	elif is_riding():
		if _should_get_off(target):
			_get_off()
			_walk_time = REMOUNT_PAUSE
		_walk(target, RIDE_SPEED, delta)
	elif is_instance_valid(_wanted_horse):
		if _flat_distance(_wanted_horse.global_position) < MOUNT_DISTANCE:
			_wanted_horse.mount(self)
			_wanted_horse = null
		else:
			_walk(_wanted_horse.global_position, speed, delta)
	else:
		_walk(target, speed, delta)


## Guards at ease turn slowly, so they slow down for corners instead of walking sideways.
func _walk(target: Vector3, speed: float, delta: float) -> void:
	super._move_to(target, speed, delta)
	if _is_at_ease():
		var planar := Vector3(velocity.x, 0.0, velocity.z)
		var facing := maxf(0.0, planar.normalized().dot(-global_basis.z))
		velocity.x *= facing
		velocity.z *= facing


func _patrol(delta: float) -> void:
	var barracks := Barracks.find(get_tree())
	match _errand:
		Errand.NONE:
			super(delta)
		Errand.BREAK:
			if _flat_distance(_break_spot) > 0.7:
				_move_to(_break_spot, ERRAND_SPEED, delta)
				return
			_face(barracks.global_position - global_position, delta)
			_errand_time += delta
			if (_errand_time > BREAK_TIME and not barracks.is_expecting()) or _errand_time > MAX_BREAK_TIME:
				_end_errand()
		Errand.POSTER:
			if _flat_distance(barracks.board.stand_point()) > 0.7:
				_move_to(barracks.board.stand_point(), ERRAND_SPEED, delta)
				return
			_face(barracks.board.global_position - global_position, delta)
			_errand_time += delta
			if _errand_time > HANG_TIME:
				barracks.board.hang(_poster_key)
				_end_errand()


func has_clear_view(point: Vector3) -> bool:
	return _raycast(global_position + EYE, point).is_empty()


# --- Horses ---

func is_riding() -> bool:
	return Horse.ridden_by(self) != null


func _get_off() -> void:
	var horse := Horse.ridden_by(self)
	if horse:
		horse.dismount()


## Ordinary patrols are done on foot.
func _is_on_business() -> bool:
	return state != State.PATROL or _errand != Errand.NONE or _returning


func _is_off_route() -> bool:
	if patrol.size() < 2:
		return _flat_distance(_home) > OFF_ROUTE_DISTANCE
	for i in patrol.size():
		var closest := Geometry3D.get_closest_point_to_segment(
			global_position, patrol[i], patrol[(i + 1) % patrol.size()])
		if _flat_distance(closest) < OFF_ROUTE_DISTANCE:
			return false
	return true


func _forget_route() -> void:
	_route_time = 0.0
	_blocker = null
	_smash_time = 0.0
	_want_horse(null)


func _want_horse(horse: Horse) -> void:
	if is_instance_valid(_wanted_horse) and _wanted_horse != horse and _wanted_horse.reserved_by == self:
		_wanted_horse.reserved_by = null
	_wanted_horse = horse
	if horse:
		horse.reserved_by = self


## Looks for something to smash or a horse to ride on the way to a target.
func _plan_route(target: Vector3, speed: float) -> void:
	if not _is_on_business():
		_forget_route()
		_route_time = ROUTE_INTERVAL
		return
	var path := _path_between(global_position, target)
	var blocker := _find_blocker(path, target) if state != State.PATROL else null
	if blocker != _blocker:
		_blocker = blocker
		_smash_time = 0.0
	if _blocker or is_riding() or _walk_time > 0.0:
		_want_horse(null)
		return
	var on_foot := _length(path) / speed
	# Do not change your mind on the way to a horse for a small difference.
	var best_time := on_foot - (0.0 if is_instance_valid(_wanted_horse) else HORSE_GAIN)
	var best: Horse = null
	if best_time > MOUNT_TIME:
		for horse: Horse in get_tree().get_nodes_in_group("horses"):
			if not horse.is_free_for(self) or _flat_distance(horse.global_position) / speed > best_time:
				continue
			var time := _length(_path_between(global_position, horse.global_position)) / speed + MOUNT_TIME \
				+ _length(_path_between(horse.global_position, target)) / RIDE_SPEED
			if time < best_time:
				best = horse
				best_time = time
	_want_horse(best)


## On arrival, before going into a building, or when there is nothing urgent left to do.
func _should_get_off(target: Vector3) -> bool:
	if not _is_on_business() or (state != State.ALERT and _flat_distance(target) < DISMOUNT_DISTANCE):
		return true
	return get_tree().get_nodes_in_group("building_roofs").any(func(roof: BuildingRoof):
		return roof.distance_to(target) <= 0.0 and roof.distance_to(global_position) < 1.0)


func _path_between(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)


func _length(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


# --- Placed objects in the way ---

## The first placed object on the way, but only if there is no way around it.
func _find_blocker(path: PackedVector3Array, target: Vector3) -> Placeable:
	var placeables := get_tree().get_nodes_in_group("placeables")
	if placeables.is_empty() or path.is_empty():
		return null
	var level: Node = get_tree().get_first_node_in_group("level_navigation")
	var open: PackedVector3Array = level.open_path(global_position, target)
	if open.is_empty() or _gap(path, target) < _gap(open, target) + 1.0:
		return null
	# What stands on the way comes first, then what narrows it too much to squeeze past.
	for margin: float in [0.5, 1.0]:
		for i in range(1, open.size()):
			var steps := ceili(open[i - 1].distance_to(open[i]) / 0.2)
			for step in steps + 1:
				var point := open[i - 1].lerp(open[i], float(step) / maxi(1, steps))
				for placeable: Placeable in placeables:
					if not placeable.is_queued_for_deletion() and placeable.is_near(point, margin):
						return placeable
	return null


## How far from the target a path ends, seen from above.
func _gap(path: PackedVector3Array, target: Vector3) -> float:
	var end := path[-1]
	return Vector2(end.x - target.x, end.z - target.z).length()


func _clear_the_way(speed: float, delta: float) -> void:
	if not _blocker.is_near(global_position, SMASH_REACH):
		_walk(_blocker.global_position, speed, delta)
		return
	_face(_blocker.global_position - global_position, delta)
	_smash_time += delta
	if _smash_time >= SMASH_TIME:
		Watcher.make_noise(get_tree(), _blocker.global_position, SMASH_NOISE_RADIUS)
		PlacementSystem.find(get_tree()).smash(_blocker)
		_forget_route()


# --- Conversation ---

func prompt(player: Player) -> String:
	return "[E] Make conversation" if can_chat_with(player) else ""


## Guards only talk to players they have no reason to arrest.
func can_chat_with(player: Player) -> bool:
	return state != State.ALERT and not is_unaware() and not $Drugging.is_held() and not bored \
		and not is_riding() \
		and not player.jailed and not _is_suspect(player)


## Runs on the server.
func interact(player: Player) -> void:
	if not can_chat_with(player):
		return
	_enter(State.CHATTING)
	_talker = player
	_open_conversation.rpc_id(player.get_multiplayer_authority())


func _chat(delta: float) -> void:
	if not is_instance_valid(_talker) or _talker.jailed \
			or _flat_distance(_talker.global_position) > CHAT_DISTANCE:
		_enter(State.PATROL)
		return
	suspicion = maxf(0.0, suspicion - DRAIN_RATE * delta)
	_face(_talker.global_position - global_position, delta)


## Runs whenever the guard stops chatting, for any reason.
func _stop_talking() -> void:
	_bored_time = BORED_TIME
	bored = true
	if is_instance_valid(_talker) and not _talker.is_queued_for_deletion():
		_close_conversation.rpc_id(_talker.get_multiplayer_authority())
	_talker = null


## The talking player calls this on the server when the conversation is over.
@rpc("any_peer", "call_local", "reliable")
func leave_conversation() -> void:
	if multiplayer.is_server() and state == State.CHATTING and is_instance_valid(_talker) \
			and multiplayer.get_remote_sender_id() == _talker.get_multiplayer_authority():
		_enter(State.PATROL)


@rpc("authority", "call_local", "reliable")
func _open_conversation() -> void:
	var player := Net.local_player()
	if player == null or player.busy:
		leave_conversation.rpc_id(1)
		return
	Conversation.find(get_tree()).open(player, self)


@rpc("authority", "call_local", "reliable")
func _close_conversation() -> void:
	var conversation := Conversation.find(get_tree())
	if conversation.guard == self:
		conversation.close()


# --- On the ground ---

func can_be_drugged() -> bool:
	return super() and not is_riding()


## Whoever sleeps this off forgets every outfit.
func fall_asleep(seconds: float) -> void:
	known = []
	_end_errand()
	super(seconds)


func _fall(new_state: State, seconds: float) -> void:
	_get_off()
	super(new_state, seconds)


func _on_got_up(was: State) -> void:
	if was == State.PRONE and _target:
		_lose_target()
	else:
		calm_down()


# --- Metal balls ---

func _watch_for_balls(delta: float) -> void:
	for balls: MetalBalls in get_tree().get_nodes_in_group("metal_balls"):
		if balls.is_queued_for_deletion():
			continue
		var distance := _flat_distance(balls.global_position)
		if distance < BALL_NOTICE_DISTANCE and _is_point_in_cone(balls.global_position) \
				and has_clear_view(balls.global_position + Vector3.UP * 0.2):
			_ball_views[balls] = _ball_views.get(balls, 0.0) + delta
		if distance < MetalBalls.RADIUS + 0.3 and not _has_noticed(balls):
			balls.queue_free()
			_ball_views.erase(balls)
			_fall(State.PRONE, balls.down_time)
			Watcher.make_noise(get_tree(), global_position, FALL_NOISE_RADIUS)
			return
	for balls in _ball_views.keys():
		if not is_instance_valid(balls):
			_ball_views.erase(balls)


func _has_noticed(balls: MetalBalls) -> bool:
	return _ball_views.get(balls, 0.0) >= REACTION_TIME


## Curves around metal balls the guard has noticed. In a gap too narrow to go around, the guard
## gives up after a moment and steps over them carefully.
func _steer(direction: Vector3, delta: float) -> Vector3:
	for balls in _ball_views:
		if not is_instance_valid(balls) or not _has_noticed(balls):
			continue
		var offset: Vector3 = balls.global_position - global_position
		offset.y = 0.0
		var ahead := offset.dot(direction)
		var side := direction.cross(Vector3.UP)
		var sideways := offset.dot(side)
		if ahead < 0.0 or ahead > BALL_CLEARANCE * 2.0 or absf(sideways) > BALL_CLEARANCE:
			continue
		_blocked_time = _blocked_time + delta if get_real_velocity().length() < 0.5 else 0.0
		if _blocked_time > 0.5:
			if _blocked_time > 2.0:
				_blocked_time = 0.0
			return direction
		var push := (BALL_CLEARANCE - absf(sideways)) / maxf(0.4, ahead)
		return (direction - side * (1.0 if sideways >= 0.0 else -1.0) * push).normalized()
	return direction


func _mcp_state() -> Dictionary:
	var result := super()
	result.merge({"known": known, "errand": Errand.keys()[_errand], "talking": talking})
	return result
