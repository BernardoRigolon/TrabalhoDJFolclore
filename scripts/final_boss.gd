extends CharacterBody2D

##
## SCRIPT DO FINAL BOSS - FASE 3
## 
## Comportamento:
## 1. Persegue o jogador continuamente pelo cenário.
## 2. Na fase normal, ataca corpo a corpo com a motosserra quando próximo.
## 3. Ao atingir 30% ou menos de vida, ativa o MODO EMERGÊNCIA:
##    - Troca o visual para o SpriteFrames de emergência.
##    - Torna-se mais rápido e com ataques mais fortes.
##    - Passa a atirar projéteis de fogo à distância (como o inimigo atirava machado)
##      além de expelir labaredas nos ataques próximos.
##

# ==============================================================================
# CONFIGURAÇÕES EXPORTADAS (Ajustáveis pelo Inspector da Godot Engine)
# ==============================================================================
@export_group("Movimentação")
@export var velocidade: float = 80.0                  # Velocidade normal de perseguição
@export var velocidade_emergencia: float = 125.0       # Velocidade aumentada no modo emergência
@export var gravidade: float = 980.0                  # Força da gravidade

@export_group("Combate - Corpo a Corpo")
@export var max_health: int = 10                      # Vida máxima do boss
@export var dano_motosserra: int = 1                  # Dano normal da motosserra
@export var dano_motosserra_emergencia: int = 2       # Dano aumentado no modo emergência
@export var distancia_ataque: float = 55.0            # Distância para iniciar ataque de perto
@export var alcance_corte: float = 70.0               # Alcance horizontal do golpe
@export var tempo_entre_ataques: float = 1.4          # Cooldown entre ataques normais
@export var tempo_entre_ataques_emergencia: float = 0.8 # Cooldown mais agressivo em emergência

@export_group("Modo Emergência & Fogo")
@export_range(0.05, 0.95, 0.05) var porcentagem_emergencia: float = 0.30 # 30% da vida restante
@export var sprite_frames_emergencia: SpriteFrames = preload("res://characters/emergency_final_boss.tres")
@export var cena_fogo: PackedScene = preload("res://scenes/fire.tscn")     # Projétil de fogo (estilo machado)
@export var tempo_tiro_fogo: float = 2.2              # Intervalo para atirar fogo à distância

@export_group("Tela Final de Vitória")
@export var cena_vitoria: String = "res://scenes/victory.tscn"            # Tela final "Você salvou a floresta"
@export var delay_tela_final: float = 1.6                                 # Pausa dramática antes da tela final

const INVULN_DURATION: float = 0.4                    # Duração do piscar ao levar dano

# ==============================================================================
# VARIÁVEIS INTERNAS DE ESTADO
# ==============================================================================
var direcao: int = 1                                  # 1 = Direita, -1 = Esquerda
var atacando: bool = false                            # Se está executando animação de ataque
var pode_atacar: bool = true                          # Se o cooldown de ataque corpo a corpo expirou
var modo_emergencia: bool = false                     # Se a fase de emergência já foi acionada
var _dano_aplicado: bool = false                      # Evita aplicar múltiplos danos num mesmo golpe
var _health: int = 10                                 # Vida atual
var _dead: bool = false                               # Se o boss foi derrotado
var _invuln_timer: float = 0.0                        # Temporizador da invulnerabilidade
var _timer_fogo_distancia: float = 0.0                # Temporizador para disparar fogo à distância

var player: Node2D = null                             # Referência em cache para o jogador

# ==============================================================================
# REFERÊNCIAS AOS NÓS
# ==============================================================================
@onready var sprite: AnimatedSprite2D = ($AnimatedSprite2D if has_node("AnimatedSprite2D") else $Sprite2D)
@onready var timer_cooldown: Timer = get_node_or_null("Timer")
@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")
@onready var ponto_tiro: Marker2D = get_node_or_null("PontoTiro")

