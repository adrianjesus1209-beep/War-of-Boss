class_name FondoDualMenu
extends Control

## Controlador modular de fondo interactivo con "Dualidad de Perspectivas" (Jefe <-> Soldado).
## - Reposa pausado en el fotograma 0.0 (mano abierta) sin autoplay ni loop.
## - Se activa desde cualquier clic izquierdo o toque sin bloquear botones de la UI.
## - Permite spam de clics (reinicio instantaneo a 0.0) y retorno automatico a reposo al finalizar.
## - Hot-swap limpio entre Jefe y Soldado sin fugas de audio y con transicion atmosferica configurable.

enum Personaje {
	JEFE,
	SOLDADO,
}

signal reproduccion_iniciada(personaje: Personaje)
signal reproduccion_finalizada(personaje: Personaje)
signal dualidad_cambiada(nuevo_personaje: Personaje)

const DEFAULT_PATH_JEFE: String = "res://recursos_menu/videos/fondo_jefe.ogv"
const DEFAULT_PATH_SOLDADO: String = "res://recursos_menu/videos/fondo_caballero.ogv"
const SILENT_DB: float = -80.0
const PRIMING_FRAMES_NEEDED: int = 2

@export var personaje_inicial: Personaje = Personaje.SOLDADO
@export_range(1, 20, 1) var clics_para_cambio: int = 5
@export var stream_jefe: VideoStream
@export var stream_soldado: VideoStream
@export_range(-40.0, 6.0, 0.5) var volumen_normal_db: float = 0.0
@export_range(0.05, 1.0, 0.05) var duracion_transicion: float = 0.38
@export var usar_destello_transicion: bool = true
@export var color_destello_jefe: Color = Color(0.85, 0.12, 0.10, 0.22)
@export var color_destello_soldado: Color = Color(0.65, 0.85, 1.0, 0.22)
@export var habilitar_atajo_tab: bool = true

@onready var video_jefe: VideoStreamPlayer = $VideoJefe
@onready var video_soldado: VideoStreamPlayer = $VideoSoldado
@onready var flash_overlay: ColorRect = $FlashTransicion

var personaje_activo: Personaje = Personaje.SOLDADO
var _contador_clics_cambio: int = 0
var _esta_reproduciendo: bool = false
var _bloqueado: bool = false
var _mantener_ultimo_frame_una_vez: bool = false
var _priming_counts: Dictionary = {} # VideoStreamPlayer -> frames restantes antes de pausar en 0.0
var _transition_tween: Tween = null
var _flash_tween: Tween = null
var _modales_bloqueantes: Array[Control] = []


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_configurar_reproductores()
	_cargar_streams_por_defecto()

	personaje_activo = personaje_inicial
	_aplicar_estado_inicial()


func _process(_delta: float) -> void:
	if _priming_counts.is_empty():
		return

	var completados: Array[VideoStreamPlayer] = []
	for vp in _priming_counts.keys():
		if not is_instance_valid(vp):
			completados.append(vp)
			continue
		var restantes: int = int(_priming_counts[vp]) - 1
		if restantes <= 0:
			vp.paused = true
			vp.stream_position = 0.0
			vp.volume_db = SILENT_DB
			completados.append(vp)
		else:
			_priming_counts[vp] = restantes

	for vp in completados:
		_priming_counts.erase(vp)


func _input(event: InputEvent) -> void:
	if not visible or not is_inside_tree() or _bloqueado or hay_modal_abierto():
		return

	# Disparo global al hacer clic izquierdo o tocar pantalla, sin consumir el evento para no bloquear botones.
	var es_clic_izquierdo: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
	var es_toque: bool = (event is InputEventScreenTouch and event.pressed)
	if es_clic_izquierdo or es_toque:
		var hovered: Control = get_viewport().gui_get_hovered_control() if get_viewport() else null
		if hovered is BaseButton and (hovered.name == "BtnConfig" or hovered.name == "BtnLoad"):
			return
		var es_boton_modo_o_inicio: bool = (hovered is BaseButton) and ("Dualidad" in hovered.name or "Musica" in hovered.name or hovered.name == "BtnStart")
		if not es_boton_modo_o_inicio and clics_para_cambio > 0:
			_contador_clics_cambio += 1
			if _contador_clics_cambio >= clics_para_cambio:
				_contador_clics_cambio = 0
				alternar_dualidad(true)
				return
		disparar_reaccion_clic()
		return

	if habilitar_atajo_tab and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			alternar_dualidad()


# ---------------------------------------------------------------------------
# API PUBLICA MODULAR
# ---------------------------------------------------------------------------

