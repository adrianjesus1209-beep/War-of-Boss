# Gestor del Arbol de Comportamiento y Evaluador Dinamico de Fases para el Jefe Final
# Integra la Pizarra sensorial con un Arbol de Decisiones Jerarquico y Adaptativo.

class_name GestorIAJefe
extends RefCounted

const ArbolScript = preload("res://escenas/jefe/ia/arbol_comportamiento.gd")

var raiz_bt: ArbolScript.NodoBT
var pizarra: ArbolScript.PizarraBT

# Registro textual en tiempo real para auditoria transparente del arbol:
const NOMBRES_RAMAS: Array[String] = [
	"1. Victoria (Jugador 0 HP)",
	"2. Cambio de Fase",
	"3. Terminar Accion en Curso",
	"4. Embestida en Curso",
	"5. Salto Aereo en Curso",
	"6. Defensa ante Balas",
	"7. Giro por la Espalda",
	"8. Ataque a Distancia (>4.6m)",
	"9. Combate Cuerpo a Cuerpo",
	"10. Persecucion por Defecto"
]
var rama_activa_idx: int = 0
var rama_activa_nombre: String = "Sin evaluar"
var detalle_accion_actual: String = ""
var ramas_estado: Array[String] = []

func _init(actor: CharacterBody3D) -> void:
	pizarra = ArbolScript.PizarraBT.new()
	raiz_bt = _construir_arbol(actor)
	for _i in range(NOMBRES_RAMAS.size()):
		ramas_estado.append("--")

# ---------------------------------------------------------------------------
# TICK PRINCIPAL DEL ARBOL DE COMPORTAMIENTO
# ---------------------------------------------------------------------------
func tick(actor: CharacterBody3D, delta: float) -> ArbolScript.Estado:
	if not actor or not is_instance_valid(actor):
		return ArbolScript.Estado.FALLO

	# Actualiza todas las variables criticas de salud, defensa, distancia y proyectiles en la pizarra:
	pizarra.actualizar(actor, delta)

	# Evalua las ramas del selector registrando cual se cumplio, cual fallo y cuales quedaron omitidas:
	if raiz_bt is ArbolScript.SelectorBT:
		var selector := raiz_bt as ArbolScript.SelectorBT
		var total: int = selector.hijos.size()
		for i in range(total):
			ramas_estado[i] = "--"
		for i in range(total):
			var res: ArbolScript.Estado = selector.hijos[i].tick(actor, pizarra)
			if res != ArbolScript.Estado.FALLO:
				rama_activa_idx = i + 1
				rama_activa_nombre = NOMBRES_RAMAS[i] if i < NOMBRES_RAMAS.size() else selector.hijos[i].nombre
				ramas_estado[i] = "ACTIVA" if res == ArbolScript.Estado.EN_EJECUCION else "EXITO"
				return res
			ramas_estado[i] = "NO"
		return ArbolScript.Estado.FALLO

	if raiz_bt:
		return raiz_bt.tick(actor, pizarra)
	return ArbolScript.Estado.FALLO

