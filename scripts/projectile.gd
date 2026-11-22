extends Area2D

@export var textura: Texture2D = null
@export var velocidade: float = 250.0
@export var dano: int = 1
@export var velocidade_rotacao: float = 15.0  # Se 0.0, não gira (ex: lança)
@export var flip_sprite_com_direcao: bool = true

var direcao: int = 1
var lancador: Node2D = null

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

func _ready():
	if textura != null and sprite != null:
		sprite.texture = textura

	if velocidade_rotacao == 0.0:
		rotation = 0.0
		if flip_sprite_com_direcao and sprite != null:
			sprite.flip_h = direcao < 0
			# Inverte também o offset do shape se não estiver centralizado
			if collision_shape != null:
				collision_shape.position.x = abs(collision_shape.position.x) * direcao
	else:
		if sprite != null:
			sprite.flip_h = false

func _physics_process(delta):
	position.x += velocidade * direcao * delta
	if velocidade_rotacao != 0.0:
		rotation += velocidade_rotacao * direcao * delta

func _on_body_entered(body):
	if body == lancador:
		return

	# Ignora colisão com entidades do mesmo grupo do lançador
	if lancador != null:
		if lancador.is_in_group("enemy") and body.is_in_group("enemy"):
			return
		if lancador.is_in_group("player") and body.is_in_group("player"):
			return

	if body.has_method("take_damage"):
		body.take_damage(dano)

	queue_free()

func _on_area_entered(area):
	if area == lancador or area.get_parent() == lancador:
		return

	if lancador != null:
		var parent_node = area.get_parent()
		if lancador.is_in_group("enemy") and (area.is_in_group("enemy") or (parent_node and parent_node.is_in_group("enemy"))):
			return
		if lancador.is_in_group("player") and (area.is_in_group("player") or (parent_node and parent_node.is_in_group("player"))):
			return

	queue_free()

func _on_visible_on_screen_enabler_2d_screen_exited():
	queue_free()