var hitbox_motosserra: Area2D = null
var hitbox_shape: CollisionShape2D = null
var _som_dano: AudioStreamPlayer
var _som_motosserra: AudioStreamPlayer


func _ready() -> void:
	_health = max_health
	add_to_group("enemy")

	# Configura camadas de física 2D da Godot:
	# Layer 3 (bitmask 4) = Inimigo (para ser atingido pelos ataques do jogador)
	# Layer 1 + 2 (bitmask 1 + 2 = 3) = Colide com o mundo e com o jogador
	collision_layer = 4
	collision_mask = 3

	# Conecta e configura os sinais de animação do sprite
	_configurar_sinais_sprite()

	# Configura o timer existente na cena para cooldown de ataques
	if timer_cooldown != null:
		timer_cooldown.one_shot = true
		timer_cooldown.wait_time = tempo_entre_ataques
		if not timer_cooldown.timeout.is_connected(_on_timer_timeout):
			timer_cooldown.timeout.connect(_on_timer_timeout)

	# Criação da hitbox da motosserra e localização inicial do jogador
	_configurar_hitbox_motosserra()
	_localizar_jogador()

	_som_dano = AudioStreamPlayer.new()
	_som_dano.stream = load("res://assets/sfx/boss_damage.mp3")
	add_child(_som_dano)

	_som_motosserra = AudioStreamPlayer.new()
	_som_motosserra.stream = load("res://assets/sfx/motosserra.mp3")
	add_child(_som_motosserra)

	if sprite != null:
		sprite.play("idle")


# ------------------------------------------------------------------------------
# Configuração das conexões de sinal do AnimatedSprite2D
# ------------------------------------------------------------------------------
func _configurar_sinais_sprite() -> void:
	if sprite == null:
		return

	# Garante que as animações de ataque e hit não fiquem em loop infinito
	if sprite.sprite_frames != null:
		if sprite.sprite_frames.has_animation("attack"):
			sprite.sprite_frames.set_animation_loop("attack", false)
		if sprite.sprite_frames.has_animation("hit"):
			sprite.sprite_frames.set_animation_loop("hit", false)

	if not sprite.animation_finished.is_connected(_on_sprite_animation_finished):
		sprite.animation_finished.connect(_on_sprite_animation_finished)
	if not sprite.frame_changed.is_connected(_on_sprite_frame_changed):
		sprite.frame_changed.connect(_on_sprite_frame_changed)


# ------------------------------------------------------------------------------
# Hitbox física para o golpe com a motosserra (na camada do Player)
# ------------------------------------------------------------------------------
func _configurar_hitbox_motosserra() -> void:
	hitbox_motosserra = get_node_or_null("HitboxMotosserra") as Area2D
	if hitbox_motosserra == null:
		hitbox_motosserra = Area2D.new()
		hitbox_motosserra.name = "HitboxMotosserra"
		add_child(hitbox_motosserra)

		hitbox_shape = CollisionShape2D.new()
		var shape = RectangleShape2D.new()
		shape.size = Vector2(90, 110)
		hitbox_shape.shape = shape
		hitbox_shape.position = Vector2(60, 0)
		hitbox_motosserra.add_child(hitbox_shape)
	else:
		hitbox_shape = hitbox_motosserra.get_node_or_null("CollisionShape2D")

	# Layer 0 (não é alvo) e Mask 2 (detecta o jogador)
	hitbox_motosserra.collision_layer = 0
	hitbox_motosserra.collision_mask = 2
	hitbox_motosserra.monitoring = false
	if not hitbox_motosserra.body_entered.is_connected(_on_hitbox_body_entered):
		hitbox_motosserra.body_entered.connect(_on_hitbox_body_entered)


# ------------------------------------------------------------------------------
# Busca dinâmica pelo nó do jogador através do grupo "player"
# ------------------------------------------------------------------------------
func _localizar_jogador() -> Node2D:
	if player != null and is_instance_valid(player):
		return player
	var jogadores = get_tree().get_nodes_in_group("player")
	if jogadores.size() > 0:
		player = jogadores[0] as Node2D
		return player
	return null


