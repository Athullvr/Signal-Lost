extends SceneTree

# Run graphically (headless creates no players):
#   godot --verbose --path . --script tools/check_audio_shutdown.gd -- [close|shutdown|lobby]
# Passes when the output contains neither "leaked" nor "still in use".

const Main = preload("res://ui/main.tscn")
const Round = preload("res://gameplay/round_state.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var mode: Array = OS.get_cmdline_user_args()
	var main := Main.instantiate()
	root.add_child(main)
	var audio = main._audio
	audio.handle_phase_change(Round.Phase.ROUND_ENDED, null, {}, 1, null, 0, {"outcome": Round.Outcome.VICTORY}, 0, 0)
	audio._ambience_hum.play()
	audio._spatial_pool[0].stream = audio._streams["hunter_breath"]
	audio._spatial_pool[0].play()
	for i in range(10):
		await process_frame
	var ok: bool = audio.has_audio() and audio._ui_player.playing
	if mode.has("lobby"):
		audio.handle_phase_change(Round.Phase.LOBBY, null, {}, 1, null, 0, {}, 0, 0)
		ok = ok and not audio._ui_player.playing and not audio._spatial_pool[0].playing
		await create_timer(0.3).timeout
	print("AUDIO SHUTDOWN CHECK mode=", mode, " ok=", ok)
	if mode.has("shutdown"):
		audio.shutdown()
		quit(0 if ok else 1)
	elif mode.has("lobby"):
		main.quit_game()
	else:
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
