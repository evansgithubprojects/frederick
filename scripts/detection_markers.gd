extends Control
## Draws a "?" over every watcher that is curious. It fills from the bottom as they make out
## contraband, and becomes a "!" once they are sure. Watchers who are off screen but close
## enough to matter are shown at the screen edge.

const HEAD := Vector3(0.0, 2.6, 0.0)
const EDGE_MARGIN := 48.0
const OFFSCREEN_DISTANCE := 40.0
const POP_TIME := 0.35
const ICON_SCALE := 1.5
const STROKE := 6.0
const OUTLINE := 11.0
## Top and bottom of the drawn question mark.
const TOP := -22.0
const BOTTOM := 16.0

var _question := PackedVector2Array()
## Seconds since each watcher became alert, for the pop animation.
var _alert_time := {}


func _ready() -> void:
	for i in 21:
		_question.append(Vector2(0.0, -10.0) + Vector2.from_angle(lerpf(PI, TAU + PI / 3.0, i / 20.0)) * 9.0)
	for i in range(1, 9):
		_question.append(_question[20].lerp(Vector2(0.0, 5.0), i / 8.0))


func _process(delta: float) -> void:
	for watcher: Watcher in get_tree().get_nodes_in_group("watchers"):
		if watcher.state == Watcher.State.ALERT:
			_alert_time[watcher] = _alert_time.get(watcher, 0.0) + delta
		else:
			_alert_time.erase(watcher)
	queue_redraw()


func _draw() -> void:
	var player := Net.local_player()
	var camera := get_viewport().get_camera_3d()
	if player == null or camera == null or player.jailed:
		return
	for watcher: Watcher in get_tree().get_nodes_in_group("watchers"):
		if watcher.is_unaware() or (watcher.state == Watcher.State.PATROL and watcher.suspicion < 0.02):
			continue
		var point := _screen_point(camera, watcher.global_position + HEAD)
		var shown := Rect2(Vector2.ZERO, size).grow(-EDGE_MARGIN)
		if not shown.has_point(point):
			if watcher.suspicion <= 0.0 \
					or watcher.global_position.distance_to(player.global_position) > OFFSCREEN_DISTANCE:
				continue
			point = point.clamp(shown.position, shown.end)
		if watcher.state == Watcher.State.ALERT:
			var pop := maxf(0.0, 1.0 - _alert_time.get(watcher, 0.0) / POP_TIME)
			draw_set_transform(point, 0.0, Vector2.ONE * ICON_SCALE * (1.0 + pop))
			_draw_alert(watcher.alert_text())
		else:
			draw_set_transform(point, 0.0, Vector2.ONE * ICON_SCALE)
			_draw_question(watcher.suspicion)
	draw_set_transform(Vector2.ZERO)


func _screen_point(camera: Camera3D, point: Vector3) -> Vector2:
	var screen := camera.unproject_position(point)
	if camera.is_position_behind(point):
		# Behind the camera the projection is mirrored. Push it out past the edge.
		var away := (size / 2.0 - screen).normalized()
		return size / 2.0 + away * size.length()
	return screen


func _draw_question(fill: float) -> void:
	var dot := Vector2(0.0, 13.0)
	draw_polyline(_question, Color(0.05, 0.05, 0.08, 0.9), OUTLINE)
	draw_circle(dot, OUTLINE / 2.0 + 0.5, Color(0.05, 0.05, 0.08, 0.9))
	draw_polyline(_question, Color(0.9, 0.9, 0.95), STROKE)
	draw_circle(dot, STROKE / 2.0 + 0.5, Color(0.9, 0.9, 0.95))
	if fill <= 0.0:
		return
	var color := Color(1.0, 0.8, 0.1).lerp(Color(1.0, 0.15, 0.05), fill)
	var level := lerpf(BOTTOM, TOP, fill)
	draw_circle(dot, STROKE / 2.0 + 0.5, color)
	for i in _question.size() - 1:
		if (_question[i].y + _question[i + 1].y) / 2.0 >= level:
			draw_line(_question[i], _question[i + 1], color, STROKE)


func _draw_alert(text: String) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40 if text == "!" else 22).x
	var font_size := 40 if text == "!" else 22
	var origin := Vector2(-width / 2.0, 12.0)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, Color(0.05, 0.05, 0.08))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 0.15, 0.1))
