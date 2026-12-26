class_name Civilian
extends Watcher
## A "rat". Never confronts anyone: runs to the nearest guard to report what it saw.
## Reaching it first with a bribe keeps it quiet.
## A rat who saw someone drug a guard also describes their outfit, so that guard will know it.

const RUN_SPEED := 4.0
const REPORT_DISTANCE := 2.0
const BRIBE := 10
const BRIBE_TIME := 30.0

var _paid_time := 0.0
## Who this rat saw drugging a guard, and the outfit they wore. See Player.wanted_key().
var _criminal: Player
var _criminal_key := ""


func reset() -> void:
	_paid_time = 0.0
	super()


func calm_down() -> void:
	_criminal = null
	_criminal_key = ""
	super()


func prompt(_player: Player) -> String:
	return "[E] Bribe (%d gold)" % BRIBE if state == State.ALERT else ""


func interact(player: Player) -> void:
	if state != State.ALERT:
		return
	if not Game.spend_gold(BRIBE):
		Game.tell(player, "Not enough gold for a bribe.")
		return
	_paid_time = BRIBE_TIME
	calm_down()
	Game.tell(player, "\"I saw nothing.\"")


func _think(delta: float) -> void:
	_paid_time = maxf(0.0, _paid_time - delta)
	super(delta)


func _visible_suspect() -> Player:
	return null if _paid_time > 0.0 else super()


func witness_drugging(player: Player) -> void:
	if _criminal or _paid_time > 0.0 or not can_see(player):
		return
	_criminal = player
	_criminal_key = player.wanted_key()
	_raise_alarm(player)


func _on_alerted(suspect: Player) -> void:
	Game.tell(suspect, "A rat saw you drug a guard and is running to tell the others!" if _criminal
		else "A rat saw you and is running to the guards!")


func _alert_tick(_suspect: Player, delta: float) -> void:
	# The report describes where the smuggler was first seen, so focus stays fixed.
	var guard := _nearest_guard()
	if guard == null:
		calm_down()
	elif _flat_distance(guard.global_position) < REPORT_DISTANCE:
		# Someone who was arrested meanwhile has already paid for it.
		if is_instance_valid(_criminal) and not _criminal.jailed:
			guard.learn(_criminal_key)
			Game.tell(_criminal, "The rat described you to a guard, who now knows your outfit.")
		guard.receive_report(focus)
		Game.tell_all("A rat reported you. A guard will search the marked area.")
		calm_down()
	else:
		_move_to(guard.global_position, RUN_SPEED, delta)


func _nearest_guard() -> Guard:
	var best: Guard = null
	for guard: Guard in get_tree().get_nodes_in_group("guards"):
		if guard.is_unaware() or guard.is_being_drugged():
			continue
		if best == null or _flat_distance(guard.global_position) < _flat_distance(best.global_position):
			best = guard
	return best


func alert_text() -> String:
	return "Guards!"
