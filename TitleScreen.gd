extends Control
## Static layout is authored in TitleScreen.tscn. Only cover sizing and focus move.
const GAME_SCENE := "res://scenes/tests/HD2DVisualTest.tscn"
@onready var video: VideoStreamPlayer = $Background/Video
@onready var layout: Control = $Layout
@onready var menu: VBoxContainer = $Layout/Menu
@onready var focus_bar: ColorRect = $Layout/FocusBar
@onready var start_button: Button = $Layout/Menu/Start
@onready var exit_button: Button = $Layout/Menu/Exit
var _video_size := Vector2.ZERO
var _starting: bool = false

func _ready() -> void:
	resized.connect(_resize_content)
	_resize_content()
	start_button.grab_focus()
	_update_focus.call_deferred()

func _process(_delta: float) -> void:
	# The Theora texture supplies the actual aspect ratio after decoding begins.
	var texture := video.get_video_texture()
	if texture != null and texture.get_width() > 0 and texture.get_height() > 0:
		_video_size = texture.get_size()
		_resize_content()
		set_process(false)

func _resize_content() -> void:
	if _video_size.x > 0 and _video_size.y > 0:
		video.size = _video_size * maxf(size.x / _video_size.x, size.y / _video_size.y)
		video.position = (size - video.size) * 0.5
	var ratio := minf(size.x / 1920.0, size.y / 1080.0)
	layout.scale = Vector2.ONE * ratio
	layout.position = (size - Vector2(1920, 1080) * ratio) * 0.5
	_update_focus.call_deferred()

func _update_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused == start_button or focused == exit_button:
		focus_bar.position = menu.position + focused.position + Vector2(-38, (focused.size.y - focus_bar.size.y) * 0.5)

func _on_start_hovered() -> void:
	start_button.grab_focus()

func _on_exit_hovered() -> void:
	exit_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	# Native ui_up/down/accept handle arrows, Enter, D-pad and A; reuse movement
	# actions only for WASD/analogue input not already consumed by Control.
	if event.is_action_pressed("move_up") or event.is_action_pressed("move_down"):
		if get_viewport().gui_get_focus_owner() == start_button:
			exit_button.grab_focus()
		else:
			start_button.grab_focus()
		get_viewport().set_input_as_handled()

func _on_video_finished() -> void:
	video.play()

func _on_start_pressed() -> void:
	if _starting:
		return
	_starting = true
	var error := get_tree().change_scene_to_file(GAME_SCENE)
	if error != OK:
		_starting = false
		push_error("Cannot open HD-2D scene: %s" % error_string(error))

func _on_exit_pressed() -> void:
	get_tree().quit()
