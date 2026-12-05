extends CanvasLayer

## Menu de pausa radial nativo adaptado desde MENU DE PAUSA (HTML/CSS/JS):
## - Usa los 9 recortes normales y 54 fotogramas de glitch (6 por boton).
## - Replica la colision polar + franja paralela exacta (halfGap) y la secuencia no lineal de glitch.
## - Integra guardar/cargar partida, ajustes en vivo, controles y creditos sin fugas de entrada al jugador 3D.

const EfectoOndaClicScript = preload("res://escenas/interfaz/efecto_onda_clic.gd")

const SAVE_FILE_PATH: String = "user://partida_guardada.cfg"
const PATH_NORMAL_DIR: String = "res://recursos_menu/pausa/normal/"
const PATH_HOVER_DIR: String = "res://recursos_menu/pausa/hover/"
const SFX_PAUSA_POP: AudioStream = preload("res://audio/efectos/pausa_pop.mp3")
const SFX_PAUSA_CLICK: AudioStream = preload("res://audio/efectos/pausa_click.mp3")
const SFX_PAUSA_TONO: AudioStream = preload("res://audio/efectos/pausa_tono.mp3")
const SFX_PAUSA_TRANSICION: AudioStream = preload("res://audio/efectos/pausa_transicion.mp3")

# Metricas exactas de assets/botones/layout.js:
const FRAME_SIZE: float = 1720.0
const CENTER: Vector2 = Vector2(859.8, 859.7)
const R_CENTER: float = 316.5
const R_INNER: float = 480.5
const R_OUTER: float = 813.5
const HALF_GAP: float = 10.75

# Secuencia organica no lineal de 11 pulsos (styles.css -> 0.88s):
# 1 -> 4 -> 2 -> 5 -> 3 -> 6 -> 2 -> 5 -> 4 -> 1 -> 6
const GLITCH_DURATION: float = 0.88
const GLITCH_ENTER_DURATION: float = 0.11
const GLITCH_THRESHOLDS: Array[float] = [0.0, 0.13, 0.20, 0.32, 0.39, 0.51, 0.59, 0.66, 0.75, 0.85, 0.93]
const GLITCH_FRAMES: Array[int] = [0, 3, 1, 4, 2, 5, 1, 4, 3, 0, 5]

const BUTTON_DEFS: Array[Dictionary] = [
	{"id": "cerrar", "label": "CERRAR", "type": "center", "start_deg": 0.0, "end_deg": 360.0, "left_pct": 29.7674, "top_pct": 29.7674, "width_pct": 40.4651, "height_pct": 40.4651},
	{"id": "menu", "label": "MENU", "type": "slice", "start_deg": 225.0, "end_deg": 270.0, "left_pct": 15.2326, "top_pct": 0.7558, "width_pct": 35.9884, "height_pct": 30.8721},
	{"id": "guardar", "label": "GUARDAR", "type": "slice", "start_deg": 270.0, "end_deg": 315.0, "left_pct": 48.7791, "top_pct": 0.7558, "width_pct": 35.9884, "height_pct": 30.8140},
	{"id": "cargar", "label": "CARGAR", "type": "slice", "start_deg": 315.0, "end_deg": 360.0, "left_pct": 68.4302, "top_pct": 15.2326, "width_pct": 30.7558, "height_pct": 36.0465},
	{"id": "ajustes", "label": "AJUSTES", "type": "slice", "start_deg": 0.0, "end_deg": 45.0, "left_pct": 68.3721, "top_pct": 48.7791, "width_pct": 30.8140, "height_pct": 35.9884},
	{"id": "salir", "label": "SALIR", "type": "slice", "start_deg": 45.0, "end_deg": 90.0, "left_pct": 48.7791, "top_pct": 68.3721, "width_pct": 36.0465, "height_pct": 30.8140},
	{"id": "creditos", "label": "CREDITOS", "type": "slice", "start_deg": 90.0, "end_deg": 135.0, "left_pct": 15.2326, "top_pct": 68.3721, "width_pct": 36.0465, "height_pct": 30.8140},
	{"id": "reiniciar", "label": "REINICIAR", "type": "slice", "start_deg": 135.0, "end_deg": 180.0, "left_pct": 0.8140, "top_pct": 48.7791, "width_pct": 30.8140, "height_pct": 35.9884},
	{"id": "controles", "label": "CONTROLES", "type": "slice", "start_deg": 180.0, "end_deg": 225.0, "left_pct": 0.7558, "top_pct": 15.2326, "width_pct": 30.8721, "height_pct": 36.0465},
]

@onready var backdrop: Control = $Backdrop
@onready var dim_overlay: ColorRect = $Backdrop/DimOverlay
@onready var radial_menu: Control = $Backdrop/RadialMenu
@onready var sfx_hover_boton: AudioStreamPlayer = $SfxHoverBoton

var _efecto_onda: Control = null
var _fuente_titulo_modal: Font = null
var _fuente_nitida_modal: Font = null
var _button_entries: Dictionary = {} # id -> { "def": Dict, "layer": Control, "tex_rect": TextureRect, "normal": Texture2D, "hover": Array[Texture2D] }
var _button_order: Array[String] = []

var _hovered_id: String = ""
var _focused_id: String = ""
var _pressed_id: String = ""
var _focus_idx: int = -1
var _glitch_time: float = 0.0
var _enter_anim_time: float = 0.0
var _open_tween: Tween = null
var _sfx_click_pausa: AudioStreamPlayer = null
var _sfx_tono_pausa: AudioStreamPlayer = null
var _sfx_transicion_pausa: AudioStreamPlayer = null

var _submodal_panel: PanelContainer = null
var _submodal_title: Label = null
var _submodal_body: VBoxContainer = null
var _submodal_btn_back: Button = null
var _style_btn_normal: StyleBoxFlat = null
var _style_btn_hover: StyleBoxFlat = null
var _style_btn_pressed: StyleBoxFlat = null

static var _texturas_pausa_cache: Dictionary = {} # path -> Texture2D


