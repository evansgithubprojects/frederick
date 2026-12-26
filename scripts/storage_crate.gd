class_name StorageCrate
extends Placeable
## Holds items for the whole team. The server owns the contents.

## Synced. Replace the array instead of editing it, or changes do not sync.
var items: Array = []


## Depends on how well the crate was made.
func capacity() -> int:
	return Game.get_recipe(item_id).levels[quality]


func can_pick_up() -> bool:
	return items.is_empty()


func contents() -> Array:
	return items


func prompt(_player: Player) -> String:
	return "[E] Open crate" + ("    [X] Pick up" if can_pick_up() else "")


## Runs on the opening player's machine.
func open(player: Player) -> void:
	player.storage = self
	player.storage_open = true
	player.busy = true


## Ids are sent with the index, so a slot that changed meanwhile is never moved by mistake.
@rpc("any_peer", "call_local", "reliable")
func request_store(index: int, id: String) -> void:
	var player := _sender()
	if player == null or items.size() >= capacity() or not _matches(player.pack, index, id):
		return
	var pack := player.pack.duplicate()
	items = items + [pack.pop_at(index)]
	player.pack = pack


@rpc("any_peer", "call_local", "reliable")
func request_take(index: int, id: String) -> void:
	var player := _sender()
	if player == null or not _matches(items, index, id) or not player.add_item(items[index]):
		return
	var remaining := items.duplicate()
	remaining.remove_at(index)
	items = remaining


func _sender() -> Player:
	if not multiplayer.is_server():
		return null
	var player := Net.get_player(multiplayer.get_remote_sender_id())
	return player if player and player.can_reach(self) else null


func _matches(list: Array, index: int, id: String) -> bool:
	return index >= 0 and index < list.size() and list[index].id == id
