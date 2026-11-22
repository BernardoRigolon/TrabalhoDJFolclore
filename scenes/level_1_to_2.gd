extends Control

const NEXT_LEVEL_SCENE := "res://scenes/level_2.tscn"

@onready var continue_button: Button = $Center/VBox/PlayButton

func _ready() -> void:
	if continue_button:
		continue_button.grab_focus()
		
func _on_play_pressed() -> void:
	get_tree().change_scene_to_file(NEXT_LEVEL_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_play_pressed()
