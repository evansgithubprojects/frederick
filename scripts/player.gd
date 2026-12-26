class_name Player
extends CharacterBody3D
## Movement belongs to the owning peer (OwnerSync).
## Pack and sentence belong to the server (ServerSync).

const WALK_SPEED := 5.0
const SNEAK_SPEED := 2.4
## Guards chase at 5.5.
const SWIFT_SPEED := 8.0
## On a horse. Guards on horses do 8.
const RIDE_SPEED := 9.0
## On ice, speed and direction change only this fast, in m/s per second.
const ICE_GRIP := 4.0
const THROW_DISTANCE := 9.0
const DROP_DISTANCE := 0.8
const BANG_SNAP := preload("res://scenes/bang_snap.tscn")
const PACK_SLOTS := 6
const INTERACT_RADIUS := 2.2
## Extra reach the server allows, to absorb network delay.
const REACH_TOLERANCE := 2.0
const TAKEDOWN_TOLERANCE := 0.7
## The facing holds still while the mouse is this close, to avoid spinning.
const AIM_DEADZONE := 0.5
const STEP_LENGTH := 1.8
const FOOTSTEP_RADIUS := 3.5
const HOOF_STEP_LENGTH := 3.0
const HOOFBEAT_RADIUS := 9.0
const BASE_QUOTA := 2
const MAX_QUOTA := 5
const DUNGEON_SPAWN := Vector3(0.0, 0.0, -70.0)
## How far in front metal balls land.
const SCATTER_DISTANCE := 1.2
const OUTFIT_NAMES := ["usual clothes", "disguise"]
const DISGUISE_COLORS := [Color(0.72, 0.66, 0.5), Color(0.55, 0.6, 0.66), Color(0.66, 0.5, 0.52), Color(0.5, 0.6, 0.48)]
const COLORS := [Color(0.3, 0.16, 0.36), Color(0.15, 0.4, 0.3), Color(0.6, 0.35, 0.1), Color(0.2, 0.35, 0.6)]

## Join order, used for colour and spawn position.
var slot := 0
var spawn_point := Vector3.ZERO

# Owner state.
var net_position := Vector3.ZERO
var net_yaw := 0.0
var sneaking := false
var swift := false
## True while the local player is held in place, by brewing or talking for example.
var busy := false
var swift_time := 0.0
## Index of the equipped hotbar slot.
var equipped := 0
## Seconds left of holding a guard still. The player cannot act meanwhile.
var takedown_time := 0.0
## The crate this player has open.
var storage: StorageCrate
var storage_open := false

# Server state. Replace the pack array instead of editing it, or changes do not sync.
## Items are {"kind": "ingredient", "id"} or {"kind": "potion", "id", "quality"}.
var pack: Array = []
var jailed := false
var quota := 0
var delivered := 0
var arrests := 0
## Index into OUTFIT_NAMES. Guards recognise outfits, see wanted_key().
var outfit := 0

## How loud the player is, from 0 to 1, for the noise gauge. Only kept by the owner.
var noise := 0.0

var _step_distance := 0.0
var _shown_outfit := -1
var _last_position := Vector3.ZERO

@onready var _visual: Node3D = $Visual


func _ready() -> void:
	global_position = spawn_point
	net_position = spawn_point
	_last_position = spawn_point
	$NameTag.text = "P%d" % (slot + 1)
	$NameTag.visible = not is_multiplayer_authority()
	$Facing.visible = is_multiplayer_authority()


## Identifies one outfit of one player, for guards and wanted posters.
func wanted_key(which := outfit) -> String:
	return "%d:%d" % [get_multiplayer_authority(), which]


func outfit_color(which: int) -> Color:
	return color() if which == 0 else DISGUISE_COLORS[slot % DISGUISE_COLORS.size()]


