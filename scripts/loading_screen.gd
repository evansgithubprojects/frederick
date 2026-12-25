class_name LoadingScreen
extends CanvasLayer
## Covers everything that would stutter: loading the level, joining, the first navmesh bake
## and the first draw of each area and effect. Lives under the root, so it survives the
## scene change. Net.loading stays true until it is done.

const LEVEL := "res://scenes/main.tscn"
const FADE_TIME := 0.3
## Play starts after this many smooth frames in a row, or after SETTLE_LIMIT frames.
const SMOOTH_FRAMES := 5
const SMOOTH_SECONDS := 0.025
const SETTLE_LIMIT := 90

@onready var _cover: Control = $Cover
@onready var _status: Label = $Cover/Box/Status
@onready var _bar: ProgressBar = $Cover/Box/Bar


func _unhandled_input(event: InputEvent) -> void:
	# Joining can take a while when the host does not answer.
	if Net.loading and Net.mode == Net.Mode.CLIENT and event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		Net.leave()


func run() -> void:
	_show("Loading the castle...", 0.0)
	# Let the screen appear before the work starts.
	await _frames(2)

	ResourceLoader.load_threaded_request(LEVEL)
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(LEVEL, progress)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_bar.value = 0.5 * progress[0]
		await _frames(1)
		status = ResourceLoader.load_threaded_get_status(LEVEL, progress)
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		Net.leave("The level could not be loaded.")
		return
	get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(LEVEL))

	if Net.mode == Net.Mode.CLIENT:
		_show("Joining %s...    [Esc] Cancel" % Net.address, 0.5)
	while Net.local_player() == null:
		await _frames(1)

	var level: Node = get_tree().current_scene
	_show("Posting the guards...", 0.6)
	while not level.is_prepared():
		await _frames(1)

	_show("Lighting the torches...", 0.7)
	var warmup: Warmup = level.get_node("Warmup")
	await warmup.run(func(done: float): _bar.value = 0.7 + 0.25 * done)
	await _settle()
	_bar.value = 1.0

	Net.loading = false
	level.begin_play()
	var tween := create_tween()
	tween.tween_property(_cover, "modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(queue_free)


func _show(text: String, progress: float) -> void:
	_status.text = text
	_bar.value = progress


func _settle() -> void:
	var smooth := 0
	for i in SETTLE_LIMIT:
		await _frames(1)
		smooth = smooth + 1 if get_process_delta_time() < SMOOTH_SECONDS else 0
		if smooth >= SMOOTH_FRAMES:
			return


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