# Metade do corpo em pixels de tela. A fase está ampliada, então 55 px
# entre os centros nunca acontece: os corpos se encostam bem antes.
func _meia_extensao(corpo: Node2D) -> Vector2:
	var shape_node := corpo.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node != null and shape_node.shape is RectangleShape2D:
		var rect := shape_node.shape as RectangleShape2D
		return Vector2(
			rect.size.x * 0.5 * abs(shape_node.global_scale.x),
			rect.size.y * 0.5 * abs(shape_node.global_scale.y)
		)
	return Vector2.ZERO


func _alcance_horizontal(alvo: Node2D) -> float:
	return _meia_extensao(self).x + _meia_extensao(alvo).x + distancia_ataque


func _alcance_vertical(alvo: Node2D) -> float:
	return _meia_extensao(self).y + _meia_extensao(alvo).y + 40.0


# ==============================================================================
# LOOP PRINCIPAL DE FÍSICA E MOVIMENTO
# ==============================================================================
func _physics_process(delta: float) -> void:
	if _dead:
		if not is_on_floor():
			velocity.y += gravidade * delta
			move_and_slide()
		return

	# Efeito visual de piscar ao receber dano (invulnerabilidade temporária)
	if _invuln_timer > 0.0:
		_invuln_timer -= delta
		if sprite != null:
			sprite.visible = int(_invuln_timer * 15.0) % 2 == 0
		if _invuln_timer <= 0.0 and sprite != null:
			sprite.visible = true

	# Aplica gravidade
	if not is_on_floor():
		velocity.y += gravidade * delta
	else:
		velocity.y = 0

	# Se estiver executando animação de ataque ou de hit, fica parado
	if atacando:
		velocity.x = 0
		move_and_slide()
		return

	if sprite != null and sprite.animation == "hit":
		velocity.x = 0
		move_and_slide()
		return

	# Localiza o jogador para perseguição
	var alvo = _localizar_jogador()
	if alvo != null:
		var diff_x = alvo.global_position.x - global_position.x
		var distancia_absoluta = abs(diff_x)

		# Atualiza a direção visual para onde o jogador está
		if distancia_absoluta > 5.0:
			direcao = 1 if diff_x > 0.0 else -1

		_atualizar_orientacao()

		# --- COMPORTAMENTO NO MODO EMERGÊNCIA: DISPARO DE FOGO À DISTÂNCIA ---
		# Assim como o inimigo atirava machado pelo timer quando distante,
		# o boss em modo emergência dispara fogo se o jogador estiver longe
		if modo_emergencia and distancia_absoluta > _alcance_horizontal(alvo):
			_timer_fogo_distancia += delta
			if _timer_fogo_distancia >= tempo_tiro_fogo and pode_atacar:
				_timer_fogo_distancia = 0.0
				_iniciar_ataque_a_distancia()
				return

		# --- COMPORTAMENTO DE PERSEGUIÇÃO E ATAQUE CORPO A CORPO ---
		if distancia_absoluta <= _alcance_horizontal(alvo):
			# Jogador está próximo: para para bater
			velocity.x = 0
			if pode_atacar:
				_iniciar_ataque_corpo_a_corpo()
			else:
				if sprite != null and sprite.animation != "idle" and sprite.animation != "attack":
					sprite.play("idle")
		else:
			# Jogador está longe: persegue na direção dele
			# (Usa velocidade normal ou velocidade_emergencia caso transformado)
			var vel_atual = velocidade_emergencia if modo_emergencia else velocidade
			velocity.x = vel_atual * direcao
			if sprite != null and sprite.animation != "run":
				sprite.play("run")
	else:
		velocity.x = 0
		if sprite != null and sprite.animation != "idle":
			sprite.play("idle")

	move_and_slide()


