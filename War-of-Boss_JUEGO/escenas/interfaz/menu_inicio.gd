extends Control

## Menu principal completo con dualidad de fondos (Jefe <-> Soldado),
## soporte bilingue (Espanol / Ingles) usando los assets de Menu/Botones/,
## y paneles de Configuracion y Cargar partida.

enum Idioma {
	ES,
	EN,
}

const SCENE_MAPA: String = "res://escenas/mapa/mapa.tscn"
const EfectoOndaClicScript = preload("res://escenas/interfaz/efecto_onda_clic.gd")
const CirculoCargandoScript = preload("res://escenas/interfaz/circulo_cargando.gd")
const PATH_LOGO_INICIO: String = "res://recursos_menu/logo.webp"
const PATH_MUSICA_MENU_2: String = "res://audio/musica/musica_menu_2.mp3"
const SFX_BOTON_CLICK: AudioStream = preload("res://audio/efectos/boton_click.mp3")
const SFX_CARGA_INICIO: AudioStream = preload("res://audio/efectos/carga_inicio.mp3")
const SFX_CARGA_CLICK: AudioStream = preload("res://audio/efectos/carga_click.mp3")
const SFX_INICIAR: AudioStream = preload("res://audio/efectos/iniciar.mp3")
const SAVE_FILE_PATH: String = "user://partida_guardada.cfg"

const RECURSOS_CRITICOS_INICIO: Array[String] = [
	"res://escenas/mapa/mapa.tscn",
	"res://escenas/jugador/jugador.tscn",
	"res://modelos/jugador/caballero.glb",
	"res://escenas/jugador/espada_jugador.tscn",
	"res://escenas/jugador/escudo_jugador.tscn",
	"res://escenas/interfaz/menu_pausa.tscn",
	"res://escenas/jefe/jefe.tscn",
	"res://modelos/efectos/cristal_invocacion.glb",
	"res://modelos/entorno/cielo_skybox.glb",
	"res://modelos/jefe/JEFE.fbx",
]

const RECURSOS_SEGUNDO_PLANO: Array[String] = [
	"res://escenas/jefe/espada.tscn",
	"res://escenas/jefe/escudo.tscn",
	"res://escenas/jefe/efectos/circulo_magico_fuego.tscn",
	"res://modelos/efectos/circulo_magico_rojo_jefe.glb",
	"res://modelos/efectos/circulo_magico_azul_multiple.glb",
	"res://modelos/efectos/circulo_magico_amarillo.glb",
	"res://modelos/efectos/circulo_magico_verde.glb",
	"res://modelos/efectos/espadas_invocadas.glb",
]

const TEX_TITULO_ES: Texture2D = preload("res://recursos_menu/titulos/titulo_espanol.webp")
const TEX_TITULO_EN: Texture2D = preload("res://recursos_menu/titulos/titulo_ingles.webp")

const BOTONES_TEXTURAS := {
	Idioma.ES: {
		"start_n": preload("res://recursos_menu/botones/oscuros/iniciar_oscuro.webp"),
		"start_h": preload("res://recursos_menu/botones/claros/iniciar.webp"),
		"load_n": preload("res://recursos_menu/botones/oscuros/cargar_oscuro.webp"),
		"load_h": preload("res://recursos_menu/botones/claros/cargar.webp"),
		"config_n": preload("res://recursos_menu/botones/oscuros/config_oscuro.webp"),
		"config_h": preload("res://recursos_menu/botones/claros/config.webp"),
		"exit_n": preload("res://recursos_menu/botones/oscuros/salir_oscuro.webp"),
		"exit_h": preload("res://recursos_menu/botones/claros/salir.webp"),
	},
	Idioma.EN: {
		"start_n": preload("res://recursos_menu/botones/oscuros/start_oscuro.webp"),
		"start_h": preload("res://recursos_menu/botones/claros/start.webp"),
		"load_n": preload("res://recursos_menu/botones/oscuros/load_oscuro.webp"),
		"load_h": preload("res://recursos_menu/botones/claros/load.webp"),
		"config_n": preload("res://recursos_menu/botones/oscuros/config_oscuro.webp"),
		"config_h": preload("res://recursos_menu/botones/claros/config.webp"),
		"exit_n": preload("res://recursos_menu/botones/oscuros/exit_oscuro.webp"),
		"exit_h": preload("res://recursos_menu/botones/claros/exit.webp"),
	},
}

# Recorte exacto de la zona visible del titulo (2700x1000) para alinear los botones justo sobre la linea roja.
const TITULO_REGION := Rect2(97, 305, 2603, 448)

@export var idioma_inicial: Idioma = Idioma.EN

@onready var fondo_dual: FondoDualMenu = $FondoDualMenu
@onready var fila_botones: HBoxContainer = $BloqueInferiorIzquierdo/FilaBotones
@onready var btn_start: TextureButton = $BloqueInferiorIzquierdo/FilaBotones/BtnStart
@onready var btn_load: TextureButton = $BloqueInferiorIzquierdo/FilaBotones/BtnLoad
@onready var btn_config: TextureButton = $BloqueInferiorIzquierdo/FilaBotones/BtnConfig
@onready var btn_exit: TextureButton = $BloqueInferiorIzquierdo/FilaBotones/BtnExit
@onready var tex_titulo: TextureRect = $BloqueInferiorIzquierdo/TituloJuego

@onready var barra_superior: HBoxContainer = $BarraSuperiorDerecha
@onready var btn_musica: Button = $BarraSuperiorDerecha/BtnMusica
@onready var btn_dualidad: Button = $BarraSuperiorDerecha/BtnDualidad
@onready var btn_idioma: Button = $BarraSuperiorDerecha/BtnIdioma

@onready var panel_config: PanelContainer = $PanelConfig
@onready var lbl_config_titulo: Label = $PanelConfig/Margin/VBox/TituloConfig
@onready var btn_cfg_idioma: Button = $PanelConfig/Margin/VBox/RowIdioma/BtnCfgIdioma
@onready var btn_cfg_dualidad: Button = $PanelConfig/Margin/VBox/RowDualidad/BtnCfgDualidad
@onready var btn_cfg_musica: Button = $PanelConfig/Margin/VBox/RowMusica/BtnCfgMusica
@onready var slider_volumen: HSlider = $PanelConfig/Margin/VBox/RowVolumen/SliderVolumen
@onready var lbl_volumen_valor: Label = $PanelConfig/Margin/VBox/RowVolumen/ValorVolumen
@onready var btn_cfg_cerrar: Button = $PanelConfig/Margin/VBox/BtnCerrarConfig