func _wear_outfit() -> void:
	_shown_outfit = outfit
	var cloak := StandardMaterial3D.new()
	cloak.albedo_color = outfit_color(outfit)
	$Visual/Placeholder/Body.material_override = cloak
	$Visual/Placeholder/Hat.material_override = cloak
	# The disguise model is optional.
	var disguised := outfit == 1 and ModelSlot.LIBRARY.player_disguise != null
	$Visual/Model.key = "player_disguise" if disguised else "player"


## The player's own colour, whatever they wear.
func color() -> Color:
	return COLORS[slot % COLORS.size()]


func _physics_process(delta: float) -> void:
	$SwiftGlow.visible = swift
	var riding := is_riding()
	_visual.position.y = Horse.SADDLE_HEIGHT if riding else 0.0
	if outfit != _shown_outfit:
		_wear_outfit()
	# Snaps to the true facing, which is the direction items are thrown.
	$Facing.rotation.y = net_yaw
	if is_multiplayer_authority():
		swift_time = maxf(0.0, swift_time - delta)
		takedown_time = maxf(0.0, takedown_time - delta)
		swift = swift_time > 0.0
		if is_asleep() and busy:
			_nod_off()
		_move_from_input(delta)
		_update_noise(delta)
		net_position = global_position
	elif global_position.distance_to(net_position) > 4.0:
		global_position = net_position
	else:
		global_position = global_position.lerp(net_position, minf(1.0, 15.0 * delta))

	var step := global_position.distance_to(_last_position)
	_last_position = global_position
	_visual.rotation.y = lerp_angle(_visual.rotation.y, net_yaw, minf(1.0, 12.0 * delta))
	_visual.scale.y = move_toward(_visual.scale.y, 0.65 if sneaking else 1.0, 3.0 * delta)
	_visual.rotation.x = lerpf(_visual.rotation.x, PI / 2.0 if is_asleep() else 0.0, 0.2)
	$Visual/Model.play("idle" if riding or step < 0.5 * delta else "walk" if sneaking else "run")
	if multiplayer.is_server():
		_make_footsteps(step, riding)


func is_riding() -> bool:
	return Horse.ridden_by(self) != null


func _move_from_input(delta: float) -> void:
	var direction := Vector3.ZERO
	if not busy and takedown_time <= 0.0 and not is_asleep() and not Game.over and not Net.loading:
		var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		_face_mouse()
		# Relative to the world, whichever way the player faces.
		direction = Vector3(input.x, 0.0, input.y)
	var riding := is_riding()
	sneaking = Input.is_action_pressed("sneak") and not busy and not riding
	var speed := RIDE_SPEED if riding else SNEAK_SPEED if sneaking else SWIFT_SPEED if swift else WALK_SPEED
	var planar := Vector2(direction.x, direction.z) * speed
	if IceArea.is_ice(get_tree(), global_position):
		planar = Vector2(velocity.x, velocity.z).move_toward(planar, ICE_GRIP * delta)
	velocity.x = planar.x
	velocity.z = planar.y
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	move_and_slide()


## Quick to rise, slower to settle, so a clang stays readable.
func _update_noise(delta: float) -> void:
	var moving := Vector2(velocity.x, velocity.z).length() > 0.5
	var target := 0.0 if not moving else 0.08 if sneaking else 0.9 if is_riding() else 0.5
	noise = move_toward(noise, target, delta * (6.0 if target > noise else 1.2))


func _face_mouse() -> void:
	var offset := ground_point(get_viewport().get_mouse_position()) - global_position
	offset.y = 0.0
	if offset.length() > AIM_DEADZONE:
		net_yaw = atan2(-offset.x, -offset.z)


## Where a screen position falls on the ground plane at the player's feet.
func ground_point(screen_point: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var ground := Plane(Vector3.UP, global_position.y)
	var hit: Variant = ground.intersects_ray(
		camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point))
	return hit if hit != null else global_position


