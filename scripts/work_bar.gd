extends Control
## Shows the progress of the station in use.

var station: Station


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if station == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.1, 0.14))
	station.draw_bar(self)
