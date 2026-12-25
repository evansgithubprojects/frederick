class_name PosterBoard
extends Node3D
## Holds wanted posters, one per outfit. Guards who see a poster know that outfit from then on.
## Taking a poster down stops others from learning it, but nobody forgets.

const COLUMNS := 4
const SPACING := Vector2(0.62, 0.7)

## Synced. Outfit keys, see Player.wanted_key(). Replace the array instead of editing it.
var posters: Array = []

var _shown: Array = []


## Where someone stands to use the board.
func stand_point() -> Vector3:
	var point := global_position + global_basis.z * 1.1
	return Vector3(point.x, 0.0, point.z)


## Where to look to see the posters.
func face_point() -> Vector3:
	return global_position + global_basis.z * 0.3 + Vector3.UP * 1.4


func hang(key: String) -> void:
	if key not in posters:
		posters = posters + [key]


func remove(key: String) -> void:
	posters = posters.filter(func(other): return other != key)


func prompt(player: Player) -> String:
	if posters.is_empty():
		return ""
	return "[E] Take down poster (P%d)" % _slot_number(_choose(player))


## Runs on the server.
func interact(player: Player) -> void:
	if posters.is_empty():
		return
	var key := _choose(player)
	remove(key)
	Game.tell(player, "You took down the poster of P%d." % _slot_number(key))


## The player's current outfit first, then their other one, then anyone's.
func _choose(player: Player) -> String:
	for key in [player.wanted_key(), player.wanted_key(1 - player.outfit)]:
		if key in posters:
			return key
	return posters[0]


func _slot_number(key: String) -> int:
	var player := Net.get_player(key.get_slice(":", 0).to_int())
	return player.slot + 1 if player else 0


func _process(_delta: float) -> void:
	if posters != _shown:
		_shown = posters.duplicate()
		_rebuild()


func _rebuild() -> void:
	for child in $Posters.get_children():
		child.queue_free()
	for i in posters.size():
		var poster: Node3D = $Template.duplicate()
		poster.visible = true
		poster.position = Vector3((i % COLUMNS - (COLUMNS - 1) / 2.0) * SPACING.x,
			1.75 - i / COLUMNS * SPACING.y, 0.09)
		var key: String = posters[i]
		var player := Net.get_player(key.get_slice(":", 0).to_int())
		poster.get_node("Text").text = "WANTED\nP%d" % _slot_number(key)
		if player:
			var material := StandardMaterial3D.new()
			material.albedo_color = player.outfit_color(key.get_slice(":", 1).to_int())
			poster.get_node("Portrait").material_override = material
		$Posters.add_child(poster)