@onready var panel_cargar: PanelContainer = $PanelCargar
@onready var lbl_cargar_titulo: Label = $PanelCargar/Margin/VBox/TituloCargar
@onready var lbl_cargar_desc: Label = $PanelCargar/Margin/VBox/DescCargar
@onready var btn_cargar_cerrar: Button = $PanelCargar/Margin/VBox/BtnCerrarCargar
@onready var transicion_inicio: ColorRect = $TransicionInicio
@onready var lbl_cargando: Label = $TransicionInicio/LblCargando
@onready var sfx_hover_boton: AudioStreamPlayer = $SfxHoverBoton
@onready var musica_menu: AudioStreamPlayer = $MusicaMenu

signal _press_any_key_confirmado

var idioma_actual: Idioma = Idioma.EN
var _atlas_es: AtlasTexture
var _atlas_en: AtlasTexture
var _iniciando_juego: bool = false
var _intro_en_curso: bool = false
var _musica_pausada: bool = false
var _musica_iniciada_en_carga: bool = false
var _volumen_musica_objetivo_db: float = -8.0
var _musica_fade_tween: Tween = null
var _playlist_musica: Array[AudioStream] = []
var _indice_pista_musica: int = 0
var _volumen_sfx_base_db: float = 0.0
var _sfx_click_boton: AudioStreamPlayer = null
var _sfx_carga_inicio: AudioStreamPlayer = null
var _sfx_carga_click: AudioStreamPlayer = null
var _efecto_onda: Control = null
var _logo_rect: TextureRect = null
var _contenedor_carga_logo: HBoxContainer = null
var _circulo_cargando: Control = null
var _lbl_press_any_key: Label = null
var _pulso_press_tween: Tween = null
var _esperando_press_any_key: bool = false
var _press_any_key_activado: bool = false
var _btn_confirmar_carga: Button = null
var _btn_eliminar_guardado: Button = null


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_efecto_onda = EfectoOndaClicScript.new()
	add_child(_efecto_onda)
	if transicion_inicio:
		move_child(_efecto_onda, transicion_inicio.get_index())

	_configurar_pantalla_logo_con_circulo()

	_atlas_es = AtlasTexture.new()
	_atlas_es.atlas = TEX_TITULO_ES
	_atlas_es.region = TITULO_REGION

	_atlas_en = AtlasTexture.new()
	_atlas_en.atlas = TEX_TITULO_EN
	_atlas_en.region = TITULO_REGION

	_asegurar_reproductores_sfx()
	_conectar_seniales()
	_configurar_boton_cargar_partida()

	if fondo_dual:
		var modales: Array[Control] = []
		if panel_config:
			modales.append(panel_config)
		if panel_cargar:
			modales.append(panel_cargar)
		fondo_dual.registrar_modales_bloqueantes(modales)

	idioma_actual = idioma_inicial
	if slider_volumen and fondo_dual:
		slider_volumen.value = db_to_linear(fondo_dual.volumen_normal_db) * 100.0
		_on_volumen_changed(slider_volumen.value)
	_aplicar_idioma(idioma_actual)
	_actualizar_etiquetas_dualidad()
	_preparar_musica_sin_reproducir()
	_preparar_estado_intro()
	call_deferred("_reproducir_entrada_suave")


func _cargar_textura_logo() -> Texture2D:
	if ResourceLoader.exists(PATH_LOGO_INICIO):
		var tex := ResourceLoader.load(PATH_LOGO_INICIO) as Texture2D
		if tex:
			return tex
	for path_candidato in [PATH_LOGO_INICIO, "res://recursos_menu/logo_inicio.png"]:
		var abs_p: String = ProjectSettings.globalize_path(path_candidato)
		if FileAccess.file_exists(abs_p):
			var img := Image.load_from_file(abs_p)
			if img and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null


