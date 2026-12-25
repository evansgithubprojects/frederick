extends Control
## Shows the progress of the station in use, and passes clicks on to it.

var station: Station


func _process(_delta: float) -> void:
	if station:
		custom_minimum_size.y = station.bar_height()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if station and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		station.click_bar(event.position, size)
		accept_event()


func _draw() -> void:
	if station == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.1, 0.14))
	station.draw_bar(self)
