extends Node2D

@onready var submarino_chefe = $submarinoChefe

func _ready() -> void:
	if submarino_chefe:
		submarino_chefe.defeated.connect(_on_chefe_defeated)

func _on_chefe_defeated() -> void:
	await get_tree().create_timer(1.5).timeout
	get_tree().change_scene_to_file("res://scenes/level2to3.tscn")

func _process(_delta: float) -> void:
	pass