func _configurar_pantalla_logo_con_circulo() -> void:
	if not transicion_inicio:
		return

	# 1. Imagen del logo a pantalla completa (empalma de forma continua con el boot_splash de Godot):
	if not _logo_rect:
		_logo_rect = TextureRect.new()
		_logo_rect.name = "LogoPantallaInicio"
		_logo_rect.texture = _cargar_textura_logo()
		_logo_rect.layout_mode = 1
		_logo_rect.anchors_preset = Control.PRESET_FULL_RECT
		_logo_rect.anchor_right = 1.0
		_logo_rect.anchor_bottom = 1.0
		_logo_rect.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_logo_rect.grow_vertical = Control.GROW_DIRECTION_BOTH
		_logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		transicion_inicio.add_child(_logo_rect)
		transicion_inicio.move_child(_logo_rect, 0)

	# 2. Contenedor inferior derecho con el circulo animado de carga y el porcentaje de progreso:
	if not _contenedor_carga_logo:
		_contenedor_carga_logo = HBoxContainer.new()
		_contenedor_carga_logo.name = "ContenedorCargaLogo"
		_contenedor_carga_logo.layout_mode = 1
		_contenedor_carga_logo.anchors_preset = Control.PRESET_BOTTOM_RIGHT
		_contenedor_carga_logo.anchor_left = 1.0
		_contenedor_carga_logo.anchor_top = 1.0
		_contenedor_carga_logo.anchor_right = 1.0
		_contenedor_carga_logo.anchor_bottom = 1.0
		_contenedor_carga_logo.offset_left = -350.0
		_contenedor_carga_logo.offset_top = -92.0
		_contenedor_carga_logo.offset_right = -32.0
		_contenedor_carga_logo.offset_bottom = -20.0
		_contenedor_carga_logo.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_contenedor_carga_logo.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_contenedor_carga_logo.alignment = BoxContainer.ALIGNMENT_END
		_contenedor_carga_logo.add_theme_constant_override("separation", 14)
		_contenedor_carga_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		transicion_inicio.add_child(_contenedor_carga_logo)

		_circulo_cargando = CirculoCargandoScript.new()
		_circulo_cargando.name = "CirculoCargando"
		_circulo_cargando.custom_minimum_size = Vector2(68.0, 68.0)
		_contenedor_carga_logo.add_child(_circulo_cargando)

		if lbl_cargando:
			if lbl_cargando.get_parent():
				lbl_cargando.get_parent().remove_child(lbl_cargando)
			_contenedor_carga_logo.add_child(lbl_cargando)
			lbl_cargando.visible = true
			lbl_cargando.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl_cargando.add_theme_color_override("font_color", Color(0.95, 0.90, 0.84, 1.0))
			lbl_cargando.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
			lbl_cargando.add_theme_constant_override("shadow_offset_x", 2)
			lbl_cargando.add_theme_constant_override("shadow_offset_y", 2)
			lbl_cargando.add_theme_font_size_override("font_size", 19)

	# 3. Texto limpio "PRESS ANY KEY" centrado debajo del logo al finalizar la carga:
	if not _lbl_press_any_key:
		_lbl_press_any_key = Label.new()
		_lbl_press_any_key.name = "LblPressAnyKey"
		_lbl_press_any_key.text = "PRESS ANY KEY"
		_lbl_press_any_key.visible = false
		_lbl_press_any_key.modulate.a = 0.0
		_lbl_press_any_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lbl_press_any_key.layout_mode = 1
		_lbl_press_any_key.anchor_left = 0.0
		_lbl_press_any_key.anchor_right = 1.0
		_lbl_press_any_key.anchor_top = 0.86
		_lbl_press_any_key.anchor_bottom = 0.86
		_lbl_press_any_key.offset_left = 0.0
		_lbl_press_any_key.offset_right = 0.0
		_lbl_press_any_key.offset_top = -24.0
		_lbl_press_any_key.offset_bottom = 24.0
		_lbl_press_any_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_press_any_key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

		var sys_font := SystemFont.new()
		sys_font.font_names = PackedStringArray(["Segoe UI Light", "Segoe UI", "Century Gothic", "Arial", "Sans-Serif"])
		sys_font.font_weight = 300
		sys_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		sys_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		sys_font.oversampling = 2.5
		var fv := FontVariation.new()
		fv.base_font = sys_font
		fv.spacing_glyph = 14
		fv.spacing_space = 18
		_lbl_press_any_key.add_theme_font_override("font", fv)
		_lbl_press_any_key.add_theme_font_size_override("font_size", 28)
		_lbl_press_any_key.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
		transicion_inicio.add_child(_lbl_press_any_key)


func _input(event: InputEvent) -> void:
	if not _esperando_press_any_key or _press_any_key_activado or _iniciando_juego:
		return
	var activado: bool = false
	if event is InputEventKey:
		var ke := event as InputEventKey
		activado = ke.pressed and not ke.echo
	elif event is InputEventMouseButton:
		activado = (event as InputEventMouseButton).pressed
	elif event is InputEventJoypadButton:
		activado = (event as InputEventJoypadButton).pressed
	elif event is InputEventScreenTouch:
		activado = (event as InputEventScreenTouch).pressed
	if activado:
		_press_any_key_activado = true
		_esperando_press_any_key = false
		_reproducir_sfx(_sfx_carga_click, -8.0)
		if get_viewport():
			get_viewport().set_input_as_handled()
		_press_any_key_confirmado.emit()


func _preparar_estado_intro() -> void:
	_intro_en_curso = true
	_musica_iniciada_en_carga = false
	_esperando_press_any_key = false
	_press_any_key_activado = false
	_set_botones_menu_habilitados(false)
	if fondo_dual:
		fondo_dual.bloquear_para_inicio(false)
	if tex_titulo:
		tex_titulo.modulate.a = 0.0
	if fila_botones:
		fila_botones.modulate.a = 1.0
	for b in [btn_start, btn_load, btn_config, btn_exit]:
		if b:
			b.modulate.a = 0.0
	if barra_superior:
		barra_superior.modulate.a = 0.0
	if _musica_fade_tween and _musica_fade_tween.is_valid():
		_musica_fade_tween.kill()

	if transicion_inicio:
		transicion_inicio.visible = true
		transicion_inicio.modulate.a = 1.0
	if _logo_rect:
		_logo_rect.visible = true
		_logo_rect.modulate.a = 1.0
	if _contenedor_carga_logo:
		_contenedor_carga_logo.visible = true
		_contenedor_carga_logo.modulate.a = 1.0
	if _pulso_press_tween and _pulso_press_tween.is_valid():
		_pulso_press_tween.kill()
	if _lbl_press_any_key:
		_lbl_press_any_key.visible = false
		_lbl_press_any_key.modulate.a = 0.0
	_actualizar_texto_progreso_carga(0)


func _actualizar_texto_progreso_carga(porcentaje: int) -> void:
	var pct: int = clampi(porcentaje, 0, 100)
	if not lbl_cargando:
		return
	if idioma_actual == Idioma.ES:
		lbl_cargando.text = "Cargando... %d%%" % pct
	else:
		lbl_cargando.text = "Loading... %d%%" % pct


func _obtener_cache_global_recursos() -> Dictionary:
	var root := get_tree().root if get_tree() else null
	if root and root.has_meta("war_of_boss_resource_cache"):
		var existente = root.get_meta("war_of_boss_resource_cache")
		if existente is Dictionary:
			return existente
	var nuevo_cache: Dictionary = {}
	if root:
		root.set_meta("war_of_boss_resource_cache", nuevo_cache)
	return nuevo_cache


