extends Node2D

func _ready() -> void:
	preload("res://scripts/music.gd").tocar()
	var player := get_node_or_null("Player")
	if player == null:
		return
	var camera := player.get_node_or_null("Camera2D")
	if camera == null:
		return
	camera.limit_right = 6000
	camera.limit_bottom = 1100

func _process(delta: float) -> void:
	pass