static func _obtener_textura_pausa(path: String) -> Texture2D:
	if _texturas_pausa_cache.has(path):
		return _texturas_pausa_cache[path] as Texture2D
	var tex := ResourceLoader.load(path) as Texture2D
	if tex:
		_texturas_pausa_cache[path] = tex
	return tex


static func precargar_texturas_pausa_lote(lote_max: int = -1) -> bool:
	var cargadas: int = 0
	for def in BUTTON_DEFS:
		var bid: String = str(def["id"])
		var paths: Array[String] = [PATH_NORMAL_DIR + bid + ".png"]
		for f_idx in range(1, 7):
			paths.append("%s%s_%d.png" % [PATH_HOVER_DIR, bid, f_idx])
		for p in paths:
			if not _texturas_pausa_cache.has(p):
				_obtener_textura_pausa(p)
				cargadas += 1
				if lote_max > 0 and cargadas >= lote_max:
					return false
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_nodes()
	_cargar_texturas_y_construir_rueda()
	_construir_submodal()

	if backdrop:
		backdrop.visible = false
		if not backdrop.gui_input.is_connected(_on_backdrop_gui_input):
			backdrop.gui_input.connect(_on_backdrop_gui_input)
		if not _efecto_onda:
			_efecto_onda = EfectoOndaClicScript.new()
			backdrop.add_child(_efecto_onda)

	if radial_menu:
		if not radial_menu.gui_input.is_connected(_on_backdrop_gui_input):
			radial_menu.gui_input.connect(_on_backdrop_gui_input)

	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_actualizar_geometria_radial):
		vp.size_changed.connect(_actualizar_geometria_radial)
	_actualizar_geometria_radial()

	# Si el jugador eligio "Cargar partida" desde el menu principal, restaura la instantanea al cargar el mapa:
	var tree := get_tree()
	if tree and tree.root and tree.root.has_meta("war_of_boss_cargar_al_iniciar"):
		var wants_load: bool = bool(tree.root.get_meta("war_of_boss_cargar_al_iniciar"))
		tree.root.remove_meta("war_of_boss_cargar_al_iniciar")
		if wants_load:
			call_deferred("_cargar_al_entrar_al_mapa")


func _cargar_al_entrar_al_mapa() -> void:
	if not is_inside_tree() or not get_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree():
		cargar_partida_guardada(false)


func _ensure_nodes() -> void:
	if not backdrop:
		backdrop = get_node_or_null("Backdrop")
	if backdrop and not dim_overlay:
		dim_overlay = backdrop.get_node_or_null("DimOverlay")
	if backdrop and not radial_menu:
		radial_menu = backdrop.get_node_or_null("RadialMenu")
	if not sfx_hover_boton:
		sfx_hover_boton = get_node_or_null("SfxHoverBoton")
	_asegurar_reproductores_sfx()


func _asegurar_reproductores_sfx() -> void:
	if sfx_hover_boton and sfx_hover_boton.stream is AudioStreamMP3:
		(sfx_hover_boton.stream as AudioStreamMP3).loop = false
	if not _sfx_click_pausa:
		_sfx_click_pausa = _crear_sfx_pausa_player("SfxClickPausa", SFX_PAUSA_CLICK, -8.0)
	if not _sfx_tono_pausa:
		_sfx_tono_pausa = _crear_sfx_pausa_player("SfxTonoPausa", SFX_PAUSA_TONO, -7.0)
	if not _sfx_transicion_pausa:
		_sfx_transicion_pausa = _crear_sfx_pausa_player("SfxTransicionPausa", SFX_PAUSA_TRANSICION, -8.0)


func _crear_sfx_pausa_player(nombre: String, stream: AudioStream, vol_db: float) -> AudioStreamPlayer:
	var existente := get_node_or_null(nombre) as AudioStreamPlayer
	if existente:
		return existente
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	var p := AudioStreamPlayer.new()
	p.name = nombre
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.stream = stream
	p.volume_db = vol_db
	add_child(p)
	return p


func _crear_fuente_titulo_modal() -> Font:
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Georgia", "Times New Roman", "Palatino Linotype", "Serif"])
	sys.font_weight = 700
	sys.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sys.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	sys.oversampling = 2.5
	var fv := FontVariation.new()
	fv.base_font = sys
	fv.spacing_glyph = 1
	return fv


func _crear_fuente_nitida_modal() -> Font:
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Segoe UI", "Trebuchet MS", "Arial", "Sans-Serif"])
	sys.font_weight = 600
	sys.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	sys.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	sys.oversampling = 2.5
	return sys


func _cargar_texturas_y_construir_rueda() -> void:
	if not radial_menu or not _button_entries.is_empty():
		return

	if not _fuente_titulo_modal:
		_fuente_titulo_modal = _crear_fuente_titulo_modal()
	if not _fuente_nitida_modal:
		_fuente_nitida_modal = _crear_fuente_nitida_modal()

	radial_menu.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	for child in radial_menu.get_children():
		child.queue_free()
	_button_order.clear()

	for def in BUTTON_DEFS:
		var bid: String = str(def["id"])
		_button_order.append(bid)

		var normal_tex := _obtener_textura_pausa(PATH_NORMAL_DIR + bid + ".png")
		var hover_frames: Array[Texture2D] = []
		if _texturas_pausa_cache.has("%s%s_1.png" % [PATH_HOVER_DIR, bid]):
			for f_idx in range(1, 7):
				var h_tex := _obtener_textura_pausa("%s%s_%d.png" % [PATH_HOVER_DIR, bid, f_idx])
				if h_tex:
					hover_frames.append(h_tex)

		var layer := Control.new()
		layer.name = "BtnLayer_" + bid
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l_pct: float = float(def["left_pct"]) / 100.0
		var t_pct: float = float(def["top_pct"]) / 100.0
		var w_pct: float = float(def["width_pct"]) / 100.0
		var h_pct: float = float(def["height_pct"]) / 100.0
		layer.anchor_left = l_pct
		layer.anchor_top = t_pct
		layer.anchor_right = l_pct + w_pct
		layer.anchor_bottom = t_pct + h_pct
		layer.offset_left = 0.0
		layer.offset_top = 0.0
		layer.offset_right = 0.0
		layer.offset_bottom = 0.0
		radial_menu.add_child(layer)

		var tex_rect := TextureRect.new()
		tex_rect.name = "Tex_" + bid
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		tex_rect.anchor_left = 0.0
		tex_rect.anchor_top = 0.0
		tex_rect.anchor_right = 1.0
		tex_rect.anchor_bottom = 1.0
		tex_rect.offset_left = 0.0
		tex_rect.offset_top = 0.0
		tex_rect.offset_right = 0.0
		tex_rect.offset_bottom = 0.0
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
		tex_rect.texture = normal_tex
		layer.add_child(tex_rect)

		_button_entries[bid] = {
			"def": def,
			"layer": layer,
			"tex_rect": tex_rect,
			"normal": normal_tex,
			"hover": hover_frames,
		}


