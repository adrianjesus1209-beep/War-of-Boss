# Sistema de Arbol de Comportamiento (Behavior Tree) modular para Inteligencia Artificial de Jefes
# Arquitectura basada en Pizarra (Blackboard), Nodos Compuestos (Selector, Secuencia), Condiciones y Acciones.

class_name ArbolComportamiento
extends RefCounted

# Estados estandar de evaluacion de cada nodo del arbol:
enum Estado {
	EXITO,        # La tarea o condicion se cumplio satisfactoriamente.
	FALLO,        # La tarea fallo o la condicion no se cumple.
	EN_EJECUCION  # La tarea requiere multiples fotogramas (ej. animacion o carrera activa).
}

# ---------------------------------------------------------------------------
# CLASE BASE: NODO DEL ARBOL DE COMPORTAMIENTO (NodoBT)
# ---------------------------------------------------------------------------
class NodoBT extends RefCounted:
	var nombre: String = "NodoBT"

	func _init(p_nombre: String = "NodoBT") -> void:
		nombre = p_nombre

	func tick(actor: CharacterBody3D, pizarra: PizarraBT) -> Estado:
		return Estado.EXITO

# ---------------------------------------------------------------------------
# NODO COMPUESTO: SELECTOR (Fallback / Priority)
# Evalua hijos en orden de prioridad hasta que uno retorne EXITO o EN_EJECUCION.
# Si todos los hijos retornan FALLO, el selector retorna FALLO.
# ---------------------------------------------------------------------------
class SelectorBT extends NodoBT:
	var hijos: Array[NodoBT] = []

	func _init(p_nombre: String = "Selector", p_hijos: Array[NodoBT] = []) -> void:
		super(p_nombre)
		hijos = p_hijos

	func agregar_hijo(hijo: NodoBT) -> SelectorBT:
		hijos.append(hijo)
		return self

	func tick(actor: CharacterBody3D, pizarra: PizarraBT) -> Estado:
		for hijo in hijos:
			var res: Estado = hijo.tick(actor, pizarra)
			if res != Estado.FALLO:
				return res
		return Estado.FALLO

# ---------------------------------------------------------------------------
# NODO COMPUESTO: SECUENCIA (Sequence / And)
# Evalua hijos secuencialmente; si alguno retorna FALLO o EN_EJECUCION, se detiene.
# Retorna EXITO solo cuando todos sus hijos retornan EXITO.
# ---------------------------------------------------------------------------
class SecuenciaBT extends NodoBT:
	var hijos: Array[NodoBT] = []

	func _init(p_nombre: String = "Secuencia", p_hijos: Array[NodoBT] = []) -> void:
		super(p_nombre)
		hijos = p_hijos

	func agregar_hijo(hijo: NodoBT) -> SecuenciaBT:
		hijos.append(hijo)
		return self

	func tick(actor: CharacterBody3D, pizarra: PizarraBT) -> Estado:
		for hijo in hijos:
			var res: Estado = hijo.tick(actor, pizarra)
			if res != Estado.EXITO:
				return res
		return Estado.EXITO

# ---------------------------------------------------------------------------
# HOJA DE CONDICION (BTCondition)
# Evalua un predicado booleano en la pizarra o actor.
# ---------------------------------------------------------------------------
class CondicionBT extends NodoBT:
	var predicado: Callable

	func _init(p_nombre: String, p_predicado: Callable) -> void:
		super(p_nombre)
		predicado = p_predicado

	func tick(actor: CharacterBody3D, pizarra: PizarraBT) -> Estado:
		if predicado.is_valid() and predicado.call(actor, pizarra):
			return Estado.EXITO
		return Estado.FALLO

# ---------------------------------------------------------------------------
# HOJA DE ACCION (BTAction)
# Ejecuta una tarea o comportamiento concreto en el actor.
# ---------------------------------------------------------------------------
class AccionBT extends NodoBT:
	var ejecutor: Callable

	func _init(p_nombre: String, p_ejecutor: Callable) -> void:
		super(p_nombre)
		ejecutor = p_ejecutor

	func tick(actor: CharacterBody3D, pizarra: PizarraBT) -> Estado:
		if ejecutor.is_valid():
			return ejecutor.call(actor, pizarra)
		return Estado.FALLO

