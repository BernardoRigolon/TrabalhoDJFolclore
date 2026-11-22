extends CharacterBody2D

const INVULN_DURATION: float = 0.8

@export var character: CharacterData
@export var attack_damage: int = 1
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
var _dead: bool = false
var _hurting: bool = false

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

	if not is_on_floor():
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("jump") and is_on_floor() and not _attacking:
		velocity.y = _jump_velocity

	if Input.is_action_just_pressed("attack"):
		_start_attack()

	var is_inverted: bool = invert_horizontal_movement or (character != null and (character.id == &"curupira" or character.id == "curupira" or character.invert_horizontal_movement))
	var raw_direction := Input.get_axis("move_left", "move_right")
	var direction := -raw_direction if is_inverted else raw_direction
	if direction != 0.0 and not _attacking:
		velocity.x = direction * _speed
		facing = 1 if direction > 0.0 else -1
		sprite.flip_h = facing < 0
		muzzle.position.x = _muzzle_offset_x * facing
		attack_shape.position.x = _attack_hitbox_offset_x * facing
	else:
		velocity.x = move_toward(velocity.x, 0.0, _speed)

	if not _attacking and not _hurting:
		if not is_on_floor():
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
	

	if position.y > 450.0:
		health.take_damage(health.current)

func _start_attack() -> void:
	if _attacking or _dead:
		return
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(&"attack"):
		return
	_attacking = true
	sprite.play("attack")
	if character == null or character.projectile_scene == null:
		attack_shape.disabled = false
		
func _shoot_projectile() -> void:
	var proj = character.projectile_scene.instantiate()
	get_parent().add_child(proj)
	proj.global_position = muzzle.global_position
	proj.direcao = facing
	proj.lancador = self

func _on_sprite_animation_finished() -> void:
	if sprite.animation == &"attack":
		_attacking = false
		attack_shape.disabled = true
	elif sprite.animation == &"hit":
		_hurting = false
		
func _on_sprite_frame_changed() -> void:
	if not _attacking:
		return
	if sprite.animation != &"attack":
		return
	if character == null or character.projectile_scene == null:
		return
	var ultimo := sprite.sprite_frames.get_frame_count(&"attack") - 1
	if sprite.frame == ultimo:
		_shoot_projectile()
		
func _on_attack_hitbox_body_entered(body: Node2D) -> void:
	if body.has_method("take_damage"):
		body.take_damage(attack_damage)

func take_damage(amount: int) -> void:
	if _dead or _invuln_timer > 0.0:
		return
	_invuln_timer = INVULN_DURATION
	_hurting = true
	_attacking = false
	attack_shape.disabled = true
	velocity.y = -120.0
	velocity.x = -facing * 60.0
	sprite.play("hit")
	health.take_damage(amount)
	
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
