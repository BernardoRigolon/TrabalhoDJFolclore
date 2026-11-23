extends CharacterBody2D

const INVULN_DURATION: float = 0.8
const SING_STUN_DURATION: float = 2.5
const SING_COOLDOWN: float = 1.0
const WATER_SINK_SPEED: float = 400.0
@export var character: CharacterData
@export var attack_damage: int = 1
@export var altura_morte: float = 450.0
@export var invert_horizontal_movement: bool = false

@export_group("Tela de Game Over")
@export var cena_game_over: String = "res://scenes/game_over.tscn"
@export var delay_game_over: float = 1.0

@onready var muzzle: Marker2D = $Muzzle
@onready var sprite: AnimatedSprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var health: Health = $Health
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D

var facing: int = 1
var _speed: float = 100.0
var _jump_velocity: float = -270.0
var _invuln_timer: float = 0.0
var _muzzle_offset_x: float = 12.0
var _attack_hitbox_offset_x: float = 99.0
var _attacking: bool = false
var _ataque_na_fila: bool = false
var _ataque_id: int = 0
var _ignorando_fim_ataque: bool = false
var _ataque_atingiu: Array[int] = []
var _attack_time: float = 0.0
var _attack_limit: float = 0.5
var _dead: bool = false
var _hurting: bool = false
var _hurt_time: float = 0.0
var _hurt_limit: float = 0.4
var _singing: bool = false
var _in_water: bool = false
var _sing_cooldown_timer: float = 0.0
var _som_lanca: AudioStreamPlayer
var _som_soco: AudioStreamPlayer
var _som_dano: AudioStreamPlayer
var sing_area: Area2D
var water_detector: Area2D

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

	_som_lanca = AudioStreamPlayer.new()
	_som_lanca.stream = load("res://assets/sfx/spear_thrust.mp3")
	add_child(_som_lanca)

	_som_soco = AudioStreamPlayer.new()
	_som_soco.stream = load("res://assets/sfx/melee_punch.mp3")
	add_child(_som_soco)

	_som_dano = AudioStreamPlayer.new()
	_som_dano.stream = load("res://assets/sfx/hurt.mp3")
	add_child(_som_dano)

	sing_area = get_node_or_null("SingArea")
	water_detector = get_node_or_null("WaterDetector")
	if water_detector != null:
		water_detector.area_entered.connect(_on_water_entered)
		water_detector.area_exited.connect(_on_water_exited)

	health.died.connect(_on_died)
	sprite.animation_finished.connect(_on_sprite_animation_finished)
	sprite.frame_changed.connect(_on_sprite_frame_changed)
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)

