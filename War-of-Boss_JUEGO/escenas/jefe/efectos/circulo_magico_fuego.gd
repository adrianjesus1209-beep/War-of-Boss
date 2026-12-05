extends Node3D

## Efecto 3D en suelo que instancia el modelo GLB del circulo magico rojo del jefe,
## escala al diametro solicitado, reproduce su animacion de giro y se desvanece al terminar.

const BASE_DIAMETER_METERS: float = 10.4486

@onready var model_root: Node3D = $ModeloCirculo

var _anim_player: AnimationPlayer = null
var _materials: Array[StandardMaterial3D] = []
var _base_albedo_colors: Array[Color] = []
var _base_emission_energies: Array[float] = []

var _elapsed: float = 0.0
var _duration: float = 1.8
var _playing: bool = false
var _tint: Color = Color.WHITE


func _ready() -> void:
	if not model_root:
		return
	_anim_player = model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_prepare_meshes_recursive(model_root)


func _prepare_meshes_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var surf_count: int = mi.mesh.get_surface_count() if mi.mesh else 0
		for i in range(surf_count):
			var src_mat := mi.get_active_material(i)
			if src_mat is StandardMaterial3D:
				var mat := src_mat.duplicate() as StandardMaterial3D
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.emission_energy_multiplier = maxf(mat.emission_energy_multiplier, 1.5)
				mat.render_priority = 1
				mi.set_surface_override_material(i, mat)
				_materials.append(mat)
				_base_albedo_colors.append(mat.albedo_color)
				_base_emission_energies.append(mat.emission_energy_multiplier)
	for child in node.get_children():
		_prepare_meshes_recursive(child)


func play(duration_sec: float = 1.8, diameter_meters: float = 8.5, tint: Color = Color.WHITE) -> void:
	_duration = maxf(0.25, duration_sec)
	_elapsed = 0.0
	_playing = true
	_tint = tint
	_apply_fade(1.0)

	if model_root:
		var target_scale: float = maxf(0.05, diameter_meters / BASE_DIAMETER_METERS)
		model_root.scale = Vector3.ONE * (target_scale * 0.78)
		var tw: Tween = create_tween()
		tw.tween_property(model_root, "scale", Vector3.ONE * target_scale, minf(0.22, _duration * 0.16)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if _anim_player and _anim_player.has_animation("CircleAction"):
		var anim := _anim_player.get_animation("CircleAction")
		var speed: float = (anim.length / _duration) if (anim and anim.length > 0.0) else 1.5
		_anim_player.play("CircleAction", -1.0, speed, false)


func _apply_fade(alpha_factor: float) -> void:
	for i in range(_materials.size()):
		var mat := _materials[i]
		var base_col := _base_albedo_colors[i]
		mat.albedo_color = Color(base_col.r * _tint.r, base_col.g * _tint.g, base_col.b * _tint.b, base_col.a * _tint.a * alpha_factor)
		mat.emission_energy_multiplier = _base_emission_energies[i] * alpha_factor


func _process(delta: float) -> void:
	if not _playing:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)

	if t > 0.80:
		_apply_fade(clampf((1.0 - t) / 0.20, 0.0, 1.0))

	if _elapsed >= _duration:
		_playing = false
		queue_free()
