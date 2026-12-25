@tool
class_name ModelSlot
extends Node3D
## Shows a model from res://models.tres in place of placeholder shapes.
## The model is scaled to `size`, centred, and set on the ground.

const LIBRARY: ModelLibrary = preload("res://models.tres")

## Property name in ModelLibrary.
@export var key := "":
	set(value):
		key = value
		_refresh()
## Target size in metres. Only the height is used unless `stretch` is on.
@export var size := Vector3.ONE:
	set(value):
		size = value
		_refresh()
## Fill the whole size, ignoring the model's proportions.
@export var stretch := false:
	set(value):
		stretch = value
		_refresh()
## Turns the model. Characters use 180 because imported models usually face +Z.
@export var yaw_degrees := 0.0:
	set(value):
		yaw_degrees = value
		_refresh()
@export var placeholders: Array[Node3D] = []

var _model: Node3D
var _animation_player: AnimationPlayer


func _ready() -> void:
	LIBRARY.changed.connect(_refresh)
	_refresh()


## Plays the first animation whose name contains `text`, if the model has one.
func play(text: String) -> void:
	if _animation_player == null:
		return
	for animation in _animation_player.get_animation_list():
		if text in animation.to_lower():
			if _animation_player.current_animation != animation:
				_animation_player.get_animation(animation).loop_mode = Animation.LOOP_LINEAR
				_animation_player.play(animation, 0.2)
			return


func _refresh() -> void:
	if not is_node_ready():
		return
	if _model:
		_model.free()
		_model = null
		_animation_player = null
	var scene: PackedScene = LIBRARY.get(key) if key != "" else null
	if scene:
		_model = scene.instantiate() as Node3D
	for placeholder in placeholders:
		if placeholder is CSGShape3D:
			# Hiding a CSG shape would also hide this slot, so clear its render layers.
			placeholder.layers = 0 if _model else 1
		elif placeholder:
			placeholder.visible = _model == null
	if _model == null:
		return
	add_child(_model)
	_fit()
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_animation_player = players[0]
		play("idle")


func _fit() -> void:
	_model.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_degrees)), Vector3.ZERO) * _model.transform
	var bounds := AABB()
	var first := true
	var meshes := _model.find_children("*", "GeometryInstance3D", true, false)
	if _model is GeometryInstance3D:
		meshes.append(_model)
	for mesh: GeometryInstance3D in meshes:
		var box := global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	if first or bounds.size.y < 0.0001:
		return
	var factor := Vector3.ONE * (size.y / bounds.size.y)
	if stretch:
		factor = size / bounds.size.max(Vector3.ONE * 0.0001)
	var origin := bounds.get_center()
	origin.y = bounds.position.y
	_model.transform = Transform3D(Basis.from_scale(factor), -origin * factor) * _model.transform
