class_name BuildingRoof
extends CSGBox3D
## Fades while the local player is under it, or hidden behind it. It has no collision, so it
## blocks neither guards' sight nor their paths. Put one on any building players can enter.

const FADED := 1.0
const FADE_SPEED := 4.0
## The high camera cannot see this far behind the building, on its north side.
const HIDDEN_BEHIND := 2.5

var _amount := 0.0
var _meshes: Array[Node] = []


func _ready() -> void:
	_meshes = find_children("*", "GeometryInstance3D", true, false)
	_meshes.append(self)


func _process(delta: float) -> void:
	# The loading screen fades everything itself.
	if Net.loading:
		return
	var player := Net.local_player()
	var target := FADED if player and _covers(player.global_position) else 0.0
	if _amount == target:
		return
	_amount = move_toward(_amount, target, FADE_SPEED * delta)
	for mesh: GeometryInstance3D in _meshes:
		mesh.transparency = _amount


func _covers(point: Vector3) -> bool:
	var local := to_local(point)
	return absf(local.x) < size.x / 2.0 and local.z < size.z / 2.0 and local.z > -size.z / 2.0 - HIDDEN_BEHIND