# ------------------------------------------------------------------------------
# Atualiza o espelhamento do sprite e da posição da hitbox/tiro conforme a direção
# ------------------------------------------------------------------------------
func _atualizar_orientacao() -> void:
	if sprite != null:
		sprite.flip_h = direcao < 0

	if hitbox_shape != null:
		hitbox_shape.position.x = abs(hitbox_shape.position.x) * direcao

	if ponto_tiro != null:
		ponto_tiro.position.x = abs(ponto_tiro.position.x) * direcao


# ==============================================================================
# SISTEMA DE ATAQUE (CORPO A CORPO E DISPARO DE FOGO)
# ==============================================================================

# Inicia o ataque com a motosserra quando perto do jogador
func _iniciar_ataque_corpo_a_corpo() -> void:
	atacando = true
	pode_atacar = false
	_dano_aplicado = false
	velocity.x = 0

	if sprite != null:
		sprite.play("attack")
	if _som_motosserra != null:
		_som_motosserra.play()


# Inicia o ataque com disparo de fogo à distância (modo emergência)
func _iniciar_ataque_a_distancia() -> void:
	atacando = true
	pode_atacar = false
	_dano_aplicado = false
	velocity.x = 0

	if sprite != null:
		sprite.play("attack")


# Disparado pelo sinal frame_changed do AnimatedSprite2D
func _on_sprite_frame_changed() -> void:
	if not atacando or sprite == null or sprite.animation != "attack":
		return

	# Frame 1: Ápice do golpe da motosserra / momento em que a labareda sai
	if sprite.frame == 1:
		_ativar_golpe()
	elif sprite.frame > 1:
		_desativar_golpe()


# Executa o acerto do golpe e, se em modo emergência, lança também o projétil de fogo
func _ativar_golpe() -> void:
	if hitbox_motosserra != null:
		hitbox_motosserra.monitoring = true

	# Se estiver em modo emergência, atira o projétil de fogo para frente
	if modo_emergencia:
		atirar_fogo()

	# Checagem de proximidade direta para aplicar o dano corpo a corpo
	if not _dano_aplicado:
		var alvo = _localizar_jogador()
		if alvo != null:
			var diff = alvo.global_position - global_position
			var esta_na_frente = (diff.x * direcao) >= -10.0
			var dentro_alcance = abs(diff.x) <= _alcance_horizontal(alvo) + alcance_corte and abs(diff.y) <= _alcance_vertical(alvo)
			if esta_na_frente and dentro_alcance:
				_aplicar_dano_no_alvo(alvo)


func _desativar_golpe() -> void:
	if hitbox_motosserra != null:
		hitbox_motosserra.monitoring = false


# Sinal disparado quando o corpo do jogador encosta na hitbox da motosserra
func _on_hitbox_body_entered(body: Node2D) -> void:
	if not atacando or _dano_aplicado:
		return
	if body.is_in_group("player") or body.name == "Player":
		_aplicar_dano_no_alvo(body)


# Aplica o dano no jogador (dano normal ou aumentado caso em emergência)
func _aplicar_dano_no_alvo(alvo: Node2D) -> void:
	if _dano_aplicado:
		return
	if alvo.has_method("take_damage"):
		_dano_aplicado = true
		var dano_final = dano_motosserra_emergencia if modo_emergencia else dano_motosserra
		alvo.take_damage(dano_final)


# ------------------------------------------------------------------------------
# Dispara o projétil de fogo (funciona de forma modular igual ao machado do enemy)
# ------------------------------------------------------------------------------
func atirar_fogo() -> void:
	if cena_fogo == null:
		print("AVISO: Cena de fogo não configurada no boss!")
		return

	var fogo = cena_fogo.instantiate()
	get_parent().add_child(fogo)

	# Posiciona na saída de tiro ou com offset padrão na frente do boss
	if ponto_tiro != null:
		fogo.global_position = ponto_tiro.global_position
	else:
		fogo.global_position = global_position + Vector2(35.0 * direcao, -5.0)

	fogo.direcao = direcao
	fogo.lancador = self


