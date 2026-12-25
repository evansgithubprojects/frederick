class_name Guard
extends Watcher
## Confronts smugglers: chases on alert and arrests on contact.
## An innocent player seen at a searched spot sends the guard back to their post.

const CHASE_SPEED := 5.5
const CATCH_DISTANCE := 1.2
const LOSE_TIME := 3.0
## Other guards this close come to look when one raises the alarm.
const SHOUT_RADIUS := 12.0

## True while investigating a rat's report. Synced, so the minimap can show the area.
var reported := false

var _lost_time := 0.0


## Townsfolk call this when they report a smuggler.
func receive_report(point: Vector3) -> void:
	if state == State.ALERT:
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


func _enter(new_state: State) -> void:
	super(new_state)
	reported = false


func _on_dismissed() -> void:
	if reported:
		Game.tell_all("The guard found nobody suspicious and moved on.")


func _on_alerted(suspect: Player) -> void:
	_lost_time = 0.0
	Game.tell(suspect, "A guard saw your contraband. Run!")
	Watcher.make_noise(get_tree(), global_position, SHOUT_RADIUS)


func _alert_tick(suspect: Player, delta: float) -> void:
	if suspect:
		focus = suspect.global_position
		_lost_time = 0.0
		if _flat_distance(focus) < CATCH_DISTANCE:
			suspect.arrest()
			calm_down()
			return
	else:
		_lost_time += delta
		if _lost_time > LOSE_TIME:
			suspicion = 0.5
			_enter(State.INVESTIGATE)
			return
	if _flat_distance(focus) > 0.4:
		_move_to(focus, CHASE_SPEED, delta)