## Dispara o reinicia instantaneamente la reproduccion one-shot del personaje activo desde 0.0s.
func disparar_reaccion_clic() -> void:
	var vp: VideoStreamPlayer = _obtener_reproductor(personaje_activo)
	if not vp or not vp.stream:
		return

	if _transition_tween and _transition_tween.is_valid():
		_transition_tween.kill()
		var otro: VideoStreamPlayer = _obtener_reproductor(Personaje.SOLDADO if personaje_activo == Personaje.JEFE else Personaje.JEFE)
		if otro:
			_detener_y_silenciar(otro)
			otro.visible = false
			otro.modulate.a = 0.0

	_cancelar_priming(vp)
	_esta_reproduciendo = true

	vp.visible = true
	vp.modulate.a = 1.0
	vp.stop()
	vp.autoplay = false
	vp.loop = false
	vp.paused = false
	vp.volume_db = volumen_normal_db
	vp.play()
	vp.stream_position = 0.0

	reproduccion_iniciada.emit(personaje_activo)


## Alterna dinamicamente entre Jefe <-> Soldado con transicion fluida y reproduccion inmediata.
func alternar_dualidad(con_transicion: bool = true, reproducir_al_cambiar: bool = true) -> void:
	var siguiente: Personaje = Personaje.SOLDADO if personaje_activo == Personaje.JEFE else Personaje.JEFE
	cambiar_personaje(siguiente, con_transicion, reproducir_al_cambiar)


## Cambia directamente al personaje objetivo (Personaje.JEFE o Personaje.SOLDADO).
func cambiar_personaje(objetivo: Personaje, con_transicion: bool = true, reproducir_al_cambiar: bool = true) -> void:
	if objetivo == personaje_activo:
		return

	_contador_clics_cambio = 0

	var saliente: VideoStreamPlayer = _obtener_reproductor(personaje_activo)
	var entrante: VideoStreamPlayer = _obtener_reproductor(objetivo)

	if _transition_tween and _transition_tween.is_valid():
		_transition_tween.kill()

	# 1. Silencia y pausa el saliente SIN hacer stop() aun para conservar su ultimo fotograma durante el fundido.
	if saliente:
		_cancelar_priming(saliente)
		saliente.volume_db = SILENT_DB
		saliente.paused = true
	_esta_reproduciendo = false

	# 2. Actualiza estado activo y reproduce inmediatamente el video entrante desde 0.0s (o lo prepara en reposo).
	personaje_activo = objetivo
	if reproducir_al_cambiar and entrante and entrante.stream:
		_cancelar_priming(entrante)
		_esta_reproduciendo = true
		entrante.stop()
		entrante.autoplay = false
		entrante.loop = false
		entrante.paused = false
		entrante.volume_db = volumen_normal_db
		entrante.play()
		entrante.stream_position = 0.0
		reproduccion_iniciada.emit(personaje_activo)
	else:
		_preparar_reposo_cero(entrante)

	if con_transicion and duracion_transicion > 0.0:
		_ejecutar_transicion_atmosferica(saliente, entrante, objetivo)
	else:
		if saliente:
			_detener_y_silenciar(saliente)
			saliente.visible = false
			saliente.modulate.a = 0.0
		if entrante:
			entrante.visible = true
			entrante.modulate.a = 1.0

	dualidad_cambiada.emit(personaje_activo)


func obtener_personaje_activo() -> Personaje:
	return personaje_activo


func esta_reproduciendo() -> bool:
	return _esta_reproduciendo


## Bloquea clics/Tab mientras se completa la animacion de inicio del juego.
func bloquear_para_inicio(congelar_al_finalizar: bool = true) -> void:
	_bloqueado = true
	_mantener_ultimo_frame_una_vez = congelar_al_finalizar


func desbloquear() -> void:
	_bloqueado = false
	_mantener_ultimo_frame_una_vez = false


## Registra los paneles modales que, mientras esten visibles, impiden que los clics disparen la animacion del fondo.
func registrar_modales_bloqueantes(modales: Array[Control]) -> void:
	_modales_bloqueantes.clear()
	for m in modales:
		if m and is_instance_valid(m):
			_modales_bloqueantes.append(m)


func hay_modal_abierto() -> bool:
	for m in _modales_bloqueantes:
		if is_instance_valid(m) and m.is_visible_in_tree():
			return true
	return false


# ---------------------------------------------------------------------------
# LOGICA INTERNA DE CONTROL DE VIDEO Y TRANSICIONES
# ---------------------------------------------------------------------------

func _configurar_reproductores() -> void:
	for vp in [video_jefe, video_soldado]:
		if not vp:
			continue
		vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vp.autoplay = false
		vp.loop = false
		vp.expand = true
		vp.volume_db = SILENT_DB
		if not vp.finished.is_connected(_on_video_finished.bind(vp)):
			vp.finished.connect(_on_video_finished.bind(vp))

	if flash_overlay:
		flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flash_overlay.visible = false
		flash_overlay.modulate.a = 0.0