func _asegurar_hover_lote_en_segundo_plano(lote_max: int = -1) -> bool:
	var cargadas: int = 0
	for def in BUTTON_DEFS:
		var bid: String = str(def["id"])
		if not _button_entries.has(bid):
			continue
		var entry: Dictionary = _button_entries[bid]
		var hover_arr: Array = entry["hover"]
		if hover_arr.size() >= 6:
			continue
		for f_idx in range(hover_arr.size() + 1, 7):
			var h_tex := _obtener_textura_pausa("%s%s_%d.png" % [PATH_HOVER_DIR, bid, f_idx])
			if h_tex:
				hover_arr.append(h_tex)
			cargadas += 1
			if lote_max > 0 and cargadas >= lote_max:
				return false
	return true


func _actualizar_geometria_radial() -> void:
	if not radial_menu:
		return
	var vp := get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp else Vector2(1280.0, 720.0)
	var lado: float = clampf(minf(vp_size.x, vp_size.y) * 0.89, 300.0, 700.0)
	var half: float = lado * 0.5
	radial_menu.anchor_left = 0.5
	radial_menu.anchor_top = 0.5
	radial_menu.anchor_right = 0.5
	radial_menu.anchor_bottom = 0.5
	radial_menu.offset_left = -half
	radial_menu.offset_top = -half
	radial_menu.offset_right = half
	radial_menu.offset_bottom = half
	radial_menu.pivot_offset = Vector2(half, half)

	for bid in _button_entries.keys():
		var layer := _button_entries[bid]["layer"] as Control
		if layer:
			var d_def: Dictionary = _button_entries[bid]["def"]
			layer.pivot_offset = Vector2(lado * float(d_def["width_pct"]) * 0.005, lado * float(d_def["height_pct"]) * 0.005)


# Evalua colision exacta sobre el circulo central y los 8 sectores anulares con franja paralela halfGap:
func _hit_test_radial(local_pos: Vector2) -> String:
	if not radial_menu:
		return ""
	var sz: Vector2 = radial_menu.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return ""
	if local_pos.x < 0.0 or local_pos.y < 0.0 or local_pos.x > sz.x or local_pos.y > sz.y:
		return ""

	var v := Vector2((local_pos.x / sz.x) * FRAME_SIZE, (local_pos.y / sz.y) * FRAME_SIZE)
	var d: Vector2 = v - CENTER
	var r: float = d.length()

	if r <= R_CENTER:
		return "cerrar"
	if r < R_INNER or r > R_OUTER:
		return ""

	var ang_deg: float = fposmod(rad_to_deg(atan2(d.y, d.x)), 360.0)
	for def in BUTTON_DEFS:
		if str(def["type"]) != "slice":
			continue
		var s_deg: float = float(def["start_deg"])
		var e_deg: float = float(def["end_deg"])
		if ang_deg >= s_deg and ang_deg < e_deg:
			var gap_start: float = r * sin(deg_to_rad(ang_deg - s_deg))
			var gap_end: float = r * sin(deg_to_rad(e_deg - ang_deg))
			if gap_start >= HALF_GAP and gap_end >= HALF_GAP:
				return str(def["id"])
			return ""
	return ""


func _process(delta: float) -> void:
	if not Engine.is_editor_hint() and not _button_entries.is_empty():
		_asegurar_hover_lote_en_segundo_plano(4)

	if not backdrop or not backdrop.visible:
		return
	if _is_submodal_open():
		return

	var activo_id: String = _hovered_id if _hovered_id != "" else _focused_id
	if activo_id != "":
		_glitch_time = fposmod(_glitch_time + delta, GLITCH_DURATION)
		_enter_anim_time = minf(_enter_anim_time + delta, GLITCH_ENTER_DURATION)

	_actualizar_visuales_botones(delta)


func _obtener_frame_glitch_actual() -> int:
	var norm_t: float = clampf(_glitch_time / GLITCH_DURATION, 0.0, 0.9999)
	var frame_idx: int = GLITCH_FRAMES[0]
	for i in range(GLITCH_THRESHOLDS.size()):
		if norm_t >= GLITCH_THRESHOLDS[i]:
			frame_idx = GLITCH_FRAMES[i]
		else:
			break
	return frame_idx


