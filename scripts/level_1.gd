extends Node2D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	preload("res://scripts/music.gd").tocar()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_watter_trigger_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		get_tree().change_scene_to_file("res://scenes/level1to2.tscn")
