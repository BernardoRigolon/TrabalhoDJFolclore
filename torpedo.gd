class_name Torpedo
extends Area2D

@export var speed: float = 110.0
@export var damage: int = 1
@export var lifetime: float = 4.0
@export var homing_turn_rate: float = 0.0   # rad/s; 0 = segue reto

var direction: Vector2 = Vector2.RIGHT
var target: Node2D = null

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var _age: float = 0.0
var _exploded: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	direction = direction.normalized()
	_update_rotation()
	sprite.play("fly")


func _physics_process(delta: float) -> void:
	if _exploded:
		return

	_age += delta
	if _age >= lifetime:
		explode()
		return

	# Perseguição leve (usada na fase 2 do chefe)
	if homing_turn_rate > 0.0 and target != null and is_instance_valid(target):
		var wanted: float = (target.global_position - global_position).angle()
		var diff: float = angle_difference(direction.angle(), wanted)
		var step: float = clampf(diff, -homing_turn_rate * delta, homing_turn_rate * delta)
		direction = direction.rotated(step)
		_update_rotation()

	global_position += direction * speed * delta


func _update_rotation() -> void:
	# O sprite olha para a direita; vira o eixo vertical se for para a esquerda
	rotation = direction.angle()
	sprite.flip_v = direction.x < 0.0


func _on_body_entered(body: Node2D) -> void:
	if _exploded:
		return

	# Ignora o próprio chefe e outros inimigos
	if body.is_in_group("enemies"):
		return

	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage)

	explode()


func explode() -> void:
	if _exploded:
		return

	_exploded = true
	set_deferred("monitoring", false)
	rotation = 0.0
	sprite.flip_v = false
	sprite.play("explode")
	await sprite.animation_finished
	queue_free()
