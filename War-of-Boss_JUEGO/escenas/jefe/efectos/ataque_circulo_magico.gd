extends Node3D
class_name AtaqueCirculoMagico

## Circulo magico ofensivo pre-instanciado en pool (Rojo, Azul, Amarillo o Verde).
## Cero lag en combate: sin OmniLight3D dinamicas, sin duplicar materiales ni recompilar shaders al lanzarse.

const CONFIG_CIRCULOS := {
	"rojo": {
		"path": "res://modelos/efectos/circulo_magico_rojo_jefe.glb",
		"base_diameter": 10.4486,
		"anim": "CircleAction",
		"color": Color(1.0, 0.22, 0.12, 1.0),
		"detonation_ratio": 0.46,
	},
	"azul": {
		"path": "res://modelos/efectos/circulo_magico_azul_multiple.glb",
		"base_diameter": 58.8433,
		"anim": "",
		"color": Color(0.22, 0.80, 1.0, 1.0),
		"detonation_ratio": 0.48,
	},
	"amarillo": {
		"path": "res://modelos/efectos/circulo_magico_amarillo.glb",
		"base_diameter": 6.7623,
		"anim": "Take 01",
		"color": Color(1.0, 0.86, 0.18, 1.0),
		"detonation_ratio": 0.45,
	},
	"verde": {
		"path": "res://modelos/efectos/circulo_magico_verde.glb",
		"base_diameter": 7.8864,
		"anim": "PlaneAction",
		"color": Color(0.18, 0.96, 0.36, 1.0),
		"detonation_ratio": 0.46,
	},
}

static var _escenas_cache: Dictionary = {}

var color_id: String = "azul"
var model_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _nodo_estrella_grande: Node3D = null
var _nodo_circulo_medio: Node3D = null

var _elapsed: float = 0.0
var _delay_aparicion: float = 0.0
var _seguimiento_al_aparecer: bool = false
var _offset_secuencia: Vector3 = Vector3.ZERO
var _duration: float = 2.0
var _diameter: float = 7.2
var _target_scale: float = 1.0
var _detonation_time: float = 0.92
var _detonated: bool = false
var _playing: bool = false
var _target_player: Node3D = null
var _modelo_inicializado: bool = false


func inicializar_en_pool(p_color_id: String) -> void:
	color_id = p_color_id.to_lower()
	if not CONFIG_CIRCULOS.has(color_id):
		color_id = "azul"
	if _modelo_inicializado and model_root:
		return
	_modelo_inicializado = true

	var cfg: Dictionary = CONFIG_CIRCULOS[color_id]
	var ruta: String = cfg["path"]
	var packed: PackedScene = null
	if _escenas_cache.has(ruta):
		packed = _escenas_cache[ruta]
	else:
		var tree_root := get_tree().root if get_tree() else null
		if tree_root and tree_root.has_meta("war_of_boss_resource_cache"):
			var g_cache: Dictionary = tree_root.get_meta("war_of_boss_resource_cache")
			if g_cache.has(ruta) and g_cache[ruta] is PackedScene:
				packed = g_cache[ruta] as PackedScene
		if not packed:
			packed = ResourceLoader.load(ruta) as PackedScene
		if packed:
			_escenas_cache[ruta] = packed

	if packed:
		model_root = packed.instantiate() as Node3D
		if model_root:
			model_root.name = "ModeloCirculo_" + color_id
			add_child(model_root)
			_anim_player = model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
			_nodo_estrella_grande = model_root.find_child("big_star", true, false) as Node3D
			_nodo_circulo_medio = model_root.find_child("base_middle_cicrle", true, false) as Node3D
			_optimizar_mallas_sin_duplicar(model_root)

	desactivar_en_pool()


