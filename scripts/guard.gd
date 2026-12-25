class_name Guard
extends Watcher
## Confronts smugglers: chases on alert and arrests on contact, whatever the player carries.
## An innocent player seen at a searched spot sends the guard back to their post.
##
## A guard remembers the outfit of everyone they chased (`known`) and treats it as suspect from
## then on. After losing someone they walk to the barracks to hang a wanted poster.
## A drugged guard forgets everything.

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
const DRUG_DISTANCE := 1.5
## A player counts as behind the guard within this angle.
const BEHIND_DEGREES := 120.0
const DRUG_TIME := 1.0
## Metal balls must be in view this long before the guard steps around them.
const REACTION_TIME := 0.7
const BALL_NOTICE_DISTANCE := 10.0
## Room a guard leaves around metal balls.
const BALL_CLEARANCE := 1.4
const FALL_NOISE_RADIUS := 6.0

## Guards on entrance duty never take a break together.
@export var watches_entrance := false

# Synced from the server.
## True while investigating a rat's report, so the minimap can show the area.
var reported := false
## Outfit keys, see Player.wanted_key(). Replace the array instead of editing it.
var known: Array = []
var talking := false
var has_poster := false

var _lost_time := 0.0
## The player being chased.
var _target: Player
var _errand := Errand.NONE
var _errand_time := 0.0
var _break_spot := Vector3.ZERO
var _poster_key := ""
## The player drugging this guard, and the pack slot of the rag.
var _attacker: Player
var _attacker_slot := 0
var _drug_time := 0.0
## Seconds each patch of metal balls has been in view.
var _ball_views := {}
var _blocked_time := 0.0


func _process(_delta: float) -> void:
	var player := Net.local_player()
	$Ring.visible = player != null and not player.jailed and player.wanted_key() in known
	$Bubble.text = "Zz" if state == State.DRUGGED else "Ow!" if state == State.PRONE \
		else "WANTED\nposter" if has_poster and state == State.PATROL else ". . ." if talking else ""


func reset() -> void:
	known = []
	_attacker = null
	_ball_views.clear()
	_end_errand()
	super()


## Townsfolk call this when they report a smuggler.
func receive_report(point: Vector3) -> void:
	if state == State.ALERT or is_down():
		return
	focus = point
	suspicion = maxf(suspicion, INVESTIGATE_SUSPICION)
	_enter(State.INVESTIGATE)
	reported = true


## A guard who lost sight of a smuggler chases by ear.
func hear(point: Vector3, radius: float) -> void:
	super(point, radius)
	if state == State.ALERT and _lost_time > 0.0 and _can_hear(point, radius):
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
	return player.wanted_key() in known or super(player)


func _fill_time(suspect: Player) -> float:
	return super(suspect) * (KNOWN_FILL_FACTOR if suspect.wanted_key() in known else 1.0)


# --- Chase ---

func _think(delta: float) -> void:
	if _attacker:
		_be_drugged(delta)
		return
	if not is_down():
		_watch_for_balls(delta)
	super(delta)


func _enter(new_state: State) -> void:
	super(new_state)
	reported = false
	if new_state == State.PATROL:
		_target = null


func _on_dismissed() -> void:
	if reported:
		Game.tell_all("The guard found nobody suspicious and moved on.")


func _on_alerted(suspect: Player) -> void:
	_lost_time = 0.0
	_target = suspect
	if _errand == Errand.BREAK:
		_end_errand()
	Game.tell(suspect, "A guard saw your contraband. Run!" if learn(suspect.wanted_key())
		else "A guard recognised you. Run!")
	Watcher.make_noise(get_tree(), global_position, SHOUT_RADIUS)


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
			Game.tell(_target, "You got away, but the guard will hang a wanted poster in the barracks.")
	_enter(State.INVESTIGATE)


# --- Errands. They run in place of the patrol, so guards still notice everything. ---

func is_visiting() -> bool:
	return _errand == Errand.BREAK


func can_take_break() -> bool:
	return state == State.PATROL and suspicion <= 0.0 and _errand == Errand.NONE and _attacker == null


func take_break(spot: Vector3) -> void:
	_errand = Errand.BREAK
	_errand_time = 0.0
	_break_spot = spot


func _end_errand() -> void:
	_errand = Errand.NONE
	_errand_time = 0.0
	_poster_key = ""
	has_poster = false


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


# --- Drugged rag ---

func is_behind(point: Vector3) -> bool:
	var offset := point - global_position
	offset.y = 0.0
	return global_basis.z.angle_to(offset) < deg_to_rad(BEHIND_DEGREES) / 2.0


## `extra` widens the reach to absorb network delay.
func can_be_drugged_by(player: Player, extra := 0.0) -> bool:
	return not is_down() and _attacker == null and not player.jailed \
		and _flat_distance(player.global_position) < DRUG_DISTANCE + extra \
		and is_behind(player.global_position)


## Holds the guard still. The rag is only used up if the player sees it through.
func start_drugging(player: Player, slot: int) -> void:
	_attacker = player
	_attacker_slot = slot
	_drug_time = 0.0


func _be_drugged(delta: float) -> void:
	if not is_instance_valid(_attacker) or _attacker.jailed \
			or _flat_distance(_attacker.global_position) > DRUG_DISTANCE * 2.0:
		_attacker = null
		return
	_drug_time += delta
	if _drug_time < DRUG_TIME:
		return
	var rag := _attacker.take_gear(_attacker_slot, "drugged_rag")
	if not rag.is_empty():
		Game.tell(_attacker, "The guard passes out and will remember nobody.")
		known = []
		suspicion = 0.0
		_end_errand()
		_fall(State.DRUGGED, Game.item_level(rag))
	_attacker = null


func _fall(new_state: State, seconds: float) -> void:
	_enter(new_state)
	_down_time = seconds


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
