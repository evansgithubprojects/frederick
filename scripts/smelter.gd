class_name Smelter
extends Station
## Melts ore into metal bars. Takes a while but needs no skill and makes no noise.

const SMELT_TIME := 4.0

var _time := 0.0


func work_text() -> String:
	return "%s\nSmelting..." % recipe.name


func draw_bar(bar: Control) -> void:
	bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * minf(1.0, _time / SMELT_TIME), bar.size.y)),
		Color(1.0, 0.5, 0.15))


func _start_work() -> void:
	_time = 0.0


func _process(delta: float) -> void:
	if state != State.WORKING:
		return
	_time += delta
	if _time >= SMELT_TIME:
		_finish_work(0)
