class_name Placeable
extends StaticBody3D
## Something players craft, place freely and can pick up again.
##
## To add one: make a scene in scenes/placeables whose root uses this script (or a subclass)
## and has a "Visual" child, set `size`, then add a recipe with "use": "Place" and "scene".
## Collision, the placement preview, network spawning and guard pathfinding come for free.

## Width, height and depth in metres. The origin is on the ground at the centre.
@export var size := Vector3.ONE

## Id of the recipe that makes this object.
var item_id := ""
## How well it was made, from 0 to 3. Kept when it is picked up again.
var quality := 0


func _ready() -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = size.y / 2.0
	add_child(collision)
	add_to_group("placeables")
	add_to_group("interactable")


## Overridden: some objects must be emptied first.
func can_pick_up() -> bool:
	return true


func prompt(_player: Player) -> String:
	return "[X] Pick up" if can_pick_up() else ""


## Overridden: what [E] does. Runs on the server.
func interact(_player: Player) -> void:
	pass


## Overridden: items that spill out when a guard smashes this.
func contents() -> Array:
	return []


## True if a point on the ground is on this object, or this close to it.
func is_near(point: Vector3, margin: float) -> bool:
	var local := to_local(point)
	return absf(local.x) < size.x / 2.0 + margin and absf(local.z) < size.z / 2.0 + margin


## Ground corners in world space.
func footprint() -> PackedVector3Array:
	return corners(size, global_transform)


static func corners(box: Vector3, at: Transform3D) -> PackedVector3Array:
	var x := box.x / 2.0
	var z := box.z / 2.0
	return PackedVector3Array([at * Vector3(-x, 0, -z), at * Vector3(x, 0, -z),
		at * Vector3(x, 0, z), at * Vector3(-x, 0, z)])
