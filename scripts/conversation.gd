class_name Conversation
extends Control
## Small talk that keeps a guard busy, on the HUD of the player who is talking. A half ring
## spins, and pressing interact while it covers the marked half keeps the guard listening.
## Every topic spins faster and allows less error, so all conversations end sooner or later.
##
## Runs on the talking player's machine to stay free of lag. The guard lives on the server,
## see "Conversation" in guard.gd.

## What the player says and what the guard answers. Shuffled for each conversation.
const TOPICS := [
	["Cold tonight, isn't it?", "My toes went numb an hour ago."],
	["Is that a new spear?", "Same spear. I polished it, though."],
	["How is the family?", "The little one bites. Takes after her mother."],
	["What's for supper in the barracks?", "Turnip stew. It is always turnip stew."],
	["Caught any smugglers lately?", "They wouldn't dare. Not on my watch."],
	["Do your boots leak too?", "Both of them! I've asked for new ones twice."],
	["Have you ever met the king?", "He nodded at me once. I think it was at me."],
	["Did you hear that howling last night?", "That was the cook. Stubbed his toe."],
	["How long have you been a guard?", "Eleven winters. It feels like twelve."],
	["Skated on the lake yet?", "Once. My helmet is still down there."],
	["You must be very brave.", "Well... I don't like to boast. Go on."],
	["Who's the best guard here?", "I shouldn't say. It's me."],
]
const AWKWARD := [
	"So... do you like... walls?",
	"I forgot what I was saying.",
	"You look tired. And old.",
	"Ha ha! ...Why am I laughing?",
]

## Turns per second at the start, added per topic, and at most.
const START_SPEED := 0.35
const SPEED_STEP := 0.03
const MAX_SPEED := 1.5
## Largest error that still counts, in degrees: at the start, factor per topic, and at least.
const START_TOLERANCE := 28.0
const TOLERANCE_FACTOR := 0.95
const MIN_TOLERANCE := 7.0
## The guard loses interest if the player says nothing for this many turns of the ring.
const PATIENCE_TURNS := 2.0
## How far before the marked half the ring starts, in turns.
const LEAD_MIN := 0.45
const LEAD_MAX := 0.85
## Pause after each topic, so the answer can be read.
const GAP_TIME := 0.45
const RING_RADIUS := 62.0
const RING_CENTER_Y := 128.0

var guard: Guard
## Topics the guard has enjoyed so far.
var round_number := 0
## Angles in radians of the middle of the spinning half ring and of the marked half.
var angle := 0.0
var target := 0.0

var _player: Player
var _direction := 1.0
## Turns made during this topic.
var _turned := 0.0
var _gap := 0.0
var _seconds := 0.0
var _topics: Array = []


func _ready() -> void:
	add_to_group("conversation")
	visible = false


static func find(tree: SceneTree) -> Conversation:
	return tree.get_first_node_in_group("conversation")


func is_open() -> bool:
	return guard != null


func open(player: Player, with: Guard) -> void:
	guard = with
	_player = player
	player.busy = true
	visible = true
	round_number = 0
	_seconds = 0.0
	_gap = 0.0
	_topics = TOPICS.duplicate()
	_topics.shuffle()
	_next_round()


## Closes the panel without telling the server.
func close() -> void:
	if not is_open():
		return
	guard = null
	visible = false
	if is_instance_valid(_player):
		_player.busy = false
	_player = null


func speed() -> float:
	return minf(START_SPEED + SPEED_STEP * round_number, MAX_SPEED)


func tolerance() -> float:
	return deg_to_rad(maxf(START_TOLERANCE * pow(TOLERANCE_FACTOR, round_number), MIN_TOLERANCE))


func is_matched() -> bool:
	return absf(angle_difference(angle, target)) <= tolerance()


func _process(delta: float) -> void:
	if not is_open() or Game.over:
		return
	_seconds += delta
	queue_redraw()
	if _gap > 0.0:
		_gap -= delta
		return
	var step := speed() * delta
	angle += _direction * step * TAU
	_turned += step
	if _turned >= PATIENCE_TURNS:
		leave("You ran out of things to say.")


func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or Game.over:
		return
	if event.is_action_pressed("cancel"):
		leave("You wished the guard a good night.")
	elif event.is_action_pressed("interact"):
		if _gap <= 0.0:
			_answer()
	else:
		return
	get_viewport().set_input_as_handled()


func _answer() -> void:
	if not is_matched():
		leave("\"%s\" The guard turns away." % AWKWARD.pick_random())
		return
	round_number += 1
	_gap = GAP_TIME
	_next_round()


func _next_round() -> void:
	_turned = 0.0
	_direction = [-1.0, 1.0].pick_random()
	target = randf() * TAU
	angle = target - _direction * randf_range(LEAD_MIN, LEAD_MAX) * TAU


## Ends the conversation and tells the player why.
func leave(text: String) -> void:
	Game.say("%s You kept them busy for %d s." % [text, roundi(_seconds)])
	guard.leave_conversation.rpc_id(1)
	close()


func _topic(index: int) -> Array:
	return _topics[index % _topics.size()]


func _draw() -> void:
	if not is_open():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.08, 0.13, 0.88))
	var reply: String = "\"Yes? What is it?\"" if round_number == 0 else "\"%s\"" % _topic(round_number - 1)[1]
	_text("Guard: " + reply, 26.0, 15, Color(0.75, 0.85, 1.0))
	_text("You: \"%s\"" % _topic(round_number)[0], 48.0, 15, Color(1.0, 0.95, 0.8))

	var center := Vector2(size.x / 2.0, RING_CENTER_Y)
	var listening := _gap > 0.0
	# The marked half, with its middle pointed out.
	draw_arc(center, RING_RADIUS, 0.0, TAU, 64, Color(0.25, 0.28, 0.36), 16.0, true)
	draw_arc(center, RING_RADIUS, target - PI / 2.0, target + PI / 2.0, 40, Color(0.3, 0.75, 0.35), 16.0, true)
	_notch(center, target, RING_RADIUS + 13.0, Color(0.5, 1.0, 0.55))
	if not listening:
		draw_arc(center, RING_RADIUS, angle - PI / 2.0, angle + PI / 2.0, 40, Color.WHITE, 6.0, true)
		_notch(center, angle, RING_RADIUS - 13.0, Color.WHITE)
	# The guard's patience, as a shrinking disc.
	var patience := 1.0 - _turned / PATIENCE_TURNS
	draw_circle(center, 26.0 * patience, Color(1.0, 0.35, 0.2).lerp(Color(0.6, 0.65, 0.8), patience))
	_text("Topic %d    %d s" % [round_number + 1, floori(_seconds)], 224.0, 16, Color.WHITE)
	_text("[E] Speak when white covers green    [Esc] Leave", 248.0, 14, Color(0.7, 0.74, 0.82))


func _notch(center: Vector2, at: float, radius: float, color: Color) -> void:
	draw_circle(center + Vector2.from_angle(at) * radius, 4.5, color)


func _text(text: String, y: float, font_size: int, color: Color) -> void:
	draw_string(get_theme_default_font(), Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)
