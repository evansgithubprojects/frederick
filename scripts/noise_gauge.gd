extends Control
## Shows how much noise the local player is making, as a wave in a circle.

const POINTS := 48
const WAVES := 3.0

var _phase := 0.0


func _process(delta: float) -> void:
	_phase += delta * 9.0
	queue_redraw()


func _draw() -> void:
	var player := Net.local_player()
	if player == null:
		return
	var center := size / 2.0
	var radius := minf(size.x, size.y) / 2.0 - 2.0
	draw_circle(center, radius, Color(0.05, 0.07, 0.12, 0.75))
	var line := PackedVector2Array()
	for i in POINTS + 1:
		var x := lerpf(-1.0, 1.0, float(i) / POINTS)
		# Flat at the rim, tallest in the middle.
		var height := (1.0 - x * x) * player.noise * radius * 0.8
		line.append(center + Vector2(x * radius * 0.92, sin(x * PI * WAVES + _phase) * height))
	draw_polyline(line, Color(0.75, 0.6, 1.0).lerp(Color(1.0, 0.45, 0.3), player.noise), 2.5, true)
	draw_arc(center, radius, 0.0, TAU, 40, Color(0.55, 0.6, 0.7), 2.0, true)
