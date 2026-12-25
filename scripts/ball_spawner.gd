class_name BallSpawner
extends Node3D
## Spawns patches of metal balls on every peer. Call it on the server only.

const METAL_BALLS := preload("res://scenes/metal_balls.tscn")

var _next_name := 0

@onready var _spawner: MultiplayerSpawner = $Spawner


func _ready() -> void:
	add_to_group("ball_spawner")
	_spawner.spawn_function = _create


static func find(tree: SceneTree) -> BallSpawner:
	return tree.get_first_node_in_group("ball_spawner")


func scatter(point: Vector3, down_time: float) -> void:
	_next_name += 1
	_spawner.spawn({"point": point, "down_time": down_time, "name": "Balls_%d" % _next_name})


func clear() -> void:
	for child in get_children():
		if child is MetalBalls:
			child.queue_free()


## Runs on every peer for each patch.
func _create(data: Dictionary) -> Node:
	var balls: MetalBalls = METAL_BALLS.instantiate()
	balls.name = data.name
	balls.down_time = data.down_time
	balls.position = data.point
	return balls