func _precargar_todo_el_juego_en_logo() -> void:
	if not is_inside_tree():
		return
	var cache: Dictionary = _obtener_cache_global_recursos()

	# Recopila las animaciones .res del jefe para dejarlas fijadas en RAM:
	var lista_animaciones: Array[String] = []
	var dir := DirAccess.open("res://escenas/jefe/animaciones")
	if dir:
		for f in dir.get_files():
			if f.ends_with(".res"):
				lista_animaciones.append("res://escenas/jefe/animaciones/" + f)

	var raices_criticas: Array[String] = [
		SCENE_MAPA,
		"res://modelos/efectos/cristal_invocacion.glb",
		"res://modelos/jefe/JEFE.fbx",
	]
	var total_criticos: int = raices_criticas.size()
	var total_pasos: int = maxi(1, total_criticos * 6 + lista_animaciones.size())
	var t_inicio_ms: int = Time.get_ticks_msec()

	# 1. Encola SOLO las raices criticas independientes para evitar contencion de hilos sobre sub-dependencias:
	var pendientes: Array[String] = []
	for res_path in raices_criticas:
		if not cache.has(res_path):
			pendientes.append(res_path)
			var st := ResourceLoader.load_threaded_get_status(res_path)
			if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS and st != ResourceLoader.THREAD_LOAD_LOADED:
				ResourceLoader.load_threaded_request(res_path)

	# 2. Espera progreso unificado:
	while not pendientes.is_empty():
		if not is_inside_tree() or _iniciando_juego:
			return
		var cargados_prev: int = total_criticos - pendientes.size()
		var progreso_en_vuelo: float = 0.0
		var siguientes: Array[String] = []
		for res_path in pendientes:
			var prog := []
			var st := ResourceLoader.load_threaded_get_status(res_path, prog)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				var res := ResourceLoader.load_threaded_get(res_path)
				if res:
					cache[res_path] = res
			elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				siguientes.append(res_path)
				progreso_en_vuelo += float(prog[0]) if prog.size() > 0 else 0.35
			else:
				var fallback_res := ResourceLoader.load(res_path)
				if fallback_res:
					cache[res_path] = fallback_res
		pendientes = siguientes
		var pasos_crit: float = (float(cargados_prev) + progreso_en_vuelo) * 6.0
		_actualizar_texto_progreso_carga(mini(99, int(round(pasos_crit / float(total_pasos) * 100.0))))
		if not pendientes.is_empty():
			await get_tree().process_frame

	# Registra referencias ya residentes en memoria dentro de cache global:
	for dep_path in RECURSOS_CRITICOS_INICIO:
		if not cache.has(dep_path):
			var dep_res := ResourceLoader.load(dep_path)
			if dep_res:
				cache[dep_path] = dep_res

	# 3. Precarga las animaciones .res del jefe en lotes rapidos (16 por fotograma):
	var pasos_anim_base: int = total_criticos * 6
	var anims_hechas: int = 0
	var lote_contador: int = 0
	for anim_path in lista_animaciones:
		if not is_inside_tree() or _iniciando_juego:
			return
		if not cache.has(anim_path):
			var anim_res := ResourceLoader.load(anim_path)
			if anim_res:
				cache[anim_path] = anim_res
		anims_hechas += 1
		lote_contador += 1
		if lote_contador >= 16:
			lote_contador = 0
			_actualizar_texto_progreso_carga(mini(99, int(round(float(pasos_anim_base + anims_hechas) / float(total_pasos) * 100.0))))
			await get_tree().process_frame

	var transcurrido_s: float = float(Time.get_ticks_msec() - t_inicio_ms) / 1000.0
	var tiempo_minimo_logo: float = 0.35
	while transcurrido_s < tiempo_minimo_logo:
		if not is_inside_tree() or _iniciando_juego:
			return
		var ratio_t: float = clampf(transcurrido_s / tiempo_minimo_logo, 0.0, 1.0)
		_actualizar_texto_progreso_carga(mini(99, int(round(ratio_t * 100.0))))
		await get_tree().process_frame
		transcurrido_s = float(Time.get_ticks_msec() - t_inicio_ms) / 1000.0

	_actualizar_texto_progreso_carga(100)
	_iniciar_precarga_segundo_plano_menu()
	await get_tree().create_timer(0.06).timeout


func _iniciar_precarga_segundo_plano_menu() -> void:
	if not is_inside_tree():
		return
	var cache: Dictionary = _obtener_cache_global_recursos()
	var pendientes: Array[String] = []
	for path in RECURSOS_SEGUNDO_PLANO:
		if not cache.has(path):
			pendientes.append(path)
			var st := ResourceLoader.load_threaded_get_status(path)
			if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS and st != ResourceLoader.THREAD_LOAD_LOADED:
				ResourceLoader.load_threaded_request(path)
	_completar_precarga_segundo_plano_async(pendientes)


func _completar_precarga_segundo_plano_async(pendientes: Array[String]) -> void:
	var cache: Dictionary = _obtener_cache_global_recursos()
	var menu_pausa_script := load("res://escenas/interfaz/menu_pausa.gd")
	var tex_idx: int = 0
	while (not pendientes.is_empty() or (menu_pausa_script and tex_idx >= 0)):
		if not is_inside_tree() or _iniciando_juego:
			return
		var siguientes: Array[String] = []
		for path in pendientes:
			var st := ResourceLoader.load_threaded_get_status(path)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				var res := ResourceLoader.load_threaded_get(path)
				if res:
					cache[path] = res
			elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				siguientes.append(path)
		pendientes = siguientes

		if menu_pausa_script and tex_idx >= 0:
			var terminado: bool = bool(menu_pausa_script.call("precargar_texturas_pausa_lote", 6))
			if terminado:
				tex_idx = -1
		await get_tree().process_frame


func _set_botones_menu_habilitados(habilitados: bool) -> void:
	for b in [btn_start, btn_load, btn_config, btn_exit, btn_musica, btn_dualidad, btn_idioma]:
		if b:
			b.disabled = not habilitados


