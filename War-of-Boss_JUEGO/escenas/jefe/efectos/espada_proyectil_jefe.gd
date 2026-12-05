extends Node3D
class_name EspadaProyectilJefe

## Espada proyectil pre-instanciada en pool (cero lag, sin luces dinamicas ni duplicacion de materiales).
## La punta real de la hoja en espadas_invocadas.glb esta en +Z (z = +5.92) y el mango en -Z (z = -20.22),
## por lo que pivote_espada rota 180 grados en Y para que look_at() apunte la punta (-Z) directo al jugador.

const MODELO_ESPADA_PATH: String = "res://modelos/efectos/espadas_invocadas.glb"
const ESCALA_ESPADA: float = 0.082
const VELOCIDAD_VUELO: float = 46.8

enum EstadoEspada {
	INACTIVA,
	APUNTANDO,
	VOLANDO,
	CLAVADA,
}

static var _escena_espada_cache: PackedScene = null

var estado: EstadoEspada = EstadoEspada.INACTIVA
var pivote_espada: Node3D = null

var _boss_ref: Node3D = null
var _player_ref: Node3D = null
var _hover_offset_local: Vector3 = Vector3.ZERO
var _hover_base_pos: Vector3 = Vector3.ZERO
var _flight_dir: Vector3 = Vector3.FORWARD
var _elapsed: float = 0.0
var _launch_time: float = 0.55
var _embed_elapsed: float = 0.0
var _modelo_inicializado: bool = false


static func _obtener_escena_espada(tree: SceneTree) -> PackedScene:
	if _escena_espada_cache:
		return _escena_espada_cache
	if tree and tree.root and tree.root.has_meta("war_of_boss_resource_cache"):
		var g_cache: Dictionary = tree.root.get_meta("war_of_boss_resource_cache")
		if g_cache.has(MODELO_ESPADA_PATH) and g_cache[MODELO_ESPADA_PATH] is PackedScene:
			_escena_espada_cache = g_cache[MODELO_ESPADA_PATH] as PackedScene
			return _escena_espada_cache
	_escena_espada_cache = ResourceLoader.load(MODELO_ESPADA_PATH) as PackedScene
	return _escena_espada_cache


func inicializar_en_pool() -> void:
	if _modelo_inicializado:
		return
	_modelo_inicializado = true

	pivote_espada = Node3D.new()
	pivote_espada.name = "PivoteEspadaInvocada"
	# En Object_2 la punta esta en +Z (+5.92) y la empuñadura en -Z (-20.22);
	# rotamos 180 grados en Y para que la punta quede alineada con -Z (direccion de look_at):
	pivote_espada.rotation_degrees.y = 180.0
	add_child(pivote_espada)

	var packed := _obtener_escena_espada(get_tree())
	if packed:
		var inst := packed.instantiate() as Node3D
		if inst:
			pivote_espada.add_child(inst)
			var sk_model := inst.get_node_or_null("Sketchfab_model") as Node3D
			if sk_model:
				sk_model.position = Vector3.ZERO
				sk_model.rotation = Vector3.ZERO
			var mesh_obj := inst.find_child("Object_2", true, false) as MeshInstance3D
			if mesh_obj:
				mesh_obj.position = Vector3(0.0, 0.41, 7.15)
			_desactivar_sombras_recursivo(inst)

	desactivar_en_pool()


