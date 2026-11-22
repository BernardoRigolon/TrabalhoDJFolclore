extends Control

const MAIN_MENU_SCENE := "res://scenes/main.tscn"
const LEVEL_1_SCENE := "res://scenes/level_1.tscn"

@onready var main_vbox: VBoxContainer = $Center/VBox
@onready var credits_panel: PanelContainer = $Center/CreditsPanel
@onready var restart_button: Button = $Center/VBox/RestartButton
@onready var credits_button: Button = $Center/VBox/CreditsButton
@onready var back_button: Button = $Center/CreditsPanel/VBox/BackButton
@onready var victory_audio: AudioStreamPlayer = $VictoryAudio

func _ready() -> void:
	victory_audio.play()
	if credits_panel != null:
		credits_panel.visible = false
	if main_vbox != null:
		main_vbox.visible = true
	if restart_button != null:
		restart_button.grab_focus()

func _on_restart_pressed() -> void:
	get_tree().change_scene_to_file(LEVEL_1_SCENE)

func _on_credits_pressed() -> void:
	if main_vbox != null:
		main_vbox.visible = false
	if credits_panel != null:
		credits_panel.visible = true
	if back_button != null:
		back_button.grab_focus()

func _on_back_pressed() -> void:
	if credits_panel != null:
		credits_panel.visible = false
	if main_vbox != null:
		main_vbox.visible = true
	if credits_button != null:
		credits_button.grab_focus()
	elif restart_button != null:
		restart_button.grab_focus()

func _on_quit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if credits_panel != null and credits_panel.visible:
			_on_back_pressed()
		else:
			_on_quit_pressed()
	elif event.is_action_pressed("ui_accept"):
		if credits_panel != null and credits_panel.visible:
			_on_back_pressed()
		elif restart_button != null and restart_button.has_focus():
			_on_restart_pressed()
