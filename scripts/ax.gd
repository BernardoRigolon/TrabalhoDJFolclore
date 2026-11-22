extends Area2D

@export var velocidade: float = 250.0
@export var dano: int = 1

var direcao: int = 1
var lancador: Node2D = null

func _physics_process(delta):
	position.x += velocidade * direcao * delta
	rotation += 15 * direcao * delta

func _on_body_entered(body):
	if body == lancador:
		return
	if body.is_in_group("enemy"):
		return

	if body.has_method("take_damage"):
		body.take_damage(dano)

	queue_free()

func _on_area_entered(area):
	if area == lancador or area.get_parent() == lancador:
		return
	queue_free()

func _on_visible_on_screen_enabler_2d_screen_exited():
	queue_free()
