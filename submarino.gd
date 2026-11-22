extends CharacterBody2D
## Submarino inimigo que persegue a Iara.
## Compatível com o código da Iara: grupo "enemies", take_damage(), apply_stun() e Health.
##
## Estrutura da cena:
##   CharacterBody2D (este script)
##   ├── AnimatedSprite2D          (animações: move, hit, explode)
##   ├── CollisionShape2D          (corpo)
##   ├── Health                    (mesmo componente usado pela Iara)
##   ├── DetectionArea (Area2D)    + CollisionShape2D circular (~120 px)
##   ├── HitBox (Area2D)           + CollisionShape2D (dano de contato)
##   └── WaterDetector (Area2D)    (opcional, igual ao da Iara)

const HIT_STAGGER: float = 0.15
const STUN_TINT: Color = Color(0.6, 0.8, 1.0)

@export var speed: float = 50.0
@export var acceleration: float = 120.0
@export var friction: float = 80.0
@export var max_health: int = 3
@export var contact_damage: int = 1
@export var knockback_force: float = 90.0
@export var only_in_water: bool = true   # fora da água ele cai e para de perseguir
@export var bob_amplitude: float = 3.0
@export var bob_speed: float = 3.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var health: Health = $Health
@onready var detection: Area2D = $DetectionArea
@onready var hitbox: Area2D = $HitBox
@onready var water_detector: Area2D = get_node_or_null("WaterDetector")

var target: Node2D = null

var _dead: bool = false
var _hurt_timer: float = 0.0
var _stun_timer: float = 0.0
var _in_water: bool = true
var _time: float = 0.0

@export_group("Limites")
@export var use_surface_limit: bool = true
@export var surface_y: float = 5.0   # altura máxima (posição Y global); acima disso ele não passa


func _ready() -> void:
	print("submarino pronto | grupos: ", get_groups())
	# A Iara só afeta corpos deste grupo (ataque da cauda e canto)
	add_to_group("enemies")

	health.max_health = max_health
	health.current = max_health
	health.changed.emit(health.current, health.max_health)
	health.died.connect(_on_died)

	detection.body_entered.connect(_on_detection_entered)
	detection.body_exited.connect(_on_detection_exited)

	if water_detector != null:
		_in_water = false
		water_detector.area_entered.connect(_on_water_entered)
		water_detector.area_exited.connect(_on_water_exited)

	sprite.play("move")


func _physics_process(delta: float) -> void:
	if _dead:
		return

	_time += delta

	if _hurt_timer > 0.0:
		_hurt_timer -= delta
		if _hurt_timer <= 0.0 and _stun_timer <= 0.0:
			sprite.play("move")

	if _stun_timer > 0.0:
		# Paralisado pelo canto da Iara
		_stun_timer -= delta
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		if _stun_timer <= 0.0:
			_end_stun()

	elif _hurt_timer > 0.0:
		# Recuo ao levar dano
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	elif only_in_water and not _in_water:
		# Fora da água: cai como qualquer corpo
		velocity += get_gravity() * delta

	elif target != null and is_instance_valid(target):
		# Persegue a Iara
		var dir: Vector2 = (target.global_position - global_position).normalized()
		velocity = velocity.move_toward(dir * speed, acceleration * delta)
		if absf(dir.x) > 0.1:
			sprite.flip_h = dir.x < 0.0

	else:
		# Sem alvo: desacelera e balança no lugar
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		velocity.y += cos(_time * bob_speed) * bob_amplitude * delta * 10.0

		# Não deixa subir acima da superfície
	if use_surface_limit and global_position.y <= surface_y and velocity.y < 0.0:
		velocity.y = 0.0

	move_and_slide()

	# Garante que não ultrapasse por causa de recuo ou empurrões
	if use_surface_limit and global_position.y < surface_y:
		global_position.y = surface_y

	_check_contact_damage()


# DANO DE CONTATO
func _check_contact_damage() -> void:
	if _stun_timer > 0.0:
		return  # paralisado não machuca

	# A invulnerabilidade da Iara já cuida de não aplicar dano repetido
	for body in hitbox.get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("take_damage"):
			body.take_damage(contact_damage)


# DETECÇÃO DO PLAYER
func _on_detection_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		target = body


func _on_detection_exited(body: Node2D) -> void:
	if body == target:
		target = null


# ENTRADA E SAÍDA DA ÁGUA
func _on_water_entered(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = true
		velocity.y = 0.0


func _on_water_exited(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = false


# CANTO DA IARA (chamado por _start_sing da Iara)
func apply_stun(duration: float) -> void:
	if _dead:
		return

	_stun_timer = maxf(_stun_timer, duration)
	sprite.modulate = STUN_TINT
	sprite.pause()


func _end_stun() -> void:
	sprite.modulate = Color.WHITE
	sprite.play("move")


# RECEBENDO DANO (chamado pelo ataque da cauda da Iara)
func take_damage(amount: int = 1) -> void:
	if _dead:
		return

	health.take_damage(amount)

	if _dead:
		return

	_hurt_timer = HIT_STAGGER

	# Recuo para longe da Iara
	if target != null and is_instance_valid(target):
		velocity = (global_position - target.global_position).normalized() * knockback_force

	if _stun_timer <= 0.0:
		sprite.play("hit")


# MORTE
func _on_died() -> void:
	_dead = true
	velocity = Vector2.ZERO
	remove_from_group("enemies")

	hitbox.set_deferred("monitoring", false)
	detection.set_deferred("monitoring", false)
	collision_shape.set_deferred("disabled", true)

	sprite.modulate = Color.WHITE
	sprite.play("explode")
	await sprite.animation_finished
	queue_free()
