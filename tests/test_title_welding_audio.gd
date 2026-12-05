extends SceneTree
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	var title = load("res://scenes/main/TitleScreen.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	var audio = title.get_node("WeldingAudio")
	audio.set_process(false)
	audio.reset_cycle()
	audio.sync_to_time(0.0)
	check(audio.sounds[0].playing and not audio.sounds[1].playing, "Opening spark plays Buzz0")
	var second: float = audio.cue_times[1]
	audio.sync_to_time(second)
	check(audio.sounds[1].playing and not audio.sounds[0].playing, "Second spark switches to Buzz1")
	audio.sounds[1].stop()
	audio.sync_to_time(second)
	check(not audio.sounds[1].playing, "Same timestamp does not retrigger")
	audio.sync_to_time(2.5)
	check(audio.sounds[0].playing, "Middle spark plays Buzz0")
	title.video.paused = true
	audio._process(0.0)
	check(audio.sounds[0].stream_paused, "Pausing video pauses sound")
	title.video.paused = false
	audio._process(0.0)
	check(not audio.sounds[0].stream_paused, "Unpausing video releases sound pause")
	audio.reset_cycle()
	audio.sync_to_time(3.2)
	check(not audio.sounds[0].playing and not audio.sounds[1].playing, "Forward seek skips expired cues")
	audio.sync_to_time(0.0)
	check(audio.sounds[0].playing and not audio.sounds[1].playing, "Backward seek starts a fresh cycle")
	audio.reset_cycle()
	check(not audio.sounds[0].playing and not audio.sounds[1].playing, "Loop reset stops previous tail")
	var loops := [0]
	title.video.finished.connect(func(): loops[0] += 1)
	title.video.stop()
	title.video.play()
	audio.set_process(true)
	await create_timer(10.8).timeout
	check(loops[0] >= 2 and title.video.is_playing(), "Actual video loops twice with audio clock reset")
	check(absf(audio._previous_time - title.video.stream_position) < 0.1, "Audio cue clock follows video after loops")
	print("TITLE WELD AUDIO RESULT: %d failures; actual loops: %d" % [failures, loops[0]])
	title.video.stop()
	audio.reset_cycle()
	title.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures == 0 else 1)