func _make_footsteps(step: float, riding: bool) -> void:
	# A step over 1 m is a teleport.
	if sneaking or step > 1.0:
		return
	_step_distance += step
	if _step_distance >= (HOOF_STEP_LENGTH if riding else STEP_LENGTH):
		_step_distance = 0.0
		Watcher.make_noise(get_tree(), global_position, HOOFBEAT_RADIUS if riding else FOOTSTEP_RADIUS, self)


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or busy or takedown_time > 0.0 or is_asleep() \
			or Game.over or Net.loading:
		return
	var riding := is_riding()
	if event.is_action_pressed("interact"):
		if riding:
			_request_dismount.rpc_id(1)
		else:
			_interact_with_nearest()
	elif event.is_action_pressed("use_item"):
		if riding:
			Game.say("Get off the horse first.")
		else:
			_use_equipped()
	elif event.is_action_pressed("drop_item"):
		var item := equipped_item()
		if not item.is_empty():
			_request_drop.rpc_id(1, equipped, item.id, net_yaw)
	elif event.is_action_pressed("pick_up"):
		var target := nearest_interactable()
		if target is Placeable and target.can_pick_up():
			PlacementSystem.find(get_tree()).pick_up(target)
	elif event.is_action_pressed("slot_next"):
		equipped = (equipped + 1) % PACK_SLOTS
	elif event.is_action_pressed("slot_previous"):
		equipped = posmod(equipped - 1, PACK_SLOTS)
	else:
		for i in PACK_SLOTS:
			if event.is_action_pressed("slot_%d" % (i + 1)):
				equipped = i


## The item in the equipped slot, or an empty dictionary.
func equipped_item() -> Dictionary:
	return pack[equipped] if equipped < pack.size() else {}


func _use_equipped() -> void:
	var item := equipped_item()
	if item.is_empty() or Game.use_name(item) == "" or (item.id == "swift" and swift):
		return
	if Game.is_placeable(item):
		PlacementSystem.find(get_tree()).place_ghost()
	elif item.id == "drugged_rag":
		_try_takedown()
	else:
		_request_use.rpc_id(1, equipped, item.id, net_yaw)


func _try_takedown() -> void:
	var victim := Drugging.find_victim(self)
	if victim:
		_request_takedown.rpc_id(1, equipped, victim.get_path())
	else:
		Game.say("Get right next to someone to use the rag. Guards and rats only from behind.")


# --- Asleep. A teammate can do this to you. ---

func is_asleep() -> bool:
	return $Drugging.asleep


func can_be_drugged() -> bool:
	return not jailed and not is_riding()


## Runs on the server.
func fall_asleep(seconds: float) -> void:
	get_tree().call_group("stations", "drop_session", get_multiplayer_authority())
	$Drugging.sleep(seconds)
	Game.tell(self, "Someone drugged you...")


## Whatever the owner had open closes.
func _nod_off() -> void:
	get_tree().call_group("stations", "close")
	close_storage()
	var conversation := Conversation.find(get_tree())
	if conversation.is_open():
		conversation.leave("You fell asleep mid-sentence.")


func _interact_with_nearest() -> void:
	var target := nearest_interactable()
	if target == null:
		return
	get_viewport().set_input_as_handled()
	if target.has_method("open"):
		target.open(self)
	else:
		_request_interact.rpc_id(1, target.get_path())


## Riders have their hands full.
func nearest_interactable() -> Node3D:
	if is_riding():
		return null
	var best: Node3D = null
	var best_distance := INTERACT_RADIUS
	for node: Node3D in get_tree().get_nodes_in_group("interactable"):
		var distance := global_position.distance_to(node.global_position)
		if distance < best_distance and node.prompt(self) != "":
			best = node
			best_distance = distance
	return best


func close_storage() -> void:
	storage = null
	if storage_open:
		storage_open = false
		busy = false


func can_reach(node: Node3D) -> bool:
	return global_position.distance_to(node.global_position) < INTERACT_RADIUS + REACH_TOLERANCE


@rpc("any_peer", "call_local", "reliable")
func _request_interact(path: NodePath) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	var target := get_node_or_null(path) as Node3D
	if target and target.is_in_group("interactable") and not target.has_method("open") \
			and can_reach(target) and not Game.over and not is_riding():
		target.interact(self)


