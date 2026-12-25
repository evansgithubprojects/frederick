extends ItemSlots
## Contents of the crate the local player has open.


func _items() -> Array:
	var player := Net.local_player()
	return player.storage.items if player and is_instance_valid(player.storage) else []