func _actualizar_visuales_botones(delta: float) -> void:
	var activo_id: String = _hovered_id if _hovered_id != "" else _focused_id
	var frame_idx: int = _obtener_frame_glitch_actual()
	var jitter_x: float = 0.0
	if activo_id != "" and _pressed_id != activo_id and _enter_anim_time < GLITCH_ENTER_DURATION:
		var prog: float = _enter_anim_time / GLITCH_ENTER_DURATION
		jitter_x = 1.5 if prog < 0.45 else -1.0

	for bid in _button_entries.keys():
		var entry: Dictionary = _button_entries[bid]
		var layer := entry["layer"] as Control
		var tex_rect := entry["tex_rect"] as TextureRect
		var normal_tex := entry["normal"] as Texture2D
		var hover_list: Array = entry["hover"]
		if not layer or not tex_rect:
			continue

		var is_active: bool = (bid == activo_id)
		var is_pressed: bool = (bid == _pressed_id)

		if is_active and not hover_list.is_empty():
			var idx: int = clampi(frame_idx, 0, hover_list.size() - 1)
			tex_rect.texture = hover_list[idx] as Texture2D
		else:
			tex_rect.texture = normal_tex

		var dx: float = jitter_x if (is_active and not is_pressed) else 0.0
		tex_rect.offset_left = dx
		tex_rect.offset_right = dx

		var target_scale: Vector2 = Vector2(0.985, 0.985) if is_pressed else Vector2.ONE
		if layer.pivot_offset == Vector2.ZERO and layer.size != Vector2.ZERO:
			layer.pivot_offset = layer.size * 0.5
		if is_pressed:
			layer.scale = target_scale
		else:
			layer.scale = layer.scale.lerp(target_scale, clampf(delta * 18.0, 0.0, 1.0))


func _set_hovered_button(new_id: String) -> void:
	if new_id == _hovered_id:
		return
	_hovered_id = new_id
	if _hovered_id != "":
		_focused_id = ""
		_glitch_time = 0.0
		_enter_anim_time = 0.0
		_play_hover_sfx()
		if radial_menu:
			radial_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		if radial_menu:
			radial_menu.mouse_default_cursor_shape = Control.CURSOR_ARROW


func _set_focused_button(new_id: String) -> void:
	if new_id == _focused_id:
		return
	_focused_id = new_id
	if _focused_id != "":
		_glitch_time = 0.0
		_enter_anim_time = 0.0
		_play_hover_sfx()


func _clear_all_button_states() -> void:
	_hovered_id = ""
	_focused_id = ""
	_pressed_id = ""
	_focus_idx = -1
	_glitch_time = 0.0
	_enter_anim_time = GLITCH_ENTER_DURATION
	if radial_menu:
		radial_menu.mouse_default_cursor_shape = Control.CURSOR_ARROW
	for bid in _button_entries.keys():
		var entry: Dictionary = _button_entries[bid]
		var layer := entry["layer"] as Control
		var tex_rect := entry["tex_rect"] as TextureRect
		if layer:
			layer.scale = Vector2.ONE
		if tex_rect:
			tex_rect.offset_left = 0.0
			tex_rect.offset_right = 0.0
			tex_rect.texture = entry["normal"] as Texture2D


func _play_sfx_node(player: AudioStreamPlayer, vol_db: float, pitch: float = 1.0) -> void:
	_asegurar_reproductores_sfx()
	if not player or not player.stream:
		return
	if player.stream is AudioStreamMP3:
		(player.stream as AudioStreamMP3).loop = false
	player.volume_db = vol_db
	player.pitch_scale = pitch
	player.stop()
	player.play()


func _play_hover_sfx() -> void:
	if sfx_hover_boton and not sfx_hover_boton.stream:
		sfx_hover_boton.stream = SFX_PAUSA_POP
	_play_sfx_node(sfx_hover_boton, -10.0, 1.0)


func _play_click_sfx() -> void:
	_play_sfx_node(_sfx_click_pausa, -8.0, 1.0)


func _play_tono_sfx() -> void:
	_play_sfx_node(_sfx_tono_pausa, -7.0, 1.0)


func _play_transicion_sfx(pitch: float = 1.0) -> void:
	_play_sfx_node(_sfx_transicion_pausa, -8.0, pitch)


func _play_persistente_sfx(stream: AudioStream, vol_db: float) -> void:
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
	p.volume_db = vol_db
	root_vp.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not backdrop or not backdrop.visible or _is_submodal_open():
		return

	if event is InputEventMouseMotion:
		var local_p: Vector2 = radial_menu.get_local_mouse_position() if radial_menu else Vector2(-1.0, -1.0)
		_set_hovered_button(_hit_test_radial(local_p))
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var local_p: Vector2 = radial_menu.get_local_mouse_position() if radial_menu else Vector2(-1.0, -1.0)
			var hit_id: String = _hit_test_radial(local_p)
			if backdrop:
				backdrop.accept_event()
			if mb.pressed:
				_pressed_id = hit_id
				_set_hovered_button(hit_id)
			else:
				var target_id: String = _pressed_id
				_pressed_id = ""
				if target_id != "" and hit_id == target_id:
					_ejecutar_accion(target_id)
			_actualizar_visuales_botones(0.016)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev := event as InputEventKey
		if key_ev.physical_keycode == KEY_ESCAPE:
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()
			var tree := get_tree()
			if tree and tree.paused:
				if _is_submodal_open():
					_cerrar_submodal()
				else:
					resume()
			else:
				pause()
			return

		var tree_cur := get_tree()
		if tree_cur and tree_cur.paused and backdrop and backdrop.visible and not _is_submodal_open():
			if key_ev.physical_keycode == KEY_TAB or key_ev.physical_keycode == KEY_RIGHT or key_ev.physical_keycode == KEY_DOWN:
				if _focus_idx < 0:
					_focus_idx = 0
				else:
					_focus_idx = (_focus_idx + 1) % _button_order.size()
				_set_focused_button(_button_order[_focus_idx])
				get_viewport().set_input_as_handled()
			elif key_ev.physical_keycode == KEY_LEFT or key_ev.physical_keycode == KEY_UP:
				if _focus_idx <= 0:
					_focus_idx = _button_order.size() - 1
				else:
					_focus_idx -= 1
				_set_focused_button(_button_order[_focus_idx])
				get_viewport().set_input_as_handled()
			elif key_ev.physical_keycode == KEY_ENTER or key_ev.physical_keycode == KEY_KP_ENTER or key_ev.physical_keycode == KEY_SPACE:
				var target_key_id: String = _focused_id if _focused_id != "" else _hovered_id
				if target_key_id != "":
					get_viewport().set_input_as_handled()
					_ejecutar_accion(target_key_id)


