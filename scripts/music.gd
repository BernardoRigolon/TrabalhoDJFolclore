extends Node

const CAMINHO := "res://assets/music/market.mp3"
const NOME := "MusicaDeFundo"

static var _esperando_start := false

static func tocar() -> void:
	if _esperando_start:
		return
	var player := _pegar()
	if player == null or player.playing:
		return
	player.play()

static func silenciar() -> void:
	_esperando_start = true
	var player := _existente()
	if player != null:
		player.stop()

static func reiniciar() -> void:
	_esperando_start = false
	var player := _pegar()
	if player == null:
		return
	player.stop()
	player.play()

static func _existente() -> AudioStreamPlayer:
	var arvore := Engine.get_main_loop() as SceneTree
	if arvore == null or arvore.root == null:
		return null
	return arvore.root.get_node_or_null(NOME) as AudioStreamPlayer

static func _pegar() -> AudioStreamPlayer:
	var existente := _existente()
	if existente != null:
		return existente

	var arvore := Engine.get_main_loop() as SceneTree
	if arvore == null or arvore.root == null:
		return null

	var musica := load(CAMINHO)
	if musica == null:
		push_warning("Não foi possível carregar a música de fundo.")
		return null
	musica = musica.duplicate()
	if musica is AudioStreamMP3:
		(musica as AudioStreamMP3).loop = true

	var player := AudioStreamPlayer.new()
	player.name = NOME
	player.stream = musica
	player.volume_db = -6.0
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	arvore.root.add_child(player)
	return player