func _optimizar_mallas_sin_duplicar(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_optimizar_mallas_sin_duplicar(child)


func configurar_y_lanzar(p_color_id: String, p_player: Node3D, duration_sec: float = 2.0, diameter_meters: float = 7.2, p_delay_aparicion: float = 0.0, p_offset_secuencia: Vector3 = Vector3.ZERO) -> void:
	if not _modelo_inicializado or color_id != p_color_id.to_lower():
		inicializar_en_pool(p_color_id)

	_target_player = p_player
	_duration = maxf(0.5, duration_sec)
	_diameter = maxf(1.5, diameter_meters)
	var cfg: Dictionary = CONFIG_CIRCULOS[color_id]
	_detonation_time = _duration * float(cfg["detonation_ratio"])
	_elapsed = 0.0
	_delay_aparicion = maxf(0.0, p_delay_aparicion)
	_offset_secuencia = p_offset_secuencia
	_seguimiento_al_aparecer = (_delay_aparicion > 0.01)
	_detonated = false
	_playing = true
	set_process(true)

	var base_diam: float = float(cfg["base_diameter"])
	_target_scale = maxf(0.02, _diameter / base_diam)

	if _delay_aparicion > 0.01:
		visible = false
	else:
		_iniciar_despliegue_visual()


func _iniciar_despliegue_visual() -> void:
	if _seguimiento_al_aparecer and _target_player and is_instance_valid(_target_player):
		var p_pos: Vector3 = _target_player.global_position + _offset_secuencia
		global_position = Vector3(p_pos.x, global_position.y, p_pos.z)
	visible = true
	var cfg: Dictionary = CONFIG_CIRCULOS[color_id]
	if model_root:
		model_root.scale = Vector3.ONE * (_target_scale * 0.25)
		var tw := create_tween()
		tw.tween_property(model_root, "scale", Vector3.ONE * _target_scale, minf(0.28, _detonation_time * 0.60)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		var anim_name: String = String(cfg["anim"])
		if _anim_player and anim_name != "" and _anim_player.has_animation(anim_name):
			var anim := _anim_player.get_animation(anim_name)
			var spd: float = (anim.length / _duration) if (anim and anim.length > 0.05) else 1.35
			_anim_player.play(anim_name, -1.0, spd, false)


func desactivar_en_pool() -> void:
	_playing = false
	_delay_aparicion = 0.0
	visible = false
	set_process(false)
	if _anim_player and _anim_player.is_playing():
		_anim_player.stop()


func _process(delta: float) -> void:
	if not _playing:
		return
	if _delay_aparicion > 0.0:
		_delay_aparicion -= delta
		if _delay_aparicion <= 0.0:
			_delay_aparicion = 0.0
			_iniciar_despliegue_visual()
		return
	_elapsed += delta

	if model_root:
		model_root.rotate_y(delta * 1.15)
	if _nodo_estrella_grande:
		_nodo_estrella_grande.rotate_y(-delta * 2.10)
	if _nodo_circulo_medio:
		_nodo_circulo_medio.rotate_y(delta * 1.75)

	if not _detonated and _elapsed >= _detonation_time:
		_detonated = true
		_ejecutar_detonacion_circulo()

	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)
	if t > 0.80 and model_root:
		var collapse: float = clampf((1.0 - t) / 0.20, 0.0, 1.0)
		model_root.scale = Vector3.ONE * (_target_scale * collapse)

	if _elapsed >= _duration:
		desactivar_en_pool()


func _ejecutar_detonacion_circulo() -> void:
	if model_root:
		var tw_pulse := create_tween()
		tw_pulse.tween_property(model_root, "scale", Vector3.ONE * (_target_scale * 1.08), 0.08)
		tw_pulse.tween_property(model_root, "scale", Vector3.ONE * _target_scale, 0.14)

	if not _target_player or not is_instance_valid(_target_player):
		return

	if _target_player.has_method("shake_camera"):
		_target_player.shake_camera(0.30, 0.32)

	var dx: float = _target_player.global_position.x - global_position.x
	var dz: float = _target_player.global_position.z - global_position.z
	var dist_horiz: float = sqrt(dx * dx + dz * dz)
	var radio_efectivo: float = _diameter * 0.52

	if dist_horiz <= radio_efectivo:
		if _target_player.has_method("aplicar_efecto_circulo_magico"):
			_target_player.aplicar_efecto_circulo_magico(color_id, global_position)
		elif _target_player.has_method("on_boss_attack_impact"):
			_target_player.on_boss_attack_impact(global_position, 15.5)