func _ejecutar_accion(action_id: String) -> void:
	match action_id:
		"cerrar":
			resume()
		"reiniciar":
			retry_game()
		"menu":
			go_to_main_menu()
		"salir":
			_play_click_sfx()
			quit_game()
		"guardar":
			if guardar_partida_actual():
				_play_tono_sfx()
			_abrir_submodal_guardar()
		"cargar":
			_play_click_sfx()
			_abrir_submodal_cargar()
		"ajustes":
			_play_click_sfx()
			_abrir_submodal_ajustes()
		"controles":
			_play_click_sfx()
			_abrir_submodal_controles()
		"creditos":
			_play_click_sfx()
			_abrir_submodal_creditos()


# Alterna entre pausar y reanudar el juego segun el estado actual.
func toggle_pause() -> void:
	var tree := get_tree()
	if tree and tree.paused:
		resume()
	else:
		pause()


# Pausa la simulacion del juego, muestra el menu radial con transicion suave y libera el cursor.
func pause() -> void:
	_asegurar_hover_lote_en_segundo_plano(-1)
	var tree := get_tree()
	if tree:
		tree.paused = true
	_ensure_nodes()
	_cerrar_submodal_interno()
	_clear_all_button_states()
	_actualizar_geometria_radial()

	if backdrop:
		backdrop.visible = true
	_play_transicion_sfx(1.0)
	if radial_menu:
		radial_menu.visible = true
		radial_menu.modulate.a = 0.0
		radial_menu.scale = Vector2(0.95, 0.95)
		if _open_tween and _open_tween.is_valid():
			_open_tween.kill()
		_open_tween = create_tween()
		_open_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_open_tween.set_parallel(true)
		_open_tween.tween_property(radial_menu, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_open_tween.tween_property(radial_menu, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# Reanuda la simulacion del juego, oculta el menu y recaptura el cursor del raton.
func resume(reproducir_sfx: bool = true) -> void:
	_ensure_nodes()
	var tree := get_tree()
	var estaba_abierto: bool = (backdrop and backdrop.visible) or (tree and tree.paused)
	_cerrar_submodal_interno()
	_clear_all_button_states()
	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	if tree:
		tree.paused = false
	if backdrop:
		backdrop.visible = false
	if reproducir_sfx and estaba_abierto:
		_play_transicion_sfx(0.90)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# Despausa la escena, recaptura el raton y reinicia la partida recargando el mapa.
func retry_game() -> void:
	_play_persistente_sfx(SFX_PAUSA_TONO, -7.0)
	_cerrar_submodal_interno()
	_clear_all_button_states()
	var tree := get_tree()
	if tree:
		tree.paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		tree.reload_current_scene()


# Despausa la escena, libera el raton y regresa al menu principal.
func go_to_main_menu() -> void:
	_play_persistente_sfx(SFX_PAUSA_TONO, -7.0)
	_cerrar_submodal_interno()
	_clear_all_button_states()
	var tree := get_tree()
	if tree:
		tree.paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		tree.change_scene_to_file("res://escenas/interfaz/menu_inicio.tscn")


# Cierra la aplicacion y finaliza el proceso del juego.
func quit_game() -> void:
	var tree := get_tree()
	if tree:
		tree.quit()


# ---------------------------------------------------------------------------
# SISTEMA DE GUARDADO Y CARGA DE PARTIDA
# ---------------------------------------------------------------------------

func guardar_partida_actual() -> bool:
	var tree := get_tree()
	if not tree:
		return false

	var cfg := ConfigFile.new()
	cfg.set_value("meta", "saved_at", Time.get_datetime_string_from_system(false, true))

	var player := tree.get_first_node_in_group("player") as CharacterBody3D
	if player and is_instance_valid(player):
		cfg.set_value("player", "pos", player.global_position)
		var visuals_p := player.get_node_or_null("Visuals") as Node3D
		cfg.set_value("player", "rot_y", visuals_p.rotation.y if visuals_p else 0.0)
		var cam_pivot := player.get_node_or_null("CameraPivot") as Node3D
		cfg.set_value("player", "cam_yaw", cam_pivot.rotation.y if cam_pivot else 0.0)
		var spring_arm := player.get_node_or_null("CameraPivot/SpringArm3D") as Node3D
		cfg.set_value("player", "cam_pitch", spring_arm.rotation.x if spring_arm else 0.0)

	var boss := tree.get_first_node_in_group("boss")
	if boss and is_instance_valid(boss) and boss.has_method("obtener_estado_guardado"):
		var estado: Dictionary = boss.obtener_estado_guardado()
		for k in estado.keys():
			cfg.set_value("boss", str(k), estado[k])

	return cfg.save(SAVE_FILE_PATH) == OK


func cargar_partida_guardada(reanudar_al_terminar: bool = true) -> bool:
	var tree := get_tree()
	if not tree:
		return false

	var cfg := ConfigFile.new()
	if cfg.load(SAVE_FILE_PATH) != OK:
		return false

	var player := tree.get_first_node_in_group("player") as CharacterBody3D
	if player and is_instance_valid(player) and cfg.has_section("player"):
		var p_pos = cfg.get_value("player", "pos", player.global_position)
		if p_pos is Vector3:
			player.global_position = p_pos
		player.velocity = Vector3.ZERO
		if "knockback_velocity" in player:
			player.knockback_velocity = Vector3.ZERO
		if "knockback_timer" in player:
			player.knockback_timer = 0.0
		var visuals_p := player.get_node_or_null("Visuals") as Node3D
		if visuals_p:
			visuals_p.rotation.y = float(cfg.get_value("player", "rot_y", visuals_p.rotation.y))
		var cam_pivot := player.get_node_or_null("CameraPivot") as Node3D
		if cam_pivot:
			cam_pivot.rotation.y = float(cfg.get_value("player", "cam_yaw", cam_pivot.rotation.y))
		var spring_arm := player.get_node_or_null("CameraPivot/SpringArm3D") as Node3D
		if spring_arm:
			spring_arm.rotation.x = float(cfg.get_value("player", "cam_pitch", spring_arm.rotation.x))

	var boss := tree.get_first_node_in_group("boss")
	if boss and is_instance_valid(boss) and cfg.has_section("boss") and boss.has_method("aplicar_estado_guardado"):
		var datos: Dictionary = {}
		for k in cfg.get_section_keys("boss"):
			datos[k] = cfg.get_value("boss", k)
		boss.aplicar_estado_guardado(datos)

	if reanudar_al_terminar:
		_play_tono_sfx()
		resume(false)
	return true


func eliminar_partida_guardada() -> bool:
	var tree := get_tree()
	if tree and tree.root and tree.root.has_meta("war_of_boss_cargar_al_iniciar"):
		tree.root.remove_meta("war_of_boss_cargar_al_iniciar")
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE_PATH)) == OK