func _reproducir_entrada_suave() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree() or _iniciando_juego:
		return

	# 0. En la pantalla del logo inicial muestra el circulo de carga y precarga todo el juego en RAM:
	await _precargar_todo_el_juego_en_logo()
	if not is_inside_tree() or _iniciando_juego:
		return

	if _contenedor_carga_logo:
		var tw_spinner := create_tween()
		tw_spinner.tween_property(_contenedor_carga_logo, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await tw_spinner.finished
		if not is_inside_tree() or _iniciando_juego:
			return
		_contenedor_carga_logo.visible = false

	# 0.5. Muestra "PRESS ANY KEY" al finalizar la carga y espera cualquier tecla o clic antes de entrar al menu:
	if _lbl_press_any_key:
		_press_any_key_activado = false
		_esperando_press_any_key = true
		_lbl_press_any_key.visible = true
		_lbl_press_any_key.modulate.a = 0.0
		_reproducir_sfx(_sfx_carga_inicio, -8.0)
		var tw_lbl_in := create_tween()
		tw_lbl_in.tween_property(_lbl_press_any_key, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await tw_lbl_in.finished
		if not is_inside_tree() or _iniciando_juego:
			return

		if not _press_any_key_activado:
			if _pulso_press_tween and _pulso_press_tween.is_valid():
				_pulso_press_tween.kill()
			_pulso_press_tween = create_tween()
			_pulso_press_tween.set_loops()
			_pulso_press_tween.tween_property(_lbl_press_any_key, "modulate:a", 0.55, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_pulso_press_tween.tween_property(_lbl_press_any_key, "modulate:a", 1.0, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await _press_any_key_confirmado
			if not is_inside_tree() or _iniciando_juego:
				return

		if _pulso_press_tween and _pulso_press_tween.is_valid():
			_pulso_press_tween.kill()
		_esperando_press_any_key = false
		var tw_lbl_out := create_tween()
		tw_lbl_out.tween_property(_lbl_press_any_key, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await tw_lbl_out.finished
		if not is_inside_tree() or _iniciando_juego:
			return
		_lbl_press_any_key.visible = false

	# 1. Al presionar tecla/clic, inicia la musica del menu, desbloquea el video y desvanece la pantalla del logo:
	if fondo_dual:
		fondo_dual.desbloquear()
	if not _musica_iniciada_en_carga:
		_musica_iniciada_en_carga = true
		_iniciar_musica_con_fade_in(1.10)

	if transicion_inicio:
		var tw_video := create_tween()
		tw_video.tween_property(transicion_inicio, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw_video.tween_callback(func():
			if is_instance_valid(transicion_inicio) and not _iniciando_juego:
				transicion_inicio.visible = false
				if _logo_rect:
					_logo_rect.visible = false
		)

	# 2. Luego aparece el nombre del juego (WAR OF BOSS).
	await get_tree().create_timer(0.25).timeout
	if not is_inside_tree() or _iniciando_juego:
		return
	if tex_titulo:
		var tw_titulo := create_tween()
		tw_titulo.tween_property(tex_titulo, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	# 3. Finalmente entran los botones del menu de forma agil y progresiva:
	await get_tree().create_timer(0.25).timeout
	if not is_inside_tree() or _iniciando_juego:
		return
	_set_botones_menu_habilitados(true)
	var tw_botones := create_tween()
	tw_botones.set_parallel(true)
	var botones_principales: Array[TextureButton] = [btn_start, btn_load, btn_config, btn_exit]
	for idx in range(botones_principales.size()):
		var b: TextureButton = botones_principales[idx]
		if b:
			tw_botones.tween_property(b, "modulate:a", 1.0, 0.65).set_delay(float(idx) * 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if barra_superior:
		tw_botones.tween_property(barra_superior, "modulate:a", 1.0, 0.65).set_delay(0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw_botones.finished
	_intro_en_curso = false


func _conectar_seniales() -> void:
	if btn_start:
		btn_start.pressed.connect(_on_start_pressed)
	if btn_load:
		btn_load.pressed.connect(_on_load_pressed)
	if btn_config:
		btn_config.pressed.connect(_on_config_pressed)
	if btn_exit:
		btn_exit.pressed.connect(_on_exit_pressed)

	if btn_musica:
		btn_musica.pressed.connect(_on_toggle_musica)
	if btn_dualidad:
		btn_dualidad.pressed.connect(_on_toggle_dualidad)
	if btn_idioma:
		btn_idioma.pressed.connect(_on_toggle_idioma)

	if btn_cfg_idioma:
		btn_cfg_idioma.pressed.connect(_on_toggle_idioma)
	if btn_cfg_dualidad:
		btn_cfg_dualidad.pressed.connect(_on_toggle_dualidad)
	if btn_cfg_musica:
		btn_cfg_musica.pressed.connect(_on_toggle_musica)
	if slider_volumen:
		slider_volumen.value_changed.connect(_on_volumen_changed)
	if btn_cfg_cerrar:
		btn_cfg_cerrar.pressed.connect(func():
			_reproducir_sfx(_sfx_click_boton, -8.0)
			panel_config.visible = false
		)

	if btn_cargar_cerrar:
		btn_cargar_cerrar.pressed.connect(func():
			_reproducir_sfx(_sfx_click_boton, -8.0)
			panel_cargar.visible = false
		)

	if fondo_dual:
		fondo_dual.dualidad_cambiada.connect(func(_nuevo): _actualizar_etiquetas_dualidad())

	for btn in [btn_start, btn_load, btn_config, btn_exit, btn_musica, btn_dualidad, btn_idioma, btn_cfg_idioma, btn_cfg_dualidad, btn_cfg_musica, btn_cfg_cerrar, btn_cargar_cerrar]:
		if btn:
			btn.mouse_entered.connect(_on_boton_hover.bind(btn))


func _asegurar_reproductores_sfx() -> void:
	if sfx_hover_boton and sfx_hover_boton.stream is AudioStreamMP3:
		(sfx_hover_boton.stream as AudioStreamMP3).loop = false
	if not _sfx_click_boton:
		_sfx_click_boton = _crear_sfx_player("SfxClickBoton", SFX_BOTON_CLICK, _calcular_db_sfx(-8.0))
	if not _sfx_carga_inicio:
		_sfx_carga_inicio = _crear_sfx_player("SfxCargaInicio", SFX_CARGA_INICIO, _calcular_db_sfx(-8.0))
	if not _sfx_carga_click:
		_sfx_carga_click = _crear_sfx_player("SfxCargaClick", SFX_CARGA_CLICK, _calcular_db_sfx(-8.0))


func _crear_sfx_player(nombre: String, stream: AudioStream, vol_db: float) -> AudioStreamPlayer:
	var existente := get_node_or_null(nombre) as AudioStreamPlayer
	if existente:
		return existente
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	var p := AudioStreamPlayer.new()
	p.name = nombre
	p.stream = stream
	p.volume_db = vol_db
	add_child(p)
	return p


func _calcular_db_sfx(offset_db: float) -> float:
	if _volumen_sfx_base_db <= -39.5:
		return -80.0
	return _volumen_sfx_base_db + offset_db


func _reproducir_sfx(player: AudioStreamPlayer, offset_db: float) -> void:
	if not player or not player.stream:
		return
	if player.stream is AudioStreamMP3:
		(player.stream as AudioStreamMP3).loop = false
	player.volume_db = _calcular_db_sfx(offset_db)
	player.stop()
	player.play()


func _reproducir_sfx_persistente(stream: AudioStream, offset_db: float) -> void:
	if not stream or not is_inside_tree() or not get_tree():
		return
	var root_vp := get_tree().root
	if not root_vp:
		return
	var previo := root_vp.get_node_or_null("SfxTransicionPersistente")
	if previo and is_instance_valid(previo):
		previo.queue_free()
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	var p := AudioStreamPlayer.new()
	p.name = "SfxTransicionPersistente"
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.stream = stream
	p.volume_db = _calcular_db_sfx(offset_db)
	root_vp.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _on_boton_hover(btn: BaseButton) -> void:
	if _iniciando_juego or _intro_en_curso or not btn or btn.disabled:
		return
	_reproducir_sfx(sfx_hover_boton, -10.0)


func _on_start_pressed() -> void:
	if _iniciando_juego:
		return
	_iniciando_juego = true
	_reproducir_sfx_persistente(SFX_INICIAR, -6.0)

	if panel_config:
		panel_config.visible = false
	if panel_cargar:
		panel_cargar.visible = false

	for b in [btn_start, btn_load, btn_config, btn_exit, btn_musica, btn_dualidad, btn_idioma]:
		if b:
			b.disabled = true

	var cache: Dictionary = _obtener_cache_global_recursos()
	if not cache.has(SCENE_MAPA):
		var req_status := ResourceLoader.load_threaded_get_status(SCENE_MAPA)
		if req_status != ResourceLoader.THREAD_LOAD_IN_PROGRESS and req_status != ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_request(SCENE_MAPA)

	if fondo_dual:
		fondo_dual.bloquear_para_inicio(true)

	if _musica_fade_tween and _musica_fade_tween.is_valid():
		_musica_fade_tween.kill()

	_esperando_press_any_key = false
	_press_any_key_activado = true
	if _pulso_press_tween and _pulso_press_tween.is_valid():
		_pulso_press_tween.kill()

	if transicion_inicio:
		if _logo_rect:
			_logo_rect.visible = false
		if _contenedor_carga_logo:
			_contenedor_carga_logo.visible = false
		if _lbl_press_any_key:
			_lbl_press_any_key.visible = false
		transicion_inicio.visible = true
		transicion_inicio.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(transicion_inicio, "modulate:a", 1.0, 0.32).set_trans(Tween.TRANS_SINE)
		if musica_menu and musica_menu.playing:
			tw.parallel().tween_property(musica_menu, "volume_db", -40.0, 0.32)
		await tw.finished

	if not get_tree():
		return

	if cache.has(SCENE_MAPA) and cache[SCENE_MAPA] is PackedScene:
		get_tree().change_scene_to_packed(cache[SCENE_MAPA] as PackedScene)
		return

	var status := ResourceLoader.load_threaded_get_status(SCENE_MAPA)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and _contenedor_carga_logo:
		_contenedor_carga_logo.visible = true
		_contenedor_carga_logo.modulate.a = 1.0
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(SCENE_MAPA)

	if not get_tree():
		return
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		var packed := ResourceLoader.load_threaded_get(SCENE_MAPA) as PackedScene
		if packed:
			cache[SCENE_MAPA] = packed
			get_tree().change_scene_to_packed(packed)
			return
	get_tree().change_scene_to_file(SCENE_MAPA)


func _on_load_pressed() -> void:
	_reproducir_sfx(_sfx_click_boton, -8.0)
	if panel_config:
		panel_config.visible = false
	_actualizar_panel_cargar()
	if panel_cargar:
		panel_cargar.visible = not panel_cargar.visible


func _configurar_boton_cargar_partida() -> void:
	if _btn_confirmar_carga or not panel_cargar or not btn_cargar_cerrar:
		return
	var vbox := btn_cargar_cerrar.get_parent()
	if not vbox:
		return
	_btn_confirmar_carga = Button.new()
	_btn_confirmar_carga.name = "BtnCargarPartidaMenu"
	_btn_confirmar_carga.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st_norm := btn_cargar_cerrar.get_theme_stylebox("normal")
	var st_hov := btn_cargar_cerrar.get_theme_stylebox("hover")
	if st_norm:
		_btn_confirmar_carga.add_theme_stylebox_override("normal", st_norm)
		_btn_confirmar_carga.add_theme_stylebox_override("focus", st_norm)
	if st_hov:
		_btn_confirmar_carga.add_theme_stylebox_override("hover", st_hov)
		_btn_confirmar_carga.add_theme_stylebox_override("pressed", st_hov)
	_btn_confirmar_carga.visible = false
	vbox.add_child(_btn_confirmar_carga)
	vbox.move_child(_btn_confirmar_carga, btn_cargar_cerrar.get_index())
	_btn_confirmar_carga.pressed.connect(_on_confirmar_carga_menu)
	_btn_confirmar_carga.mouse_entered.connect(_on_boton_hover.bind(_btn_confirmar_carga))

	_btn_eliminar_guardado = Button.new()
	_btn_eliminar_guardado.name = "BtnEliminarPartidaMenu"
	_btn_eliminar_guardado.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if st_norm is StyleBoxFlat:
		var st_del_norm := (st_norm as StyleBoxFlat).duplicate() as StyleBoxFlat
		st_del_norm.bg_color = Color(0.28, 0.05, 0.06, 0.92)
		st_del_norm.border_color = Color(0.85, 0.20, 0.20, 0.95)
		_btn_eliminar_guardado.add_theme_stylebox_override("normal", st_del_norm)
		_btn_eliminar_guardado.add_theme_stylebox_override("focus", st_del_norm)
	if st_hov is StyleBoxFlat:
		var st_del_hov := (st_hov as StyleBoxFlat).duplicate() as StyleBoxFlat
		st_del_hov.bg_color = Color(0.45, 0.08, 0.09, 0.98)
		st_del_hov.border_color = Color(1.0, 0.30, 0.28, 1.0)
		_btn_eliminar_guardado.add_theme_stylebox_override("hover", st_del_hov)
		_btn_eliminar_guardado.add_theme_stylebox_override("pressed", st_del_hov)
	_btn_eliminar_guardado.add_theme_color_override("font_color", Color(1.0, 0.72, 0.72, 1.0))
	_btn_eliminar_guardado.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.92, 1.0))
	_btn_eliminar_guardado.visible = false
	vbox.add_child(_btn_eliminar_guardado)
	vbox.move_child(_btn_eliminar_guardado, btn_cargar_cerrar.get_index())
	_btn_eliminar_guardado.pressed.connect(_on_eliminar_guardado_menu)
	_btn_eliminar_guardado.mouse_entered.connect(_on_boton_hover.bind(_btn_eliminar_guardado))


func _actualizar_panel_cargar() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_FILE_PATH)
	var tiene_guardado: bool = (err == OK and (cfg.has_section("boss") or cfg.has_section("player")))
	if tiene_guardado:
		var summoned: bool = bool(cfg.get_value("boss", "is_boss_summoned", false))
		var fase: int = int(cfg.get_value("boss", "current_phase", 2))
		var hp: int = int(cfg.get_value("boss", "current_health", 650))
		var fecha: String = str(cfg.get_value("meta", "saved_at", ""))
		if idioma_actual == Idioma.ES:
			var estado_es: String = ("Fase %d (%d HP)" % [fase, hp]) if summoned else "Antes de invocar a Gaius"
			if lbl_cargar_desc:
				lbl_cargar_desc.text = "Partida: %s\n%s" % [estado_es, fecha] if fecha != "" else ("Partida: %s" % estado_es)
			if _btn_confirmar_carga:
				_btn_confirmar_carga.text = "Cargar partida"
				_btn_confirmar_carga.visible = true
			if _btn_eliminar_guardado:
				_btn_eliminar_guardado.text = "Eliminar partida"
				_btn_eliminar_guardado.visible = true
		else:
			var estado_en: String = ("Phase %d (%d HP)" % [fase, hp]) if summoned else "Before summoning Gaius"
			if lbl_cargar_desc:
				lbl_cargar_desc.text = "Save: %s\n%s" % [estado_en, fecha] if fecha != "" else ("Save: %s" % estado_en)
			if _btn_confirmar_carga:
				_btn_confirmar_carga.text = "Load saved game"
				_btn_confirmar_carga.visible = true
			if _btn_eliminar_guardado:
				_btn_eliminar_guardado.text = "Delete saved game"
				_btn_eliminar_guardado.visible = true
	else:
		if lbl_cargar_desc:
			lbl_cargar_desc.text = "No hay partidas guardadas todavia." if idioma_actual == Idioma.ES else "No saved games found yet."
		if _btn_confirmar_carga:
			_btn_confirmar_carga.visible = false
		if _btn_eliminar_guardado:
			_btn_eliminar_guardado.visible = false


func eliminar_partida_guardada() -> bool:
	var tree := get_tree()
	if tree and tree.root and tree.root.has_meta("war_of_boss_cargar_al_iniciar"):
		tree.root.remove_meta("war_of_boss_cargar_al_iniciar")
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE_PATH)) == OK


func _on_eliminar_guardado_menu() -> void:
	_reproducir_sfx(_sfx_click_boton, -8.0)
	var eliminada: bool = eliminar_partida_guardada()
	_actualizar_panel_cargar()
	if eliminada and lbl_cargar_desc:
		lbl_cargar_desc.text = "Partida guardada eliminada." if idioma_actual == Idioma.ES else "Saved game deleted."


func _on_confirmar_carga_menu() -> void:
	if _iniciando_juego or not get_tree():
		return
	get_tree().root.set_meta("war_of_boss_cargar_al_iniciar", true)
	_on_start_pressed()


func _on_config_pressed() -> void:
	_reproducir_sfx(_sfx_click_boton, -8.0)
	if panel_cargar:
		panel_cargar.visible = false
	if panel_config:
		panel_config.visible = not panel_config.visible


func _on_exit_pressed() -> void:
	_reproducir_sfx(_sfx_click_boton, -8.0)
	if get_tree():
		get_tree().quit()


func _on_toggle_dualidad() -> void:
	_reproducir_sfx(_sfx_click_boton, -8.0)
	if fondo_dual:
		fondo_dual.alternar_dualidad(true)


func _on_toggle_idioma() -> void:
	_reproducir_sfx(_sfx_click_boton, -8.0)
	var nuevo: Idioma = Idioma.ES if idioma_actual == Idioma.EN else Idioma.EN
	_aplicar_idioma(nuevo)


func _preparar_musica_sin_reproducir() -> void:
	if not musica_menu:
		return
	_playlist_musica.clear()
	_indice_pista_musica = 0
	if musica_menu.stream:
		if musica_menu.stream is AudioStreamMP3:
			(musica_menu.stream as AudioStreamMP3).loop = false
		_playlist_musica.append(musica_menu.stream)
	if ResourceLoader.exists(PATH_MUSICA_MENU_2):
		var segunda_pista := ResourceLoader.load(PATH_MUSICA_MENU_2) as AudioStream
		if segunda_pista:
			if segunda_pista is AudioStreamMP3:
				(segunda_pista as AudioStreamMP3).loop = false
			_playlist_musica.append(segunda_pista)
	if _playlist_musica.is_empty():
		return
	# Si solo hay una pista, mantiene loop; con 2 o mas pistas, avanza en secuencia al terminar cada una:
	if _playlist_musica.size() == 1 and _playlist_musica[0] is AudioStreamMP3:
		(_playlist_musica[0] as AudioStreamMP3).loop = true
	musica_menu.stream = _playlist_musica[0]
	if not musica_menu.finished.is_connected(_on_musica_finished):
		musica_menu.finished.connect(_on_musica_finished)
	musica_menu.stop()
	musica_menu.volume_db = -36.0
	_actualizar_etiquetas_musica()


func _iniciar_musica_con_fade_in(duracion: float = 1.15) -> void:
	if not musica_menu or not musica_menu.stream:
		return
	if _musica_pausada or _iniciando_juego:
		return
	if _musica_fade_tween and _musica_fade_tween.is_valid():
		_musica_fade_tween.kill()
	musica_menu.stream_paused = false
	musica_menu.volume_db = -36.0
	if not musica_menu.playing:
		musica_menu.play()
	_musica_fade_tween = create_tween()
	_musica_fade_tween.tween_property(musica_menu, "volume_db", _volumen_musica_objetivo_db, duracion).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_actualizar_etiquetas_musica()


func _on_musica_finished() -> void:
	if not musica_menu or _musica_pausada or _iniciando_juego:
		return
	if not _playlist_musica.is_empty():
		_indice_pista_musica = (_indice_pista_musica + 1) % _playlist_musica.size()
		musica_menu.stream = _playlist_musica[_indice_pista_musica]
	musica_menu.volume_db = _volumen_musica_objetivo_db
	musica_menu.play()


func _on_toggle_musica() -> void:
	_reproducir_sfx(_sfx_click_boton, -8.0)
	_musica_pausada = not _musica_pausada
	if _musica_fade_tween and _musica_fade_tween.is_valid():
		_musica_fade_tween.kill()
	if musica_menu:
		if not _musica_pausada:
			musica_menu.volume_db = _volumen_musica_objetivo_db
			if not musica_menu.playing:
				musica_menu.play()
		musica_menu.stream_paused = _musica_pausada
	_actualizar_etiquetas_musica()


func _on_volumen_changed(val_pct: float) -> void:
	var lin: float = clampf(val_pct / 100.0, 0.0, 1.0)
	var db: float = -40.0 if lin <= 0.01 else linear_to_db(lin)
	_volumen_sfx_base_db = db
	_volumen_musica_objetivo_db = -80.0 if lin <= 0.01 else (db - 8.0)
	if _musica_fade_tween and _musica_fade_tween.is_valid():
		_musica_fade_tween.kill()
	if fondo_dual:
		fondo_dual.volumen_normal_db = db
	if sfx_hover_boton:
		sfx_hover_boton.volume_db = _calcular_db_sfx(-10.0)
	if _sfx_click_boton:
		_sfx_click_boton.volume_db = _calcular_db_sfx(-8.0)
	if _sfx_carga_inicio:
		_sfx_carga_inicio.volume_db = _calcular_db_sfx(-8.0)
	if _sfx_carga_click:
		_sfx_carga_click.volume_db = _calcular_db_sfx(-8.0)
	if musica_menu:
		musica_menu.volume_db = _volumen_musica_objetivo_db
	if lbl_volumen_valor:
		lbl_volumen_valor.text = "%d%%" % int(round(val_pct))


func _aplicar_idioma(lang: Idioma) -> void:
	idioma_actual = lang
	var pack: Dictionary = BOTONES_TEXTURAS[lang]

	_asignar_texturas_boton(btn_start, pack["start_n"], pack["start_h"])
	_asignar_texturas_boton(btn_load, pack["load_n"], pack["load_h"])
	_asignar_texturas_boton(btn_config, pack["config_n"], pack["config_h"])
	_asignar_texturas_boton(btn_exit, pack["exit_n"], pack["exit_h"])

	if tex_titulo:
		tex_titulo.texture = _atlas_es if lang == Idioma.ES else _atlas_en

	if lang == Idioma.ES:
		if btn_idioma:
			btn_idioma.text = "Idioma: ES"
		if lbl_config_titulo:
			lbl_config_titulo.text = "CONFIGURACION"
		if btn_cfg_idioma:
			btn_cfg_idioma.text = "Espanol"
		if btn_cfg_cerrar:
			btn_cfg_cerrar.text = "Cerrar"
		if lbl_cargar_titulo:
			lbl_cargar_titulo.text = "CARGAR PARTIDA"
		if lbl_cargar_desc:
			lbl_cargar_desc.text = "No hay partidas guardadas todavia."
		if btn_cargar_cerrar:
			btn_cargar_cerrar.text = "Cerrar"
	else:
		if btn_idioma:
			btn_idioma.text = "Language: EN"
		if lbl_config_titulo:
			lbl_config_titulo.text = "CONFIGURATION"
		if btn_cfg_idioma:
			btn_cfg_idioma.text = "English"
		if btn_cfg_cerrar:
			btn_cfg_cerrar.text = "Close"
		if lbl_cargar_titulo:
			lbl_cargar_titulo.text = "LOAD GAME"
		if lbl_cargar_desc:
			lbl_cargar_desc.text = "No saved games found yet."
		if btn_cargar_cerrar:
			btn_cargar_cerrar.text = "Close"

	_actualizar_panel_cargar()
	_actualizar_etiquetas_dualidad()
	_actualizar_etiquetas_musica()


func _actualizar_etiquetas_musica() -> void:
	if idioma_actual == Idioma.ES:
		if btn_musica:
			btn_musica.text = "Musica: Pausada" if _musica_pausada else "Musica: ON"
		if btn_cfg_musica:
			btn_cfg_musica.text = "Pausada" if _musica_pausada else "Activa"
	else:
		if btn_musica:
			btn_musica.text = "Music: Paused" if _musica_pausada else "Music: ON"
		if btn_cfg_musica:
			btn_cfg_musica.text = "Paused" if _musica_pausada else "Playing"


func _actualizar_etiquetas_dualidad() -> void:
	var es_jefe: bool = true
	if fondo_dual:
		es_jefe = (fondo_dual.obtener_personaje_activo() == FondoDualMenu.Personaje.JEFE)

	var nombre_modo: String
	if idioma_actual == Idioma.ES:
		nombre_modo = "Jefe" if es_jefe else "Soldado"
		if btn_dualidad:
			btn_dualidad.text = "Fondo: %s" % nombre_modo
		if btn_cfg_dualidad:
			btn_cfg_dualidad.text = nombre_modo
	else:
		nombre_modo = "Boss" if es_jefe else "Soldier"
		if btn_dualidad:
			btn_dualidad.text = "Mode: %s" % nombre_modo
		if btn_cfg_dualidad:
			btn_cfg_dualidad.text = nombre_modo


func _asignar_texturas_boton(btn: TextureButton, normal_tex: Texture2D, hover_tex: Texture2D) -> void:
	if not btn:
		return
	btn.texture_normal = normal_tex
	btn.texture_hover = hover_tex
	btn.texture_pressed = hover_tex
	btn.texture_focused = hover_tex
