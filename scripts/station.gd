class_name Station
extends Node3D
## A place where players turn ingredients into items. Lists every recipe in Game.RECIPES
## whose "station" matches station_id. Subclasses define the work itself.
##
## Every player has their own session, so several can work at once. The work runs on the
## player's machine to stay free of lag. The server handles ingredients and finished items.

enum State { IDLE, MENU, WORKING }

@export var station_id := "cauldron"
@export var verb := "Brew"

# Local session.
var state := State.IDLE
var recipe: Dictionary

var _user: Player
## Server only: peer id to the id of the recipe in progress.
var _sessions := {}


func recipes() -> Array[Dictionary]:
	return Game.RECIPES.filter(func(r): return r.station == station_id)


func prompt(_player: Player) -> String:
	return "[E] " + verb


func open(player: Player) -> void:
	_user = player
	player.busy = true
	state = State.MENU


func close() -> void:
	if state == State.IDLE:
		return
	state = State.IDLE
	if is_instance_valid(_user):
		_user.busy = false
	_user = null


func can_make(r: Dictionary) -> bool:
	return _user.has_ingredients(r.needs)


## Overridden: set up the work for `recipe`.
func _start_work() -> void:
	pass


## Overridden: handle input while working. Returns true if the event was used.
func _work_input(_event: InputEvent) -> bool:
	return false


## Overridden: text shown while working.
func work_text() -> String:
	return recipe.name


## Overridden: draw progress on the HUD bar.
func draw_bar(_bar: Control) -> void:
	pass


## Overridden: height of the area draw_bar uses.
func bar_height() -> float:
	return 36.0


## Overridden: the player clicked on the bar.
func click_bar(_point: Vector2, _size: Vector2) -> void:
	pass


## Subclasses call this when the work is done. Quality goes from 0 to 3.
func _finish_work(quality: int) -> void:
	_complete.rpc_id(1, quality)
	if recipes().any(can_make):
		state = State.MENU
	else:
		close()


func _unhandled_input(event: InputEvent) -> void:
	if state == State.IDLE:
		return
	var used := false
	if state == State.WORKING:
		used = _work_input(event)
	elif event.is_action_pressed("cancel"):
		close()
		used = true
	else:
		used = _choose_recipe(event)
	if used:
		get_viewport().set_input_as_handled()


func _choose_recipe(event: InputEvent) -> bool:
	var available := recipes()
	for i in available.size():
		if not event.is_action_pressed("slot_%d" % (i + 1)):
			continue
		if can_make(available[i]):
			_request_start.rpc_id(1, available[i].id)
		else:
			Game.say("Missing ingredients.")
		return true
	return false


# --- Server ---

func drop_session(peer_id: int) -> void:
	_sessions.erase(peer_id)


@rpc("any_peer", "call_local", "reliable")
func _request_start(recipe_id: String) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	var player := Net.get_player(peer_id)
	var chosen := Game.get_recipe(recipe_id)
	if not multiplayer.is_server() or player == null or chosen not in recipes() \
			or _sessions.has(peer_id) or not player.can_reach(self) or not player.has_ingredients(chosen.needs):
		return
	player.remove_ingredients(chosen.needs)
	_sessions[peer_id] = recipe_id
	_begin.rpc_id(peer_id, recipe_id)


@rpc("any_peer", "call_local", "reliable")
func _complete(quality: int) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	var player := Net.get_player(peer_id)
	if not multiplayer.is_server() or player == null or not _sessions.has(peer_id):
		return
	var item := Game.make_item(Game.get_recipe(_sessions[peer_id]), clampi(quality, 0, 3))
	_sessions.erase(peer_id)
	player.add_item(item)
	Game.tell(player, "Made %s." % Game.item_title(item))


# --- User ---

@rpc("authority", "call_local", "reliable")
func _begin(recipe_id: String) -> void:
	if state != State.MENU:
		return
	recipe = Game.get_recipe(recipe_id)
	state = State.WORKING
	_start_work()


func _mcp_state() -> Dictionary:
	return {"state": State.keys()[state], "recipes": recipes().map(func(r): return r.id)}
