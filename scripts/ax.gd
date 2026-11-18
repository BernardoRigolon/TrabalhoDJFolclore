extends Area2D

@export var velocidade: float = 250.0

var direcao: int = 1
var lancador: Node2D = null

func _physics_process(delta):
	position.x += velocidade * direcao * delta
	rotation += 15 * direcao * delta


func _on_body_entered(body):
	# Ignorar o inimigo que lançou o machado primeiro!
	if body == lancador:
		return

	print("Machado atingiu corpo: ", body.name)
	queue_free()


func _on_area_entered(area):
	# Ignorar áreas pertencentes ao lançador
	if area == lancador or area.get_parent() == lancador:
		return

	queue_free()


func _on_visible_on_screen_enabler_2d_screen_exited():
	queue_free()
