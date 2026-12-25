class_name ItemDrops
extends Node3D
## Spawns dropped items on every peer. Call it on the server only.

const DROPPED_ITEM := preload("res://scenes/dropped_item.tscn")

var _next_name := 0

@onready var _spawner: MultiplayerSpawner = $Spawner


func _ready() -> void:
	add_to_group("item_drops")
	_spawner.spawn_function = _create


static func find(tree: SceneTree) -> ItemDrops:
	return tree.get_first_node_in_group("item_drops")


func drop(item: Dictionary, point: Vector3) -> void:
	_next_name += 1
	_spawner.spawn({"item": item, "point": point, "name": "Drop_%d" % _next_name})


func clear() -> void:
	for child in get_children():
		if child is DroppedItem:
			child.queue_free()


## Runs on every peer for each dropped item.
func _create(data: Dictionary) -> Node:
	var dropped: DroppedItem = DROPPED_ITEM.instantiate()
	dropped.name = data.name
	dropped.item = data.item
	dropped.position = data.point
	return dropped
