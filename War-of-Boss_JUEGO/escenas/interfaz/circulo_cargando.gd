extends Control
class_name CirculoCargando

## Reproduce la secuencia animada de 97 fotogramas de recursos_menu/carga/ (1.webp .. 97.webp) en bucle fluido.

const CARPETA_CARGA: String = "res://recursos_menu/carga"
const TOTAL_FOTOGRAMAS: int = 97

@export var fps: float = 48.0

static var _fotogramas_cache: Array[Texture2D] = []
var _indice_actual: int = 0
var _acumulador_tiempo: float = 0.0


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(68.0, 68.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_asegurar_fotogramas_cargados()


static func _cargar_fotograma(idx: int) -> Texture2D:
	var ruta: String = "%s/%d.webp" % [CARPETA_CARGA, idx]
	if ResourceLoader.exists(ruta):
		var tex := ResourceLoader.load(ruta) as Texture2D
		if tex:
			return tex
	var abs_p: String = ProjectSettings.globalize_path(ruta)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _asegurar_fotogramas_cargados() -> void:
	if not _fotogramas_cache.is_empty():
		return
	for i in range(1, TOTAL_FOTOGRAMAS + 1):
		var tex := _cargar_fotograma(i)
		if tex:
			_fotogramas_cache.append(tex)


func obtener_cantidad_fotogramas() -> int:
	return _fotogramas_cache.size()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _fotogramas_cache.is_empty():
		return
	_acumulador_tiempo += delta * maxf(1.0, fps)
	var pasos: int = int(_acumulador_tiempo)
	if pasos > 0:
		_acumulador_tiempo -= float(pasos)
		_indice_actual = (_indice_actual + pasos) % _fotogramas_cache.size()
		queue_redraw()


func _draw() -> void:
	if _fotogramas_cache.is_empty():
		return
	var tex: Texture2D = _fotogramas_cache[_indice_actual % _fotogramas_cache.size()]
	if not tex:
		return
	var lado: float = minf(size.x, size.y)
	var pos: Vector2 = (size - Vector2(lado, lado)) * 0.5
	draw_texture_rect(tex, Rect2(pos, Vector2(lado, lado)), false, Color(1.0, 1.0, 1.0, 1.0))
