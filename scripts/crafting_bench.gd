class_name CraftingBench
extends Station
## Builds gear by hammering in three nails: click each one before its ring closes. Every nail
## is smaller and quicker than the last. Clicking beside a nail only costs time. Quiet, unlike
## the cauldron: a nail that is not hit in time only costs quality.
## To add gear, add a recipe with "station": "bench" to Game.RECIPES. Its "levels" say what
## good hits improve.

## Click radius in pixels and seconds to react, for each nail.
const NAIL_RADII := [26.0, 22.0, 18.0]
const NAIL_TIMES := [1.6, 1.3, 1.05]
const BOARD_HEIGHT := 180.0
## Pause before each nail, so the result of the last one can be seen.
const GAP_TIME := 0.35
## The ring starts at this many times the nail's radius.
const RING_SCALE := 2.6
const EDGE_MARGIN := 50.0
## One place across the board per nail, used in random order so nails never overlap.
const COLUMNS := [0.12, 0.5, 0.88]
const COLUMN_JITTER := 0.1

var hit := 0
var good_hits := 0
## Position on the board, from 0 to 1 on both axes.
var nail := Vector2(0.5, 0.5)

## Negative during the pause before a nail appears.
var _time := 0.0
var _results: Array = []
## Where the player clicked beside the current nail, in pixels.
var _misses: Array[Vector2] = []
var _columns: Array = []


func work_text() -> String:
	return "%s\nNail %d / %d\n%s\nClick each nail before its ring closes" % [
		recipe.name, hit + 1, NAIL_RADII.size(), Game.quality_progress(good_hits)]


func bar_height() -> float:
	return BOARD_HEIGHT


func draw_bar(bar: Control) -> void:
	bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0.34, 0.23, 0.14))
	for i in range(1, 4):
		var y := bar.size.y * i / 4.0
		bar.draw_line(Vector2(0.0, y), Vector2(bar.size.x, y), Color(0.25, 0.16, 0.1), 2.0)
	for result in _results:
		var color := Color(0.4, 1.0, 0.5) if result.good else Color(1.0, 0.3, 0.2)
		var at := _on_board(result.at, bar.size)
		bar.draw_circle(at, 9.0, color)
		if not result.good:
			bar.draw_line(at - Vector2(12, 12), at + Vector2(12, 12), color, 4.0)
			bar.draw_line(at + Vector2(12, -12), at + Vector2(-12, 12), color, 4.0)
	if _time < 0.0:
		return
	for miss in _misses:
		bar.draw_circle(miss, 5.0, Color(0.16, 0.1, 0.06))
	var center := _on_board(nail, bar.size)
	var radius: float = NAIL_RADII[hit]
	var left: float = 1.0 - _time / NAIL_TIMES[hit]
	bar.draw_circle(center, radius, Color(0.75, 0.78, 0.85))
	bar.draw_circle(center, radius * 0.45, Color(0.45, 0.48, 0.55))
	bar.draw_arc(center, radius * lerpf(1.0, RING_SCALE, left), 0.0, TAU, 40,
		Color(1.0, 0.3, 0.2).lerp(Color(1.0, 0.95, 0.6), left), 3.0, true)


## A click on the board. After clicking beside the nail, the player can try again until the
## ring closes.
func click_bar(point: Vector2, board: Vector2) -> void:
	if state != State.WORKING or _time < 0.0:
		return
	if point.distance_to(_on_board(nail, board)) <= NAIL_RADII[hit]:
		_strike(true)
	else:
		_misses.append(point)


func _start_work() -> void:
	hit = 0
	good_hits = 0
	_results = []
	_columns = COLUMNS.duplicate()
	_columns.shuffle()
	_place_nail()


func _process(delta: float) -> void:
	if state != State.WORKING:
		return
	_time += delta
	if _time >= NAIL_TIMES[hit]:
		_strike(false)


func _strike(good: bool) -> void:
	if good:
		good_hits += 1
	_results.append({"at": nail, "good": good})
	if hit + 1 < NAIL_RADII.size():
		hit += 1
		_place_nail()
	else:
		_finish_work(good_hits)


func _place_nail() -> void:
	_time = -GAP_TIME
	_misses.clear()
	nail = Vector2(_columns[hit] + randf_range(-COLUMN_JITTER, COLUMN_JITTER), randf())


func _on_board(at: Vector2, board: Vector2) -> Vector2:
	return Vector2.ONE * EDGE_MARGIN + at * (board - Vector2.ONE * EDGE_MARGIN * 2.0)