func _cargar_streams_por_defecto() -> void:
	if not stream_jefe and ResourceLoader.exists(DEFAULT_PATH_JEFE):
		stream_jefe = load(DEFAULT_PATH_JEFE) as VideoStream
	if not stream_soldado and ResourceLoader.exists(DEFAULT_PATH_SOLDADO):
		stream_soldado = load(DEFAULT_PATH_SOLDADO) as VideoStream

	if video_jefe and stream_jefe:
		video_jefe.stream = stream_jefe
	if video_soldado and stream_soldado:
		video_soldado.stream = stream_soldado


func _aplicar_estado_inicial() -> void:
	var activo: VideoStreamPlayer = _obtener_reproductor(personaje_activo)
	var inactivo: VideoStreamPlayer = _obtener_reproductor(Personaje.SOLDADO if personaje_activo == Personaje.JEFE else Personaje.JEFE)

	if inactivo:
		_detener_y_silenciar(inactivo)
		inactivo.visible = false
		inactivo.modulate.a = 0.0

	if activo:
		activo.visible = true
		activo.modulate.a = 1.0
		_preparar_reposo_cero(activo)


func _preparar_reposo_cero(vp: VideoStreamPlayer) -> void:
	if not vp:
		return
	vp.volume_db = SILENT_DB
	vp.autoplay = false
	vp.loop = false
	if not vp.stream:
		vp.paused = true
		return

	# Reproduce en silencio durante 2 frames para decodificar y mostrar exactamente el fotograma 0.0.
	vp.stop()
	vp.paused = false
	vp.play()
	vp.stream_position = 0.0
	_priming_counts[vp] = PRIMING_FRAMES_NEEDED


func _detener_y_silenciar(vp: VideoStreamPlayer) -> void:
	if not vp:
		return
	_cancelar_priming(vp)
	vp.volume_db = SILENT_DB
	vp.paused = true
	vp.stop()
	vp.stream_position = 0.0


func _cancelar_priming(vp: VideoStreamPlayer) -> void:
	if _priming_counts.has(vp):
		_priming_counts.erase(vp)


func _ejecutar_transicion_atmosferica(saliente: VideoStreamPlayer, entrante: VideoStreamPlayer, objetivo: Personaje) -> void:
	# Coloca el video entrante justo encima del saliente (debajo del destello) para un fundido 100% opaco sin parpadeo negro.
	if saliente:
		saliente.visible = true
		saliente.modulate.a = 1.0
	if entrante:
		if flash_overlay:
			move_child(entrante, maxi(0, flash_overlay.get_index() - 1))
		entrante.visible = true
		entrante.modulate.a = 0.0

	_transition_tween = create_tween()
	if entrante:
		_transition_tween.tween_property(entrante, "modulate:a", 1.0, duracion_transicion).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	else:
		_transition_tween.tween_interval(duracion_transicion)
	_transition_tween.tween_callback(func():
		if is_instance_valid(saliente) and _obtener_reproductor(personaje_activo) != saliente:
			_detener_y_silenciar(saliente)
			saliente.visible = false
			saliente.modulate.a = 0.0
	)

	if usar_destello_transicion and flash_overlay:
		if _flash_tween and _flash_tween.is_valid():
			_flash_tween.kill()
		flash_overlay.color = color_destello_jefe if objetivo == Personaje.JEFE else color_destello_soldado
		flash_overlay.visible = true
		flash_overlay.modulate.a = 0.0
		_flash_tween = create_tween()
		_flash_tween.tween_property(flash_overlay, "modulate:a", 0.75, duracion_transicion * 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_flash_tween.tween_property(flash_overlay, "modulate:a", 0.0, duracion_transicion * 0.80).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_flash_tween.tween_callback(func():
			if is_instance_valid(flash_overlay):
				flash_overlay.visible = false
		)


func _obtener_reproductor(p: Personaje) -> VideoStreamPlayer:
	return video_jefe if p == Personaje.JEFE else video_soldado


func _on_video_finished(vp: VideoStreamPlayer) -> void:
	# Ignora eventos de videos inactivos o mientras estaba primando el frame 0.
	if vp != _obtener_reproductor(personaje_activo) or _priming_counts.has(vp):
		return

	_esta_reproduciendo = false
	if _mantener_ultimo_frame_una_vez:
		_mantener_ultimo_frame_una_vez = false
		vp.paused = true
		vp.volume_db = SILENT_DB
	else:
		_preparar_reposo_cero(vp)
	reproduccion_finalizada.emit(personaje_activo)
