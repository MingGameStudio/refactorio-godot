extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func frames(count: int = 5) -> void:
	for i in count:
		await process_frame
func key(code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event)
	event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	root.push_input(event)
func run() -> void:
	var title = load("res://scenes/main/TitleScreen.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await frames(30)
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/main/TitleScreen.tscn", "Title is startup scene")
	check(root.gui_get_focus_owner() == title.start_button, "Start has default focus")
	check(title.get_node("Layout/Menu/Settings").disabled, "Settings disabled")
	check(title.video.is_playing() and title.video.volume == 0.0, "Video autoplays muted")
	check(title._video_size.x > 0, "Decoded native video dimensions available")
	print("Video native size: ", title._video_size)
	if title._video_size.x > 0:
		check(absf(title.video.size.aspect() - title._video_size.aspect()) < 0.001, "Video aspect preserved")
		check(title.video.size.x >= title.size.x - 1 and title.video.size.y >= title.size.y - 1, "Video covers viewport")
	var original_size: Vector2 = title.size
	for dimensions in [Vector2(800, 800), Vector2(1800, 600)]:
		title.size = dimensions
		title._resize_content()
		check(absf(title.video.size.aspect() - title._video_size.aspect()) < 0.001 and title.video.size.x >= dimensions.x - 1 and title.video.size.y >= dimensions.y - 1, "Square and wide layouts preserve cover scaling")
	title.size = original_size
	title._resize_content()
	key(KEY_DOWN)
	await frames()
	check(root.gui_get_focus_owner() == title.exit_button, "Arrow navigation skips disabled settings")
	check(is_equal_approx(title.focus_bar.position.y, title.menu.position.y + title.exit_button.position.y + (title.exit_button.size.y - title.focus_bar.size.y) * 0.5), "Indicator follows focused exit")
	key(KEY_UP)
	await frames()
	check(root.gui_get_focus_owner() == title.start_button, "Arrow up returns to start")
	var joy := InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_DPAD_DOWN
	joy.pressed = true
	root.push_input(joy)
	joy = InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_DPAD_DOWN
	root.push_input(joy)
	await frames()
	check(root.gui_get_focus_owner() == title.exit_button, "Gamepad navigation works")
	title._on_start_hovered()
	await frames()
	check(root.gui_get_focus_owner() == title.start_button, "Mouse hover focuses start")
	title.video.stop()
	title.video.finished.emit()
	check(title.video.is_playing(), "Finished signal restarts video")
	await frames(20)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://tests/.runtime/title_screen.png")
	if "--exit" in OS.get_cmdline_user_args():
		print("EXIT BUTTON TEST")
		title.exit_button.pressed.emit()
		return
	key(KEY_ENTER)
	await frames(20)
	check(current_scene != null and current_scene.name == "HD2DVisualTest", "Enter opens HD2DVisualTest")
	print("TITLE RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
