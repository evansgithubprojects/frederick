extends CanvasLayer

var _message_time := 0.0

@onready var _status: Label = $Status
@onready var _hint: Label = $Hint
@onready var _prompt: Label = $Prompt
@onready var _message: Label = $Message
@onready var _station_panel: PanelContainer = $Station
@onready var _station_text: Label = $Station/Box/Text
@onready var _work_bar: Control = $Station/Box/WorkBar
@onready var _end: ColorRect = $End


func _ready() -> void:
	Game.message.connect(_on_message)


func _process(delta: float) -> void:
	_message_time -= delta
	_message.visible = _message_time > 0.0
	_end.visible = Game.over
	$End/Text.text = "The operation is funded. You win!\n\n%s" % (
		"[R] Play again" if multiplayer.is_server() else "Waiting for the host to restart")

	var player := Net.local_player()
	_station_panel.visible = false
	if player == null:
		_status.text = "Connecting to %s..." % Net.address
		_hint.text = ""
		_prompt.text = ""
		return

	_status.text = "Gold  %d / %d" % [Game.gold, Game.GOLD_GOAL]
	if player.jailed:
		_status.text += "\nKing's quota  %d / %d perfect salves" % [player.delivered, player.quota]
	if player.swift:
		_status.text += "\nSwiftfoot  %.1f s" % player.swift_time
	if player.outfit != 0:
		_status.text += "\nWearing your " + Player.OUTFIT_NAMES[player.outfit]
	var aware := get_tree().get_nodes_in_group("guards").filter(func(guard): return player.wanted_key() in guard.known)
	if not aware.is_empty():
		_status.text += "\nWanted: %d guard%s this outfit" % [aware.size(), " knows" if aware.size() == 1 else "s know"]
	if Barracks.find(get_tree()).contains(player.global_position):
		_status.text += "\nOff limits! Guards arrest anyone they see in the barracks"
	if player.is_asleep():
		_status.text += "\nAsleep..."
	if player.takedown_time > 0.0:
		_status.text += "\nHolding the rag..."
	if Net.mode == Net.Mode.HOST:
		_status.text += "\nHosting: " + ", ".join(Net.lan_addresses())

	_hint.text = "" if player.busy or player.is_riding() else _equipped_hint(player)

	var target := player.nearest_interactable()
	_prompt.text = target.prompt(player) if target and not player.busy \
		else "[E] Get off" if player.is_riding() else ""

	for station: Station in get_tree().get_nodes_in_group("stations"):
		if station.state != Station.State.IDLE:
			_show_station(station)


## Names the equipped item and, if it can be used, shows its control.
func _equipped_hint(player: Player) -> String:
	var item := player.equipped_item()
	if item.is_empty():
		return ""
	var use := Game.use_name(item)
	var hint := Game.item_summary(item)
	if use != "":
		hint += "    [Q] " + use
	if Game.is_placeable(item):
		hint += "    Hold [R] Rotate"
	hint += "    [G] Drop"
	return hint


func _show_station(station: Station) -> void:
	_station_panel.visible = true
	_work_bar.station = station
	_work_bar.visible = station.state == Station.State.WORKING
	if station.state == Station.State.WORKING:
		_station_text.text = station.work_text()
		return
	var lines := ["Choose a recipe"]
	var recipes := station.recipes()
	for i in recipes.size():
		var recipe := recipes[i]
		var needs: Array = Game.needs_with_counts(recipe).map(func(need):
			return "%d %s" % [need[1], Game.material_info(need[0]).name])
		var result := Game.recipe_result(recipe)
		lines.append("[%d] %s: %s, %s%s" % [i + 1, recipe.name, " + ".join(needs), result,
			"" if station.can_make(recipe) else "  (missing)"])
	lines.append("[Esc] Leave")
	_station_text.text = "\n".join(lines)


func _on_message(text: String) -> void:
	_message.text = text
	_message_time = 4.0
