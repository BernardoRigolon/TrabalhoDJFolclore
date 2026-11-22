
extends CharacterBody2D

const INVULN_DURATION: float = 0.8
const SING_STUN_DURATION: float = 2.5
const SING_COOLDOWN: float = 1.0
const WATER_SINK_SPEED: float = 400.0
const WATER_SWIM_SPEED: float = 90.0
const WATER_JUMP_VELOCITY: float = -170.0

@export var character: CharacterData
@export var attack_damage: int = 1

@export_group("Tela de Game Over")
@export var cena_game_over: String = "res://scenes/game_over.tscn"
@export var delay_game_over: float = 1.0

@onready var muzzle: Marker2D = $Muzzle
@onready var sprite: AnimatedSprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var health: Health = $Health
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var sing_area: Area2D = $SingArea
@onready var water_detector: Area2D = $WaterDetector

var facing: int = 1
var _speed: float = 100.0
var _jump_velocity: float = -270.0
var _invuln_timer: float = 0.0
var _muzzle_offset_x: float = 12.0
var _attack_hitbox_offset_x: float = 99.0

var _attacking: bool = false
var _singing: bool = false
var _dead: bool = false
var _hurting: bool = false
var _in_water: bool = false

var _sing_cooldown_timer: float = 0.0


func _ready() -> void:
	add_to_group("player")

	_attack_hitbox_offset_x = abs(attack_shape.position.x)

	attack_shape.disabled = true

	if character != null:
		apply_character(character)
	else:
		_muzzle_offset_x = abs(muzzle.position.x)
		sprite.flip_h = facing < 0
		sprite.play("idle")

	health.died.connect(_on_died)
	sprite.animation_finished.connect(_on_sprite_animation_finished)
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)

	water_detector.area_entered.connect(_on_water_entered)
	water_detector.area_exited.connect(_on_water_exited)


func apply_character(data: CharacterData) -> void:
	character = data
	_speed = data.speed
	_jump_velocity = data.jump_velocity
	facing = data.default_facing

	_muzzle_offset_x = abs(data.muzzle_offset.x)

	sprite.scale = Vector2(data.node_scale, data.node_scale)
	collision_shape.scale = Vector2(data.node_scale, data.node_scale)

	if data.sprite_frames != null:
		sprite.sprite_frames = data.sprite_frames

	sprite.position = data.sprite_offset
	sprite.flip_h = facing < 0
	sprite.play("idle")

	muzzle.position = Vector2(
		_muzzle_offset_x * facing,
		data.muzzle_offset.y
	)

	attack_shape.position.x = _attack_hitbox_offset_x * facing

	var shape := RectangleShape2D.new()
	shape.size = data.collision_size

	collision_shape.shape = shape
	collision_shape.position = data.collision_offset

	health.max_health = data.max_health
	health.current = data.max_health
	health.changed.emit(health.current, health.max_health)


