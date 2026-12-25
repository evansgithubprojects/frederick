class_name BuildArea
extends Node3D
## A rectangle where players may place objects. Add more of these to open up new places.

## Width and depth in metres.
@export var size := Vector2(4.0, 4.0)


func _ready() -> void:
	add_to_group("build_areas")


func contains(points: PackedVector3Array) -> bool:
	for point in points:
		var local := to_local(point)
		if absf(local.x) > size.x / 2.0 or absf(local.z) > size.y / 2.0 or absf(local.y) > 0.2:
			return false
	return true
