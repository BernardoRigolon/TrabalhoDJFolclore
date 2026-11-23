extends CharacterBody2D
signal defeated

const HIT_STAGGER: float = 0.08
const SHOOT_WINDUP: float = 0.05    # tempo de "carregamento" antes do tiro
const SHOOT_RECOVER: float = 0.3    # tempo parado depois do tiro
const INVULN_DURATION: float = 0.4
const STUN_TINT: Color = Color(0.6, 0.8, 1.0)

@export var torpedo_scene: PackedScene
@export var max_health: int = 40
@export var speed: float = 38.0
@export var acceleration: float = 90.0
@export var friction: float = 80.0
@export var knockback_force: float = 25.0

@export_group("Tiro")
@export var torpedo_damage: int = 1
@export var torpedo_speed: float = 110.0
@export var shoot_cooldown: float = 4.5
@export var shoot_range: float = 240.0
@export var keep_distance: float = 80.0   # mantém essa distância e fica atirando

@export_group("Fase 2 (fúria)")
@export_range(0.0, 1.0) var enrage_threshold: float = 0.5   # % de vida
@export var enrage_speed_mult: float = 1.4
@export var enrage_cooldown_mult: float = 0.6
@export var enrage_burst: int = 3                             # torpedos por rajada
@export var enrage_spread: float = 0.25                       # abertura em radianos
@export var enrage_homing: float = 1.2                        # guiamento dos torpedos

@export_group("Comportamento")
@export_range(0.0, 1.0) var stun_resistance: float = 0.6     # 0.6 = canto dura 40%
@export var only_in_water: bool = true
@export var lose_target: bool = false      # false = depois de ver a Iara, nunca desiste
@export var bob_amplitude: float = 3.0
@export var bob_speed: float = 2.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var health: Health = $Health
@onready var muzzle: Marker2D = $Muzzle
@onready var detection: Area2D = $DetectionArea
@onready var hitbox: Area2D = $HitBox
@onready var water_detector: Area2D = get_node_or_null("WaterDetector")

var facing: int = 1
var target: Node2D = null

var _muzzle_offset_x: float = 28.0
var _dead: bool = false
var _enraged: bool = false
var _shooting: bool = false
var _hurt_timer: float = 0.0
var _stun_timer: float = 0.0
var _invuln_timer: float = 0.0
var _som_dano: AudioStreamPlayer
var _som_tiro: AudioStreamPlayer
var _shoot_timer: float = 1.5     # primeiro tiro um pouco depois de ver a Iara
var _in_water: bool = true
var _time: float = 0.0


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("boss")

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
		# Já nasce dentro da água? Confere as áreas sobrepostas.
		await get_tree().physics_frame
		for a in water_detector.get_overlapping_areas():
			if a.is_in_group("water"):
				_in_water = true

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
		if _hurt_timer <= 0.0 and _stun_timer <= 0.0 and not _shooting:
			sprite.play("move")

	var move_speed: float = speed * (enrage_speed_mult if _enraged else 1.0)

	if _stun_timer > 0.0:
		# Paralisado pelo canto da Iara
		_stun_timer -= delta
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		if _stun_timer <= 0.0:
			_end_stun()

	elif _hurt_timer > 0.0:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	elif only_in_water and not _in_water:
		velocity += get_gravity() * delta

	elif target != null and is_instance_valid(target):
		var to_target: Vector2 = target.global_position - global_position
		var dist: float = to_target.length()
		_face(to_target.x)

		if _shooting:
			# Parado enquanto carrega o tiro (dá tempo da Iara reagir)
			velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		else:
			var desired: Vector2
			if dist > keep_distance:
				desired = to_target.normalized() * move_speed
			else:
				# Perto o bastante: só ajusta a altura e atira
				desired = Vector2(0.0, clampf(to_target.y, -1.0, 1.0) * move_speed * 0.5)
			velocity = velocity.move_toward(desired, acceleration * delta)

			if _shoot_timer <= 0.0 and dist <= shoot_range:
				_start_shoot()

	else:
		# Sem alvo: balança suavemente no lugar
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.y = cos(_time * bob_speed) * bob_amplitude * bob_speed

	move_and_slide()


