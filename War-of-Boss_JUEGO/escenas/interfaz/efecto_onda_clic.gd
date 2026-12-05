class_name EfectoOndaClic
extends Control

## Dibuja un efecto sutil de onda circular que nace pequeno en el punto del clic
## y se expande hacia afuera dentro del menu, sin bloquear botones.

const DURACION_ONDA: float = 0.34
const RADIO_MIN: float = 1.5
const RADIO_MAX: float = 24.0

var _ondas: Array[Dictionary] = []


func _ready() -> void:
	name = "EfectoOndaClic"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 40


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		disparar_onda(get_local_mouse_position())


func disparar_onda(pos: Vector2) -> void:
	_ondas.append({
		"pos": pos,
		"elapsed": 0.0,
	})
	queue_redraw()


func _process(delta: float) -> void:
	if _ondas.is_empty():
		return
	for i in range(_ondas.size() - 1, -1, -1):
		_ondas[i]["elapsed"] += delta
		if float(_ondas[i]["elapsed"]) >= DURACION_ONDA:
			_ondas.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for onda in _ondas:
		var pos: Vector2 = onda["pos"]
		var t: float = clampf(float(onda["elapsed"]) / DURACION_ONDA, 0.0, 1.0)
		var prog: float = lerpf(t, 1.0 - pow(1.0 - t, 2.0), 0.45)
		var radio: float = lerpf(RADIO_MIN, RADIO_MAX, prog)
		var grosor: float = lerpf(1.6, 0.5, t)
		var alpha: float = (1.0 - t) * 0.78
		draw_arc(pos, radio, 0.0, TAU, 28, Color(0.95, 0.28, 0.20, alpha), grosor, true)
