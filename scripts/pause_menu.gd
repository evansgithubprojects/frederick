class_name PauseMenu
extends Control
## Opens with Esc when nothing else is open. Solo play pauses. In co-op the game goes on and
## only this player stands still.

## Also shown on the main menu.
const CONTROLS := """Mouse: aim   WASD: move   Shift: sneak
E: interact, get on or off a horse   Hold Tab: recipe book
1-6 or wheel: choose item   Q or click: use item   G: drop item
Placing objects: hold R to rotate, X to pick up
Esc: pause menu"""

var _player: Player


func _ready() -> void:
	# Keeps working while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	$Panel/Box/Controls.text = CONTROLS
	$Panel/Box/Resume.pressed.connect(close)
	$Panel/Box/Leave.pressed.connect(_leave)
	$Panel/Box/Warning.visible = Net.mode == Net.Mode.HOST


func open() -> void:
	_player = Net.local_player()
	_player.busy = true
	visible = true
	$Panel/Box/Resume.grab_focus()
	get_tree().paused = Net.mode == Net.Mode.SOLO


func close() -> void:
	visible = false
	get_tree().paused = false
	if is_instance_valid(_player):
		_player.busy = false
	_player = null


func _leave() -> void:
	close()
	Net.leave()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("cancel") or Net.loading:
		return
	if visible:
		close()
	else:
		var player := Net.local_player()
		# Whatever keeps the player busy closes with Esc itself.
		if player == null or player.busy:
			return
		open()
	get_viewport().set_input_as_handled()
