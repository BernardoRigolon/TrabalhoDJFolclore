extends Node2D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	preload("res://scripts/music.gd").tocar()


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_watter_trigger_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	if _tem_lenhador_vivo():
		return
	get_tree().change_scene_to_file("res://scenes/level1to2.tscn")


func _tem_lenhador_vivo() -> bool:
	for no in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(no) or not no.has_method("atirar_machado"):
			continue
		if bool(no.get("_dead")):
			continue
		return true
	return false
