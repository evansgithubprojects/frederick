class_name MetalBalls
extends Node3D
## A patch of metal balls on the ground. A guard who runs onto it without noticing it first
## falls over, which uses it up. Guards decide that themselves, see guard.gd.

const LIFETIME := 60.0
const RADIUS := 0.75

## Seconds a guard stays down. Only needed on the server.
var down_time := 2.0

## Clock time, because summed frame times fall behind on a slow host.
var _placed_at := Time.get_ticks_msec()


func _ready() -> void:
	add_to_group("metal_balls")


func _process(_delta: float) -> void:
	if multiplayer.is_server() and Time.get_ticks_msec() - _placed_at > LIFETIME * 1000.0:
		queue_free()