func _physics_process(delta: float) -> void:
	if _dead:
		return

	# Temporizador de invulnerabilidade
	if _invuln_timer > 0.0:
		_invuln_timer -= delta
		sprite.visible = int(_invuln_timer * 15.0) % 2 == 0

		if _invuln_timer <= 0.0:
			sprite.visible = true

	# Cooldown do canto
	if _sing_cooldown_timer > 0.0:
		_sing_cooldown_timer -= delta

		# Gravidade: na água, a Iara não cai normalmente
	if not is_on_floor() and not _in_water:
		velocity += get_gravity() * delta
	elif _in_water:
		velocity.y = move_toward(velocity.y, WATER_SINK_SPEED, 100.0 * delta)

	# Pulo normal ou nado infinito
	if Input.is_action_just_pressed("jump"):
		if _in_water and not _attacking and not _singing:
			velocity.y = WATER_JUMP_VELOCITY
		elif is_on_floor() and not _attacking and not _singing:
			velocity.y = _jump_velocity

	# Ataque com a cauda
	if Input.is_action_just_pressed("attack"):
		_start_attack()

	# Canto que paralisa inimigos
	if Input.is_action_just_pressed("sing"):
		_start_sing()

	# Movimentação horizontal
	var direction := Input.get_axis("move_left", "move_right")

	if direction != 0.0 and not _attacking and not _singing:
		velocity.x = direction * _speed

		facing = 1 if direction > 0.0 else -1
		sprite.flip_h = facing < 0

		muzzle.position.x = _muzzle_offset_x * facing
		attack_shape.position.x = _attack_hitbox_offset_x * facing
	else:
		velocity.x = move_toward(velocity.x, 0.0, _speed)

	# Controle das animações
	if not _attacking and not _singing and not _hurting:
		if _in_water:
			if sprite.animation != &"walk":
				sprite.play("walk")

		elif not is_on_floor():
			if velocity.y < 0.0:
				if sprite.animation != &"jump":
					sprite.play("jump")
			else:
				if sprite.animation != &"fall":
					sprite.play("fall")

		elif direction != 0.0:
			if sprite.animation != &"walk":
				sprite.play("walk")

		else:
			if sprite.animation != &"idle":
				sprite.play("idle")

	move_and_slide()

	if position.y > 280.0:
		health.take_damage(health.current)


# ATAQUE COM A CAUDA
func _start_attack() -> void:
	if _attacking or _singing or _dead:
		return

	_attacking = true
	sprite.play("attack")
	attack_shape.disabled = false


# CANTO DA IARA

func _start_sing() -> void:
	if _singing or _attacking or _dead or _hurting:
		return

	if _sing_cooldown_timer > 0.0:
		return

	_singing = true
	_sing_cooldown_timer = SING_COOLDOWN

	velocity.x = 0.0
	sprite.play("sing")

	# Aguarda a atualização das colisões
	await get_tree().physics_frame

	if _dead:
		return

	# Paralisa os inimigos próximos
	for enemy in sing_area.get_overlapping_bodies():
		if enemy == self:
			continue

		if enemy.is_in_group("enemies"):
			if enemy.has_method("apply_stun"):
				enemy.apply_stun(SING_STUN_DURATION)



# ENTRADA E SAÍDA DA ÁGUA
func _on_water_entered(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = true
		velocity.y = 0.0

		if not _attacking and not _singing:
			sprite.play("walk")


func _on_water_exited(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = false


# FINALIZAÇÃO DAS ANIMAÇÕES

func _on_sprite_animation_finished() -> void:
	if sprite.animation == &"attack":
		_attacking = false
		attack_shape.set_deferred("disabled", true)

	elif sprite.animation == &"sing":
		_singing = false

		if _in_water:
			sprite.play("walk")
		elif is_on_floor():
			sprite.play("idle")
		else:
			sprite.play("fall")

	elif sprite.animation == &"hit":
		_hurting = false


# COLISÃO DO ATAQUE
func _on_attack_hitbox_body_entered(body: Node2D) -> void:
	if body.is_in_group("enemies"):
		if body.has_method("take_damage"):
			body.take_damage(attack_damage)


# RECEBENDO DANO
func take_damage(amount: int) -> void:
	if _dead or _invuln_timer > 0.0:
		return

	_invuln_timer = INVULN_DURATION
	_hurting = true
	_attacking = false
	_singing = false

	velocity.y = -120.0
	velocity.x = -facing * 60.0

	sprite.play("hit")
	health.take_damage(amount)


# MORTE
func _on_died() -> void:
	_dead = true
	visible = false
	set_physics_process(false)
	_finalizar_game_over()

func _finalizar_game_over() -> void:
	await get_tree().create_timer(delay_game_over).timeout
	if cena_game_over != "" and ResourceLoader.exists(cena_game_over):
		get_tree().change_scene_to_file(cena_game_over)
