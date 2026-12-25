extends PanelContainer
## Moves items between the local player's pack and an open storage crate.

@export var hotbar: ItemSlots

@onready var _slots: ItemSlots = $Box/Slots


func _ready() -> void:
	_slots.slot_clicked.connect(_take)
	hotbar.slot_clicked.connect(_store)


func _process(_delta: float) -> void:
	var player := Net.local_player()
	# The crate can disappear while open, for example when the host restarts.
	if player and player.storage_open and not is_instance_valid(player.storage):
		player.close_storage()
	visible = player != null and player.storage_open
	if visible:
		_slots.slot_count = player.storage.capacity()
	# The hotbar only catches clicks while a crate is open. Otherwise clicks use the item.
	hotbar.mouse_filter = Control.MOUSE_FILTER_STOP if visible else Control.MOUSE_FILTER_IGNORE


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("interact"):
		Net.local_player().close_storage()
		get_viewport().set_input_as_handled()
		return
	for i in Player.PACK_SLOTS:
		if event.is_action_pressed("slot_%d" % (i + 1)):
			_store(i)
			get_viewport().set_input_as_handled()


func _store(index: int) -> void:
	var player := Net.local_player()
	if not visible or index >= player.pack.size():
		return
	if player.storage.items.size() >= player.storage.capacity():
		Game.say("The crate is full.")
		return
	player.storage.request_store.rpc_id(1, index, player.pack[index].id)


func _take(index: int) -> void:
	var player := Net.local_player()
	if not visible or index >= player.storage.items.size():
		return
	if player.pack.size() >= Player.PACK_SLOTS:
		Game.say("Pack is full.")
		return
	player.storage.request_take.rpc_id(1, index, player.storage.items[index].id)