@rpc("any_peer", "call_local", "reliable")
func _request_dismount() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_get_off()


## Server only.
func _get_off() -> void:
	var horse := Horse.ridden_by(self)
	if horse:
		horse.dismount()


# --- Pack. Changes are server only. ---

func add_item(item: Dictionary) -> bool:
	if pack.size() >= PACK_SLOTS:
		return false
	pack = pack + [item]
	return true


func has_ingredients(needs: Array) -> bool:
	return needs.all(func(id):
		return pack.filter(func(item): return _is_material(item, id)).size() >= needs.count(id))


## Recipes can use ingredients and potions.
func _is_material(item: Dictionary, id: String) -> bool:
	return item.kind != "gear" and item.id == id


func remove_ingredients(needs: Array) -> void:
	var remaining := pack.duplicate()
	for id in needs:
		# Use up the worst potion first.
		var worst := -1
		for i in remaining.size():
			if _is_material(remaining[i], id) and (worst < 0 \
					or remaining[i].get("quality", 0) < remaining[worst].get("quality", 0)):
				worst = i
		if worst >= 0:
			remaining.remove_at(worst)
	pack = remaining


## Removes and returns every potion in the pack.
func take_potions() -> Array:
	var potions := pack.filter(func(i): return i.kind == "potion")
	pack = pack.filter(func(i): return i.kind != "potion")
	return potions


## Removes everything the buyer wants and returns what it is worth.
func sell_all() -> int:
	var total := sale_value()
	pack = pack.filter(func(i): return Game.sell_price(i) == 0)
	return total


func sale_value() -> int:
	var total := 0
	for item in pack:
		total += Game.sell_price(item)
	return total


## How suspicious the pack looks. Potions are riskier than raw ingredients.
func contraband_load() -> int:
	var total := 0
	for item in pack:
		total += Game.item_load(item)
	return total


# --- Gear ---

## Uses up one piece of gear from a slot and returns it, or an empty dictionary if the slot
## no longer holds that gear. Server only.
func take_gear(index: int, id: String) -> Dictionary:
	if index < 0 or index >= pack.size() or pack[index].kind != "gear" or pack[index].id != id:
		return {}
	var item: Dictionary = pack[index].duplicate()
	var remaining := pack.duplicate()
	if item.get("count", 1) > 1:
		var rest := item.duplicate()
		rest.count -= 1
		remaining[index] = rest
	else:
		remaining.remove_at(index)
	pack = remaining
	return item


## Drops a whole slot in front of the player. The id is sent too, so a slot that changed
## meanwhile is never dropped by mistake.
@rpc("any_peer", "call_local", "reliable")
func _request_drop(index: int, id: String, yaw: float) -> void:
	if not multiplayer.is_server() or Game.over or not is_finite(yaw) \
			or multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	if index < 0 or index >= pack.size() or pack[index].id != id:
		return
	var remaining := pack.duplicate()
	var item: Dictionary = remaining.pop_at(index)
	pack = remaining
	ItemDrops.find(get_tree()).drop(item, _landing_point(yaw, DROP_DISTANCE))


## New gear needs a case here and a recipe with a "use" name.
@rpc("any_peer", "call_local", "reliable")
func _request_use(index: int, id: String, yaw: float) -> void:
	if not multiplayer.is_server() or Game.over \
			or multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	# Placeables go through the PlacementSystem, and the rag through _request_takedown.
	if Game.get_recipe(id).has("scene") or id == "drugged_rag" or is_riding():
		return
	var item := take_gear(index, id)
	if item.is_empty():
		return
	match id:
		"swift":
			_start_swift.rpc_id(get_multiplayer_authority(), Game.item_level(item))
		"snaps":
			_show_throw.rpc(global_position + Vector3.UP, _landing_point(yaw), Game.item_level(item))
		"metal_balls":
			BallSpawner.find(get_tree()).scatter(_landing_point(yaw, SCATTER_DISTANCE), Game.item_level(item))


