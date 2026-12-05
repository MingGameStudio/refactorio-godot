extends Node
## Cues use the decoded video clock, never accumulated delta or free-running timers.
@export var video_path: NodePath
@export var cue_times: PackedFloat32Array
@export var cue_sounds: PackedInt32Array
@onready var video: VideoStreamPlayer = get_node(video_path)
@onready var sounds: Array[AudioStreamPlayer] = [$Buzz0, $Buzz1]
var _previous_time: float = -1.0

func _ready() -> void:
	assert(cue_times.size() == cue_sounds.size(), "Each welding cue needs a sound index")
	for i in cue_times.size():
		assert(cue_sounds[i] >= 0 and cue_sounds[i] < sounds.size())
		assert(cue_times[i] >= 0.0 and (i == 0 or cue_times[i] > cue_times[i - 1]))

func _process(_delta: float) -> void:
	for sound in sounds:
		sound.stream_paused = video.paused
	if video.paused:
		return
	if not video.is_playing():
		reset_cycle()
		return
	sync_to_time(video.stream_position)

func sync_to_time(time: float) -> void:
	if time < _previous_time:
		reset_cycle()
	# On a slow frame/forward seek, only the latest cue may still be audible.
	var latest: int = -1
	for i in cue_times.size():
		if cue_times[i] > _previous_time and cue_times[i] <= time:
			latest = i
	_previous_time = time
	if latest < 0:
		return
	for sound in sounds:
		sound.stop()
	var selected := sounds[cue_sounds[latest]]
	var elapsed := time - cue_times[latest]
	if elapsed < selected.stream.get_length():
		selected.play(elapsed)

func reset_cycle() -> void:
	for sound in sounds:
		sound.stop()
	_previous_time = -1.0

func _exit_tree() -> void:
	for sound in sounds:
		if is_instance_valid(sound):
			sound.stop()