func _desactivar_sombras_recursivo(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_desactivar_sombras_recursivo(c)


func configurar_y_lanzar(p_boss: Node3D, p_player: Node3D, p_hover_world_pos: Vector3, p_launch_delay: float = 0.55) -> void:
	if not _modelo_inicializado:
		inicializar_en_pool()

	_boss_ref = p_boss
	_player_ref = p_player
	_hover_base_pos = p_hover_world_pos
	if _boss_ref and is_instance_valid(_boss_ref):
		_hover_offset_local = p_hover_world_pos - _boss_ref.global_position
	global_position = p_hover_world_pos
	_launch_time = maxf(0.18, p_launch_delay)
	_elapsed = 0.0
	_embed_elapsed = 0.0
	estado = EstadoEspada.APUNTANDO
	visible = true
	set_physics_process(true)

	if pivote_espada:
		pivote_espada.scale = Vector3.ONE * 0.005
		var tw := create_tween()
		tw.tween_property(pivote_espada, "scale", Vector3.ONE * ESCALA_ESPADA, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_orientar_hacia_jugador()


func desactivar_en_pool() -> void:
	estado = EstadoEspada.INACTIVA
	visible = false
	set_physics_process(false)


func _obtener_punto_apuntado_jugador() -> Vector3:
	if _player_ref and is_instance_valid(_player_ref):
		var vel_p: Vector3 = Vector3.ZERO
		if "velocity" in _player_ref:
			vel_p = _player_ref.velocity
		return _player_ref.global_position + Vector3(0.0, 0.95, 0.0) + Vector3(vel_p.x, 0.0, vel_p.z) * 0.18
	return global_position + Vector3(0.0, -1.0, -6.0)


func _orientar_hacia_jugador() -> void:
	var target_pt: Vector3 = _obtener_punto_apuntado_jugador()
	if global_position.distance_squared_to(target_pt) > 0.05:
		look_at(target_pt, Vector3.UP)


func _physics_process(delta: float) -> void:
	if estado == EstadoEspada.INACTIVA:
		return
	_elapsed += delta

	if estado == EstadoEspada.APUNTANDO:
		if _boss_ref and is_instance_valid(_boss_ref):
			_hover_base_pos = _boss_ref.global_position + _hover_offset_local
		global_position = _hover_base_pos + Vector3(0.0, sin(_elapsed * 7.5) * 0.08, 0.0)
		_orientar_hacia_jugador()

		if _elapsed >= _launch_time:
			_disparar_espada()

	elif estado == EstadoEspada.VOLANDO:
		var step_dist: float = VELOCIDAD_VUELO * delta
		var next_pos: Vector3 = global_position + _flight_dir * step_dist

		# 1. Comprueba impacto directo o bloqueo con el jugador:
		if _player_ref and is_instance_valid(_player_ref):
			var player_center: Vector3 = _player_ref.global_position + Vector3(0.0, 1.0, 0.0)
			var seg_closest: Vector3 = Geometry3D.get_closest_point_to_segment(player_center, global_position, next_pos)
			if seg_closest.distance_to(player_center) <= 1.25:
				if _player_ref.has_method("on_boss_attack_impact"):
					_player_ref.on_boss_attack_impact(global_position, 14.5)
				if _player_ref.has_method("shake_camera"):
					_player_ref.shake_camera(0.28, 0.25)
				desactivar_en_pool()
				return

		# 2. Comprueba colision con el suelo o paredes del mapa:
		var hit_floor: bool = false
		var w3d := get_world_3d()
		if w3d and w3d.direct_space_state:
			var query := PhysicsRayQueryParameters3D.create(global_position, next_pos)
			var exclude_rids: Array[RID] = []
			if _boss_ref and is_instance_valid(_boss_ref) and _boss_ref is CollisionObject3D:
				exclude_rids.append((_boss_ref as CollisionObject3D).get_rid())
			if _player_ref and is_instance_valid(_player_ref) and _player_ref is CollisionObject3D:
				exclude_rids.append((_player_ref as CollisionObject3D).get_rid())
			query.exclude = exclude_rids
			var res: Dictionary = w3d.direct_space_state.intersect_ray(query)
			if res.has("position"):
				next_pos = res["position"]
				hit_floor = true

		if not hit_floor and next_pos.y <= 0.18:
			next_pos.y = 0.18
			hit_floor = true

		global_position = next_pos
		if hit_floor:
			estado = EstadoEspada.CLAVADA
			_embed_elapsed = 0.0
		elif _elapsed > _launch_time + 3.2:
			desactivar_en_pool()

	elif estado == EstadoEspada.CLAVADA:
		_embed_elapsed += delta
		if _embed_elapsed > 0.45 and pivote_espada:
			var shrink: float = clampf(1.0 - ((_embed_elapsed - 0.45) / 0.20), 0.0, 1.0)
			pivote_espada.scale = Vector3.ONE * (ESCALA_ESPADA * shrink)
		if _embed_elapsed >= 0.65:
			desactivar_en_pool()


func _disparar_espada() -> void:
	estado = EstadoEspada.VOLANDO
	var target_pt: Vector3 = _obtener_punto_apuntado_jugador()
	var dir: Vector3 = target_pt - global_position
	if dir.length_squared() < 0.01:
		dir = -global_transform.basis.z
	_flight_dir = dir.normalized()
	look_at(global_position + _flight_dir * 5.0, Vector3.UP)