# ------------------------------------------------------------------------------
# Finalização das animações
# ------------------------------------------------------------------------------
func _on_sprite_animation_finished() -> void:
	if sprite == null:
		return

	if sprite.animation == "attack":
		atacando = false
		_desativar_golpe()
		if not _dead:
			# Cooldown mais curto em modo emergência para torná-lo mais agressivo
			var cooldown_atual = tempo_entre_ataques_emergencia if modo_emergencia else tempo_entre_ataques
			if timer_cooldown != null:
				timer_cooldown.start(cooldown_atual)
			else:
				_iniciar_cooldown_manual(cooldown_atual)
			sprite.play("idle")

	elif sprite.animation == "hit":
		if _dead:
			_finalizar_batalha()
		else:
			if sprite.animation != "attack":
				sprite.play("idle")


# ------------------------------------------------------------------------------
# Finaliza a batalha ao derrotar o Boss e exibe a tela de vitória
# ------------------------------------------------------------------------------
func _finalizar_batalha() -> void:
	# Oculta suavemente o boss antes de transicionar
	if sprite != null:
		var tween = create_tween()
		tween.tween_property(sprite, "modulate:a", 0.0, 0.8)

	await get_tree().create_timer(delay_tela_final).timeout

	if cena_vitoria != "" and ResourceLoader.exists(cena_vitoria):
		get_tree().change_scene_to_file(cena_vitoria)
	else:
		queue_free()


func _iniciar_cooldown_manual(duracao: float) -> void:
	await get_tree().create_timer(duracao).timeout
	pode_atacar = true


func _on_timer_timeout() -> void:
	pode_atacar = true


# ==============================================================================
# DANO RECEBIDO E TRANSFORMAÇÃO NO MODO EMERGÊNCIA (30% DE VIDA)
# ==============================================================================
func take_damage(amount: int) -> void:
	if _dead or _invuln_timer > 0.0:
		return

	_health -= amount
	atacando = false
	_desativar_golpe()
	velocity.x = 0
	_invuln_timer = INVULN_DURATION

	if sprite != null:
		sprite.play("hit")
	if _som_dano != null and _som_dano.stream != null:
		_som_dano.play()

	# Verifica se a vida chegou a 30% ou menos para acionar o Modo Emergência
	var porcentagem_restante: float = float(_health) / float(max_health)
	if porcentagem_restante <= porcentagem_emergencia and not modo_emergencia and _health > 0:
		_ativar_modo_emergencia()

	# Caso a vida chegue a 0, inicia o estado de derrota
	if _health <= 0:
		_dead = true
		if timer_cooldown != null:
			timer_cooldown.stop()
		if collision_shape != null:
			collision_shape.set_deferred("disabled", true)
		if hitbox_motosserra != null:
			hitbox_motosserra.set_deferred("monitoring", false)


# ------------------------------------------------------------------------------
# Ativa a transformação do Modo Emergência:
# - Troca o SpriteFrames para o de emergência
# - Aumenta a velocidade e o dano
# - Habilita disparos de fogo
# ------------------------------------------------------------------------------
func _ativar_modo_emergencia() -> void:
	modo_emergencia = true
	print("FINAL BOSS ENTROU EM MODO DE EMERGÊNCIA!")

	# Troca o conjunto de animações para o SpriteFrames de emergência
	if sprite_frames_emergencia != null and sprite != null:
		sprite.sprite_frames = sprite_frames_emergencia
		_configurar_sinais_sprite()
		sprite.play("idle")

	# Feedback visual: leve tom avermelhado no mecha energizado
	if sprite != null:
		sprite.modulate = Color(1.25, 0.85, 0.85)

	# Redefine o cooldown para ser mais rápido imediatamente
	if timer_cooldown != null:
		timer_cooldown.wait_time = tempo_entre_ataques_emergencia
