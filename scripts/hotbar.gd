extends ItemSlots
## The local player's pack.


func _items() -> Array:
	var player := Net.local_player()
	return player.pack if player else []


func _selected() -> int:
	var player := Net.local_player()
	return player.equipped if player else -1