# ---------------------------------------------------------------------------
# SUB-MODALES NATIVOS PARA GUARDAR, CARGAR, AJUSTES, CONTROLES Y CREDITOS
# ---------------------------------------------------------------------------

func _construir_submodal() -> void:
	if not backdrop or _submodal_panel:
		return

	var st_panel := StyleBoxFlat.new()
	st_panel.bg_color = Color(0.08, 0.02, 0.02, 0.95)
	st_panel.border_width_left = 2
	st_panel.border_width_top = 2
	st_panel.border_width_right = 2
	st_panel.border_width_bottom = 2
	st_panel.border_color = Color(0.82, 0.16, 0.14, 0.95)
	st_panel.corner_radius_top_left = 8
	st_panel.corner_radius_top_right = 8
	st_panel.corner_radius_bottom_right = 8
	st_panel.corner_radius_bottom_left = 8
	st_panel.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	st_panel.shadow_size = 14

	_style_btn_normal = StyleBoxFlat.new()
	_style_btn_normal.bg_color = Color(0.24, 0.06, 0.06, 0.88)
	_style_btn_normal.border_width_left = 1
	_style_btn_normal.border_width_top = 1
	_style_btn_normal.border_width_right = 1
	_style_btn_normal.border_width_bottom = 1
	_style_btn_normal.border_color = Color(0.75, 0.14, 0.12, 0.95)
	_style_btn_normal.corner_radius_top_left = 4
	_style_btn_normal.corner_radius_top_right = 4
	_style_btn_normal.corner_radius_bottom_right = 4
	_style_btn_normal.corner_radius_bottom_left = 4
	_style_btn_normal.content_margin_left = 12.0
	_style_btn_normal.content_margin_right = 12.0
	_style_btn_normal.content_margin_top = 8.0
	_style_btn_normal.content_margin_bottom = 8.0

	_style_btn_hover = _style_btn_normal.duplicate() as StyleBoxFlat
	_style_btn_hover.bg_color = Color(0.38, 0.08, 0.08, 0.96)
	_style_btn_hover.border_color = Color(0.98, 0.24, 0.18, 1.0)

	_style_btn_pressed = _style_btn_normal.duplicate() as StyleBoxFlat
	_style_btn_pressed.bg_color = Color(0.16, 0.03, 0.03, 0.98)

	_submodal_panel = PanelContainer.new()
	_submodal_panel.name = "PauseSubModal"
	_submodal_panel.visible = false
	_submodal_panel.layout_mode = 1
	_submodal_panel.anchors_preset = Control.PRESET_CENTER
	_submodal_panel.anchor_left = 0.5
	_submodal_panel.anchor_top = 0.5
	_submodal_panel.anchor_right = 0.5
	_submodal_panel.anchor_bottom = 0.5
	_submodal_panel.offset_left = -225.0
	_submodal_panel.offset_top = -170.0
	_submodal_panel.offset_right = 225.0
	_submodal_panel.offset_bottom = 170.0
	_submodal_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_submodal_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_submodal_panel.custom_minimum_size = Vector2(450.0, 0.0)
	_submodal_panel.add_theme_stylebox_override("panel", st_panel)
	backdrop.add_child(_submodal_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_bottom", 22)
	_submodal_panel.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(root_vbox)

	_submodal_title = Label.new()
	_submodal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _fuente_titulo_modal:
		_submodal_title.add_theme_font_override("font", _fuente_titulo_modal)
	_submodal_title.add_theme_font_size_override("font_size", 22)
	_submodal_title.add_theme_color_override("font_color", Color(0.95, 0.28, 0.24, 1.0))
	root_vbox.add_child(_submodal_title)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0.0, 2.0)
	sep.color = Color(0.84, 0.16, 0.14, 0.88)
	root_vbox.add_child(sep)

	_submodal_body = VBoxContainer.new()
	_submodal_body.add_theme_constant_override("separation", 10)
	root_vbox.add_child(_submodal_body)

	_submodal_btn_back = _crear_boton_modal("Volver")
	_submodal_btn_back.pressed.connect(_cerrar_submodal)
	root_vbox.add_child(_submodal_btn_back)


func _crear_boton_modal(texto: String) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _fuente_nitida_modal:
		btn.add_theme_font_override("font", _fuente_nitida_modal)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.95, 0.88, 0.86, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_stylebox_override("normal", _style_btn_normal)
	btn.add_theme_stylebox_override("focus", _style_btn_normal)
	btn.add_theme_stylebox_override("hover", _style_btn_hover)
	btn.add_theme_stylebox_override("pressed", _style_btn_pressed)
	btn.mouse_entered.connect(_play_hover_sfx)
	return btn


func _crear_etiqueta_modal(texto: String, color_txt: Color = Color(0.92, 0.89, 0.88, 1.0), tam: int = 15) -> Label:
	var lbl := Label.new()
	lbl.text = texto
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _fuente_nitida_modal:
		lbl.add_theme_font_override("font", _fuente_nitida_modal)
	lbl.add_theme_font_size_override("font_size", tam)
	lbl.add_theme_color_override("font_color", color_txt)
	return lbl