# ---------------------------------------------------------------------------
# CONSTRUCCION DEL ARBOL DE COMPORTAMIENTO JERARQUICO
# ---------------------------------------------------------------------------
func _construir_arbol(actor: CharacterBody3D) -> ArbolScript.NodoBT:
	var master_selector = ArbolScript.SelectorBT.new("Master_Boss_Selector")

	# RAMA 1: Derrota del Jugador (Victoria del Jefe)
	var rama_victoria = ArbolScript.SecuenciaBT.new("Rama_Victoria_Jefe", [
		ArbolScript.CondicionBT.new("JugadorDerrotado", Callable(self, "_cond_jugador_derrotado")),
		ArbolScript.AccionBT.new("CelebrarVictoria", Callable(self, "_act_celebrar_victoria"))
	])
	master_selector.agregar_hijo(rama_victoria)

	# RAMA 2: Evaluacion Dinamica de Transiciones de Fase (Salud + Defensa)
	var rama_transicion = ArbolScript.SecuenciaBT.new("Rama_Transicion_Dinamica", [
		ArbolScript.CondicionBT.new("RequiereTransicionFase", Callable(self, "_cond_evaluar_transicion_fase")),
		ArbolScript.AccionBT.new("EjecutarTransicionFase", Callable(self, "_act_ejecutar_transicion_fase"))
	])
	master_selector.agregar_hijo(rama_transicion)

	# RAMA 3: Control de Acciones en Curso (Interrupcion y Cancelacion Inteligente)
	var rama_en_accion = ArbolScript.SecuenciaBT.new("Rama_En_Accion", [
		ArbolScript.CondicionBT.new("EstaActuando", Callable(self, "_cond_esta_actuando")),
		ArbolScript.AccionBT.new("GestionarAccionActiva", Callable(self, "_act_gestionar_accion_activa"))
	])
	master_selector.agregar_hijo(rama_en_accion)

	# RAMA 4: Control de Embestida / Carrera Pesada Activa
	var rama_embestida = ArbolScript.SecuenciaBT.new("Rama_Embestida_Activa", [
		ArbolScript.CondicionBT.new("EstaEmvistiendo", Callable(self, "_cond_esta_embistiendo")),
		ArbolScript.AccionBT.new("GestionarEmbestida", Callable(self, "_act_gestionar_embestida"))
	])
	master_selector.agregar_hijo(rama_embestida)

	# RAMA 5: Salto de Asalto Aereo Activo
	var rama_salto = ArbolScript.SecuenciaBT.new("Rama_Salto_Activo", [
		ArbolScript.CondicionBT.new("EstaEnSalto", Callable(self, "_cond_esta_en_salto")),
		ArbolScript.AccionBT.new("GestionarSalto", Callable(self, "_act_gestionar_salto"))
	])
	master_selector.agregar_hijo(rama_salto)

	# RAMA 6: Defensa Reactiva y Evasion Dinamica ante Fuego del Jugador
	var rama_defensa = ArbolScript.SecuenciaBT.new("Rama_Defensa_Reactiva", [
		ArbolScript.CondicionBT.new("AmenazaProyectilesDetectada", Callable(self, "_cond_amenaza_proyectiles")),
		ArbolScript.AccionBT.new("EjecutarRespuestaDefensiva", Callable(self, "_act_respuesta_defensiva"))
	])
	master_selector.agregar_hijo(rama_defensa)

	# RAMA 7: Reacciones Tacticas a Quemarropa (Espalda / Flanqueo Extremo)
	var rama_quemarropa = ArbolScript.SecuenciaBT.new("Rama_Giro_Espalda", [
		ArbolScript.CondicionBT.new("JugadorEnEspaldaCercana", Callable(self, "_cond_jugador_en_espalda")),
		ArbolScript.AccionBT.new("EjecutarGiro180", Callable(self, "_act_ejecutar_giro_180"))
	])
	master_selector.agregar_hijo(rama_quemarropa)

	# RAMA 8: Reaccion Ofensiva a Media/Larga Distancia (> 4.6 m)
	var rama_distancia = ArbolScript.SecuenciaBT.new("Rama_Media_Larga_Distancia", [
		ArbolScript.CondicionBT.new("EnRangoLejanoYListo", Callable(self, "_cond_en_rango_lejano")),
		ArbolScript.AccionBT.new("EjecutarAtaqueLejano", Callable(self, "_act_ejecutar_ataque_lejano"))
	])
	master_selector.agregar_hijo(rama_distancia)

	# RAMA 9: Combate Cuerpo a Cuerpo (Melee Dinamico)
	var rama_melee = ArbolScript.SecuenciaBT.new("Rama_Combate_Melee", [
		ArbolScript.CondicionBT.new("EnRangoMelee", Callable(self, "_cond_en_rango_melee")),
		ArbolScript.AccionBT.new("EjecutarMeleeODuelo", Callable(self, "_act_ejecutar_melee_o_duelo"))
	])
	master_selector.agregar_hijo(rama_melee)

	# RAMA 10: Locomocion y Persecucion Ultra-Fluida (Fallback de Movimiento)
	var rama_persecucion = ArbolScript.AccionBT.new("Persecucion_Locomocion_Fluida", Callable(self, "_act_persecucion_locomocion"))
	master_selector.agregar_hijo(rama_persecucion)

	return master_selector

