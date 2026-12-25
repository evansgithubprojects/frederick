class_name CraftingBench
extends Station
## Builds gear. Quiet and needs no timing, only a few seconds.
## To add gear, add a recipe with "station": "bench" to Game.RECIPES.

const CRAFT_TIME := 2.0

var _time := 0.0


func work_text() -> String:
	return "Making %s..." % recipe.name


func draw_bar(bar: Control) -> void:
	bar.draw_rect(Rect2(0.0, 0.0, bar.size.x * _time / CRAFT_TIME, bar.size.y), Color(0.85, 0.6, 0.25))


func _start_work() -> void:
	_time = 0.0


func _process(delta: float) -> void:
	if state != State.WORKING:
		return
	_time = minf(CRAFT_TIME, _time + delta)
	if _time >= CRAFT_TIME:
		_finish_work(0)