func _face(dir_x: float) -> void:
	if absf(dir_x) < 4.0:
		return

	facing = 1 if dir_x > 0.0 else -1
	sprite.flip_h = facing < 0
	muzzle.position.x = _muzzle_offset_x * facing


# TIRO
func _start_shoot() -> void:
	_shooting = true
	_shoot_timer = shoot_cooldown * (enrage_cooldown_mult if _enraged else 1.0)
	sprite.play("shoot")

	await get_tree().create_timer(SHOOT_WINDUP).timeout
	if _dead:
		return

	# Foi paralisado durante o carregamento: cancela o tiro
	if _stun_timer > 0.0:
		_shooting = false
		return

	_fire()

	await get_tree().create_timer(SHOOT_RECOVER).timeout
	if _dead:
		return

	_shooting = false
	if _stun_timer <= 0.0 and _hurt_timer <= 0.0:
		sprite.play("move")


func _fire() -> void:
	if torpedo_scene == null:
		push_warning("Boss: torpedo_scene não foi atribuída no Inspetor.")
		return
	if target == null or not is_instance_valid(target):
		return

	if _som_tiro != null and _som_tiro.stream != null:
		_som_tiro.play()

	var base_dir: Vector2 = (target.global_position - muzzle.global_position).normalized()
	var shots: int = enrage_burst if _enraged else 1

	for i in shots:
		var angle: float = (float(i) - float(shots - 1) / 2.0) * enrage_spread

		var torpedo = torpedo_scene.instantiate()
		torpedo.direction = base_dir.rotated(angle)
		torpedo.speed = torpedo_speed
		torpedo.damage = torpedo_damage

		if _enraged:
			torpedo.target = target
			torpedo.homing_turn_rate = enrage_homing

		get_parent().add_child(torpedo)
		torpedo.global_position = muzzle.global_position


# DETECÇÃO DO PLAYER
func _on_detection_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		target = body


func _on_detection_exited(body: Node2D) -> void:
	if lose_target and body == target:
		target = null


# ENTRADA E SAÍDA DA ÁGUA
func _on_water_entered(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = true
		velocity.y = 0.0


func _on_water_exited(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = false


# CANTO DA IARA (o chefe resiste: a paralisia dura menos)
func apply_stun(duration: float) -> void:
	if _dead:
		return

	_stun_timer = maxf(_stun_timer, duration * (1.0 - stun_resistance))
	sprite.modulate = STUN_TINT
	sprite.pause()


func _end_stun() -> void:
	sprite.modulate = Color.WHITE
	_shooting = false
	sprite.play("move")


# RECEBENDO DANO (ataque da cauda da Iara)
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
	_check_enrage()
	_hurt_timer = HIT_STAGGER

	# Recuo pequeno: o chefe é pesado
	if target != null and is_instance_valid(target):
		velocity += (global_position - target.global_position).normalized() * knockback_force

	if _stun_timer <= 0.0 and not _shooting:
		sprite.play("hit")


func _check_enrage() -> void:
	if _enraged:
		return

	if float(health.current) <= float(max_health) * enrage_threshold:
		_enraged = true
		sprite.speed_scale = 1.4


# MORTE
func _on_died() -> void:
	_dead = true
	_shooting = false
	_invuln_timer = 0.0
	sprite.visible = true
	velocity = Vector2.ZERO
	remove_from_group("enemies")

	hitbox.set_deferred("monitoring", false)
	detection.set_deferred("monitoring", false)
	collision_shape.set_deferred("disabled", true)

	sprite.speed_scale = 1.0
	sprite.modulate = Color.WHITE
	sprite.play("explode")
	await sprite.animation_finished

	defeated.emit()
	queue_free()