# ===========================================================================
# EVALUADORES Y PREDICADOS DE CONDICION (BTCondition Callables)
# ===========================================================================

func _cond_jugador_derrotado(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> bool:
	return actor.player != null and "current_health" in actor.player and actor.player.current_health <= 0

# Evaluacion Dinamica de Transiciones de Fase:
# En lugar de solo evaluar umbrales fijos de HP, analiza la combinacion critica de Salud + Defensa:
func _cond_evaluar_transicion_fase(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> bool:
	if actor.is_evolving or actor.is_summoning_weapons:
		return false
	if actor.is_boss_striking() and actor.action_elapsed > 0.05 and (actor.action_elapsed / maxf(0.1, actor.action_max_time)) < 0.78:
		return false

	# Fase 2 -> Fase 3:
	# Transiciona a Acorazado si su salud baja de 520 HP, o si el danio de combo reciente supera 60:
	if actor.current_phase == 2:
		return piz.salud_actual <= actor.PHASE_3_THRESHOLD or piz.danio_reciente_combo >= 70

	# Fase 3 -> Fase 4 (Cazador Implacable):
	# Condicion Dinamica: Transiciona si la salud baja de 360 HP, O SI EL ESCUDO SE ROMPIO PREMATURAMENTE
	# O si la vulnerabilidad combinada (Salud + Desgaste de Escudo) supera el 52%:
	if actor.current_phase == 3:
		if piz.salud_actual <= actor.PHASE_4_THRESHOLD:
			return true
		if piz.escudo_roto:
			return true # Rotura temprana de escudo -> acelera inmediatamente la agresividad tactica
		if piz.indice_vulnerabilidad >= 0.52:
			return true

	# Fase 4 -> Fase 5 (Furia Berserker / Solo Espada):
	# Condicion Dinamica: Transiciona si la salud baja de 180 HP, O SI LA SALUD ES MENOR A 240 HP Y EL ESCUDO ESTA ROTO,
	# o bajo vulnerabilidad extrema (> 70%):
	if actor.current_phase == 4:
		if piz.salud_actual <= actor.PHASE_5_THRESHOLD:
			return true
		if piz.escudo_roto and piz.salud_actual <= 250:
			return true
		if piz.indice_vulnerabilidad >= 0.70:
			return true

	return false

func _cond_esta_actuando(actor: CharacterBody3D, _piz: ArbolScript.PizarraBT) -> bool:
	return actor.is_acting

func _cond_esta_embistiendo(actor: CharacterBody3D, _piz: ArbolScript.PizarraBT) -> bool:
	return actor.is_charging

func _cond_esta_en_salto(actor: CharacterBody3D, _piz: ArbolScript.PizarraBT) -> bool:
	return actor.is_jump_attacking

func _cond_amenaza_proyectiles(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> bool:
	if actor.is_charging or actor.is_jump_attacking or actor.is_combo_moving:
		return false
	if actor.block_cooldown_timer > 0.0 and actor.strafe_timer > 0.0:
		return false
	return actor._detect_incoming_bullets() or (piz.contador_balas_activas > 0 and piz.danio_reciente_combo >= 20)

func _cond_jugador_en_espalda(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> bool:
	return abs(piz.angulo_diferencia) > deg_to_rad(135.0) and piz.distancia_jugador <= 3.0 and actor.attack_timer <= 0.0

func _cond_en_rango_lejano(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> bool:
	if actor.charge_cooldown > 0.0 or piz.distancia_jugador <= 4.6:
		return false
	if actor.current_phase >= 3 or actor.has_weapons:
		return true
	return piz.distancia_jugador <= 10.5

func _cond_en_rango_melee(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> bool:
	return piz.distancia_jugador <= actor.attack_range

# ===========================================================================
# ACCIONES CONCRETAS DE EJECUCION (BTAction Callables)
# ===========================================================================

func _act_celebrar_victoria(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	detalle_accion_actual = "Celebrando victoria (baile_victoria)"
	actor.velocity.x = move_toward(actor.velocity.x, 0, 10.0 * piz.delta)
	actor.velocity.z = move_toward(actor.velocity.z, 0, 10.0 * piz.delta)
	if actor.anim_player and actor.anim_player.current_animation != "baile_victoria":
		actor.play_action("baile_victoria", actor.BOSS_SPEED_SCALE_FACTOR, 10.0)
	return ArbolScript.Estado.EN_EJECUCION

# Ejecuta la transicion de fase dinamica calculada:
func _act_ejecutar_transicion_fase(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	if actor.current_phase == 2:
		detalle_accion_actual = "Transicion Fase 2 -> 3 (Invocando armas)"
		actor._enter_phase_3_tactical()
		return ArbolScript.Estado.EXITO

	if actor.current_phase == 3:
		detalle_accion_actual = "Transicion Fase 3 -> 4 (Cazador)"
		actor._enter_phase_4_relentless()
		return ArbolScript.Estado.EXITO

	if actor.current_phase == 4:
		detalle_accion_actual = "Transicion Fase 4 -> 5 (Berserker)"
		actor._enter_phase_5_berserker()
		return ArbolScript.Estado.EXITO

	return ArbolScript.Estado.FALLO

func _act_gestionar_accion_activa(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	var act_label: String = actor.current_action_name if actor.current_action_name != "" else "accion"
	detalle_accion_actual = "Completando animacion: %s" % act_label
	if actor.is_uninterruptible or actor.charge_windup:
		var desired_yaw: float = atan2(piz.direccion_hacia_jugador.x, piz.direccion_hacia_jugador.z)
		actor.visuals.rotation.y = lerp_angle(actor.visuals.rotation.y, desired_yaw, 8.5 * piz.delta)
		actor.velocity.x = move_toward(actor.velocity.x, 0, 15.0 * piz.delta)
		actor.velocity.z = move_toward(actor.velocity.z, 0, 15.0 * piz.delta)
		return ArbolScript.Estado.EN_EJECUCION

	var is_already_turning: bool = actor.current_action_name.begins_with("ss_turn_")

	# Desplazamiento fisico y rotacion realista por etapas (Windup -> Strike Commit -> Recovery):
	var prof: Dictionary = actor._get_anim_motion_profile(actor.current_action_name)
	var progress: float = clampf(actor.action_elapsed / maxf(0.1, actor.action_max_time), 0.0, 1.0)
	var fwd_spd: float = float(prof.get("fwd", 0.0))
	var lat_spd: float = float(prof.get("lat", 0.0))
	var windup_end: float = float(prof.get("windup_end", 0.34))
	var commit_end: float = float(prof.get("commit_end", 0.76))

	var rot_speed: float = 0.0
	if is_already_turning:
		rot_speed = 11.5
	elif progress < windup_end:
		# 1. Preparacion (Windup): orienta el cuerpo hacia el jugador antes de descargar el golpe.
		rot_speed = 5.4 + float(actor.current_phase) * 0.8
	elif progress <= commit_end:
		# 2. Descarga del golpe (Commit): compromete la direccion del ataque sin girar como torreta.
		rot_speed = 0.45
	else:
		# 3. Recuperacion (Recovery): retoma gradualmente la postura de guardia.
		rot_speed = 2.4

	var des_yaw: float = atan2(piz.direccion_hacia_jugador.x, piz.direccion_hacia_jugador.z)
	actor.visuals.rotation.y = lerp_angle(actor.visuals.rotation.y, des_yaw, rot_speed * piz.delta)

	var w0: float = float(prof.get("w0", 0.0))
	var w1: float = float(prof.get("w1", 1.0))
	if progress >= w0 and progress <= w1 and (absf(fwd_spd) > 0.05 or absf(lat_spd) > 0.05):
		if fwd_spd > 0.0 and piz.distancia_jugador <= 1.85:
			fwd_spd = 0.0
		# Curva de impulso sinusoidal (acelera al dar la zancada y frena a 0 al plantar el pie, eliminando patinaje):
		var u: float = clampf((progress - w0) / maxf(0.05, w1 - w0), 0.0, 1.0)
		var impulse: float = sin(u * PI) * 1.32
		var forward_facing := Vector3(sin(actor.visuals.rotation.y), 0.0, cos(actor.visuals.rotation.y))
		var right_facing := Vector3(forward_facing.z, 0.0, -forward_facing.x)
		var move_vec: Vector3 = forward_facing * (fwd_spd * impulse) + right_facing * (lat_spd * impulse)
		actor.velocity.x = move_vec.x
		actor.velocity.z = move_vec.z
	else:
		if absf(fwd_spd) < 0.05 and absf(lat_spd) < 0.05:
			actor.velocity.x = 0.0
			actor.velocity.z = 0.0
		else:
			actor.velocity.x = move_toward(actor.velocity.x, 0, 28.0 * piz.delta)
			actor.velocity.z = move_toward(actor.velocity.z, 0, 28.0 * piz.delta)

	return ArbolScript.Estado.EN_EJECUCION

func _act_gestionar_embestida(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	actor.charge_elapsed += piz.delta
	var smart_target: Vector3 = actor._get_smart_target_pos()
	actor.charge_target = actor.charge_target.lerp(smart_target, (4.5 + float(actor.current_phase)) * piz.delta)
	var to_target: Vector3 = (actor.charge_target - actor.global_position)
	to_target.y = 0.0
	var dist_to_target: float = to_target.length()
	var forward_dir: Vector3 = Vector3(sin(actor.visuals.rotation.y), 0.0, cos(actor.visuals.rotation.y))
	var dot_to_player: float = forward_dir.dot(piz.direccion_hacia_jugador)

	if piz.distancia_jugador <= 2.65:
		detalle_accion_actual = "Remate de embestida (_slam_ground)"
		actor._slam_ground()
		return ArbolScript.Estado.EXITO
	elif dist_to_target <= 1.4 or actor.charge_elapsed >= 2.2:
		detalle_accion_actual = "Embestida completada -> Continua carrera fluida"
		actor.is_charging = false
		actor.is_blocking = false
		actor._process_coloso_movement(piz.direccion_anticipada, piz.direccion_lateral, piz.distancia_jugador, piz.velocidad_lateral_jugador, piz.velocidad_radial_jugador, piz.delta)
		return ArbolScript.Estado.EXITO
	elif actor.charge_elapsed > 0.35 and dot_to_player < -0.25:
		detalle_accion_actual = "Embestida pasada de largo -> Giro 180"
		actor.is_charging = false
		actor.velocity = Vector3.ZERO
		actor.play_action("ss_turn_180_1" if (actor.attack_cycle_idx % 2 == 0) else "ss_turn_180_2", 1.55 * actor._get_phase_speed_multiplier(), 0.48)
		actor.attack_timer = 0.18
		return ArbolScript.Estado.EXITO
	else:
		var cur_run: String = actor.anim_player.current_animation if actor.anim_player else "correr"
		detalle_accion_actual = "Corriendo en embestida (%s)" % cur_run
		var run_prof: Dictionary = actor._get_anim_motion_profile(cur_run)
		var c_speed: float = abs(run_prof["fwd"]) if abs(run_prof["fwd"]) > 1.0 else (6.0 * actor._get_phase_speed_multiplier())
		actor.velocity.x = piz.direccion_anticipada.x * c_speed
		actor.velocity.z = piz.direccion_anticipada.z * c_speed
		actor.visuals.rotation.y = lerp_angle(actor.visuals.rotation.y, atan2(piz.direccion_anticipada.x, piz.direccion_anticipada.z), 8.5 * piz.delta)
		return ArbolScript.Estado.EN_EJECUCION

func _act_gestionar_salto(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	detalle_accion_actual = "Dirigiendo salto aereo (%s)" % actor.current_action_name
	var j_prof: Dictionary = actor._get_anim_motion_profile(actor.current_action_name)
	var j_fwd: float = j_prof["fwd"]
	var progress: float = actor.action_elapsed / max(0.1, actor.action_max_time)
	if j_fwd > 0.1 and progress >= j_prof["w0"] and progress <= j_prof["w1"]:
		var smart_target: Vector3 = actor._get_smart_target_pos()
		actor.charge_target = actor.charge_target.lerp(smart_target, (4.0 + float(actor.current_phase)) * piz.delta)
		var to_target: Vector3 = (actor.charge_target - actor.global_position)
		to_target.y = 0.0
		if to_target.length() > 1.1:
			var jump_dir: Vector3 = to_target.normalized()
			actor.velocity.x = jump_dir.x * j_fwd
			actor.velocity.z = jump_dir.z * j_fwd
			actor.visuals.rotation.y = lerp_angle(actor.visuals.rotation.y, atan2(jump_dir.x, jump_dir.z), 9.0 * piz.delta)
		else:
			actor.velocity.x = move_toward(actor.velocity.x, 0, 16.0 * piz.delta)
			actor.velocity.z = move_toward(actor.velocity.z, 0, 16.0 * piz.delta)
	else:
		actor.velocity.x = move_toward(actor.velocity.x, 0, 16.0 * piz.delta)
		actor.velocity.z = move_toward(actor.velocity.z, 0, 16.0 * piz.delta)
	return ArbolScript.Estado.EN_EJECUCION

# Respuesta Dinamica al Fuego y Balas del Jugador segun Salud y Estado del Escudo:
func _act_respuesta_defensiva(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	var is_sprinting_far: bool = piz.distancia_jugador > 5.5 and actor.current_locomotion_anim in ["correr", "ss_run_1", "nuevo_carrera_espada_escudo", "nuevo_carrera_espada_solo"]
	# 1. Si conserva escudo y armas: Bloqueo activo (en carrera lejana cubre con el escudo sin detener su ciclo de carrera)
	if actor.has_weapons and piz.tiene_escudo and actor.current_phase >= 3:
		actor.is_blocking = true
		actor.block_hold_timer = 0.75
		actor.block_cooldown_timer = 0.65
		if is_sprinting_far:
			return ArbolScript.Estado.FALLO
		detalle_accion_actual = "Cubriendose de balas con escudo"
		var desired_yaw: float = atan2(piz.direccion_hacia_jugador.x, piz.direccion_hacia_jugador.z)
		actor.visuals.rotation.y = lerp_angle(actor.visuals.rotation.y, desired_yaw, 18.0 * piz.delta)
		if not actor.is_acting:
			var blk_anim: String = ("ss_crouch_block_1" if (actor.attack_cycle_idx % 2 == 0) else "ss_crouch_block_2") if actor.is_crouching_mode else ("ss_block_1" if (actor.attack_cycle_idx % 2 == 0) else "ss_block_2")
			actor.play_action(blk_anim, 1.45 * actor._get_phase_speed_multiplier(), 0.42)
		return ArbolScript.Estado.EXITO

	# 2. Si no tiene escudo (Modo Solo Espada / Escudo Destruido): Evasion o Salto para romper asedio en rango medio
	elif actor.has_weapons and not piz.tiene_escudo and not actor.is_acting:
		if piz.distancia_jugador > 4.2 and piz.distancia_jugador <= 8.5 and actor.charge_cooldown <= 0:
			detalle_accion_actual = "Sin escudo: salto evasivo ofensivo"
			actor._start_jump_attack("nuevo_gran_salto_espada" if (actor.attack_cycle_idx % 2 == 0) else "ss_jump_1")
			return ArbolScript.Estado.EXITO
		elif piz.distancia_jugador <= 3.8:
			detalle_accion_actual = "Sin escudo: esquiva lateral rapida"
			actor.strafe_timer = 0.85
			actor.strafe_anim_idx = 4 if piz.velocidad_lateral_jugador >= 0.0 else 3
			return ArbolScript.Estado.EXITO

	# 3. Fase 2 Desarmado:
	elif actor.current_phase == 2 and not actor.is_acting and piz.distancia_jugador > 3.6 and piz.distancia_jugador <= 7.5 and actor.charge_cooldown <= 0:
		detalle_accion_actual = "Fase 2: salto evasivo ante disparo"
		actor._start_jump_attack("ss_jump_1" if piz.distancia_jugador > 4.8 else "ss_jump_2")
		return ArbolScript.Estado.EXITO

	return ArbolScript.Estado.FALLO

func _act_ejecutar_giro_180(actor: CharacterBody3D, _piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	var turn180_anim: String = "ss_turn_180_1" if (actor.attack_cycle_idx % 2 == 0) else "ss_turn_180_2"
	detalle_accion_actual = "Jugador detras -> Giro rapido 180 (%s)" % turn180_anim
	actor.attack_cycle_idx += 1
	actor.play_action(turn180_anim, 1.50 * actor._get_phase_speed_multiplier(), 0.45)
	actor.attack_timer = max(actor.attack_timer, 0.14)
	return ArbolScript.Estado.EXITO

# Accion de Media y Larga Distancia evaluando dinamicamente agresividad:
func _act_ejecutar_ataque_lejano(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	actor.attack_cycle_idx += 1

	# 1. Cuando estan lejos uno del otro (> 7.5 m) y el jefe ya tiene poder de armas/magia (Fase 3+):
	#    Invoca de 1 a 5 espadas proyectil o lanza los circulos magicos elementales bajo el jugador:
	if piz.distancia_jugador > 7.5 and (actor.current_phase >= 3 or actor.has_weapons):
		var far_choice: int = actor.attack_cycle_idx % 3
		if far_choice == 0 or far_choice == 1:
			detalle_accion_actual = "Lejano: Invocando de 1 a 5 espadas proyectil"
			actor._invocar_y_lanzar_espadas()
		else:
			detalle_accion_actual = "Lejano: Lanzando circulo magico elemental"
			actor._cast_dark_magic()
		return ArbolScript.Estado.EXITO

	# 2. Modo Berserker / Solo Espada en rango medio-largo (4.6 m .. 7.5 m):
	if piz.postura_sugerida == "BERSERKER_ESPADA" or piz.escudo_roto:
		var b_choice: int = actor.attack_cycle_idx % 4
		if b_choice == 0:
			detalle_accion_actual = "Lejano (Berserker): Invocando espadas proyectil"
			actor._invocar_y_lanzar_espadas()
		elif b_choice == 1:
			detalle_accion_actual = "Lejano (Berserker): Circulo magico elemental"
			actor._cast_dark_magic()
		elif actor.current_phase >= 4 and b_choice == 2:
			detalle_accion_actual = "Lejano (Berserker): Gran salto con espada"
			actor._start_jump_attack("nuevo_gran_salto_espada")
		else:
			detalle_accion_actual = "Lejano (Berserker): Embestida directa"
			actor._start_charge()
		return ArbolScript.Estado.EXITO

	# 3. Modo con Escudo y Armas en rango medio-largo (4.6 m .. 7.5 m):
	if piz.distancia_jugador <= 7.5 and actor.has_weapons and actor.current_phase >= 3:
		var mid_choice: int = actor.attack_cycle_idx % 5
		if mid_choice == 0:
			detalle_accion_actual = "Lejano: Lanzando circulo magico elemental"
			actor._cast_dark_magic("ss_casting_1")
			return ArbolScript.Estado.EXITO
		elif mid_choice == 1:
			detalle_accion_actual = "Lejano: Invocando de 1 a 5 espadas proyectil"
			actor._invocar_y_lanzar_espadas()
			return ArbolScript.Estado.EXITO
		elif mid_choice == 2:
			detalle_accion_actual = "Lejano: Salto de asalto"
			actor._start_jump_attack("nuevo_gran_salto_espada" if actor.current_phase >= 4 else "ss_jump_1")
			return ArbolScript.Estado.EXITO
		elif mid_choice == 3 and not actor.is_crouching_mode:
			detalle_accion_actual = "Lejano: Circulo magico elemental"
			actor._cast_dark_magic("ss_casting_2")
			return ArbolScript.Estado.EXITO
		else:
			detalle_accion_actual = "Lejano: Embestida hacia el jugador"
			actor._start_charge()
			return ArbolScript.Estado.EXITO
	else:
		if actor.current_phase == 2 and (actor.attack_cycle_idx % 2 == 0):
			detalle_accion_actual = "Lejano (F2): Salto de asalto"
			actor._start_jump_attack("ss_jump_1")
		else:
			detalle_accion_actual = "Lejano: Embestida rapida"
			actor._start_charge()
		return ArbolScript.Estado.EXITO

# Accion de Combate Cuerpo a Cuerpo (Melee Dinamico):
func _act_ejecutar_melee_o_duelo(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	if actor.attack_timer <= 0:
		var desired_yaw: float = atan2(piz.direccion_hacia_jugador.x, piz.direccion_hacia_jugador.z)
		actor.visuals.rotation.y = lerp_angle(actor.visuals.rotation.y, desired_yaw, 16.0 * piz.delta)
		actor._execute_phase_melee_attack(piz.distancia_jugador, piz.angulo_diferencia, piz.velocidad_lateral_jugador, piz.velocidad_radial_jugador)
		detalle_accion_actual = "Ataque melee (%s)" % actor.current_action_name
		return ArbolScript.Estado.EXITO
	else:
		# Si esta en enfriamiento a corta distancia:
		if piz.distancia_jugador < 1.70:
			var back_anim: String = "ss_walk_2"
			if actor.is_crouching_mode and actor.has_weapons and actor.has_shield:
				back_anim = "ss_crouching_2"
			elif not actor.has_shield or actor.current_phase >= 4 or piz.velocidad_radial_jugador < -1.8:
				back_anim = "ss_run_2"
			var back_prof: Dictionary = actor._get_anim_motion_profile(back_anim)
			actor.velocity.x = piz.direccion_hacia_jugador.x * back_prof["fwd"]
			actor.velocity.z = piz.direccion_hacia_jugador.z * back_prof["fwd"]
			actor._play_smooth(back_anim, back_prof["spd"], 0.18)
			actor.locomotion_commit_timer = 0.32
			actor.current_locomotion_anim = back_anim
			detalle_accion_actual = "Enfriamiento melee: retrocediendo (%s)" % back_anim
			return ArbolScript.Estado.EN_EJECUCION
		elif actor.strafe_timer > 0 and piz.distancia_jugador > 1.75:
			actor.strafe_anim_idx = actor._select_adaptive_strafe_idx(piz.velocidad_lateral_jugador)
			var st_anim: String = "ss_strafe_%d" % actor.strafe_anim_idx
			var st_prof: Dictionary = actor._get_anim_motion_profile(st_anim)
			actor.velocity.x = piz.direccion_lateral.x * st_prof["lat"]
			actor.velocity.z = piz.direccion_lateral.z * st_prof["lat"]
			actor._play_smooth(st_anim, st_prof["spd"], 0.22)
			actor.locomotion_commit_timer = 0.30
			actor.current_locomotion_anim = st_anim
			detalle_accion_actual = "Enfriamiento melee: rodeando lateral (%s)" % st_anim
			return ArbolScript.Estado.EN_EJECUCION
		elif actor.locomotion_commit_timer <= 0.0:
			actor.velocity.x = move_toward(actor.velocity.x, 0, 16.0 * piz.delta)
			actor.velocity.z = move_toward(actor.velocity.z, 0, 16.0 * piz.delta)
			actor._play_phase_idle()
			detalle_accion_actual = "Enfriamiento melee: manteniendo guardia"
			return ArbolScript.Estado.EXITO
	return ArbolScript.Estado.FALLO

# Locomocion y Persecucion Ultra-Fluida:
func _act_persecucion_locomocion(actor: CharacterBody3D, piz: ArbolScript.PizarraBT) -> ArbolScript.Estado:
	actor._process_coloso_movement(piz.direccion_anticipada, piz.direccion_lateral, piz.distancia_jugador, piz.velocidad_lateral_jugador, piz.velocidad_radial_jugador, piz.delta)
	var mov_name: String = actor.current_locomotion_anim if actor.current_locomotion_anim != "" else "persecucion"
	detalle_accion_actual = "Moviendose hacia el jugador (%s)" % mov_name
	return ArbolScript.Estado.EN_EJECUCION
