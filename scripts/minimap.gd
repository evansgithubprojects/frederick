extends Control
## Shows the castle walls, every player, and the area guards search after a rat's report.
## Walls are read from the level, so the map follows level edits.

## Level area shown, in metres (x and z).
@export var world_rect := Rect2(-24.0, -34.0, 48.0, 100.0)
## Only boxes at least this tall are drawn, which leaves out crates.
@export var min_wall_height := 2.0

var _walls: Array[Rect2] = []


func _ready() -> void:
	for box: CSGBox3D in get_tree().get_nodes_in_group("map_walls"):
		if box.size.y < min_wall_height:
			continue
		var center := Vector2(box.global_position.x, box.global_position.z)
		var footprint := Vector2(box.size.x, box.size.z)
		_walls.append(Rect2(center - footprint / 2.0, footprint))


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.12, 0.8))
	for ice: IceArea in get_tree().get_nodes_in_group("ice"):
		var shore := PackedVector2Array()
		for point in ice.outline:
			var world := ice.to_global(Vector3(point.x, 0.0, point.y))
			shore.append(_to_map(Vector2(world.x, world.z)))
		draw_colored_polygon(shore, Color(0.35, 0.55, 0.75))
	for wall in _walls:
		draw_rect(Rect2(_to_map(wall.position), wall.size * _map_scale()), Color(0.55, 0.6, 0.7))

	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 150.0)
	for guard: Guard in get_tree().get_nodes_in_group("guards"):
		if guard.reported:
			var center := _to_map(Vector2(guard.focus.x, guard.focus.z))
			var radius := Watcher.SEARCH_RADIUS * _map_scale().x
			draw_circle(center, radius, Color(1.0, 0.2, 0.1, 0.25 + 0.25 * pulse))
			draw_arc(center, radius, 0.0, TAU, 32, Color(1.0, 0.3, 0.2), 2.0)

	var jailed := PackedStringArray()
	for player: Player in get_tree().get_nodes_in_group("player"):
		if player.jailed:
			jailed.append("P%d" % (player.slot + 1))
			continue
		var point := _to_map(Vector2(player.global_position.x, player.global_position.z))
		if player.is_multiplayer_authority():
			draw_circle(point, 6.5, Color.WHITE)
		draw_circle(point, 4.5, player.color().lightened(0.35))
	if not jailed.is_empty():
		draw_string(get_theme_default_font(), Vector2(6.0, size.y - 6.0),
			"Dungeon: " + ", ".join(jailed), HORIZONTAL_ALIGNMENT_LEFT, size.x - 12.0, 12)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.6, 0.7), false, 2.0)


func _map_scale() -> Vector2:
	return size / world_rect.size


func _to_map(point: Vector2) -> Vector2:
	return (point - world_rect.position) * _map_scale()
