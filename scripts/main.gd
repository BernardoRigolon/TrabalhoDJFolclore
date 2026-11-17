extends Control

const LEVEL_SCENE := "res://scenes/level_1.tscn"

func _ready() -> void:
	$Center/VBox/PlayButton.grab_focus()

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file(LEVEL_SCENE)

func _on_quit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_play_pressed()
	elif event.is_action_pressed("ui_cancel"):
		_on_quit_pressed()
