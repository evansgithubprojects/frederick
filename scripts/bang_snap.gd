class_name BangSnap
extends Node3D
## A thrown noisemaker. Every peer shows the throw; only the server's copy makes noise.

const FLIGHT_TIME := 0.5
const ARC_HEIGHT := 2.0
const FLASH_TIME := 0.35
## The burst is drawn at normal size for this radius.
const NORMAL_RADIUS := 16.0

var from := Vector3.ZERO
var to := Vector3.ZERO
var noise_radius := NORMAL_RADIUS

var _time := 0.0
var _landed := false

@onready var _flash: OmniLight3D = $Flash
@onready var _burst: MeshInstance3D = $Burst


func _ready() -> void:
	global_position = from


func _physics_process(delta: float) -> void:
	_time += delta
	if not _landed:
		var progress := minf(1.0, _time / FLIGHT_TIME)
		global_position = from.lerp(to, progress) + Vector3.UP * ARC_HEIGHT * sin(PI * progress)
		if progress >= 1.0:
			_land()
		return
	var fade := 1.0 - _time / FLASH_TIME
	if fade <= 0.0:
		queue_free()
		return
	_flash.light_energy = 12.0 * fade
	_burst.scale = Vector3.ONE * (2.5 - 2.0 * fade) * noise_radius / NORMAL_RADIUS
	_burst.transparency = 1.0 - fade


func _land() -> void:
	_landed = true
	_time = 0.0
	$Visual.visible = false
	_flash.visible = true
	_burst.visible = true
	if multiplayer.is_server():
		# Use the nearest walkable point, so guards can always reach the noise.
		var map := get_world_3d().navigation_map
		Watcher.make_noise(get_tree(), NavigationServer3D.map_get_closest_point(map, to), noise_radius)
