extends Camera3D
## Follows the local player from a fixed angle and fades walls that block the view.

@export var offset := Vector3(0.0, 15.0, 10.0)

var _target: Player
var _faded: Array[GeometryInstance3D] = []


func _physics_process(delta: float) -> void:
	if _target == null:
		_target = Net.local_player()
		if _target == null:
			return
		look_at_from_position(offset, Vector3.UP)
	var goal := _target.global_position + offset
	if global_position.distance_to(goal) > 15.0:
		global_position = goal
	global_position = global_position.lerp(goal, minf(1.0, 8.0 * delta))

	var blocking := _find_blocking()
	for wall in _faded:
		if is_instance_valid(wall) and wall not in blocking:
			wall.transparency = 0.0
	for wall in blocking:
		wall.transparency = 0.7
	_faded = blocking


func _find_blocking() -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	var to := _target.global_position + Vector3.UP * 0.8
	var query := PhysicsRayQueryParameters3D.create(global_position, to, 1)
	var exclude: Array[RID] = []
	for i in 4:
		query.exclude = exclude
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break
		exclude.append(hit.rid)
		if hit.collider is GeometryInstance3D:
			found.append(hit.collider)
		found.append_array(hit.collider.find_children("*", "GeometryInstance3D", true, false))
	return found