func apply_character(data: CharacterData) -> void:
	character = data
	invert_horizontal_movement = data.invert_horizontal_movement or data.id == &"curupira" or data.id == "curupira"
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

	muzzle.position = Vector2(_muzzle_offset_x * facing, data.muzzle_offset.y)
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

	if _invuln_timer > 0.0:
		_invuln_timer -= delta
		sprite.visible = int(_invuln_timer * 15.0) % 2 == 0
		if _invuln_timer <= 0.0:
			sprite.visible = true

	if _sing_cooldown_timer > 0.0:
		_sing_cooldown_timer -= delta

	if not is_on_floor() and not _in_water:
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("jump"):
		if is_on_floor() and not _in_water and not _attacking and not _singing:
			velocity.y = _jump_velocity

	if Input.is_action_just_pressed("attack"):
		_start_attack()

	if sing_area != null and Input.is_action_just_pressed("sing"):
		_start_sing()

	if _hurting:
		_hurt_time += delta
		var hit_parou := sprite.animation == &"hit" and not sprite.is_playing() and _hurt_time > 0.05
		if hit_parou or _hurt_time >= _hurt_limit:
			_encerrar_dano()

	if _attacking:
		_attack_time += delta
		var animacao_parou := sprite.animation == &"attack" and not sprite.is_playing() and _attack_time > 0.05
		if animacao_parou or _attack_time >= _attack_limit:
			_encerrar_ataque(_ataque_id)

	var is_inverted: bool = invert_horizontal_movement or (character != null and (character.id == &"curupira" or character.id == "curupira" or character.invert_horizontal_movement))
	var raw_direction := Input.get_axis("move_left", "move_right")
	var direction := -raw_direction if is_inverted else raw_direction
	if _in_water:
		velocity.y = move_toward(velocity.y, WATER_SINK_SPEED, 100.0 * delta)
		if not _attacking and not _singing:
			if Input.is_action_pressed("move_down"):
				velocity.y = _speed
			elif Input.is_action_pressed("move_up") or Input.is_action_pressed("jump"):
				velocity.y = -_speed

	if direction != 0.0 and not _attacking and not _singing:
		velocity.x = direction * _speed
		facing = 1 if direction > 0.0 else -1
		sprite.flip_h = facing < 0
		muzzle.position.x = _muzzle_offset_x * facing
		attack_shape.position.x = _attack_hitbox_offset_x * facing
	else:
		velocity.x = move_toward(velocity.x, 0.0, _speed)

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
	

	if position.y > altura_morte:
		health.take_damage(health.current)

func _start_attack() -> void:
	if _singing or _dead or _hurting:
		return
	if _attacking:
		_ataque_na_fila = true
		return
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(&"attack"):
		return
	_attacking = true
	_ataque_id += 1
	_attack_time = 0.0
	_ataque_atingiu.clear()
	_attack_limit = _duracao_animacao(&"attack") + 0.05
	_tocar_ataque()
	if character == null or character.projectile_scene == null:
		if _eh_iara():
			attack_shape.disabled = true
		else:
			_liberar_golpe_corpo()

func _tocar_ataque() -> void:
	_ignorando_fim_ataque = true
	_tocar_animacao(&"attack")
	_ignorando_fim_ataque = false

func _tocar_animacao(nome: StringName) -> void:
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(nome):
		return
	if sprite.animation == nome:
		var troca := &"idle" if sprite.sprite_frames.has_animation(&"idle") else &"walk"
		if troca != nome and sprite.sprite_frames.has_animation(troca):
			sprite.animation = troca
	sprite.play(nome)
	sprite.frame = 0
	sprite.frame_progress = 0.0

func _varrer_golpe() -> void:
	await get_tree().physics_frame
	if not _attacking or attack_shape.disabled:
		return
	for body in attack_hitbox.get_overlapping_bodies():
		_aplicar_golpe(body)

func _aplicar_golpe(body: Node2D) -> void:
	if body == null or not is_instance_valid(body) or not body.has_method("take_damage"):
		return
	var id := body.get_instance_id()
	if id in _ataque_atingiu:
		return
	_ataque_atingiu.append(id)
	body.take_damage(attack_damage)
		
func _shoot_projectile() -> void:
	var proj = character.projectile_scene.instantiate()
	get_parent().add_child(proj)
	proj.global_position = muzzle.global_position
	proj.direcao = facing
	proj.lancador = self
	if _som_lanca != null and _som_lanca.stream != null:
		_som_lanca.play()

func _duracao_animacao(nome: StringName) -> float:
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(nome):
		return 0.4
	var frames := sprite.sprite_frames
	var total := 0.0
	var quantidade := frames.get_frame_count(nome)
	for i in quantidade:
		total += frames.get_frame_duration(nome, i)
	var velocidade := frames.get_animation_speed(nome) * sprite.speed_scale
	if velocidade <= 0.0:
		return 0.4
	return total / velocidade

func _encerrar_ataque(id: int) -> void:
	if id != _ataque_id or not _attacking:
		return
	_attacking = false
	attack_shape.disabled = true
	if _ataque_na_fila and not _dead and not _singing and not _hurting:
		_ataque_na_fila = false
		_start_attack()
	else:
		_ataque_na_fila = false