@rpc("any_peer", "call_local", "reliable")
func _request_takedown(index: int, path: NodePath) -> void:
	if not multiplayer.is_server() or Game.over \
			or multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	var victim := get_node_or_null(path) as Drugging
	if victim == null or index < 0 or index >= pack.size() or pack[index].id != "drugged_rag" \
			or is_riding() or is_asleep() or not victim.can_be_drugged_by(self, TAKEDOWN_TOLERANCE):
		return
	victim.start(self, index)
	_start_takedown.rpc_id(get_multiplayer_authority())


@rpc("any_peer", "call_local", "reliable")
func _start_takedown() -> void:
	if multiplayer.get_remote_sender_id() == 1:
		takedown_time = Drugging.HOLD_TIME


@rpc("any_peer", "call_local", "reliable")
func _start_swift(seconds: float) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		swift_time = seconds


## Throws clear crates but stop at walls and trees.
func _landing_point(yaw: float, distance := THROW_DISTANCE) -> Vector3:
	var direction := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var start := global_position + Vector3.UP * 2.0
	var end := start + direction * distance
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, end, 1))
	if hit:
		end = hit.position - direction * 0.4
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(end, end + Vector3.DOWN * 4.0, 1))
	return ground.position if ground else Vector3(end.x, 0.0, end.z)


@rpc("any_peer", "call_local", "reliable")
func _show_throw(from: Vector3, to: Vector3, noise_radius: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	var snap: BangSnap = BANG_SNAP.instantiate()
	snap.from = from
	snap.to = to
	snap.noise_radius = noise_radius
	get_tree().current_scene.add_child(snap)


# --- Dungeon. Server only. ---

func arrest() -> void:
	arrests += 1
	var fines := pack.map(Game.fine).filter(func(amount): return amount > 0)
	var paid := Game.take_gold(fines.reduce(func(sum, amount): return sum + amount, 0))
	pack = []
	quota = mini(BASE_QUOTA + arrests - 1, MAX_QUOTA)
	delivered = 0
	jailed = true
	# Once caught, nobody is looking for them any more, whatever they wore.
	for which in OUTFIT_NAMES.size():
		Barracks.find(get_tree()).forget(wanted_key(which))
	_send_to(DUNGEON_SPAWN)
	var fined := "" if fines.is_empty() else " Fined %d gold for %d illegal item%s." % [
		paid, fines.size(), "" if fines.size() == 1 else "s"]
	Game.tell(self, "Arrested!%s Brew %d perfect Healing Salves for the king to earn your freedom." % [fined, quota])


func deliver(count: int) -> void:
	delivered += count
	if delivered >= quota:
		pack = []
		jailed = false
		_send_to(spawn_point)
		Game.tell(self, "The king is satisfied. You are free, for now.")


func reset() -> void:
	pack = []
	jailed = false
	arrests = 0
	outfit = 0
	_send_to(spawn_point)


func _send_to(point: Vector3) -> void:
	_get_off()
	$Drugging.wake()
	get_tree().call_group("stations", "drop_session", get_multiplayer_authority())
	_teleport.rpc_id(get_multiplayer_authority(), point)


## The node belongs to its player, so the sender is checked instead of using "authority".
@rpc("any_peer", "call_local", "reliable")
func _teleport(point: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	get_tree().call_group("stations", "close")
	close_storage()
	velocity = Vector3.ZERO
	swift_time = 0.0
	takedown_time = 0.0
	global_position = point
	net_position = point


func _mcp_state() -> Dictionary:
	return {"pack": pack, "load": contraband_load(), "sneaking": sneaking, "busy": busy, "equipped": equipped, "swift_time": swift_time,
		"jailed": jailed, "outfit": outfit, "delivered": delivered, "quota": quota, "gold": Game.gold, "over": Game.over}
