extends SceneTree
## Run with --headless --path . --script res://scenes/tests/test_xu_zhixia_interaction.gd

var interaction_count: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func settle() -> void:
	for i in 10:
		await physics_frame
		await process_frame

func press_e(echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	event.echo = echo
	root.push_input(event)
	event = InputEventKey.new()
	event.physical_keycode = KEY_E
	root.push_input(event)

func run() -> void:
	var world = load("res://scenes/tests/HD2DVisualTest.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	var player = world.get_node("Player3DTest")
	var npc = world.get_node("XuZhixia3D")
	var welder = world.get_node("SpotWelder3DTest")
	npc.interacted.connect(func(): interaction_count += 1)
	await settle()
	check(not npc.prompt_label.visible, "NPC prompt starts hidden outside range")
	press_e()
	check(interaction_count == 0, "E outside NPC range does not emit its signal")
	player.position = npc.position + Vector3(1.0, 0.05, 0)
	player.velocity = Vector3.ZERO
	await settle()
	check(npc.prompt_label.visible and npc.can_interact(player), "Player entering independent Area3D shows prompt")
	check(not npc.is_processing_unhandled_input(), "NPC does not handle global input")
	press_e()
	check(interaction_count == 1, "Physical E emits exactly one interacted signal")
	press_e(true)
	check(interaction_count == 1, "Key repeat does not emit another signal")
	# Put the welder's interaction zone over the NPC's zone, but farther away.
	welder.position = npc.position + Vector3(0, 0, -1.28)
	await settle()
	welder.state = 0
	check(welder.can_interact(player), "Overlapping-target setup reaches both targets")
	press_e()
	check(interaction_count == 2 and not welder.is_welding(), "One E chooses only the nearer NPC")
	player.position = Vector3(8, 0.05, -2)
	player.velocity = Vector3.ZERO
	await settle()
	check(not npc.prompt_label.visible, "Leaving range hides prompt")
	press_e()
	check(interaction_count == 2, "E after leaving does not emit signal")
	print("XU ZHIXIA INTERACTION RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
