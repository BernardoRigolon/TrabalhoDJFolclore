extends CharacterBody2D

@export var velocidade: float = 60.0
@export var gravidade: float = 980.0
@export var cena_machado: PackedScene

var direcao: int = 1
var atacando: bool = false

@onready var sprite = $Sprite2D
@onready var ponto_tiro = $PontoTiro
@onready var timer = $Timer


func _ready():
	sprite.play("run")

	timer.stop()
	timer.one_shot = true

	# Iniciar o intervalo para o primeiro ataque
	timer.start()

	print("Inimigo inicializado")


func _physics_process(delta):
	# Gravidade
	if not is_on_floor():
		velocity.y += gravidade * delta
	else:
		velocity.y = 0

	# Movimento
	if atacando:
		velocity.x = 0
	else:
		velocity.x = velocidade * direcao

		sprite.flip_h = direcao < 0
		ponto_tiro.position.x = abs(ponto_tiro.position.x) * direcao

		if sprite.animation != "run":
			sprite.play("run")

	move_and_slide()

	# Virar ao bater em parede
	if is_on_wall() and not atacando:
		direcao *= -1


func _on_timer_timeout():
	if atacando:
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
		sprite.play("run")

		timer.start()
