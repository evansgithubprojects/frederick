extends Control

@onready var _address: LineEdit = $Box/Address
@onready var _notice: Label = $Box/Notice


func _ready() -> void:
	_notice.text = Net.notice
	$Box/Controls.text = PauseMenu.CONTROLS
	$Version.text = "v" + ProjectSettings.get_setting("application/config/version")
	$Box/Solo.pressed.connect(Net.start.bind(Net.Mode.SOLO))
	$Box/Host.pressed.connect(Net.start.bind(Net.Mode.HOST))
	$Box/Join.pressed.connect(func(): Net.start(Net.Mode.CLIENT, _address.text.strip_edges()))
	if Net.notice == "":
		_start_from_command_line()


## Lets you launch test instances with "-- --host" or "-- --join=127.0.0.1".
func _start_from_command_line() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--host":
			Net.start.call_deferred(Net.Mode.HOST)
		elif argument.begins_with("--join="):
			Net.start.call_deferred(Net.Mode.CLIENT, argument.trim_prefix("--join="))
