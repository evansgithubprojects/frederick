class_name Cauldron
extends Station
## Time three stirs. Good stirs raise quality; bad ones clang and draw guards.

const STIRS := 3
## Target width and marker speed by recipe difficulty.
const ZONE_WIDTHS := [0.22, 0.18, 0.14]
const SPEED_FACTORS := [1.0, 1.15, 1.35]
## One zone centre per stir, used in random order so no two stirs share a spot.
const ZONE_CENTERS := [0.34, 0.6, 0.86]
const ZONE_JITTER := 0.03
## Reaches the yard even through the shop walls, which muffle it.
const CLANG_RADIUS := 22.0

var stir := 0
var hits := 0
## Marker and zone centre positions on the bar, from 0 to 1.
var marker := 0.0
var zone := 0.5

var _time := 0.0
var _zones: Array = []


func work_text() -> String:
	return "%s\nStir %d / %d\n%s\n[E] Stir when the marker is in the green" % [
		recipe.name, stir + 1, STIRS, Game.quality_progress(hits)]


func draw_bar(bar: Control) -> void:
	var width: float = ZONE_WIDTHS[_difficulty()] * bar.size.x
	bar.draw_rect(Rect2(zone * bar.size.x - width / 2.0, 0.0, width, bar.size.y), Color(0.3, 0.75, 0.35))
	bar.draw_rect(Rect2(marker * bar.size.x - 3.0, -5.0, 6.0, bar.size.y + 10.0), Color.WHITE)


func _process(delta: float) -> void:
	if state == State.WORKING:
		_time += delta * (0.55 + 0.2 * stir) * SPEED_FACTORS[_difficulty()]
		marker = pingpong(_time, 1.0)


func _difficulty() -> int:
	return recipe.get("difficulty", 0)


func _start_work() -> void:
	stir = 0
	hits = 0
	_zones = ZONE_CENTERS.duplicate()
	_zones.shuffle()
	_next_stir()


func _work_input(event: InputEvent) -> bool:
	if not event.is_action_pressed("interact"):
		return false
	if absf(marker - zone) <= ZONE_WIDTHS[_difficulty()] / 2.0:
		hits += 1
	else:
		Net.local_player().noise = 1.0
		_report_clang.rpc_id(1)
	stir += 1
	if stir < STIRS:
		_next_stir()
	else:
		_finish_work(hits)
	return true


func _next_stir() -> void:
	_time = 0.0
	marker = 0.0
	zone = _zones[stir] + randf_range(-ZONE_JITTER, ZONE_JITTER)


@rpc("any_peer", "call_local", "reliable")
func _report_clang() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and _sessions.has(peer_id):
		Watcher.make_noise(get_tree(), global_position, CLANG_RADIUS, Net.get_player(peer_id))