# ---------------------------------------------------------------------------
# PIZARRA CENTRAL (Blackboard)
# Almacena el contexto sensorial y evaluacion heuristica de Salud y Defensa.
# ---------------------------------------------------------------------------
class PizarraBT extends RefCounted:
	# Metricas sensoriales espaciales:
	var distancia_jugador: float = 0.0
	var angulo_diferencia: float = 0.0
	var direccion_hacia_jugador: Vector3 = Vector3.ZERO
	var direccion_anticipada: Vector3 = Vector3.ZERO
	var direccion_lateral: Vector3 = Vector3.ZERO
	var velocidad_radial_jugador: float = 0.0
	var velocidad_lateral_jugador: float = 0.0
	var delta: float = 0.016

	# Metricas criticas de Salud y Resistencia:
	var salud_actual: int = 160
	var salud_maxima: int = 650
	var ratio_salud: float = 1.0
	var danio_reciente_combo: int = 0
	var salud_critica: bool = false

	# Metricas criticas de Defensa y Escudo:
	var escudo_actual: int = 200
	var escudo_maximo: int = 200
	var ratio_escudo: float = 1.0
	var tiene_escudo: bool = false
	var escudo_roto: bool = false
	var defensa_comprometida: bool = false
	var bajo_fuego_intenso: bool = false
	var contador_balas_activas: int = 0
	var racha_bloqueos: int = 0

	# Indice ponderado de Vulnerabilidad Táctica (0.0 a 1.0):
	# Combina proporcionalmente la perdida de Salud (60%) y la rotura/desgaste de Defensa (40%)
	var indice_vulnerabilidad: float = 0.0
	var postura_sugerida: String = "TACTICA" # "TACTICA", "CAZADOR", "BERSERKER_ESPADA", "DESESPERACION"

	# Actualiza todas las lecturas de la pizarra en cada fotograma:
	func actualizar(actor: CharacterBody3D, p_delta: float) -> void:
		delta = p_delta
		if not actor:
			return

		# 1. Evaluacion de Salud:
		salud_actual = actor.current_health
		salud_maxima = actor.COLOSO_MAX_HP if actor.current_phase >= 2 else actor.max_health
		ratio_salud = clamp(float(salud_actual) / max(1.0, float(salud_maxima)), 0.0, 1.0)
		danio_reciente_combo = actor.ds_combo_damage
		salud_critica = (ratio_salud <= 0.28)

		# 2. Evaluacion de Defensa:
		escudo_actual = actor.shield_health
		escudo_maximo = actor.shield_max_health
		ratio_escudo = clamp(float(escudo_actual) / max(1.0, float(escudo_maximo)), 0.0, 1.0) if actor.has_weapons else 1.0
		tiene_escudo = actor.has_shield and not actor.is_shield_broken
		escudo_roto = actor.is_shield_broken or (actor.has_weapons and actor.shield_health <= 0)
		defensa_comprometida = escudo_roto or (tiene_escudo and ratio_escudo < 0.35)
		racha_bloqueos = actor.blocked_shots_streak

		# Evaluacion de proyectiles activos en juego:
		var tree = actor.get_tree()
		var balas = tree.get_nodes_in_group("player_bullet") if tree else []
		contador_balas_activas = balas.size()
		bajo_fuego_intenso = (contador_balas_activas >= 2 or danio_reciente_combo >= 30)

		# 3. Calculo Heuristico de Indice de Vulnerabilidad:
		var factor_defensa: float = 0.0 if not actor.has_weapons else (1.0 if escudo_roto else (1.0 - ratio_escudo))
		indice_vulnerabilidad = (1.0 - ratio_salud) * 0.60 + factor_defensa * 0.40

		# 4. Clasificacion de Postura Dinamica:
		if actor.current_phase >= 2:
			if escudo_roto or (salud_critica and factor_defensa > 0.6):
				postura_sugerida = "BERSERKER_ESPADA"
			elif indice_vulnerabilidad > 0.55:
				postura_sugerida = "CAZADOR"
			else:
				postura_sugerida = "TACTICA"

		# 5. Evaluacion Espacial respecto al Jugador:
		if actor.player and is_instance_valid(actor.player):
			var real_player_pos: Vector3 = Vector3(actor.player.global_position.x, actor.global_position.y, actor.player.global_position.z)
			distancia_jugador = actor.global_position.distance_to(actor.player.global_position)
			direccion_hacia_jugador = (real_player_pos - actor.global_position).normalized() if distancia_jugador > 0.05 else Vector3.FORWARD
			direccion_lateral = Vector3(direccion_hacia_jugador.z, 0.0, -direccion_hacia_jugador.x).normalized()

			var smart_target: Vector3 = actor._get_smart_target_pos()
			direccion_anticipada = (smart_target - actor.global_position).normalized() if actor.global_position.distance_to(smart_target) > 0.05 else direccion_hacia_jugador

			var desired_yaw: float = atan2(direccion_hacia_jugador.x, direccion_hacia_jugador.z)
			angulo_diferencia = wrapf(desired_yaw - actor.visuals.rotation.y, -PI, PI)

			var p_vel: Vector3 = actor.player.velocity if "velocity" in actor.player else Vector3.ZERO
			velocidad_lateral_jugador = p_vel.dot(direccion_lateral)
			velocidad_radial_jugador = p_vel.dot(direccion_hacia_jugador)
