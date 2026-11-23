extends Control

const LEVEL_SCENE := "res://scenes/level_1.tscn"
const SOM_START := preload("res://assets/sfx/game_start.mp3")

var _indo := false

func _ready() -> void:
	preload("res://scripts/music.gd").tocar()
	$Center/VBox/PlayButton.grab_focus()

func _on_play_pressed() -> void:
	if _indo:
		return
	_indo = true
	preload("res://scripts/music.gd").silenciar()
	var som := AudioStreamPlayer.new()
	som.stream = SOM_START
	som.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(som)
	som.finished.connect(func() -> void:
		preload("res://scripts/music.gd").reiniciar()
		som.queue_free()
	)
	som.play()
	get_tree().change_scene_to_file(LEVEL_SCENE)

func _on_quit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_play_pressed()
	elif event.is_action_pressed("ui_cancel"):
		_on_quit_pressed()
