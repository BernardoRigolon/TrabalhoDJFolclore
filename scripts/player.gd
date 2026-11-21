extends CharacterBody2D

const INVULN_DURATION: float = 0.8

@export var character: CharacterData

@onready var muzzle: Marker2D = $Muzzle
@onready var sprite: AnimatedSprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var health: Health = $Health

var facing: int = 1
var _speed: float = 100.0
var _jump_velocity: float = -270.0
var _invuln_timer: float = 0.0
var _muzzle_offset_x: float = 12.0
var _dead: bool = false

func _ready() -> void:
	add_to_group("player")
	
	
	if character != null:
		apply_character(character)
	else:
		_muzzle_offset_x = abs(muzzle.position.x)
		sprite.flip_h = facing < 0
		sprite.play("idle")
	health.died.connect(_on_died)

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

	muzzle.position = Vector2(_muzzle_offset_x * facing, data.muzzle_offset.y)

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

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = _jump_velocity

	var direction := Input.get_axis("move_left", "move_right")
	if direction != 0.0:
		velocity.x = direction * _speed
		facing = 1 if direction > 0.0 else -1
		sprite.flip_h = facing < 0
		muzzle.position.x = _muzzle_offset_x * facing
	else:
		velocity.x = move_toward(velocity.x, 0.0, _speed)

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

func take_damage(amount: int) -> void:
	if _dead or _invuln_timer > 0.0:
		return
	_invuln_timer = INVULN_DURATION
	velocity.y = -120.0
	velocity.x = -facing * 60.0
	health.take_damage(amount)

func _on_died() -> void:
	_dead = true
	visible = false
	set_physics_process(false)
