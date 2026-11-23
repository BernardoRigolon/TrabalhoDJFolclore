extends CharacterBody2D
## Submarino inimigo. Dano só pelo torpedo; a Iara desvia e acerta de perto.
## Compatível com o código da Iara: grupo "enemies", take_damage(), apply_stun() e Health.

const HIT_STAGGER: float = 0.15
const SHOOT_WINDUP: float = 0.35
const INVULN_DURATION: float = 0.4
const STUN_TINT: Color = Color(0.6, 0.8, 1.0)

@export var torpedo_scene: PackedScene
@export var speed: float = 50.0
@export var acceleration: float = 120.0
@export var friction: float = 80.0
@export var max_health: int = 3
@export var knockback_force: float = 90.0
@export var only_in_water: bool = true   # fora da água ele cai e para de perseguir
@export var bob_amplitude: float = 3.0
@export var bob_speed: float = 3.0

@export_group("Tiro")
@export var torpedo_damage: int = 1
@export var torpedo_speed: float = 220.0
@export var shoot_cooldown: float = 3.2
@export var shoot_range: float = 480.0
@export var keep_distance: float = 240.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var health: Health = $Health
@onready var muzzle: Marker2D = $Muzzle
@onready var detection: Area2D = $DetectionArea
@onready var hitbox: Area2D = $HitBox
@onready var water_detector: Area2D = get_node_or_null("WaterDetector")

var target: Node2D = null

var _muzzle_offset_x: float = 20.0
var _dead: bool = false
var _shooting: bool = false
var _hurt_timer: float = 0.0
var _stun_timer: float = 0.0
var _invuln_timer: float = 0.0
var _som_dano: AudioStreamPlayer
var _som_tiro: AudioStreamPlayer
var _shoot_timer: float = 0.8
var _in_water: bool = true
var _time: float = 0.0

@export_group("Limites")
@export var use_surface_limit: bool = true
@export var surface_y: float = 5.0   # altura máxima (posição Y global); acima disso ele não passa


func _ready() -> void:
	print("submarino pronto | grupos: ", get_groups())
	# A Iara só afeta corpos deste grupo (ataque da cauda e canto)
	add_to_group("enemies")
	_muzzle_offset_x = absf(muzzle.position.x)
	hitbox.monitoring = false

	_som_dano = AudioStreamPlayer.new()
	_som_dano.stream = load("res://assets/sfx/punch.mp3")
	add_child(_som_dano)

	_som_tiro = AudioStreamPlayer.new()
	_som_tiro.stream = load("res://assets/sfx/submarine_shot.mp3")
	add_child(_som_tiro)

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
	_shoot_timer -= delta

	if _invuln_timer > 0.0:
		_invuln_timer -= delta
		sprite.visible = int(_invuln_timer * 15.0) % 2 == 0
		if _invuln_timer <= 0.0:
			sprite.visible = true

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
		var to_target: Vector2 = target.global_position - global_position
		var dist: float = to_target.length()
		_face(to_target.x)

		if _shooting:
			velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		elif dist > keep_distance:
			velocity = velocity.move_toward(to_target.normalized() * speed, acceleration * delta)
		else:
			# Para longe o bastante para a Iara fechar a distância e bater
			velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
			if absf(to_target.y) > 8.0:
				velocity.y = move_toward(velocity.y, signf(to_target.y) * speed * 0.45, acceleration * delta)

		if _shoot_timer <= 0.0 and not _shooting and dist <= shoot_range:
			_start_shoot()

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


func _face(dir_x: float) -> void:
	if absf(dir_x) < 4.0:
		return
	var facing := 1 if dir_x > 0.0 else -1
	sprite.flip_h = facing < 0
	muzzle.position.x = _muzzle_offset_x * facing


func _start_shoot() -> void:
	_shooting = true
	_shoot_timer = shoot_cooldown

	await get_tree().create_timer(SHOOT_WINDUP).timeout
	if _dead:
		return
	if _stun_timer > 0.0:
		_shooting = false
		return

	_fire()
	_shooting = false


func _fire() -> void:
	if torpedo_scene == null or target == null or not is_instance_valid(target):
		return

	var torpedo := torpedo_scene.instantiate()
	torpedo.direction = (target.global_position - muzzle.global_position).normalized()
	torpedo.speed = torpedo_speed
	torpedo.damage = torpedo_damage
	get_parent().add_child(torpedo)
	torpedo.global_position = muzzle.global_position
	if _som_tiro != null and _som_tiro.stream != null:
		_som_tiro.play()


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
	if _dead or _invuln_timer > 0.0:
		return

	health.take_damage(amount)
	if _som_dano != null and _som_dano.stream != null:
		_som_dano.play()

	if _dead:
		_invuln_timer = 0.0
		sprite.visible = true
		return

	_invuln_timer = INVULN_DURATION
	_hurt_timer = HIT_STAGGER

	# Recuo para longe da Iara
	if target != null and is_instance_valid(target):
		velocity = (global_position - target.global_position).normalized() * knockback_force

	if _stun_timer <= 0.0:
		sprite.play("hit")


# MORTE
func _on_died() -> void:
	_dead = true
	_invuln_timer = 0.0
	sprite.visible = true
	velocity = Vector2.ZERO
	remove_from_group("enemies")

	_shooting = false
	hitbox.set_deferred("monitoring", false)
	detection.set_deferred("monitoring", false)
	collision_shape.set_deferred("disabled", true)

	sprite.modulate = Color.WHITE
	sprite.play("explode")
	await sprite.animation_finished
	queue_free()
