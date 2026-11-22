extends Control

const MAIN_MENU_SCENE := "res://scenes/main.tscn"
const LEVEL_1_SCENE := "res://scenes/level_1.tscn"

@onready var restart_button: Button = $Center/VBox/RestartButton
@onready var game_over_audio: AudioStreamPlayer = $GameOverAudio

func _ready() -> void:
	game_over_audio.play()
	if restart_button != null:
		restart_button.grab_focus()

func _on_restart_pressed() -> void:
	get_tree().change_scene_to_file(LEVEL_1_SCENE)

func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

func _on_quit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_restart_pressed()
	elif event.is_action_pressed("ui_cancel"):
		_on_quit_pressed()
