extends CharacterBody2D

enum DirecaoInicial {
	DIREITA = 1,
	ESQUERDA = -1
}

@export var direcao_inicial: DirecaoInicial = DirecaoInicial.DIREITA
@export var velocidade: float = 60.0
@export var gravidade: float = 980.0
@export var cena_machado: PackedScene
@export var max_health: int = 1

var direcao: int = 1
var atacando: bool = false
var _health: int = 3
var _dead: bool = false
var _contador_ataques: int = 0

const INVULN_DURATION: float = 0.4
var _invuln_timer: float = 0.0

@onready var sprite = $Sprite2D
@onready var ponto_tiro = $PontoTiro
@onready var timer = $Timer

var _som_dano: AudioStreamPlayer

func _ready():
	direcao = direcao_inicial
	_health = max_health
	add_to_group("enemy")
	sprite.flip_h = direcao < 0
	ponto_tiro.position.x = abs(ponto_tiro.position.x) * direcao
	sprite.play("run")
	timer.stop()
	timer.one_shot = true
	timer.start()

	_som_dano = AudioStreamPlayer.new()
	_som_dano.stream = load("res://assets/sfx/punch.mp3")
	add_child(_som_dano)

func _physics_process(delta):
	if _invuln_timer > 0.0:
		_invuln_timer -= delta
		sprite.visible = int(_invuln_timer * 15.0) % 2 == 0
		if _invuln_timer <= 0.0:
			sprite.visible = true
	if _dead:
		return
	if not is_on_floor():
		velocity.y += gravidade * delta
	else:
		velocity.y = 0

	if atacando:
		velocity.x = 0
	else:
		velocity.x = velocidade * direcao
		sprite.flip_h = direcao < 0
		ponto_tiro.position.x = abs(ponto_tiro.position.x) * direcao
		if sprite.animation != "run" and sprite.animation != "hit":
			sprite.play("run")

	move_and_slide()

func take_damage(amount: int) -> void:
	if _dead or _invuln_timer > 0.0:
		return

	_health -= amount
	atacando = false
	velocity.x = 0
	_invuln_timer = INVULN_DURATION
	sprite.play("hit")
	if _som_dano != null and _som_dano.stream != null:
		_som_dano.play()

	if _health <= 0:
		_dead = true
		timer.stop()		
func _on_timer_timeout():
	if atacando or _dead:
		return

	atacando = true
	velocity.x = 0
	sprite.play("attack")
	atirar_machado()

func atirar_machado():
	if cena_machado == null:
		print("ERRO: cena do machado não foi configurada!")
		return

	var machado = cena_machado.instantiate()
	get_parent().add_child(machado)
	machado.global_position = ponto_tiro.global_position
	machado.direcao = direcao
	machado.lancador = self

func _on_sprite_2d_animation_finished():
	if sprite.animation == "attack":
		atacando = false
		if not _dead:
			_contador_ataques += 1
			if _contador_ataques >= 2:
				direcao *= -1
				_contador_ataques = 0
			sprite.play("run")
			timer.start()
	elif sprite.animation == "hit":
		if _dead:
			queue_free()
		else:
			sprite.play("run")