func _preparar_submodal(titulo: String) -> void:
	if not _submodal_panel or not _submodal_body:
		return
	for child in _submodal_body.get_children():
		child.queue_free()
	if _submodal_title:
		_submodal_title.text = titulo
	if radial_menu:
		radial_menu.visible = false
	_clear_all_button_states()
	_submodal_panel.visible = true
	_submodal_panel.reset_size()


func _cerrar_submodal_interno() -> void:
	if _submodal_panel:
		_submodal_panel.visible = false


func _cerrar_submodal() -> void:
	_play_click_sfx()
	_cerrar_submodal_interno()
	if radial_menu and backdrop and backdrop.visible:
		radial_menu.visible = true
		radial_menu.modulate.a = 0.0
		radial_menu.scale = Vector2(0.96, 0.96)
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.set_parallel(true)
		tw.tween_property(radial_menu, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(radial_menu, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _is_submodal_open() -> bool:
	return _submodal_panel != null and _submodal_panel.visible


func _abrir_submodal_guardar() -> void:
	_preparar_submodal("PARTIDA GUARDADA")
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_FILE_PATH) == OK:
		var summoned: bool = bool(cfg.get_value("boss", "is_boss_summoned", false))
		var fase: int = int(cfg.get_value("boss", "current_phase", 2))
		var hp: int = int(cfg.get_value("boss", "current_health", 650))
		var fecha: String = str(cfg.get_value("meta", "saved_at", ""))
		var estado_txt: String = ("Gaius — Fase %d (%d / 650 HP)" % [fase, hp]) if summoned else "Arena lista (antes de invocar a Gaius)"
		var info := _crear_etiqueta_modal("Progreso guardado correctamente.\n\nEstado: %s\nFecha: %s" % [estado_txt, fecha])
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_submodal_body.add_child(info)
	else:
		var err_lbl := _crear_etiqueta_modal("No se pudo escribir el archivo de guardado.")
		err_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_submodal_body.add_child(err_lbl)


func _abrir_submodal_cargar(mensaje_eliminado: bool = false) -> void:
	_preparar_submodal("CARGAR PARTIDA")
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_FILE_PATH) == OK and (cfg.has_section("boss") or cfg.has_section("player")):
		var summoned: bool = bool(cfg.get_value("boss", "is_boss_summoned", false))
		var fase: int = int(cfg.get_value("boss", "current_phase", 2))
		var hp: int = int(cfg.get_value("boss", "current_health", 650))
		var fecha: String = str(cfg.get_value("meta", "saved_at", ""))
		var estado_txt: String = ("Gaius — Fase %d (%d / 650 HP)" % [fase, hp]) if summoned else "Arena lista (antes de invocar a Gaius)"
		var info := _crear_etiqueta_modal("Punto de guardado encontrado:\n\nEstado: %s\nFecha: %s" % [estado_txt, fecha])
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_submodal_body.add_child(info)

		var btn_cargar := _crear_boton_modal("Cargar ahora")
		btn_cargar.pressed.connect(func(): cargar_partida_guardada(true))
		_submodal_body.add_child(btn_cargar)

		var btn_eliminar := _crear_boton_modal("Eliminar partida guardada")
		btn_eliminar.name = "BtnEliminarPartidaPausa"
		if _style_btn_normal is StyleBoxFlat:
			var st_del_norm := _style_btn_normal.duplicate() as StyleBoxFlat
			st_del_norm.bg_color = Color(0.32, 0.05, 0.06, 0.92)
			st_del_norm.border_color = Color(0.88, 0.22, 0.20, 0.96)
			btn_eliminar.add_theme_stylebox_override("normal", st_del_norm)
			btn_eliminar.add_theme_stylebox_override("focus", st_del_norm)
		if _style_btn_hover is StyleBoxFlat:
			var st_del_hov := _style_btn_hover.duplicate() as StyleBoxFlat
			st_del_hov.bg_color = Color(0.48, 0.08, 0.09, 0.98)
			st_del_hov.border_color = Color(1.0, 0.30, 0.28, 1.0)
			btn_eliminar.add_theme_stylebox_override("hover", st_del_hov)
		btn_eliminar.add_theme_color_override("font_color", Color(1.0, 0.72, 0.72, 1.0))
		btn_eliminar.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.92, 1.0))
		btn_eliminar.pressed.connect(func():
			_play_click_sfx()
			eliminar_partida_guardada()
			_abrir_submodal_cargar(true)
		)
		_submodal_body.add_child(btn_eliminar)
	else:
		var txt_vacio: String = "Partida guardada eliminada.\nUsa GUARDAR en este menu para crear un nuevo punto de guardado." if mensaje_eliminado else "No hay ninguna partida guardada todavia.\nUsa GUARDAR en este menu para crear un punto de guardado."
		var vacio := _crear_etiqueta_modal(txt_vacio)
		vacio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_submodal_body.add_child(vacio)


