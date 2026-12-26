class_name BuildingRoof
extends CSGBox3D
## Fades while the local player is near or inside, so the entrance and the room can be seen. It
## has no collision, so it blocks neither guards' sight nor their paths. Put one on any building
## players can enter.

const FADED := 1.0
const FADE_SPEED := 4.0

## How close the player must be to the edge of the roof, in metres.
@export var fade_distance := 8.0

var _amount := 0.0
var _meshes: Array[Node] = []


func _ready() -> void:
	add_to_group("building_roofs")
	_meshes = find_children("*", "GeometryInstance3D", true, false)
	_meshes.append(self)


func _process(delta: float) -> void:
	# The loading screen fades everything itself.
	if Net.loading:
		return
	var player := Net.local_player()
	var target := FADED if player and _is_near(player.global_position) else 0.0
	if _amount == target:
		return
	_amount = move_toward(_amount, target, FADE_SPEED * delta)
	for mesh: GeometryInstance3D in _meshes:
		mesh.transparency = _amount


func _is_near(point: Vector3) -> bool:
	return distance_to(point) < fade_distance


## How far a point is from the building, seen from above. 0 means inside.
func distance_to(point: Vector3) -> float:
	var local := to_local(point)
	var outside := Vector2(absf(local.x) - size.x / 2.0, absf(local.z) - size.z / 2.0)
	return outside.max(Vector2.ZERO).length()