func _start_sing() -> void:
	if sing_area == null or _singing or _attacking or _dead or _hurting:
		return
	if _sing_cooldown_timer > 0.0:
		return
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(&"sing"):
		return
	_singing = true
	_sing_cooldown_timer = SING_COOLDOWN
	velocity.x = 0.0
	sprite.play(&"sing")
	await get_tree().physics_frame
	if _dead or sing_area == null:
		return
	for enemy in sing_area.get_overlapping_bodies():
		if enemy == self:
			continue
		if enemy.is_in_group("enemies") and enemy.has_method("apply_stun"):
			enemy.apply_stun(SING_STUN_DURATION)

func _on_water_entered(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = true
		velocity.y = 0.0
		if not _attacking and not _singing and not _hurting:
			sprite.play(&"walk")

func _on_water_exited(area: Area2D) -> void:
	if area.is_in_group("water"):
		_in_water = false

func _on_sprite_animation_finished() -> void:
	if _ignorando_fim_ataque:
		return
	if _hurting:
		if sprite.animation == &"hit" and _hurt_time > 0.05:
			_encerrar_dano()
		return
	if sprite.animation == &"attack" and _attack_time > 0.05:
		_encerrar_ataque(_ataque_id)
	elif sprite.animation == &"sing":
		_singing = false
		_voltar_animacao()
		
func _on_sprite_frame_changed() -> void:
	if not _attacking:
		return
	if sprite.animation != &"attack":
		return
	var ultimo := sprite.sprite_frames.get_frame_count(&"attack") - 1
	if sprite.frame != ultimo:
		return
	if _eh_iara():
		_liberar_golpe_corpo()
		return
	if character == null or character.projectile_scene == null:
		return
	_shoot_projectile()

func _eh_iara() -> bool:
	if sing_area != null:
		return true
	if character == null:
		return false
	if character.id == &"iara" or str(character.id) == "iara":
		return true
	return character.display_name == "Iara"

func _liberar_golpe_corpo() -> void:
	attack_shape.disabled = false
	_varrer_golpe()
	if _som_soco != null and _som_soco.stream != null:
		_som_soco.play()
		
func _on_attack_hitbox_body_entered(body: Node2D) -> void:
	_aplicar_golpe(body)

func take_damage(amount: int) -> void:
	if _dead or _invuln_timer > 0.0:
		return
	_invuln_timer = INVULN_DURATION
	_hurting = true
	_hurt_time = 0.0
	_hurt_limit = _duracao_animacao(&"hit") + 0.05
	_attacking = false
	_ataque_na_fila = false
	_ataque_id += 1
	_singing = false
	attack_shape.disabled = true
	velocity.y = -120.0
	velocity.x = -facing * 60.0
	_tocar_animacao(&"hit")
	if _som_dano != null and _som_dano.stream != null:
		_som_dano.play()
	health.take_damage(amount)
	
func _encerrar_dano() -> void:
	if not _hurting:
		return
	_hurting = false
	_voltar_animacao()

func _voltar_animacao() -> void:
	if _dead or _attacking or _singing or _hurting:
		return
	if _in_water:
		sprite.play(&"walk")
	elif not is_on_floor():
		sprite.play(&"jump" if velocity.y < 0.0 else &"fall")
	elif Input.get_axis("move_left", "move_right") != 0.0:
		sprite.play(&"walk")
	else:
		sprite.play(&"idle")

func _on_died() -> void:
	_dead = true
	visible = false
	set_physics_process(false)
	attack_shape.set_deferred("disabled", true)
	_finalizar_game_over()

func _finalizar_game_over() -> void:
	await get_tree().create_timer(delay_game_over).timeout
	if cena_game_over != "" and ResourceLoader.exists(cena_game_over):
		get_tree().change_scene_to_file(cena_game_over)