func _abrir_submodal_ajustes() -> void:
	_preparar_submodal("AJUSTES")
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player") if tree else null
	var boss := tree.get_first_node_in_group("boss") if tree else null

	# 1. Volumen General:
	var row_vol := HBoxContainer.new()
	row_vol.add_theme_constant_override("separation", 10)
	_submodal_body.add_child(row_vol)
	var lbl_vol_t := _crear_etiqueta_modal("Volumen General", Color(0.95, 0.88, 0.86, 1.0), 14)
	lbl_vol_t.custom_minimum_size = Vector2(165.0, 0.0)
	row_vol.add_child(lbl_vol_t)

	var sl_vol := HSlider.new()
	sl_vol.min_value = 0.0
	sl_vol.max_value = 100.0
	sl_vol.step = 1.0
	sl_vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vol_actual_pct: float = 0.0 if AudioServer.is_bus_mute(0) else clampf(db_to_linear(AudioServer.get_bus_volume_db(0)) * 100.0, 0.0, 100.0)
	sl_vol.value = roundf(vol_actual_pct)
	row_vol.add_child(sl_vol)

	var lbl_vol_v := _crear_etiqueta_modal("%d%%" % int(round(sl_vol.value)), Color(0.98, 0.72, 0.68, 1.0), 14)
	lbl_vol_v.custom_minimum_size = Vector2(46.0, 0.0)
	lbl_vol_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row_vol.add_child(lbl_vol_v)

	sl_vol.value_changed.connect(func(v: float):
		var lin: float = clampf(v / 100.0, 0.0, 1.0)
		AudioServer.set_bus_mute(0, lin <= 0.01)
		AudioServer.set_bus_volume_db(0, -80.0 if lin <= 0.01 else linear_to_db(lin))
		lbl_vol_v.text = "%d%%" % int(round(v))
	)

	# 2. Sensibilidad de Camara:
	var row_sens := HBoxContainer.new()
	row_sens.add_theme_constant_override("separation", 10)
	_submodal_body.add_child(row_sens)
	var lbl_sens_t := _crear_etiqueta_modal("Sensibilidad", Color(0.95, 0.88, 0.86, 1.0), 14)
	lbl_sens_t.custom_minimum_size = Vector2(165.0, 0.0)
	row_sens.add_child(lbl_sens_t)

	var sl_sens := HSlider.new()
	sl_sens.min_value = 20.0
	sl_sens.max_value = 250.0
	sl_sens.step = 5.0
	sl_sens.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sens_pct: float = 100.0
	if player and "mouse_sensitivity" in player:
		sens_pct = clampf((float(player.mouse_sensitivity) / 0.003) * 100.0, 20.0, 250.0)
	sl_sens.value = roundf(sens_pct / 5.0) * 5.0
	row_sens.add_child(sl_sens)

	var lbl_sens_v := _crear_etiqueta_modal("%d%%" % int(round(sl_sens.value)), Color(0.98, 0.72, 0.68, 1.0), 14)
	lbl_sens_v.custom_minimum_size = Vector2(46.0, 0.0)
	lbl_sens_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row_sens.add_child(lbl_sens_v)

	sl_sens.value_changed.connect(func(v: float):
		if player and is_instance_valid(player) and "mouse_sensitivity" in player:
			player.mouse_sensitivity = 0.003 * (v / 100.0)
		lbl_sens_v.text = "%d%%" % int(round(v))
	)

	# 3. Modo de Pantalla:
	var row_win := HBoxContainer.new()
	row_win.add_theme_constant_override("separation", 10)
	_submodal_body.add_child(row_win)
	var lbl_win := _crear_etiqueta_modal("Pantalla", Color(0.95, 0.88, 0.86, 1.0), 14)
	lbl_win.custom_minimum_size = Vector2(165.0, 0.0)
	row_win.add_child(lbl_win)

	var btn_win := _crear_boton_modal("Pantalla Completa" if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else "Ventana")
	btn_win.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_win.pressed.connect(func():
		_play_click_sfx()
		var es_fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if es_fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
		btn_win.text = "Ventana" if es_fs else "Pantalla Completa"
	)
	row_win.add_child(btn_win)

	# 4. Arbol IA en Pantalla (F1):
	var row_ia := HBoxContainer.new()
	row_ia.add_theme_constant_override("separation", 10)
	_submodal_body.add_child(row_ia)
	var lbl_ia := _crear_etiqueta_modal("Arbol IA (F1)", Color(0.95, 0.88, 0.86, 1.0), 14)
	lbl_ia.custom_minimum_size = Vector2(165.0, 0.0)
	row_ia.add_child(lbl_ia)

	var ia_vis: bool = bool(boss.mostrar_arbol_ia_en_pantalla) if (boss and "mostrar_arbol_ia_en_pantalla" in boss) else true
	var btn_ia := _crear_boton_modal("Visible" if ia_vis else "Oculto")
	btn_ia.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_ia.pressed.connect(func():
		_play_click_sfx()
		if boss and is_instance_valid(boss) and "mostrar_arbol_ia_en_pantalla" in boss:
			boss.mostrar_arbol_ia_en_pantalla = not bool(boss.mostrar_arbol_ia_en_pantalla)
			if "ai_audit_panel" in boss and boss.ai_audit_panel:
				boss.ai_audit_panel.visible = boss.mostrar_arbol_ia_en_pantalla
			btn_ia.text = "Visible" if boss.mostrar_arbol_ia_en_pantalla else "Oculto"
	)
	row_ia.add_child(btn_ia)


func _abrir_submodal_controles() -> void:
	_preparar_submodal("CONTROLES")
	var lista: Array[Array] = [
		["W A S D / Flechas", "Mover al personaje"],
		["Shift", "Correr"],
		["Espacio", "Saltar"],
		["Camara", "Seguimiento automatico al objetivo"],
		["Clic Izquierdo", "Atacar con espada (combo x3)"],
		["Clic Derecho", "Bloquear con escudo"],
		["Q / Ctrl", "Esquivar (Rodar)"],
		["E", "Invocar a Gaius (cerca del cristal)"],
		["F1", "Mostrar / Ocultar Arbol de IA"],
		["ESC", "Pausar / Volver"],
	]
	for par in lista:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var lbl_k := _crear_etiqueta_modal(str(par[0]), Color(0.98, 0.62, 0.56, 1.0), 14)
		lbl_k.custom_minimum_size = Vector2(170.0, 0.0)
		var lbl_d := _crear_etiqueta_modal(str(par[1]), Color(0.92, 0.90, 0.88, 1.0), 14)
		lbl_d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl_k)
		row.add_child(lbl_d)
		_submodal_body.add_child(row)


func _abrir_submodal_creditos() -> void:
	_preparar_submodal("CREDITOS")
	var info := _crear_etiqueta_modal(
		"WAR OF BOSS\n\n" +
		"Combate contra el Coloso Gaius\n" +
		"Inteligencia Artificial evolutiva de 5 fases,\n" +
		"sistema de escudo fisico, circulos magicos y espadas invocadas.\n\n" +
		"Motor: Godot Engine 4.7 + Jolt Physics\n" +
		"Interfaz de pausa radial adaptada de MENU DE PAUSA",
		Color(0.94, 0.90, 0.88, 1.0),
		14
	)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_submodal_body.add_child(info)
