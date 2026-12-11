@tool
extends CharacterBody3D

# Controlador de Inteligencia Artificial Evolutiva y Sistema de Escudo Real del Jefe (5 Fases):
# - Escudo con colision fisica real (grupo "boss_shield", capa 2) y bloqueo activo/reactivo de balas (0 de danio y rebote).
# - Inteligencia Artificial progresiva que se vuelve mas inteligente en cada fase (deteccion de balas en vuelo,
#   cobertura tactica, prediccion de trayectoria del jugador, parry con contraataque y bloqueo en carrera).
# - Animacion unica de derrota al caer al suelo (ss_death_1.res de Nuevos movimientos).

# Estadisticas y atributos configurables desde el Inspector de Godot:
@export var max_health: int = 650                 # Salud maxima de Gaius.
@export var current_health: int = 650             # Puntos de salud actuales.
@export var shield_max_health: int = 200          # Vida maxima del escudo del Coloso (se rompe tras absorber suficientes impactos).
@export var shield_health: int = 200              # Vida actual del escudo antes de romperse.
@export var move_speed: float = 1.53              # Velocidad base imponente (+10% sobre 1.39).
@export var attack_range: float = 3.1             # Distancia estandar para golpear cuerpo a cuerpo.
@export var attack_cooldown: float = 2.09         # Tiempo de espera base entre ataques consecutivos (+10% cadencia).
@export var summon_interact_radius: float = 6.2   # Distancia maxima horizontal para mostrar "Interactuar" sobre el circulo.
@export var debug_iniciar_en_fase_2: bool = false # Opcion de depuracion para invocar directamente al Coloso al iniciar.
@export var mostrar_arbol_ia_en_pantalla: bool = true # Muestra el arbol de decisiones textual en vivo (tecla F1).

# Rutas de recursos para invocacion, modelo de Gaius y armas:
const FIRE_MAGIC_CIRCLE_PATH: String = "res://escenas/jefe/efectos/circulo_magico_fuego.tscn"
const SUMMON_CIRCLE_MODEL_PATH: String = "res://modelos/efectos/cristal_invocacion.glb"
const SUMMON_CRYSTAL_SCALE: float = 2.25
const SUMMON_CIRCLE_DIAMETER: float = 8.8
const SUMMON_CIRCLE_BASE_DIAMETER: float = 10.4486
const SOLDIER_SCENE_PATH: String = "res://modelos/jefe/JEFE.fbx"
const SWORD_SCENE_PATH: String = "res://escenas/jefe/espada.tscn"
const SHIELD_SCENE_PATH: String = "res://escenas/jefe/escudo.tscn"
const FINAL_PHASE_MUSIC_PATH: String = "res://audio/musica/musica_fase_final.mp3"

# Referencias directas a la jerarquia de nodos visuales y de efectos:
@onready var visuals: Node3D = $Visuals                                  # Contenedor raiz de los modelos visuales.
@onready var body_collision_shape: CollisionShape3D = $CollisionShape3D  # Colisionador fisico principal (inactivo antes de invocar).
var soldier_model: Node3D = null                                         # Modelo 3D de Gaius (Fases 2 a 5, cargado diferidamente).
@onready var evolution_light: OmniLight3D = $Visuals/EvolutionLight     # Luz omnidireccional para invocacion, transiciones y bloqueos.
@onready var evolution_burst: CPUParticles3D = $Visuals/EvolutionBurst   # Sistema de particulas de explosion al aparecer.
@onready var shockwave_ring: MeshInstance3D = $Visuals/ShockwaveRing     # Anillo 3D para las ondas expansivas en el suelo.
@onready var shield_shatter_burst: CPUParticles3D = $Visuals/ShieldShatterBurst # Particulas optimizadas al romperse el escudo.
@onready var shield_deflect_ring: MeshInstance3D = $Visuals/ShieldDeflectRing   # Onda de choque optimizada al desviar disparos.
@onready var label_hp: Label3D = $Label3D                               # Texto 3D flotante con fase, estado de escudo y barra de vida.

# Variables de control de estado de la Inteligencia Artificial:
var current_phase: int = 2              # Fase activa (2=Desarmado, 3=Tactico, 4=Cazador, 5=Berserker).
var is_boss_summoned: bool = false      # Verdadero tras interactuar con el circulo de invocacion.
var is_defeated: bool = false           # Verdadero una vez iniciada la secuencia de derrota.
var is_evolving: bool = false           # Verdadero durante la secuencia de invocacion de Gaius.
var is_acting: bool = false             # Verdadero mientras ejecuta una animacion activa.
var is_uninterruptible: bool = false    # Verdadero solo en transiciones cinematicas cortas (invocar armas / evolucion).
var is_charging: bool = false           # Verdadero durante la embestida / carrera a gran velocidad.
var is_jump_attacking: bool = false     # Verdadero durante el desplazamiento aereo de un ataque en salto.
var is_combo_moving: bool = false       # Verdadero mientras avanza ejecutando la Combinacion de ataques con espada.
var is_blocking: bool = false           # Verdadero cuando levanta activamente el escudo para bloquear disparos.
var is_crouching_mode: bool = false     # Alterna periodos de avance en guardia baja acorazada con escudo.
var charge_windup: bool = false         # Verdadero durante el instante de preparacion antes de embestir.
var charge_target: Vector3 = Vector3.ZERO # Posicion objetivo dinamica de la embestida o salto.
var charge_elapsed: float = 0.0         # Tiempo transcurrido en la embestida actual.
var charge_cooldown: float = 3.0        # Temporizador para volver a ejecutar una embestida o salto lejano.
var attack_timer: float = 0.0           # Temporizador de enfriamiento entre ataques.
var block_hold_timer: float = 0.0       # Tiempo restante manteniendo la guardia de escudo activa ante fuego continuo.
var block_cooldown_timer: float = 0.0   # Breve ventana tras atacar en la que no puede alzar el escudo instantaneamente.
var blocked_shots_streak: int = 0       # Contador de disparos bloqueados consecutivamente para desencadenar contraataques.
var shield_flash_timer: float = 0.0     # Temporizador visual del aviso de disparo bloqueado en el HUD.
var action_elapsed: float = 0.0         # Tiempo transcurrido desde que inicio la animacion actual.
var action_max_time: float = 1.5        # Tiempo maximo permitido antes de liberar cualquier animacion automaticamente.
var action_start_player_pos: Vector3 = Vector3.ZERO # Posicion del jugador cuando el jefe inicio su accion actual.
var current_action_name: String = ""    # Nombre de la accion activa para evaluar cancelaciones inteligentes.
var strafe_timer: float = 0.0           # Temporizador de desplazamiento lateral (strafe) o avance agachado.
var strafe_dir: int = 1                 # Direccion lateral del strafe (1 = derecha, -1 = izquierda).
var strafe_anim_idx: int = 1            # Indice de variante de animacion strafe (1 a 4).
var idle_variant_idx: int = 1           # Indice rotativo para alternar las posturas de idle (ss_idle_1 a 4).
var walk_variant_idx: int = 1           # Indice rotativo para alternar caminatas (ss_walk_1 y 2).
var run_variant_idx: int = 1            # Indice rotativo para alternar carreras (ss_run_1 y 2).
var attack_cycle_idx: int = 0           # Contador rotativo para usar secuencialmente todas las animaciones de cada fase.
var hits_taken_since_react: int = 0     # Contador de impactos recibidos para disparar reacciones.
var has_weapons: bool = false           # Verdadero una vez que el Coloso invoca su espada en Fase 3.
var has_shield: bool = false            # Verdadero mientras el Coloso conserva su escudo intacto (vida del escudo > 0).
var is_shield_broken: bool = false      # Verdadero cuando el escudo ha sido destruido y el Coloso pasa a modo Solo Espada.
var is_summoning_weapons: bool = false  # Verdadero durante la transicion cinematica de invocacion de armas.
var footstep_timer: float = 0.0         # Temporizador de pisadas pesadas del Coloso para hacer vibrar el mapa.
var evaluated_bullets: Dictionary = {}  # Registro de balas ya evaluadas para aplicar la probabilidad de bloqueo una sola vez por disparo.
var locomotion_commit_timer: float = 0.0 # Histéresis para evitar cambios bruscos de animacion de marcha en fotogramas seguidos.
var current_locomotion_anim: String = "" # Animacion de locomocion activa para mantener transiciones fluidas.
var attack_hit_delivered: bool = false   # Registra si el ataque actual del jefe ya conecto su impacto sobre el jugador.
var attack_hits_delivered_mask: int = 0  # Mascara de bits para ataques con multiples impactos (combos y tajos dobles).
const GestorIAJefeScript = preload("res://escenas/jefe/ia/gestor_ia_jefe.gd")
const AtaqueCirculoMagicoScript = preload("res://escenas/jefe/efectos/ataque_circulo_magico.gd")
const EspadaProyectilJefeScript = preload("res://escenas/jefe/efectos/espada_proyectil_jefe.gd")
var gestor_ia = null                        # Instancia del Arbol de Comportamiento y Evaluador Dinamico de Fases.
var magic_circle_color_idx: int = 0         # Indice rotativo para alternar los circulos magicos (azul, rojo, amarillo, verde).
var _pool_circulos_magicos: Dictionary = {} # Pool pre-instanciado de los 4 circulos magicos para 0 lag en combate.
var _pool_espadas_proyectil: Array[Node3D] = [] # Pool pre-instanciado de las 5 espadas proyectil para 0 lag en combate.
var _pools_efectos_listos: bool = false

func _get_gestor_ia():
	if not gestor_ia:
		gestor_ia = GestorIAJefeScript.new(self)
	return gestor_ia

# Umbrales de salud del Coloso alargados (650 HP maximos repartidos en Fases 2, 3, 4 y 5 para un combate mas exigente):
const COLOSO_MAX_HP: int = 650
const BOSS_SPEED_SCALE_FACTOR: float = 0.693 # +10% sobre 0.63 en velocidad de animaciones y ataques en todas las fases.
const PHASE_3_THRESHOLD: int = 520      # Al bajar a 520 HP pasa a Fase 3 (invoca armas y activa el Escudo Real).
const PHASE_4_THRESHOLD: int = 360      # Al bajar a 360 HP pasa a Fase 4 (Prediccion, Parry, Slashes y Casting).
const PHASE_5_THRESHOLD: int = 180      # Al bajar a 180 HP pasa a Fase 5 (IA Maestra Berserker: Carrera con Escudo, Salto y Combo).

# Referencias a reproductores de animacion, nodos de armas, colisionador de escudo y jugador:
var anim_player: AnimationPlayer          # Reproductor de animaciones activo actualmente.
var anim_player_soldier: AnimationPlayer   # Reproductor de animaciones del modelo del Coloso.
var sword_node: Node3D                    # Instancia de la gran espada acoplada a la mano derecha.
var shield_node: Node3D                   # Instancia del escudo acoplado a la mano izquierda.
var shield_collision_shape: CollisionShape3D # Forma de colision fisica real del escudo para interceptar balas.
var player: CharacterBody3D               # Referencia al personaje del jugador en el mapa.
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) # Gravedad del proyecto.

# Nodos y variables de la interfaz de barra de vida inferior estilo Dark Souls:
const CRIT_PROBABILITY: float = 0.08      # Probabilidad muy baja (8%) de que un impacto sea Golpe Critico.
var crit_cooldown_timer: float = 0.0      # Enfriamiento entre criticos para que no salgan seguido.
var boss_hud_layer: CanvasLayer           # Capa 2D de interfaz para la barra de vida inferior del jefe.
var ds_bar_root: Control                  # Contenedor inferior centrado estilo Dark Souls.
var ds_name_label: Label                  # Etiqueta superior izquierda con el nombre y titulo del jefe.
var ds_damage_label: Label                # Etiqueta superior derecha de la barra.
var ds_bar_frame: Panel                   # Marco metalico/piedra oscuro de la barra de salud.
var ds_frame_style: StyleBoxFlat          # Estilo visual del borde para destellar en azul al bloquear con escudo.
var ds_trail_fill: ColorRect              # Barra amarilla de retraso de danio (efecto clasico de Dark Souls).
var ds_hp_fill: ColorRect                 # Barra principal roja carmesi de salud actual.
var ds_phase_ticks: Array[ColorRect] = [] # Marcas divisorias sutiles de los umbrales de fase del Coloso.
var ds_victory_banner: Control            # Cartel central estilo Dark Souls al derrotar al jefe.
var ds_hp_ratio: float = 1.0              # Porcentaje actual de salud (0.0 a 1.0).
var ds_trail_ratio: float = 1.0           # Porcentaje de la barra amarilla de danio diferido (0.0 a 1.0).
var ds_trail_delay: float = 0.0           # Tiempo de espera antes de que la barra amarilla baje hacia la roja.
var ds_combo_damage: int = 0              # Danio acumulado en la rafaga/combo reciente del jugador.
var ds_combo_reset_timer: float = 0.0     # Temporizador para reiniciar el contador interno de combo.
var ds_shield_root: Control               # Contenedor de la barra de vida del escudo sobre la barra del jefe.
var ds_shield_label: Label                # Etiqueta con el estado y puntos de vida del escudo.
var ds_shield_frame: Panel                # Marco metalico de la barra de vida del escudo.
var ds_shield_trail_fill: ColorRect       # Barra de retraso de danio del escudo.
var ds_shield_fill: ColorRect             # Barra azul celeste de vida actual del escudo.
var ds_shield_ratio: float = 1.0          # Porcentaje actual de vida del escudo (0.0 a 1.0).
var ds_shield_trail_ratio: float = 1.0    # Porcentaje diferido de vida del escudo (0.0 a 1.0).
var ds_shield_trail_delay: float = 0.0    # Retraso antes de bajar la barra diferida del escudo.
var shield_broken_banner_timer: float = 0.0 # Temporizador para mostrar el aviso de Escudo Destruido antes de ocultar su barra.
var initial_spawn_position: Vector3 = Vector3.ZERO # Ubicacion original de aparicion para rescate en caso de caida al vacio.
var ai_audit_panel: PanelContainer = null   # Panel textual en pantalla para auditar en vivo el arbol de decisiones.
var ai_audit_label: RichTextLabel = null    # Texto enriquecido con las ramas activas y postura de la IA.
var ai_audit_override_detail: String = ""
var ai_audit_override_timer: float = 0.0
var ai_audit_refresh_timer: float = 0.0
var _final_music_player: AudioStreamPlayer = null
var _final_music_tween: Tween = null
var _final_music_stream: AudioStreamMP3 = null

# Nodos del cristal de invocacion interactuable (sustituye al antiguo circulo interactuable):
var summon_circle_root: Node3D = null
var summon_crystal_floating_mesh: Node3D = null
var summon_crystal_quad_mesh: Node3D = null
var summon_circle_materials: Array[StandardMaterial3D] = []
var summon_circle_base_emission: Array[float] = []
var summon_prompt_panel: PanelContainer = null
var summon_prompt_label: Label = null

# Control de carga diferida y en segundo plano para Fases 2 a 5 (Gaius + Escudo + Animaciones + Circulo):
var _fire_magic_circle_scene: PackedScene = null
var _soldier_scene_cached: PackedScene = null
var _sword_scene_cached: PackedScene = null
var _shield_scene_cached: PackedScene = null
var _bg_preload_started: bool = false
var _soldier_anim_queue: Array = []
var _soldier_ref_quats: Dictionary = {}
var _soldier_anim_lib: AnimationLibrary = null
var _soldier_anims_ready: bool = false
static var _soldier_anims_prepared_cache: Dictionary = {} # anim_name -> Animation ya suavizada/cerrada en cache global.
var _weapons_ready: bool = false
var sword_grip_modifier: SwordGripModifier = null
var _sword_base_scale: Vector3 = Vector3(0.088, 0.088, 0.088)
var _sword_dynamic_rot_deg: Vector3 = Vector3.ZERO
var _current_action_base_speed: float = 1.0

# Calibracion del agarre dentro del tunel anatomico del puno derecho y angulo de ataque del mandoble:
const SWORD_GRIP_BASE_POS: Vector3 = Vector3(0.021, 0.034, 0.025)
const SWORD_GRIP_RAKE_DEG: float = 18.0
const SWORD_WEIGHT_MODULATED_ANIMS: Array[String] = [
	"golpe_espada", "golpe_cargado", "nuevo_combo_espada", "nuevo_gran_salto_espada",
	"ss_slash_1", "ss_slash_2", "ss_slash_3", "ss_slash_4", "ss_slash_5",
	"ss_attack_1", "ss_attack_2", "ss_attack_3", "ss_attack_4"
]


# Modificador de esqueleto que cierra firmemente los dedos y el pulgar del guantelete derecho
# alrededor de la empunadura de la espada despues de evaluar cualquier clip de animacion.
class SwordGripModifier extends SkeletonModifier3D:
	const GRIP_BLEND_WEIGHT: float = 0.94
	var _bones_ready: bool = false
	var _bone_targets: Array[Dictionary] = []

	func _ensure_bones(skel: Skeleton3D) -> void:
		if _bones_ready or not skel:
			return
		_bones_ready = true
		_bone_targets.clear()
		# Especificacion de cierre anatomico respecto a la pose rest de JEFE.fbx:
		# - Index1..3 envuelven los 4 dedos cerrados hacia la palma.
		# - Thumb1..3 cierran el pulgar por delante bloqueando la empunadura sobre el indice.
		var spec: Array = [
			["mixamorig_RightHandIndex1", Vector3(57.0, -51.0, -100.0), Vector3(5.0, 0.0, 0.0)],
			["mixamorig_RightHandIndex2", Vector3(23.0, -13.0, -27.0), Vector3(6.0, 0.0, 0.0)],
			["mixamorig_RightHandIndex3", Vector3(41.0, -29.0, -51.0), Vector3(6.0, 0.0, 0.0)],
			["mixamorig_RightHandThumb1", Vector3(48.0, 4.0, 0.0), Vector3(24.0, 0.0, 10.0)],
			["mixamorig_RightHandThumb2", Vector3(-10.0, -18.0, -1.0), Vector3(24.0, 0.0, 0.0)],
			["mixamorig_RightHandThumb3", Vector3(-3.0, 14.0, 28.0), Vector3(20.0, 0.0, 0.0)],
		]
		for entry in spec:
			var b_idx: int = skel.find_bone(entry[0])
			if b_idx < 0:
				continue
			var base_euler_rad: Vector3 = (entry[1] as Vector3) * (PI / 180.0)
			var curl_euler_rad: Vector3 = (entry[2] as Vector3) * (PI / 180.0)
			var q_rest: Quaternion = skel.get_bone_rest(b_idx).basis.get_rotation_quaternion()
			var q_grip: Quaternion = Quaternion.from_euler(base_euler_rad)
			var q_curl: Quaternion = Quaternion(Vector3(1.0, 0.0, 0.0), curl_euler_rad.x) * Quaternion(Vector3(0.0, 0.0, 1.0), curl_euler_rad.z)
			var q_target: Quaternion = (q_rest * q_grip * q_curl).normalized()
			_bone_targets.append({"idx": b_idx, "q": q_target})

	func _process_modification_with_delta(_delta: float) -> void:
		var skel: Skeleton3D = get_skeleton()
		if not skel:
			return
		_ensure_bones(skel)
		for item in _bone_targets:
			var b_idx: int = item["idx"]
			var q_target: Quaternion = item["q"]
			var q_cur: Quaternion = skel.get_bone_pose_rotation(b_idx)
			if q_cur.dot(q_target) < 0.0:
				q_target = -q_target
			skel.set_bone_pose_rotation(b_idx, q_cur.slerp(q_target, GRIP_BLEND_WEIGHT))

func _ready() -> void:
	# En el editor de Godot (@tool), muestra el modelo del Coloso con sus armas para previsualizarlo comodamente.
	if Engine.is_editor_hint():
		_init_models()
		_ensure_soldier_ready_sync()
		_ensure_weapons_ready_sync()
		if soldier_model:
			soldier_model.visible = true
		if sword_node:
			sword_node.visible = true
		if shield_node:
			shield_node.visible = true
		return

	# Guarda la ubicacion de aparicion inicial para evitar caidas infinitas al fondo:
	initial_spawn_position = global_position

	# Registro en el grupo global "boss" para interaccion con balas y otros scripts.
	add_to_group("boss")
	# Localizacion automatica del jugador en el arbol de la escena.
	if get_tree():
		player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not player and get_parent():
		player = get_parent().get_node_or_null("Player") as CharacterBody3D

	# Oculta el texto 3D flotante sobre la cabeza para usar la barra inferior estilo Dark Souls.
	if label_hp:
		label_hp.visible = false

	# Inicializacion en espera de invocacion (circulo rojo interactuable); Gaius y armas se precargan en segundo plano.
	_init_models()
	_setup_dark_souls_hud()
	_setup_summon_prompt_ui()
	_update_label()

	# Orienta al jefe hacia el jugador al iniciar el nivel.
	if player:
		var target_pos: Vector3 = Vector3(player.global_position.x, global_position.y, player.global_position.z)
		var look_dir: Vector3 = (target_pos - global_position).normalized()
		visuals.rotation.y = atan2(look_dir.x, look_dir.z)

	# Inicio segun la configuracion de depuracion elegida.
	if debug_iniciar_en_fase_2:
		_ensure_soldier_ready_sync()
		_ensure_weapons_ready_sync()
		_finish_evolution()
	else:
		if body_collision_shape:
			body_collision_shape.disabled = true
		if ds_bar_root:
			ds_bar_root.visible = false
		_setup_summon_circle()
		_iniciar_precarga_fases_posteriores()

func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	# Atajos de teclado e interaccion con el circulo de invocacion:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1:
			mostrar_arbol_ia_en_pantalla = not mostrar_arbol_ia_en_pantalla
			if ai_audit_panel:
				ai_audit_panel.visible = mostrar_arbol_ia_en_pantalla
		elif event.keycode == KEY_E:
			if not is_boss_summoned and not is_evolving and _is_player_in_summon_range():
				trigger_summon()
		elif event.keycode == KEY_2 or event.keycode == KEY_F2:
			if not is_boss_summoned and not is_evolving:
				trigger_summon()
		elif event.keycode == KEY_3 or event.keycode == KEY_F3:
			if is_boss_summoned and current_phase >= 2 and current_phase < 3:
				take_damage(max(1, current_health - PHASE_3_THRESHOLD))
		elif event.keycode == KEY_4 or event.keycode == KEY_F4:
			if is_boss_summoned and current_phase >= 2 and current_phase < 4:
				take_damage(max(1, current_health - PHASE_4_THRESHOLD))
		elif event.keycode == KEY_5 or event.keycode == KEY_F5:
			if is_boss_summoned and current_phase >= 2 and current_phase < 5:
				take_damage(max(1, current_health - PHASE_5_THRESHOLD))
		elif event.keycode == KEY_6 or event.keycode == KEY_F6:
			if is_boss_summoned and has_shield and shield_health > 0:
				damage_shield(shield_health, global_position + Vector3(0, 1.5, 0))
		elif event.keycode == KEY_7 or event.keycode == KEY_F7:
			if is_boss_summoned:
				_cast_dark_magic()
		elif event.keycode == KEY_8 or event.keycode == KEY_F8:
			if is_boss_summoned:
				_invocar_y_lanzar_espadas()

# Inicializa estado base del Coloso (Gaius queda oculto hasta interactuar con el circulo rojo):
func _init_models() -> void:
	if not soldier_model and visuals:
		soldier_model = visuals.get_node_or_null("SoldierModel")

	current_phase = 2
	max_health = COLOSO_MAX_HP
	current_health = COLOSO_MAX_HP
	is_boss_summoned = false
	if soldier_model:
		soldier_model.visible = false
	anim_player = anim_player_soldier

# Obtiene la posicion del suelo bajo el punto de invocacion para apoyar el circulo sin flotar:
func _get_summon_circle_ground_pos() -> Vector3:
	var ground_pos: Vector3 = Vector3(global_position.x, 0.05, global_position.z)
	var world_3d := get_world_3d()
	if world_3d and world_3d.direct_space_state:
		var exclude: Array[RID] = [get_rid()]
		if player and is_instance_valid(player):
			exclude.append(player.get_rid())
		var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 2.0, 0.0), global_position + Vector3(0.0, -16.0, 0.0))
		query.exclude = exclude
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(query)
		if hit.has("position"):
			ground_pos = (hit["position"] as Vector3) + Vector3(0.0, 0.05, 0.0)
	return ground_pos

# Crea en el suelo el cristal de invocacion interactuable (cristal_invocacion.glb) con levitacion y giro suave:
func _setup_summon_circle() -> void:
	if summon_circle_root and is_instance_valid(summon_circle_root):
		return
	var sc: PackedScene = ResourceLoader.load(SUMMON_CIRCLE_MODEL_PATH) as PackedScene
	if not sc:
		return
	summon_circle_root = sc.instantiate() as Node3D
	if not summon_circle_root:
		return
	summon_circle_root.name = "CristalInvocacionJefe"
	summon_circle_root.scale = Vector3.ONE * SUMMON_CRYSTAL_SCALE
	add_child(summon_circle_root)
	summon_circle_root.global_position = _get_summon_circle_ground_pos()

	summon_crystal_floating_mesh = summon_circle_root.find_child("Atlas_atlas skin_0", true, false) as Node3D
	summon_crystal_quad_mesh = summon_circle_root.find_child("Atlas_luz proj cuadro_0", true, false) as Node3D

	summon_circle_materials.clear()
	summon_circle_base_emission.clear()

	if evolution_light:
		evolution_light.light_energy = 0.0

# Crea el aviso en HUD "Interactuar" que aparece al acercarse al circulo de invocacion:
func _setup_summon_prompt_ui() -> void:
	if not boss_hud_layer or summon_prompt_panel:
		return
	summon_prompt_panel = PanelContainer.new()
	summon_prompt_panel.name = "SummonInteractPrompt"
	summon_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summon_prompt_panel.anchor_left = 0.5
	summon_prompt_panel.anchor_right = 0.5
	summon_prompt_panel.anchor_top = 1.0
	summon_prompt_panel.anchor_bottom = 1.0
	summon_prompt_panel.offset_left = -130.0
	summon_prompt_panel.offset_right = 130.0
	summon_prompt_panel.offset_top = -140.0
	summon_prompt_panel.offset_bottom = -92.0
	summon_prompt_panel.visible = false

	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.04, 0.04, 0.88)
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_top = 2
	st.border_width_bottom = 2
	st.border_color = Color(0.82, 0.24, 0.18, 0.95)
	st.corner_radius_top_left = 8
	st.corner_radius_top_right = 8
	st.corner_radius_bottom_right = 8
	st.corner_radius_bottom_left = 8
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	summon_prompt_panel.add_theme_stylebox_override("panel", st)
	boss_hud_layer.add_child(summon_prompt_panel)

	summon_prompt_label = Label.new()
	summon_prompt_label.name = "SummonInteractLabel"
	summon_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summon_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summon_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summon_prompt_label.text = "[E] Interactuar"
	summon_prompt_label.add_theme_font_size_override("font_size", 20)
	summon_prompt_label.add_theme_color_override("font_color", Color(0.96, 0.90, 0.82, 1.0))
	summon_prompt_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	summon_prompt_label.add_theme_constant_override("shadow_offset_x", 2)
	summon_prompt_label.add_theme_constant_override("shadow_offset_y", 2)
	summon_prompt_panel.add_child(summon_prompt_label)

func _is_player_in_summon_range() -> bool:
	if not player or not is_instance_valid(player):
		return false
	var ref_pos: Vector3 = summon_circle_root.global_position if (summon_circle_root and is_instance_valid(summon_circle_root)) else global_position
	var dx: float = player.global_position.x - ref_pos.x
	var dz: float = player.global_position.z - ref_pos.z
	return (dx * dx + dz * dz) <= (summon_interact_radius * summon_interact_radius)

func _update_summon_prompt() -> void:
	if summon_circle_root and is_instance_valid(summon_circle_root):
		summon_circle_root.global_position = _get_summon_circle_ground_pos()
		# Animacion suave de levitacion y giro del cristal sobre su base:
		var t_sec: float = float(Time.get_ticks_msec()) * 0.001
		var bob_z: float = sin(t_sec * 2.4) * 3.2
		if summon_crystal_floating_mesh and is_instance_valid(summon_crystal_floating_mesh):
			summon_crystal_floating_mesh.rotate_z(0.016)
			summon_crystal_floating_mesh.position.z = bob_z
		if summon_crystal_quad_mesh and is_instance_valid(summon_crystal_quad_mesh):
			summon_crystal_quad_mesh.rotate_z(0.016)
			summon_crystal_quad_mesh.position.z = bob_z
	var can_interact: bool = (not is_boss_summoned) and (not is_evolving) and _is_player_in_summon_range()
	if summon_prompt_panel:
		summon_prompt_panel.visible = can_interact


func _iniciar_precarga_fases_posteriores() -> void:
	if _bg_preload_started or Engine.is_editor_hint():
		return
	_bg_preload_started = true

	var root := get_tree().root if get_tree() else null
	var global_cache: Dictionary = root.get_meta("war_of_boss_resource_cache") if (root and root.has_meta("war_of_boss_resource_cache") and root.get_meta("war_of_boss_resource_cache") is Dictionary) else {}

	if global_cache.has(SOLDIER_SCENE_PATH) and global_cache[SOLDIER_SCENE_PATH] is PackedScene:
		_soldier_scene_cached = global_cache[SOLDIER_SCENE_PATH] as PackedScene
	if global_cache.has(FIRE_MAGIC_CIRCLE_PATH) and global_cache[FIRE_MAGIC_CIRCLE_PATH] is PackedScene:
		_fire_magic_circle_scene = global_cache[FIRE_MAGIC_CIRCLE_PATH] as PackedScene
	if global_cache.has(SWORD_SCENE_PATH) and global_cache[SWORD_SCENE_PATH] is PackedScene:
		_sword_scene_cached = global_cache[SWORD_SCENE_PATH] as PackedScene
	if global_cache.has(SHIELD_SCENE_PATH) and global_cache[SHIELD_SCENE_PATH] is PackedScene:
		_shield_scene_cached = global_cache[SHIELD_SCENE_PATH] as PackedScene

	for path in [SOLDIER_SCENE_PATH, FIRE_MAGIC_CIRCLE_PATH, SWORD_SCENE_PATH, SHIELD_SCENE_PATH]:
		if global_cache.has(path):
			continue
		var st := ResourceLoader.load_threaded_get_status(path)
		if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS and st != ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_request(path)


func _process_background_preload() -> void:
	if not _bg_preload_started:
		return

	if not _fire_magic_circle_scene:
		if ResourceLoader.load_threaded_get_status(FIRE_MAGIC_CIRCLE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			_fire_magic_circle_scene = ResourceLoader.load_threaded_get(FIRE_MAGIC_CIRCLE_PATH) as PackedScene

	if not _sword_scene_cached:
		if ResourceLoader.load_threaded_get_status(SWORD_SCENE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			_sword_scene_cached = ResourceLoader.load_threaded_get(SWORD_SCENE_PATH) as PackedScene

	if not _shield_scene_cached:
		if ResourceLoader.load_threaded_get_status(SHIELD_SCENE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			_shield_scene_cached = ResourceLoader.load_threaded_get(SHIELD_SCENE_PATH) as PackedScene

	if not soldier_model:
		if not _soldier_scene_cached and ResourceLoader.load_threaded_get_status(SOLDIER_SCENE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			_soldier_scene_cached = ResourceLoader.load_threaded_get(SOLDIER_SCENE_PATH) as PackedScene
		if _soldier_scene_cached:
			_instanciar_soldier_model(_soldier_scene_cached)
			_iniciar_cola_animaciones_soldier()

	# Procesa un lote de animaciones por frame (reutilizando cache global si ya se prepararon) para 0 tirones:
	if not _soldier_anims_ready and not _soldier_anim_queue.is_empty() and _soldier_anim_lib:
		var root_node := get_tree().root if get_tree() else null
		var global_cache: Dictionary = root_node.get_meta("war_of_boss_resource_cache") if (root_node and root_node.has_meta("war_of_boss_resource_cache") and root_node.get_meta("war_of_boss_resource_cache") is Dictionary) else {}
		var batch: int = mini(8, _soldier_anim_queue.size())
		for _i in range(batch):
			var item: Array = _soldier_anim_queue.pop_front()
			var anim_name: String = item[0]
			var anim_path: String = item[1]
			var res: Animation = null
			if _soldier_anims_prepared_cache.has(anim_name):
				res = _soldier_anims_prepared_cache[anim_name] as Animation
			else:
				var res_orig: Animation = global_cache.get(anim_path, null) as Animation
				if not res_orig:
					res_orig = ResourceLoader.load(anim_path) as Animation
				if res_orig:
					res = _prepare_smooth_animation(res_orig.duplicate() as Animation, anim_name, _soldier_ref_quats)
					_soldier_anims_prepared_cache[anim_name] = res
			if res:
				if _soldier_anim_lib.has_animation(anim_name):
					_soldier_anim_lib.remove_animation(anim_name)
				_soldier_anim_lib.add_animation(anim_name, res)
		if _soldier_anim_queue.is_empty():
			_finalizar_animaciones_soldier(anim_player_soldier, _soldier_anim_lib)

	if soldier_model and not _weapons_ready and _sword_scene_cached and _shield_scene_cached:
		_setup_weapons()

	if _soldier_anims_ready and _weapons_ready and not _pools_efectos_listos:
		_asegurar_pools_efectos_magicos()


func _instanciar_soldier_model(scene_res: PackedScene) -> void:
	if soldier_model or not visuals or not scene_res:
		return
	var inst := scene_res.instantiate() as Node3D
	if not inst:
		return
	if not inst.get_node_or_null("Skeleton3D"):
		var skel_nested := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel_nested and skel_nested.get_parent() != inst:
			var old_parent := skel_nested.get_parent()
			var skel_xform: Transform3D = (old_parent as Node3D).transform * skel_nested.transform if old_parent is Node3D else skel_nested.transform
			old_parent.remove_child(skel_nested)
			skel_nested.owner = null
			for sk_child in skel_nested.get_children():
				sk_child.owner = null
			skel_nested.transform = skel_xform
			inst.add_child(skel_nested)
			if old_parent != inst and old_parent.get_child_count() == 0:
				old_parent.free()
	var ap: AnimationPlayer = inst.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if not ap:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		inst.add_child(ap)
	if not ap.has_animation_library(""):
		ap.add_animation_library("", AnimationLibrary.new())
	for mesh_child in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_child as MeshInstance3D
		if not mi or not mi.mesh:
			continue
		for surf_idx in range(mi.mesh.get_surface_count()):
			var surf_mat := mi.get_active_material(surf_idx)
			if surf_mat is BaseMaterial3D:
				var dbl_mat := (surf_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				dbl_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(surf_idx, dbl_mat)
	inst.name = "SoldierModel"
	inst.scale = Vector3(5.5, 5.5, 5.5)
	inst.visible = false
	visuals.add_child(inst)
	soldier_model = inst


func _ensure_soldier_ready_sync() -> void:
	if not soldier_model:
		if visuals:
			soldier_model = visuals.get_node_or_null("SoldierModel")
		if not soldier_model:
			if not _soldier_scene_cached:
				if ResourceLoader.load_threaded_get_status(SOLDIER_SCENE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
					_soldier_scene_cached = ResourceLoader.load_threaded_get(SOLDIER_SCENE_PATH) as PackedScene
				else:
					_soldier_scene_cached = ResourceLoader.load(SOLDIER_SCENE_PATH) as PackedScene
			_instanciar_soldier_model(_soldier_scene_cached)

	if soldier_model and not _soldier_anims_ready:
		if not _soldier_anim_lib or _soldier_anim_queue.is_empty():
			anim_player_soldier = _setup_model_animations(soldier_model, true)
		else:
			for item in _soldier_anim_queue:
				var anim_name: String = item[0]
				var res: Animation = _soldier_anims_prepared_cache.get(anim_name, null) as Animation
				if not res:
					var res_orig: Animation = ResourceLoader.load(item[1]) as Animation
					if res_orig:
						res = _prepare_smooth_animation(res_orig.duplicate() as Animation, anim_name, _soldier_ref_quats)
						_soldier_anims_prepared_cache[anim_name] = res
				if res:
					if _soldier_anim_lib.has_animation(anim_name):
						_soldier_anim_lib.remove_animation(anim_name)
					_soldier_anim_lib.add_animation(anim_name, res)
			_soldier_anim_queue.clear()
			_finalizar_animaciones_soldier(anim_player_soldier, _soldier_anim_lib)


func _ensure_weapons_ready_sync() -> void:
	_ensure_soldier_ready_sync()
	if not _weapons_ready:
		_setup_weapons()


func _get_fire_magic_circle_scene() -> PackedScene:
	if not _fire_magic_circle_scene:
		if ResourceLoader.load_threaded_get_status(FIRE_MAGIC_CIRCLE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			_fire_magic_circle_scene = ResourceLoader.load_threaded_get(FIRE_MAGIC_CIRCLE_PATH) as PackedScene
		else:
			_fire_magic_circle_scene = ResourceLoader.load(FIRE_MAGIC_CIRCLE_PATH) as PackedScene
	return _fire_magic_circle_scene

# Construye la base local calibrada para que la espada siga el tunel del puno e incline el filo hacia adelante:
static func _build_sword_base_basis() -> Basis:
	var tunnel_dir: Vector3 = Vector3(0.781, 0.097, -0.617).normalized()
	var flat_dir: Vector3 = tunnel_dir.cross(Vector3.UP).normalized()
	var guard_base: Vector3 = flat_dir.cross(tunnel_dir).normalized()
	var rake_rad: float = deg_to_rad(SWORD_GRIP_RAKE_DEG)
	var blade_dir: Vector3 = (tunnel_dir * cos(rake_rad) + guard_base * sin(rake_rad)).normalized()
	var guard_dir: Vector3 = (-tunnel_dir * sin(rake_rad) + guard_base * cos(rake_rad)).normalized()
	return Basis(blade_dir, guard_dir, flat_dir)


# Sincroniza la activacion del cierre de dedos y reinicia el desplazamiento dinamico del agarre:
func _sync_sword_grip_state() -> void:
	if sword_grip_modifier and is_instance_valid(sword_grip_modifier):
		sword_grip_modifier.active = has_weapons
	_sword_dynamic_rot_deg = Vector3.ZERO
	if sword_node and is_instance_valid(sword_node):
		sword_node.position = SWORD_GRIP_BASE_POS
		sword_node.basis = _build_sword_base_basis().scaled(_sword_base_scale)


# Crea y ancla los sockets de huesos (BoneAttachment3D) para la Espada y el Escudo con su Colisionador Fisico Real.
func _setup_weapons() -> void:
	if _weapons_ready or not soldier_model:
		return
	var skel: Skeleton3D = soldier_model.get_node_or_null("Skeleton3D")
	if not skel:
		return

	if not _sword_scene_cached:
		if ResourceLoader.load_threaded_get_status(SWORD_SCENE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			_sword_scene_cached = ResourceLoader.load_threaded_get(SWORD_SCENE_PATH) as PackedScene
		else:
			_sword_scene_cached = ResourceLoader.load(SWORD_SCENE_PATH) as PackedScene

	if not _shield_scene_cached:
		if ResourceLoader.load_threaded_get_status(SHIELD_SCENE_PATH) == ResourceLoader.THREAD_LOAD_LOADED:
			_shield_scene_cached = ResourceLoader.load_threaded_get(SHIELD_SCENE_PATH) as PackedScene
		else:
			_shield_scene_cached = ResourceLoader.load(SHIELD_SCENE_PATH) as PackedScene

	# 0. Modificador de esqueleto para cerrar los dedos del guantelete alrededor del mango al portar la espada.
	sword_grip_modifier = skel.get_node_or_null("SwordGripModifier") as SwordGripModifier
	if not sword_grip_modifier:
		sword_grip_modifier = SwordGripModifier.new()
		sword_grip_modifier.name = "SwordGripModifier"
		skel.add_child(sword_grip_modifier)
	sword_grip_modifier.active = has_weapons

	# 1. Socket de la mano derecha para la Espada (hueso mixamorig_RightHand).
	var r_att = skel.get_node_or_null("RightHandSocket") as BoneAttachment3D
	if not r_att:
		r_att = BoneAttachment3D.new()
		r_att.name = "RightHandSocket"
		r_att.bone_name = "mixamorig_RightHand"
		skel.add_child(r_att)

	for child in r_att.get_children():
		child.queue_free()
	if _sword_scene_cached:
		sword_node = _sword_scene_cached.instantiate()
		_sword_base_scale = sword_node.scale
		sword_node.position = SWORD_GRIP_BASE_POS
		sword_node.basis = _build_sword_base_basis().scaled(_sword_base_scale)
		sword_node.visible = false
		r_att.add_child(sword_node)

	# 2. Socket de la mano izquierda para el Escudo (hueso mixamorig_LeftHand).
	var l_att = skel.get_node_or_null("LeftHandSocket") as BoneAttachment3D
	if not l_att:
		l_att = BoneAttachment3D.new()
		l_att.name = "LeftHandSocket"
		l_att.bone_name = "mixamorig_LeftHand"
		skel.add_child(l_att)

	for child in l_att.get_children():
		child.queue_free()
	if _shield_scene_cached:
		shield_node = _shield_scene_cached.instantiate()
		# Coordenadas, escala y orientacion calibradas para ajustar el escudo verticalmente a lo largo del antebrazo izquierdo.
		shield_node.position = Vector3(0.060, -0.026, -0.027)
		shield_node.rotation_degrees = Vector3(21.0, -65.3, -172.6)
		shield_node.scale = Vector3(0.44, 0.44, 0.44)
		shield_node.visible = false
		l_att.add_child(shield_node)

		# 3. Colisionador fisico real del Escudo (en capa 2 para interceptar y rebotar las balas del jugador):
		if not Engine.is_editor_hint():
			var shield_body := StaticBody3D.new()
			shield_body.name = "ShieldPhysicalBody"
			shield_body.collision_layer = 2
			shield_body.collision_mask = 0
			shield_body.add_to_group("boss_shield")
			shield_collision_shape = CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.32, 0.58, 0.14)
			shield_collision_shape.shape = box
			shield_collision_shape.disabled = true # Se activa cuando el jefe invoca el escudo en Fase 3.
			shield_body.add_child(shield_collision_shape)
			shield_node.add_child(shield_body)

	_weapons_ready = true

# Devuelve el mapa completo de animaciones de Gaius (Fases 2 a 5).
func _get_soldier_anim_map() -> Dictionary:
	return {
		# --- Animaciones base de movimientos-JEFE2 ---
		"guardia": "res://escenas/jefe/animaciones/jefe_guardia.res",
		"idle": "res://escenas/jefe/animaciones/jefe_guardia.res",
		"caminar": "res://escenas/jefe/animaciones/jefe_caminar.res",
		"walk": "res://escenas/jefe/animaciones/jefe_caminar.res",
		"caminar_molesto": "res://escenas/jefe/animaciones/jefe_caminar_molesto.res",
		"correr": "res://escenas/jefe/animaciones/jefe_correr.res",
		"golpe_espada": "res://escenas/jefe/animaciones/jefe_golpe_espada.res",
		"golpe_cargado": "res://escenas/jefe/animaciones/jefe_golpe_cargado.res",
		"golpe_punio": "res://escenas/jefe/animaciones/jefe_golpe_punio.res",
		"grito_guerra": "res://escenas/jefe/animaciones/jefe_grito_guerra.res",
		"invocar_armas": "res://escenas/jefe/animaciones/jefe_invocar_armas.res",
		"baile_victoria": "res://escenas/jefe/animaciones/jefe_victoria.res",
		"derrota": "res://escenas/jefe/animaciones/ss_death_1.res",

		# --- 3 Movimientos Principales de Nuevos movimientos/ ---
		"nuevo_carrera_espada_escudo": "res://escenas/jefe/animaciones/nuevo_carrera_espada_escudo.res",
		"nuevo_combo_espada": "res://escenas/jefe/animaciones/nuevo_combo_espada.res",
		"nuevo_gran_salto_espada": "res://escenas/jefe/animaciones/nuevo_gran_salto_espada.res",

		# --- Movimientos de Nuevos movimientos/Sword and Shield Pack ---
		"ss_sheath_1": "res://escenas/jefe/animaciones/ss_sheath_1.res",
		"ss_sheath_2": "res://escenas/jefe/animaciones/ss_sheath_2.res",
		"ss_turn_180_1": "res://escenas/jefe/animaciones/ss_turn_180_1.res",
		"ss_turn_180_2": "res://escenas/jefe/animaciones/ss_turn_180_2.res",
		"ss_turn_1": "res://escenas/jefe/animaciones/ss_turn_1.res",
		"ss_turn_2": "res://escenas/jefe/animaciones/ss_turn_2.res",
		"ss_attack_1": "res://escenas/jefe/animaciones/ss_attack_1.res",
		"ss_attack_2": "res://escenas/jefe/animaciones/ss_attack_2.res",
		"ss_attack_3": "res://escenas/jefe/animaciones/ss_attack_3.res",
		"ss_attack_4": "res://escenas/jefe/animaciones/ss_attack_4.res",
		"ss_slash_1": "res://escenas/jefe/animaciones/ss_slash_1.res",
		"ss_slash_2": "res://escenas/jefe/animaciones/ss_slash_2.res",
		"ss_slash_3": "res://escenas/jefe/animaciones/ss_slash_3.res",
		"ss_slash_4": "res://escenas/jefe/animaciones/ss_slash_4.res",
		"ss_slash_5": "res://escenas/jefe/animaciones/ss_slash_5.res",
		"ss_kick": "res://escenas/jefe/animaciones/ss_kick.res",
		"ss_block_1": "res://escenas/jefe/animaciones/ss_block_1.res",
		"ss_block_2": "res://escenas/jefe/animaciones/ss_block_2.res",
		"ss_block_idle": "res://escenas/jefe/animaciones/ss_block_idle.res",
		"ss_casting_1": "res://escenas/jefe/animaciones/ss_casting_1.res",
		"ss_casting_2": "res://escenas/jefe/animaciones/ss_casting_2.res",
		"ss_crouch": "res://escenas/jefe/animaciones/ss_crouch.res",
		"ss_crouch_idle": "res://escenas/jefe/animaciones/ss_crouch_idle.res",
		"ss_crouching_1": "res://escenas/jefe/animaciones/ss_crouching_1.res",
		"ss_crouching_2": "res://escenas/jefe/animaciones/ss_crouching_2.res",
		"ss_crouching_3": "res://escenas/jefe/animaciones/ss_crouching_3.res",
		"ss_crouch_block_1": "res://escenas/jefe/animaciones/ss_crouch_block_1.res",
		"ss_crouch_block_2": "res://escenas/jefe/animaciones/ss_crouch_block_2.res",
		"ss_crouch_block_idle": "res://escenas/jefe/animaciones/ss_crouch_block_idle.res",
		"ss_idle_1": "res://escenas/jefe/animaciones/ss_idle_1.res",
		"ss_idle_2": "res://escenas/jefe/animaciones/ss_idle_2.res",
		"ss_idle_3": "res://escenas/jefe/animaciones/ss_idle_3.res",
		"ss_idle_4": "res://escenas/jefe/animaciones/ss_idle_4.res",
		"ss_impact_1": "res://escenas/jefe/animaciones/ss_impact_1.res",
		"ss_impact_2": "res://escenas/jefe/animaciones/ss_impact_2.res",
		"ss_impact_3": "res://escenas/jefe/animaciones/ss_impact_3.res",
		"ss_jump_1": "res://escenas/jefe/animaciones/ss_jump_1.res",
		"ss_jump_2": "res://escenas/jefe/animaciones/ss_jump_2.res",
		"ss_power_up": "res://escenas/jefe/animaciones/ss_power_up.res",
		"ss_run_1": "res://escenas/jefe/animaciones/ss_run_1.res",
		"ss_run_2": "res://escenas/jefe/animaciones/ss_run_2.res",
		"ss_strafe_1": "res://escenas/jefe/animaciones/ss_strafe_1.res",
		"ss_strafe_2": "res://escenas/jefe/animaciones/ss_strafe_2.res",
		"ss_strafe_3": "res://escenas/jefe/animaciones/ss_strafe_3.res",
		"ss_strafe_4": "res://escenas/jefe/animaciones/ss_strafe_4.res",
		"ss_walk_1": "res://escenas/jefe/animaciones/ss_walk_1.res",
		"ss_walk_2": "res://escenas/jefe/animaciones/ss_walk_2.res"
	}


func _iniciar_cola_animaciones_soldier() -> void:
	if not soldier_model or _soldier_anims_ready:
		return
	var ap: AnimationPlayer = soldier_model.get_node_or_null("AnimationPlayer")
	if not ap:
		return
	if not ap.has_animation_library(""):
		ap.add_animation_library("", AnimationLibrary.new())
	anim_player_soldier = ap
	var lib: AnimationLibrary = ap.get_animation_library("")
	if not lib:
		return
	_soldier_anim_lib = lib

	for old_death in ["ss_death_1", "ss_death_2", "defeat"]:
		if lib.has_animation(old_death):
			lib.remove_animation(old_death)

	_soldier_ref_quats.clear()
	var ref_anim: Animation = load("res://escenas/jefe/animaciones/ss_idle_1.res")
	if ref_anim:
		for t in range(ref_anim.get_track_count()):
			if ref_anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and ref_anim.track_get_key_count(t) > 0:
				_soldier_ref_quats[str(ref_anim.track_get_path(t))] = ref_anim.track_get_key_value(t, 0)

	_soldier_anim_queue.clear()
	var soldier_anims: Dictionary = _get_soldier_anim_map()
	if _soldier_anims_prepared_cache.size() >= soldier_anims.size():
		for cached_name: String in _soldier_anims_prepared_cache.keys():
			var cached_anim := _soldier_anims_prepared_cache[cached_name] as Animation
			if cached_anim:
				if lib.has_animation(cached_name):
					lib.remove_animation(cached_name)
				lib.add_animation(cached_name, cached_anim)
		ap.playback_default_blend_time = 0.20
		_soldier_anims_ready = true
	else:
		for anim_name in soldier_anims:
			_soldier_anim_queue.append([anim_name, soldier_anims[anim_name]])

	if not ap.animation_finished.is_connected(_on_animation_finished):
		ap.animation_finished.connect(_on_animation_finished)


# Copia las pistas de rotacion de una extremidad desde una animacion donante con cierre exacto de bucle.
func _graft_limb_tracks(dst_anim: Animation, donor_anim: Animation, bone_names: Array[String], donor_cycle_len: float) -> void:
	for bone_name in bone_names:
		var t_idx: int = -1
		var d_idx: int = -1
		for i in range(dst_anim.get_track_count()):
			if dst_anim.track_get_type(i) == Animation.TYPE_ROTATION_3D and bone_name in str(dst_anim.track_get_path(i)):
				t_idx = i
				break
		for j in range(donor_anim.get_track_count()):
			if donor_anim.track_get_type(j) == Animation.TYPE_ROTATION_3D and bone_name in str(donor_anim.track_get_path(j)):
				d_idx = j
				break
		if t_idx == -1 or d_idx == -1:
			continue
		var kc: int = dst_anim.track_get_key_count(t_idx)
		var prev_q: Quaternion = Quaternion.IDENTITY
		for k in range(kc):
			var t_time: float = dst_anim.track_get_key_time(t_idx, k)
			var ratio: float = clampf(t_time / maxf(0.01, dst_anim.length), 0.0, 1.0)
			var sampled_q: Quaternion = donor_anim.rotation_track_interpolate(d_idx, ratio * donor_cycle_len)
			if k == kc - 1 and kc > 1:
				sampled_q = dst_anim.track_get_key_value(t_idx, 0)
			if k > 0 and prev_q.dot(sampled_q) < 0.0:
				sampled_q = -sampled_q
			dst_anim.track_set_key_value(t_idx, k, sampled_q)
			prev_q = sampled_q


func _finalizar_animaciones_soldier(ap: AnimationPlayer, lib: AnimationLibrary) -> void:
	if not ap or not lib:
		return
	# Prepara una sola vez la animacion adaptada a Solo Espada ("nuevo_carrera_espada_solo") para 0 lag:
	if lib.has_animation("nuevo_carrera_espada_escudo") and lib.has_animation("correr"):
		var run_solo: Animation = (lib.get_animation("nuevo_carrera_espada_escudo").duplicate() as Animation)
		var donor_run: Animation = lib.get_animation("correr")
		var left_arm_bones: Array[String] = ["mixamorig_LeftShoulder", "mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_LeftHand"]
		# Muestra exactamente 1 ciclo de zancada de correr (1/3 de sus 3 ciclos) para sincronizar brazo y piernas 1:1:
		_graft_limb_tracks(run_solo, donor_run, left_arm_bones, donor_run.length / 3.0)
		run_solo.loop_mode = Animation.LOOP_LINEAR
		if lib.has_animation("nuevo_carrera_espada_solo"):
			lib.remove_animation("nuevo_carrera_espada_solo")
		lib.add_animation("nuevo_carrera_espada_solo", run_solo)
		_soldier_anims_prepared_cache["nuevo_carrera_espada_solo"] = run_solo

	# Prepara la caminata pesada armada ("ss_walk_heavy") injertando la postura armada de brazos sobre caminar_molesto:
	if lib.has_animation("caminar_molesto") and lib.has_animation("ss_walk_1"):
		var walk_heavy: Animation = (lib.get_animation("caminar_molesto").duplicate() as Animation)
		var donor_walk: Animation = lib.get_animation("ss_walk_1")
		var armed_arm_bones: Array[String] = [
			"mixamorig_RightShoulder", "mixamorig_RightArm", "mixamorig_RightForeArm", "mixamorig_RightHand",
			"mixamorig_LeftShoulder", "mixamorig_LeftArm", "mixamorig_LeftForeArm", "mixamorig_LeftHand"
		]
		_graft_limb_tracks(walk_heavy, donor_walk, armed_arm_bones, donor_walk.length)
		walk_heavy.loop_mode = Animation.LOOP_LINEAR
		if lib.has_animation("ss_walk_heavy"):
			lib.remove_animation("ss_walk_heavy")
		lib.add_animation("ss_walk_heavy", walk_heavy)
		_soldier_anims_prepared_cache["ss_walk_heavy"] = walk_heavy

	ap.playback_default_blend_time = 0.20
	_soldier_anims_ready = true


# Configura y registra en el AnimationPlayer las animaciones del Coloso.
func _setup_model_animations(model_node: Node3D, is_soldier: bool) -> AnimationPlayer:
	if not model_node:
		return null
	var ap: AnimationPlayer = model_node.get_node_or_null("AnimationPlayer")
	if ap:
		if not ap.has_animation_library(""):
			ap.add_animation_library("", AnimationLibrary.new())
		var lib = ap.get_animation_library("")
		if lib and is_soldier:
			_iniciar_cola_animaciones_soldier()
			for item in _soldier_anim_queue:
				var anim_name: String = item[0]
				var res: Animation = _soldier_anims_prepared_cache.get(anim_name, null) as Animation
				if not res:
					var res_orig: Animation = load(item[1])
					if res_orig:
						res = _prepare_smooth_animation(res_orig.duplicate() as Animation, anim_name, _soldier_ref_quats)
						_soldier_anims_prepared_cache[anim_name] = res
				if res:
					if lib.has_animation(anim_name):
						lib.remove_animation(anim_name)
					lib.add_animation(anim_name, res)
			_soldier_anim_queue.clear()
			_finalizar_animaciones_soldier(ap, lib)

		if not ap.animation_finished.is_connected(_on_animation_finished):
			ap.animation_finished.connect(_on_animation_finished)
	return ap

# Normaliza hemisferios de cuaterniones, recorta colas pasivas y estabiliza giros de raiz para evitar saltos o tirones:
func _prepare_smooth_animation(anim: Animation, anim_name: String, ref_quats: Dictionary) -> Animation:
	if anim_name == "ss_crouching_1" or anim_name == "ss_crouching_2":
		anim.loop_mode = Animation.LOOP_NONE
	elif anim_name in [
		"caminar", "walk", "caminar_molesto", "ss_walk_1", "ss_walk_2", "ss_walk_heavy",
		"correr", "ss_run_1", "ss_run_2", "nuevo_carrera_espada_escudo", "nuevo_carrera_espada_solo",
		"ss_strafe_1", "ss_strafe_2", "ss_strafe_3", "ss_strafe_4",
		"ss_crouching_3", "guardia", "idle",
		"ss_idle_1", "ss_idle_2", "ss_idle_3", "ss_idle_4",
		"ss_block_idle", "ss_crouch_idle", "ss_crouch_block_idle"
	]:
		anim.loop_mode = Animation.LOOP_LINEAR

	# Recorta colas pasivas al final de animaciones que quedaban congeladas antes de volver a guardia:
	if anim_name == "golpe_punio" and anim.length > 1.90:
		anim.length = 1.85
	elif anim_name == "ss_attack_3" and anim.length > 1.55:
		anim.length = 1.52

	var is_turn_anim: bool = anim_name.begins_with("ss_turn_")
	var is_strafe_anim: bool = anim_name.begins_with("ss_strafe_")
	var is_loop_anim: bool = (anim.loop_mode == Animation.LOOP_LINEAR)

	for t in range(anim.get_track_count()):
		var t_type: int = anim.track_get_type(t)
		var t_path: String = str(anim.track_get_path(t))
		var kc: int = anim.track_get_key_count(t)
		if kc == 0:
			continue

		anim.track_set_interpolation_type(t, Animation.INTERPOLATION_LINEAR)
		anim.track_set_interpolation_loop_wrap(t, anim.loop_mode != Animation.LOOP_NONE)

		if t_type == Animation.TYPE_ROTATION_3D:
			# 1. En giros y desplazamientos laterales (ss_turn_*, ss_strafe_*), neutraliza la rotacion en Y de Hips para que el torso mire siempre al frente:
			if (is_turn_anim or is_strafe_anim) and "Hips" in t_path and kc > 0:
				for k in range(kc):
					var q_cur: Quaternion = anim.track_get_key_value(t, k)
					var e_cur: Vector3 = q_cur.get_euler()
					e_cur.y = 0.0
					anim.track_set_key_value(t, k, Quaternion.from_euler(e_cur))

			# 2. Alinea todos los cuaterniones al mismo hemisferio (q vs -q) respecto a la postura de referencia y al fotograma previo:
			var q0: Quaternion = anim.track_get_key_value(t, 0)
			if ref_quats.has(t_path) and q0.dot(ref_quats[t_path]) < 0.0:
				q0 = -q0
				anim.track_set_key_value(t, 0, q0)

			var prev_q: Quaternion = q0
			for k in range(1, kc):
				var qk: Quaternion = anim.track_get_key_value(t, k)
				if prev_q.dot(qk) < 0.0:
					qk = -qk
					anim.track_set_key_value(t, k, qk)
				prev_q = qk

			# 3. Cierre exacto de frontera para animaciones ciclicas (garantiza continuidad 0.0 deg entre ultimo y primer fotograma):
			if is_loop_anim and kc >= 2 and absf(anim.track_get_key_time(t, kc - 1) - anim.length) < 0.02:
				var q_close: Quaternion = q0
				var q_penult: Quaternion = anim.track_get_key_value(t, kc - 2)
				if q_penult.dot(q_close) < 0.0:
					q_close = -q_close
				anim.track_set_key_value(t, kc - 1, q_close)

	return anim

# Construye la interfaz de barra de salud inferior al estilo Dark Souls (CanvasLayer en la parte baja de la pantalla):
func _setup_dark_souls_hud() -> void:
	if Engine.is_editor_hint() or boss_hud_layer:
		return

	boss_hud_layer = CanvasLayer.new()
	boss_hud_layer.name = "DarkSoulsBossHUD"
	boss_hud_layer.layer = 5
	add_child(boss_hud_layer)

	# Contenedor inferior alargado horizontalmente (ocupa del 8% al 92% del ancho de pantalla para reflejar la mayor vida del jefe):
	ds_bar_root = Control.new()
	ds_bar_root.name = "BossBarRoot"
	ds_bar_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_bar_root.anchor_left = 0.08
	ds_bar_root.anchor_right = 0.92
	ds_bar_root.anchor_top = 1.0
	ds_bar_root.anchor_bottom = 1.0
	ds_bar_root.offset_top = -76.0
	ds_bar_root.offset_bottom = -30.0
	boss_hud_layer.add_child(ds_bar_root)

	# Etiqueta del Nombre del Jefe arriba a la izquierda de la barra (tipografia clara color pergamino con sombra negra):
	ds_name_label = Label.new()
	ds_name_label.name = "BossNameLabel"
	ds_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_name_label.anchor_left = 0.0
	ds_name_label.anchor_right = 0.72
	ds_name_label.offset_left = 2.0
	ds_name_label.offset_top = -30.0
	ds_name_label.offset_bottom = -4.0
	ds_name_label.add_theme_font_size_override("font_size", 20)
	ds_name_label.add_theme_color_override("font_color", Color(0.92, 0.89, 0.82, 1.0))
	ds_name_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	ds_name_label.add_theme_constant_override("shadow_offset_x", 2)
	ds_name_label.add_theme_constant_override("shadow_offset_y", 2)
	ds_name_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05, 0.95))
	ds_name_label.add_theme_constant_override("outline_size", 4)
	ds_bar_root.add_child(ds_name_label)

	# Etiqueta derecha desactivada visualmente (reemplazada por las imagenes .webp de "acciones sin fondo"):
	ds_damage_label = Label.new()
	ds_damage_label.name = "BossDamageLabel"
	ds_damage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_damage_label.visible = false
	ds_damage_label.text = ""
	ds_bar_root.add_child(ds_damage_label)

	# Marco metalico/piedra de la barra de vida (18px de alto y mas largo en pantalla):
	ds_bar_frame = Panel.new()
	ds_bar_frame.name = "BarFrame"
	ds_bar_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_bar_frame.anchor_left = 0.0
	ds_bar_frame.anchor_right = 1.0
	ds_bar_frame.offset_top = 0.0
	ds_bar_frame.offset_bottom = 18.0

	ds_frame_style = StyleBoxFlat.new()
	ds_frame_style.bg_color = Color(0.06, 0.05, 0.05, 0.90)
	ds_frame_style.border_width_left = 2
	ds_frame_style.border_width_right = 2
	ds_frame_style.border_width_top = 2
	ds_frame_style.border_width_bottom = 2
	ds_frame_style.border_color = Color(0.46, 0.40, 0.30, 0.95)
	ds_frame_style.shadow_color = Color(0.0, 0.0, 0.0, 0.75)
	ds_frame_style.shadow_size = 4
	ds_bar_frame.add_theme_stylebox_override("panel", ds_frame_style)
	ds_bar_root.add_child(ds_bar_frame)

	# Contenedor interno del relleno de la barra (con margen de 2px respecto al borde):
	var inner := Control.new()
	inner.name = "BarInner"
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.anchor_left = 0.0
	inner.anchor_right = 1.0
	inner.anchor_top = 0.0
	inner.anchor_bottom = 1.0
	inner.offset_left = 2.0
	inner.offset_right = -2.0
	inner.offset_top = 2.0
	inner.offset_bottom = -2.0
	ds_bar_frame.add_child(inner)

	# 1. Barra amarilla de retraso de danio (efecto clasico de Dark Souls al perder vida):
	ds_trail_fill = ColorRect.new()
	ds_trail_fill.name = "DamageTrailFill"
	ds_trail_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_trail_fill.anchor_left = 0.0
	ds_trail_fill.anchor_right = 1.0
	ds_trail_fill.anchor_top = 0.0
	ds_trail_fill.anchor_bottom = 1.0
	ds_trail_fill.color = Color(0.86, 0.68, 0.16, 0.95)
	inner.add_child(ds_trail_fill)

	# 2. Barra principal rojo sangre carmesi (salud actual del jefe):
	ds_hp_fill = ColorRect.new()
	ds_hp_fill.name = "HealthFill"
	ds_hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_hp_fill.anchor_left = 0.0
	ds_hp_fill.anchor_right = 1.0
	ds_hp_fill.anchor_top = 0.0
	ds_hp_fill.anchor_bottom = 1.0
	ds_hp_fill.color = Color(0.58, 0.09, 0.08, 1.0)
	inner.add_child(ds_hp_fill)

	# Brillo especular superior sobre la barra roja para darle relieve tubular estilo Dark Souls:
	var gloss := ColorRect.new()
	gloss.name = "GlossHighlight"
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gloss.anchor_left = 0.0
	gloss.anchor_right = 1.0
	gloss.anchor_top = 0.0
	gloss.anchor_bottom = 0.0
	gloss.offset_top = 1.0
	gloss.offset_bottom = 4.0
	gloss.color = Color(0.88, 0.32, 0.26, 0.30)
	ds_hp_fill.add_child(gloss)

	# Marcas divisorias sutiles para los umbrales de Fase 3 (80%), Fase 4 (55%) y Fase 5 (27.5%) del Coloso:
	ds_phase_ticks.clear()
	for ratio in [float(PHASE_3_THRESHOLD) / float(COLOSO_MAX_HP), float(PHASE_4_THRESHOLD) / float(COLOSO_MAX_HP), float(PHASE_5_THRESHOLD) / float(COLOSO_MAX_HP)]:
		var tick := ColorRect.new()
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.anchor_left = ratio
		tick.anchor_right = ratio
		tick.anchor_top = 0.0
		tick.anchor_bottom = 1.0
		tick.offset_left = -1.0
		tick.offset_right = 1.0
		tick.color = Color(0.12, 0.10, 0.08, 0.75)
		tick.visible = false
		inner.add_child(tick)
		ds_phase_ticks.append(tick)

	# 3. Barra de Vida del Escudo (arriba a la derecha de la barra principal del jefe, activa mientras tiene escudo):
	ds_shield_root = Control.new()
	ds_shield_root.name = "ShieldBarContainer"
	ds_shield_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_shield_root.anchor_left = 0.58
	ds_shield_root.anchor_right = 1.0
	ds_shield_root.anchor_top = 0.0
	ds_shield_root.anchor_bottom = 0.0
	ds_shield_root.offset_top = -36.0
	ds_shield_root.offset_bottom = -5.0
	ds_shield_root.visible = false
	ds_bar_root.add_child(ds_shield_root)

	ds_shield_label = Label.new()
	ds_shield_label.name = "ShieldHealthLabel"
	ds_shield_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_shield_label.anchor_left = 0.0
	ds_shield_label.anchor_right = 1.0
	ds_shield_label.offset_top = 0.0
	ds_shield_label.offset_bottom = 17.0
	ds_shield_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ds_shield_label.add_theme_font_size_override("font_size", 14)
	ds_shield_label.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0, 1.0))
	ds_shield_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	ds_shield_label.add_theme_constant_override("shadow_offset_x", 1)
	ds_shield_label.add_theme_constant_override("shadow_offset_y", 1)
	ds_shield_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.05, 0.95))
	ds_shield_label.add_theme_constant_override("outline_size", 3)
	ds_shield_root.add_child(ds_shield_label)

	ds_shield_frame = Panel.new()
	ds_shield_frame.name = "ShieldBarFrame"
	ds_shield_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_shield_frame.anchor_left = 0.0
	ds_shield_frame.anchor_right = 1.0
	ds_shield_frame.offset_top = 18.0
	ds_shield_frame.offset_bottom = 29.0

	var sh_style := StyleBoxFlat.new()
	sh_style.bg_color = Color(0.04, 0.06, 0.09, 0.92)
	sh_style.border_width_left = 2
	sh_style.border_width_right = 2
	sh_style.border_width_top = 2
	sh_style.border_width_bottom = 2
	sh_style.border_color = Color(0.32, 0.62, 0.82, 0.95)
	ds_shield_frame.add_theme_stylebox_override("panel", sh_style)
	ds_shield_root.add_child(ds_shield_frame)

	var sh_inner := Control.new()
	sh_inner.name = "ShieldInner"
	sh_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_inner.anchor_left = 0.0
	sh_inner.anchor_right = 1.0
	sh_inner.anchor_top = 0.0
	sh_inner.anchor_bottom = 1.0
	sh_inner.offset_left = 2.0
	sh_inner.offset_right = -2.0
	sh_inner.offset_top = 2.0
	sh_inner.offset_bottom = -2.0
	ds_shield_frame.add_child(sh_inner)

	ds_shield_trail_fill = ColorRect.new()
	ds_shield_trail_fill.name = "ShieldTrailFill"
	ds_shield_trail_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_shield_trail_fill.anchor_left = 0.0
	ds_shield_trail_fill.anchor_right = 1.0
	ds_shield_trail_fill.anchor_top = 0.0
	ds_shield_trail_fill.anchor_bottom = 1.0
	ds_shield_trail_fill.color = Color(0.95, 0.85, 0.35, 0.92)
	sh_inner.add_child(ds_shield_trail_fill)

	ds_shield_fill = ColorRect.new()
	ds_shield_fill.name = "ShieldFill"
	ds_shield_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_shield_fill.anchor_left = 0.0
	ds_shield_fill.anchor_right = 1.0
	ds_shield_fill.anchor_top = 0.0
	ds_shield_fill.anchor_bottom = 1.0
	ds_shield_fill.color = Color(0.18, 0.68, 0.96, 1.0)
	sh_inner.add_child(ds_shield_fill)

	# Cartel central de victoria estilo Dark Souls ("JEFE DERROTADO"), oculto hasta que muere el jefe:
	ds_victory_banner = Control.new()
	ds_victory_banner.name = "VictoryBanner"
	ds_victory_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ds_victory_banner.anchor_left = 0.0
	ds_victory_banner.anchor_right = 1.0
	ds_victory_banner.anchor_top = 0.42
	ds_victory_banner.anchor_bottom = 0.56
	ds_victory_banner.visible = false
	ds_victory_banner.modulate.a = 0.0
	boss_hud_layer.add_child(ds_victory_banner)

	var banner_bg := ColorRect.new()
	banner_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_bg.anchor_left = 0.0
	banner_bg.anchor_right = 1.0
	banner_bg.anchor_top = 0.0
	banner_bg.anchor_bottom = 1.0
	banner_bg.color = Color(0.02, 0.02, 0.02, 0.82)
	ds_victory_banner.add_child(banner_bg)

	var banner_lbl := Label.new()
	banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_lbl.anchor_left = 0.0
	banner_lbl.anchor_right = 1.0
	banner_lbl.anchor_top = 0.0
	banner_lbl.anchor_bottom = 1.0
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_lbl.text = "GAIUS DERROTADO"
	banner_lbl.add_theme_font_size_override("font_size", 42)
	banner_lbl.add_theme_color_override("font_color", Color(0.92, 0.78, 0.32, 1.0))
	banner_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	banner_lbl.add_theme_constant_override("shadow_offset_x", 3)
	banner_lbl.add_theme_constant_override("shadow_offset_y", 3)
	ds_victory_banner.add_child(banner_lbl)

	_setup_ai_audit_panel()

# Crea el panel textual superior izquierdo con fondo claro para visualizar en vivo el arbol de decisiones:
func _setup_ai_audit_panel() -> void:
	if not boss_hud_layer or ai_audit_panel:
		return

	ai_audit_panel = PanelContainer.new()
	ai_audit_panel.name = "AIAuditPanel"
	ai_audit_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ai_audit_panel.visible = mostrar_arbol_ia_en_pantalla
	ai_audit_panel.anchor_left = 0.0
	ai_audit_panel.anchor_top = 0.0
	ai_audit_panel.offset_left = 14.0
	ai_audit_panel.offset_top = 14.0
	ai_audit_panel.custom_minimum_size = Vector2(390.0, 0.0)

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.96, 0.97, 0.99, 0.90)
	panel_style.border_width_left = 2
	panel_style.border_width_right = 2
	panel_style.border_width_top = 2
	panel_style.border_width_bottom = 2
	panel_style.border_color = Color(0.22, 0.28, 0.42, 0.88)
	panel_style.corner_radius_top_left = 8
	panel_style.corner_radius_top_right = 8
	panel_style.corner_radius_bottom_right = 8
	panel_style.corner_radius_bottom_left = 8
	panel_style.content_margin_left = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 8
	ai_audit_panel.add_theme_stylebox_override("panel", panel_style)
	boss_hud_layer.add_child(ai_audit_panel)

	ai_audit_label = RichTextLabel.new()
	ai_audit_label.name = "AIAuditText"
	ai_audit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ai_audit_label.bbcode_enabled = true
	ai_audit_label.fit_content = true
	ai_audit_label.scroll_active = false
	ai_audit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ai_audit_label.custom_minimum_size = Vector2(370.0, 0.0)
	ai_audit_label.add_theme_font_size_override("normal_font_size", 12)
	ai_audit_label.add_theme_font_size_override("bold_font_size", 12)
	ai_audit_label.add_theme_color_override("default_color", Color(0.08, 0.11, 0.18, 1.0))
	ai_audit_panel.add_child(ai_audit_label)

# Refresca el panel textual del arbol de decisiones con la rama activa y el comportamiento actual:
func _update_ai_audit_panel(delta: float) -> void:
	if ai_audit_override_timer > 0.0:
		ai_audit_override_timer -= delta
		if ai_audit_override_timer <= 0.0:
			ai_audit_override_detail = ""

	if not ai_audit_panel or not ai_audit_label:
		return
	ai_audit_panel.visible = mostrar_arbol_ia_en_pantalla
	if not mostrar_arbol_ia_en_pantalla:
		return

	ai_audit_refresh_timer -= delta
	if ai_audit_refresh_timer > 0.0:
		return
	ai_audit_refresh_timer = 0.08

	var dist_txt: String = "%.1f m" % global_position.distance_to(player.global_position) if player else "--"
	var boss_name: String = "Gaius"
	var lines: Array[String] = []
	lines.append("[b][color=#1e3a8a]ARBOL DE DECISIONES IA — %s (Fase %d)[/color][/b]  [color=#64748b][F1][/color]" % [boss_name, current_phase])

	if current_health <= 0:
		lines.append("[color=#475569]Dist: %s | HP: 0 / %d[/color]" % [dist_txt, max_health])
		lines.append("[b][color=#991b1b]>> Estado: Jefe derrotado[/color][/b]")
		ai_audit_label.text = "\n".join(lines)
		return

	if is_evolving:
		lines.append("[color=#475569]Dist: %s | Invocacion en curso[/color]" % dist_txt)
		lines.append("[b][color=#b45309]>> Estado: Invocando a Gaius desde el circulo rojo[/color][/b]")
		ai_audit_label.text = "\n".join(lines)
		return

	if not is_boss_summoned:
		var en_rango_txt: String = "En rango ([E] Interactuar)" if _is_player_in_summon_range() else "Acercate al circulo rojo"
		lines.append("[color=#475569]Dist: %s | Circulo de invocacion activo[/color]" % dist_txt)
		lines.append("[b][color=#b45309]>> Estado: %s[/color][/b]" % en_rango_txt)
		ai_audit_label.text = "\n".join(lines)
		return
	else:
		var ia = _get_gestor_ia()
		var piz = ia.pizarra
		var sh_txt: String = "Sin armas" if not has_weapons else ("Roto" if piz.escudo_roto else ("%d/%d" % [shield_health, shield_max_health]))
		lines.append("[color=#475569]Dist: %s | HP: %d/%d | Escudo: %s | Balas: %d[/color]" % [dist_txt, current_health, max_health, sh_txt, piz.contador_balas_activas])
		lines.append("[color=#475569]Postura: [b]%s[/b] | Vulnerabilidad: %d%%[/color]" % [piz.postura_sugerida, int(round(piz.indice_vulnerabilidad * 100.0))])
		for i in range(ia.NOMBRES_RAMAS.size()):
			var st: String = ia.ramas_estado[i] if i < ia.ramas_estado.size() else "--"
			var label_r: String = ia.NOMBRES_RAMAS[i]
			if st == "ACTIVA" or st == "EXITO":
				lines.append("[b][color=#166534]>> [%s] %s[/color][/b]" % [st, label_r])
			elif st == "NO":
				lines.append("[color=#64748b]   [NO] %s[/color]" % label_r)
			else:
				lines.append("[color=#94a3b8]   [--] %s[/color]" % label_r)
		var detail: String = ai_audit_override_detail if ai_audit_override_detail != "" else ia.detalle_accion_actual
		lines.append("[b][color=#0f172a]Comportamiento:[/color][/b] [color=#3730a3]%s[/color]" % detail)

	ai_audit_label.text = "\n".join(lines)

# Actualiza fotograma a fotograma la animacion de la barra amarilla de danio diferido y temporizadores del HUD Dark Souls:
func _process_dark_souls_hud(delta: float) -> void:
	if crit_cooldown_timer > 0.0:
		crit_cooldown_timer -= delta

	if not ds_bar_root:
		return

	# Deslizamiento suave de la barra amarilla hacia la barra roja tras recibir danio:
	if ds_trail_ratio > ds_hp_ratio:
		if ds_trail_delay > 0.0:
			ds_trail_delay -= delta
		else:
			ds_trail_ratio = move_toward(ds_trail_ratio, ds_hp_ratio, 0.45 * delta)
			if ds_trail_fill:
				ds_trail_fill.anchor_right = ds_trail_ratio
	else:
		ds_trail_ratio = ds_hp_ratio
		if ds_trail_fill:
			ds_trail_fill.anchor_right = ds_trail_ratio

	# Deslizamiento suave de la barra diferida del escudo cuando el escudo recibe danio:
	if ds_shield_trail_ratio > ds_shield_ratio:
		if ds_shield_trail_delay > 0.0:
			ds_shield_trail_delay -= delta
		else:
			ds_shield_trail_ratio = move_toward(ds_shield_trail_ratio, ds_shield_ratio, 0.60 * delta)
			if ds_shield_trail_fill:
				ds_shield_trail_fill.anchor_right = ds_shield_trail_ratio
	else:
		ds_shield_trail_ratio = ds_shield_ratio
		if ds_shield_trail_fill:
			ds_shield_trail_fill.anchor_right = ds_shield_trail_ratio

	if shield_broken_banner_timer > 0.0:
		shield_broken_banner_timer -= delta
		if shield_broken_banner_timer <= 0.0:
			_update_label()

	# Temporizador para reiniciar el acumulador interno de combo:
	if ds_combo_reset_timer > 0.0:
		ds_combo_reset_timer -= delta
		if ds_combo_reset_timer <= 0.0:
			ds_combo_damage = 0

# Bucle principal de fisica y comportamiento:
func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	_process_dark_souls_hud(delta)
	_process_background_preload()

	# Aplicacion de gravedad al jefe.
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Seguridad contra caida infinita al vacio:
	if global_position.y < -15.0:
		_teleport_boss_to_initial_position()
		return

	# Si el jefe esta muerto o transformandose, frena gradualmente su movimiento horizontal.
	if current_health <= 0 or is_evolving:
		velocity.x = move_toward(velocity.x, 0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0, 10.0 * delta)
		move_and_slide()
		_update_ai_audit_panel(delta)
		return

	# Reintenta localizar al jugador si no estaba disponible al arrancar.
	if not player:
		if get_tree():
			player = get_tree().get_first_node_in_group("player") as CharacterBody3D
		if not player and get_parent():
			player = get_parent().get_node_or_null("Player") as CharacterBody3D

	# Antes de invocar al jefe: mantiene el circulo rojo apoyado en el suelo y actualiza el aviso "Interactuar".
	if not is_boss_summoned:
		velocity = Vector3.ZERO
		_update_summon_prompt()
		_update_ai_audit_panel(delta)
		return

	# Actualiza temporizadores de combate, escudo y el reloj anti-bloqueo de animaciones.
	# El enfriamiento entre ataques solo avanza cuando no esta ejecutando ya un ataque, evitando encadenar golpes sin recuperacion.
	if not is_acting and not is_charging and not is_jump_attacking:
		attack_timer -= delta
	charge_cooldown -= delta
	strafe_timer -= delta
	block_cooldown_timer -= delta
	locomotion_commit_timer = max(0.0, locomotion_commit_timer - delta)
	if block_hold_timer > 0:
		block_hold_timer -= delta
		if block_hold_timer <= 0:
			is_blocking = false

	if shield_flash_timer > 0:
		shield_flash_timer -= delta
		if shield_flash_timer <= 0:
			_update_label()

	if is_acting:
		action_elapsed += delta
		# Salvaguarda anti-atasco: ninguna animacion puede dejar pegado al jefe mas alla de action_max_time.
		if not is_uninterruptible and action_elapsed >= action_max_time:
			_cancel_current_action()

	# Logica del Coloso (Fases 2 a 5):
	_process_coloso_phases(delta)
	_update_sword_animation_weight()
	_update_sword_grip_dynamics(delta)
	_process_heavy_footsteps(delta)

	_check_boss_attack_hit_player()
	move_and_slide()
	_update_ai_audit_panel(delta)


# Modula la velocidad de reproduccion en ataques de mandoble para transmitir peso (carga lenta, tajo explosivo):
func _update_sword_animation_weight() -> void:
	if not has_weapons or not is_acting or is_charging or not anim_player or not anim_player.is_playing():
		return
	if not (current_action_name in SWORD_WEIGHT_MODULATED_ANIMS):
		return
	var prof: Dictionary = _get_anim_motion_profile(current_action_name)
	var progress: float = clampf(action_elapsed / maxf(0.1, action_max_time), 0.0, 1.0)
	var windup_end: float = float(prof.get("windup_end", 0.30))
	var hits: Array = prof.get("hits", [0.40])
	var last_hit: float = float(hits[-1]) if not hits.is_empty() else 0.45
	var weight_factor: float = 0.94
	if progress < windup_end:
		weight_factor = 0.86
	elif progress <= last_hit + 0.08:
		weight_factor = 1.24
	anim_player.speed_scale = _current_action_base_speed * weight_factor


# Aplica una micro-inercia rotacional sobre el pivote del puno segun carrera, bloqueo o tajo sin soltar el mango:
func _update_sword_grip_dynamics(delta: float) -> void:
	if not has_weapons or not sword_node or not is_instance_valid(sword_node) or not sword_node.visible:
		return
	var target_deg: Vector3 = Vector3.ZERO
	if is_blocking:
		target_deg = Vector3(-4.0, 0.0, 5.0)
	elif is_acting and current_action_name in SWORD_WEIGHT_MODULATED_ANIMS:
		var prof: Dictionary = _get_anim_motion_profile(current_action_name)
		var progress: float = clampf(action_elapsed / maxf(0.1, action_max_time), 0.0, 1.0)
		var windup_end: float = float(prof.get("windup_end", 0.30))
		var hits: Array = prof.get("hits", [0.40])
		var last_hit: float = float(hits[-1]) if not hits.is_empty() else 0.45
		if progress < windup_end:
			var u_w: float = clampf(progress / maxf(0.05, windup_end), 0.0, 1.0)
			target_deg = Vector3(0.0, 0.0, -6.5 * sin(u_w * PI))
		elif progress <= last_hit + 0.12:
			target_deg = Vector3(0.0, 0.0, 8.5)
		else:
			target_deg = Vector3(0.0, 0.0, 2.0)
	elif is_charging or current_locomotion_anim in ["ss_run_1", "nuevo_carrera_espada_escudo", "nuevo_carrera_espada_solo"]:
		target_deg = Vector3(0.0, -3.5, -7.0)

	_sword_dynamic_rot_deg = _sword_dynamic_rot_deg.lerp(target_deg, minf(1.0, 10.0 * delta))
	var dyn_basis: Basis = _build_sword_base_basis() * Basis.from_euler(_sword_dynamic_rot_deg * (PI / 180.0))
	sword_node.position = SWORD_GRIP_BASE_POS
	sword_node.basis = dyn_basis.scaled(_sword_base_scale)

# Comprueba si un ataque cuerpo a cuerpo, salto o embestida del jefe alcanza al jugador en el fotograma real del impacto:
func _check_boss_attack_hit_player() -> void:
	if not player or current_health <= 0 or is_evolving or is_summoning_weapons:
		return
	if not is_boss_striking():
		return

	var dist: float = global_position.distance_to(player.global_position)
	var hit_reach: float = attack_range + 1.45

	if is_charging:
		if not attack_hit_delivered and action_elapsed >= 0.14 and dist <= hit_reach:
			attack_hit_delivered = true
			if player.has_method("on_boss_attack_impact"):
				player.on_boss_attack_impact(global_position, 18.5)
		return

	var prof: Dictionary = _get_anim_motion_profile(current_action_name)
	var hits: Array = prof.get("hits", [0.38])
	var is_heavy: bool = bool(prof.get("heavy", false))
	var progress: float = clampf(action_elapsed / maxf(0.1, action_max_time), 0.0, 1.0)

	# Si el jugador consumio el golpe activamente con bloqueo reactivo, marca el impacto actual como entregado:
	if attack_hit_delivered:
		for idx in range(hits.size()):
			var bit: int = 1 << idx
			if (attack_hits_delivered_mask & bit) == 0 and progress >= float(hits[idx]) - 0.15:
				attack_hits_delivered_mask |= bit
				break
		if attack_hits_delivered_mask != ((1 << hits.size()) - 1):
			attack_hit_delivered = false
		else:
			return

	for idx in range(hits.size()):
		var bit: int = 1 << idx
		if (attack_hits_delivered_mask & bit) != 0:
			continue
		var hit_pct: float = float(hits[idx])
		if progress >= hit_pct:
			attack_hits_delivered_mask |= bit
			var is_last_hit: bool = (idx == hits.size() - 1)
			if is_last_hit:
				attack_hit_delivered = true

			# Sacudida de camara y onda de choque sincronizadas con el momento exacto en que baja el arma:
			if player.has_method("shake_camera"):
				if is_heavy and is_last_hit:
					player.shake_camera(0.45, 0.48)
					_trigger_shockwave()
				else:
					player.shake_camera(0.30, 0.34)

			if dist <= hit_reach and player.has_method("on_boss_attack_impact"):
				var push_force: float = 18.5 if is_heavy else 15.5
				player.on_boss_attack_impact(global_position, push_force)
			break

# Indica si el jefe esta ejecutando actualmente una animacion ofensiva de golpe, salto o embestida:
func is_boss_striking() -> bool:
	if is_charging or is_jump_attacking or is_combo_moving:
		return true
	if not is_acting:
		return false
	return current_action_name in [
		"punch", "attack", "golpe_punio", "ss_kick",
		"ss_attack_1", "ss_attack_2", "ss_attack_3", "ss_attack_4",
		"golpe_espada", "ss_slash_1", "ss_slash_2", "ss_slash_3", "ss_slash_4", "ss_slash_5",
		"golpe_cargado", "nuevo_combo_espada", "nuevo_gran_salto_espada", "ss_jump_1", "ss_jump_2",
		"ss_casting_1", "ss_casting_2"
	]

# Permite al jugador consultar si el jefe esta atacando cerca al presionar clic derecho para bloquear y salir empujado:
func is_boss_striking_near(player_pos: Vector3, max_dist: float = 4.8) -> bool:
	if not is_boss_summoned or current_health <= 0 or is_evolving or is_summoning_weapons:
		return false
	if not is_boss_striking():
		return false
	return global_position.distance_to(player_pos) <= max_dist

# Genera vibraciones ritmicas en el mapa y sacudida de camara con cada pisada pesada del Coloso:
func _process_heavy_footsteps(delta: float) -> void:
	if current_phase < 2 or is_jump_attacking or is_evolving or is_summoning_weapons or current_health <= 0:
		return
	if not is_on_floor() and abs(velocity.y) > 1.5:
		return

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if horiz_speed > 0.55:
		footstep_timer -= delta
		if footstep_timer <= 0.0:
			var is_running_step: bool = is_charging or horiz_speed > (move_speed * 1.08)
			footstep_timer = (0.38 if is_running_step else 0.58) / BOSS_SPEED_SCALE_FACTOR
			if player and player.has_method("shake_camera"):
				var dist: float = global_position.distance_to(player.global_position)
				var proximity_factor: float = clamp(1.0 - (dist / 26.0), 0.28, 1.0)
				var base_tremor: float = 0.14 if is_running_step else 0.085
				player.shake_camera(base_tremor * proximity_factor, 0.18)
			_trigger_footstep_tremor_ring(is_running_step)
	else:
		footstep_timer = min(footstep_timer, 0.18)

# Pulso sutil en el suelo con cada pisada del Coloso para visualizar la vibracion del mapa:
func _trigger_footstep_tremor_ring(strong: bool = false) -> void:
	if not shockwave_ring or shockwave_ring.visible:
		return
	shockwave_ring.visible = true
	shockwave_ring.scale = Vector3(0.25, 0.2, 0.25)
	var mat = shockwave_ring.get_active_material(0)
	if mat is StandardMaterial3D:
		mat.albedo_color.a = 0.48 if strong else 0.30
	var max_s: float = 5.5 if strong else 3.4
	var tw = create_tween()
	tw.tween_property(shockwave_ring, "scale", Vector3(max_s, 0.25, max_s), 0.30)
	if mat is StandardMaterial3D:
		tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.tween_callback(func(): shockwave_ring.visible = false)

# Libera de inmediato cualquier animacion en curso para que el jefe reaccione al movimiento del jugador:
func _cancel_current_action() -> void:
	is_acting = false
	is_uninterruptible = false
	is_jump_attacking = false
	is_combo_moving = false
	is_blocking = false
	charge_windup = false
	action_elapsed = 0.0
	current_action_name = ""
	_current_action_base_speed = 1.0
	if anim_player:
		anim_player.speed_scale = 1.0

# Probabilidad de bloqueo con escudo segun la fase (0% si aun no tiene escudo o si el escudo ya fue destruido):
func _get_phase_block_probability() -> float:
	if not has_weapons or not has_shield or is_shield_broken or shield_health <= 0 or current_phase < 3:
		return 0.0
	match current_phase:
		3:
			return 0.45
		4:
			return 0.52
		5:
			return 0.60
	return 0.45

# Calcula la posicion futura del jugador segun el nivel de inteligencia de la fase actual:
# - Fase 1 y 2: apunta a la posicion actual (prediccion = 0.0 s).
# - Fase 3: prediccion tactica ligera (0.22 s).
# - Fase 4: prediccion avanzada de intercepcion (0.42 s).
# - Fase 5: prediccion maestra Berserker (0.60 s).
func _get_smart_target_pos() -> Vector3:
	if not player:
		return global_position
	var lead_time: float = 0.0
	match current_phase:
		3:
			lead_time = 0.22
		4:
			lead_time = 0.42
		5:
			lead_time = 0.60
	var dist: float = global_position.distance_to(player.global_position)
	# Si ya esta muy cerca, apunta directo al cuerpo del jugador; a media/larga distancia anticipa su movimiento:
	var factor: float = clamp((dist - 2.0) / 6.0, 0.0, 1.0)
	var pred: Vector3 = player.global_position + player.velocity * (lead_time * factor)
	pred.y = global_position.y
	return pred

# Detecta proyectiles del jugador ("player_bullet") en vuelo hacia el jefe y evalua si alza el escudo (o esquiva si no tiene escudo):
func _detect_incoming_bullets() -> bool:
	if not get_tree() or is_evolving or is_summoning_weapons:
		return false
	var bullets = get_tree().get_nodes_in_group("player_bullet")
	if bullets.is_empty():
		return false

	# Limpia el historial si crece demasiado:
	if evaluated_bullets.size() > 64:
		evaluated_bullets.clear()

	var boss_center: Vector3 = global_position + Vector3(0, 1.6, 0)
	var forward_dir: Vector3 = Vector3(sin(visuals.rotation.y), 0.0, cos(visuals.rotation.y))

	for b in bullets:
		if not is_instance_valid(b) or not (b is Node3D):
			continue
		var b_id: int = b.get_instance_id()
		if evaluated_bullets.has(b_id):
			continue
		var b_pos: Vector3 = b.global_position
		var to_boss: Vector3 = boss_center - b_pos
		var dist: float = to_boss.length()
		if dist > 14.0 or dist < 0.4:
			continue
		var b_dir: Vector3 = b.direction if "direction" in b else -b.global_transform.basis.z
		# Comprueba si la bala viaja directamente hacia el jefe (cono de impacto):
		if b_dir.normalized().dot(to_boss.normalized()) > 0.82:
			# Comprueba si el disparo viene por el frente del jefe:
			var from_bullet_flat: Vector3 = Vector3(b_pos.x - global_position.x, 0.0, b_pos.z - global_position.z).normalized()
			if forward_dir.dot(from_bullet_flat) > 0.05:
				# En Fase 2 o cuando el escudo ha sido destruido (modo Solo Espada), esquiva con saltos/strafe (35%):
				if current_phase == 2 or not has_shield:
					var dodge_ok: bool = (randf() < 0.35)
					evaluated_bullets[b_id] = dodge_ok
					if dodge_ok:
						return true
				else:
					# En Fases 3-5 con escudo activo aplica la probabilidad de bloqueo una sola vez por proyectil:
					var will_block: bool = (randf() < _get_phase_block_probability())
					evaluated_bullets[b_id] = will_block
					if will_block:
						return true
	return false

# Recibe un impacto directo sobre el colisionador fisico 3D del escudo ("boss_shield"):
func receive_shield_collider_hit(amount: int, hit_pos: Vector3, bullet_dir: Vector3, bullet_id: int = -1) -> bool:
	if current_health <= 0 or is_evolving or is_summoning_weapons:
		return false
	if not has_weapons or not has_shield or is_shield_broken or shield_health <= 0:
		return receive_bullet_hit(amount, hit_pos, bullet_dir, bullet_id)
	if bullet_id != -1:
		evaluated_bullets[bullet_id] = true
	on_shield_blocked_bullet(hit_pos, bullet_dir, amount)
	return true

# Evalua si un impacto (de bala o de ataque cuerpo a cuerpo de espada) es bloqueado, esquivado o asestado (normal / critico):
func receive_bullet_hit(amount: int, hit_pos: Vector3, bullet_dir: Vector3, bullet_id: int = -1) -> bool:
	if current_health <= 0 or is_evolving or is_summoning_weapons:
		return false

	var forward_dir: Vector3 = Vector3(sin(visuals.rotation.y), 0.0, cos(visuals.rotation.y))
	var incoming_flat: Vector3 = Vector3(-bullet_dir.x, 0.0, -bullet_dir.z).normalized()
	var frontal_alignment: float = forward_dir.dot(incoming_flat)

	# 1. Evasion agil en Fase 2 (salto de esquiva) o durante un salto aereo activo:
	if (current_phase == 2 and bullet_id != -1 and evaluated_bullets.get(bullet_id, false)) or (is_jump_attacking and not is_on_floor()):
		return true

	# 2. Bloqueo con escudo cuando tiene el escudo activo (Fases 3, 4 y 5 y shield_health > 0):
	if has_weapons and has_shield and not is_shield_broken and shield_health > 0 and current_phase >= 3:
		if frontal_alignment > 0.15:
			var blocked: bool = false
			# a) Si el proyectil ya fue evaluado en vuelo, respeta el resultado de su tirada de probabilidad:
			if bullet_id != -1 and evaluated_bullets.has(bullet_id):
				blocked = evaluated_bullets[bullet_id]
			# b) Si el jefe ya levanto activamente el escudo (ventana corta de bloqueo):
			elif is_blocking:
				blocked = true
			# c) Para ataques o impactos aun no evaluados (solo si no esta en medio de un ataque):
			elif not is_acting and block_cooldown_timer <= 0.0 and not is_uninterruptible and not is_jump_attacking:
				blocked = (randf() < _get_phase_block_probability())
				if bullet_id != -1:
					evaluated_bullets[bullet_id] = blocked

			if blocked:
				on_shield_blocked_bullet(hit_pos, bullet_dir, amount)
				return true

	# 3. Un golpe normal NO es critico: el Golpe Critico ocurre exclusivamente por probabilidad muy baja (8% y con enfriamiento):
	var is_crit: bool = false
	if crit_cooldown_timer <= 0.0 and randf() < CRIT_PROBABILITY:
		is_crit = true
		crit_cooldown_timer = 2.8

	var final_dmg: int = int(max(amount + 1, round(float(amount) * 1.5))) if is_crit else amount
	take_damage(final_dmg, hit_pos, is_crit)
	return false

# Funcion compatible para ataques cuerpo a cuerpo del jugador (espada y escudo):
func try_block_melee_attack(amount: int, attacker_pos: Vector3) -> bool:
	var attack_dir: Vector3 = (global_position - attacker_pos).normalized()
	return receive_bullet_hit(amount, global_position + Vector3(0, 1.4, 0), attack_dir, -1)

# Ejecuta la respuesta visual, reduce la vida del escudo y si llega a 0 destruye el escudo pasando a modo Solo Espada:
func on_shield_blocked_bullet(hit_pos: Vector3, _bullet_dir: Vector3, damage_amount: int = 20) -> void:
	if current_health <= 0 or is_evolving or not has_shield:
		return

	# Resta vida al escudo con cada disparo o golpe bloqueado:
	damage_shield(max(1, damage_amount), hit_pos)
	if not has_shield or is_shield_broken:
		return

	is_blocking = true
	block_hold_timer = 0.28
	block_cooldown_timer = 0.65 # Enfriamiento breve tras bloquear mientras el escudo sigue entero.
	blocked_shots_streak += 1
	shield_flash_timer = 0.85

	var will_counter: bool = (current_phase >= 4 and blocked_shots_streak >= 2 and not is_charging and not is_jump_attacking and not is_combo_moving)

	# Destello azul/celeste metalico para distinguir claramente un bloqueo de escudo:
	if evolution_light:
		evolution_light.light_color = Color(0.95, 0.78, 0.25) if will_counter else Color(0.25, 0.78, 1.0)
		evolution_light.light_energy = 5.0
		var tw_l = create_tween()
		tw_l.tween_property(evolution_light, "light_energy", 0.0, 0.28)

	# Sacudida de camara corta al chocar contra el escudo y onda de deflexion 3D en el escudo:
	if player and player.has_method("shake_camera"):
		player.shake_camera(0.16, 0.14)
	_spawn_shield_deflect_wave(hit_pos, will_counter)

	if ds_frame_style:
		ds_frame_style.border_color = Color(0.38, 0.86, 1.0, 1.0)

	if label_hp and not is_summoning_weapons:
		label_hp.text = "[ESCUDO: %d / %d HP]\nFASE %d (%d / %d HP)" % [shield_health, shield_max_health, current_phase, current_health, max_health]
		label_hp.modulate = Color(0.35, 0.85, 1.0)

	# Respuesta inteligente segun la fase al bloquear con el escudo (NUNCA corta una animacion de ataque ya en curso):
	if not is_acting and not is_charging and not is_jump_attacking and not is_combo_moving:
		var dist: float = global_position.distance_to(player.global_position) if player else 4.0
		if current_phase == 5 and blocked_shots_streak >= 2:
			# En Fase 5: tras bloquear 2 ataques estando libre, contraataca con Gran Salto o Combo:
			blocked_shots_streak = 0
			is_blocking = false
			ai_audit_override_detail = "CONTRAATAQUE F5 (2 bloqueos): Salto o Combo"
			ai_audit_override_timer = 1.2
			if dist > 4.2:
				_start_jump_attack("nuevo_gran_salto_espada")
			else:
				is_combo_moving = true
				play_action("nuevo_combo_espada", 1.38 * BOSS_SPEED_SCALE_FACTOR)
			return
		elif current_phase == 4 and blocked_shots_streak >= 2:
			# En Fase 4: hace Parry con el escudo y lanza un tajo o hechizo inmediato:
			blocked_shots_streak = 0
			is_blocking = false
			ai_audit_override_detail = "PARRY F4 (2 bloqueos): Tajo o Hechizo"
			ai_audit_override_timer = 1.1
			if dist <= attack_range + 0.8:
				play_action("ss_slash_1" if (attack_cycle_idx % 2 == 0) else "ss_slash_3", 1.25 * BOSS_SPEED_SCALE_FACTOR)
			else:
				_cast_dark_magic()
			return
		else:
			# Reproduce la animacion de bloqueo alto o bajo con el escudo:
			if is_crouching_mode:
				play_action("ss_crouch_block_1" if (blocked_shots_streak % 2 == 0) else "ss_crouch_block_2", 1.35 * BOSS_SPEED_SCALE_FACTOR)
			else:
				play_action("ss_block_1" if (blocked_shots_streak % 2 == 0) else "ss_block_2", 1.35 * BOSS_SPEED_SCALE_FACTOR)

# Resta puntos de vida al escudo y si llega a 0 dispara la destruccion del escudo:
func damage_shield(amount: int, hit_pos: Vector3 = Vector3.ZERO) -> void:
	if not has_shield or is_shield_broken or shield_health <= 0:
		return
	var prev_sh: int = shield_health
	shield_health = max(0, shield_health - amount)
	if shield_health < prev_sh:
		ds_shield_trail_delay = 0.35
	_update_label()
	if shield_health <= 0:
		_break_shield(hit_pos)

# Rompe y desactiva permanentemente el escudo del Coloso, obligandolo a luchar con animaciones de Solo Espada:
func _break_shield(hit_pos: Vector3 = Vector3.ZERO) -> void:
	if is_shield_broken:
		return
	has_shield = false
	is_shield_broken = true
	shield_health = 0
	is_blocking = false
	is_crouching_mode = false
	block_hold_timer = 0.0
	blocked_shots_streak = 0
	shield_broken_banner_timer = 2.2

	var shatter_origin: Vector3 = hit_pos
	if shatter_origin.length_squared() < 0.01:
		shatter_origin = shield_node.global_position if (shield_node and is_instance_valid(shield_node)) else (global_position + Vector3(0.0, 1.5, 0.0))

	if shield_node and is_instance_valid(shield_node):
		shield_node.visible = false
	if shield_collision_shape and is_instance_valid(shield_collision_shape):
		shield_collision_shape.disabled = true
		shield_collision_shape.set_deferred("disabled", true)

	# Efecto visual instantaneo (0 lag): emite el sistema de particulas precompilado:
	if shield_shatter_burst:
		shield_shatter_burst.global_position = shatter_origin
		shield_shatter_burst.restart()

	_trigger_shockwave()

	if evolution_burst:
		evolution_burst.restart()
	if evolution_light:
		evolution_light.light_color = Color(0.30, 0.85, 1.0)
		evolution_light.light_energy = 7.5
		var tw_l = create_tween()
		tw_l.tween_property(evolution_light, "light_energy", 0.0, 0.65)

	if player and player.has_method("shake_camera"):
		player.shake_camera(0.52, 0.55)

	# Cancela cualquier postura de bloqueo o guardia agachada y ejecuta reaccion de impacto:
	_cancel_current_action()
	is_charging = false
	velocity = Vector3.ZERO
	play_action("ss_impact_1", 1.35 * _get_phase_speed_multiplier(), 0.55)
	attack_timer = 0.45
	_update_label()
	_evaluar_transiciones_dinamicas_fase()

# Genera un destello / anillo de energia metalica en 3D sobre el escudo al desviar un golpe usando el nodo precompilado:
func _spawn_shield_deflect_wave(hit_pos: Vector3, is_counter: bool = false) -> void:
	if not shield_deflect_ring:
		return
	var spawn_p: Vector3 = hit_pos if hit_pos.length_squared() > 0.01 else (shield_node.global_position if shield_node else global_position + Vector3(0, 1.5, 0))
	shield_deflect_ring.global_position = spawn_p
	shield_deflect_ring.rotation.x = deg_to_rad(90.0)
	shield_deflect_ring.rotation.y = visuals.rotation.y
	shield_deflect_ring.scale = Vector3(0.4, 0.4, 0.4)
	shield_deflect_ring.visible = true
	var mat = shield_deflect_ring.get_active_material(0)
	if mat is StandardMaterial3D:
		mat.albedo_color = Color(1.0, 0.84, 0.32, 0.92) if is_counter else Color(0.35, 0.86, 1.0, 0.90)
	var tw := create_tween()
	tw.tween_property(shield_deflect_ring, "scale", Vector3(3.2, 3.2, 3.2), 0.22)
	if mat is StandardMaterial3D:
		tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.tween_callback(func(): shield_deflect_ring.visible = false)

# Multiplicador progresivo de velocidad (+5% en cada fase y -10% global manteniendo sincronizados pies y animaciones):
func _get_phase_speed_multiplier() -> float:
	match current_phase:
		2:
			return 1.05 * BOSS_SPEED_SCALE_FACTOR
		3:
			return 1.1025 * BOSS_SPEED_SCALE_FACTOR
		4:
			return 1.1576 * BOSS_SPEED_SCALE_FACTOR
		5:
			return 1.2155 * BOSS_SPEED_SCALE_FACTOR
	return 1.05 * BOSS_SPEED_SCALE_FACTOR

# Devuelve el perfil exacto de movimiento fisico (velocidad frontal, velocidad lateral, escala de animacion y ventana de avance)
# calibrado para cada una de las 52 animaciones del Soldado Coloso y escalado un +5% adicional por cada fase:
func _get_anim_motion_profile(anim_name: String) -> Dictionary:
	var base_prof: Dictionary
	match anim_name:
		# --- CAMINATAS FRONTALES Y RETROCESO (Velocidad normal sincronizada con paso natural) ---
		"caminar", "walk":
			base_prof = {"fwd": 2.45, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"caminar_molesto":
			base_prof = {"fwd": 2.55, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_walk_1":
			base_prof = {"fwd": 2.50, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_walk_heavy":
			base_prof = {"fwd": 2.55, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_walk_2": # Caminata hacia atras (-Z en el FBX original):
			base_prof = {"fwd": -2.10, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}

		# --- CARRERAS FRONTALES Y RETROCESO RAPIDO (Sprinteo normal sincronizado sin patinaje) ---
		"correr":
			base_prof = {"fwd": 5.80, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"nuevo_carrera_espada_escudo", "nuevo_carrera_espada_solo":
			base_prof = {"fwd": 5.85, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_run_1":
			base_prof = {"fwd": 5.85, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_run_2": # Carrera hacia atras (-Z en el FBX original):
			base_prof = {"fwd": -4.20, "lat": 0.0, "spd": 1.00, "w0": 0.0, "w1": 1.0}

		# --- DESPLAZAMIENTOS LATERALES (STRAFE) ---
		"ss_strafe_1": # Strafe caminando a la derecha:
			base_prof = {"fwd": 0.0, "lat": 2.40, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_strafe_2": # Strafe caminando a la izquierda:
			base_prof = {"fwd": 0.0, "lat": -2.40, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_strafe_3": # Strafe rapido a la izquierda:
			base_prof = {"fwd": 0.0, "lat": -3.90, "spd": 1.00, "w0": 0.0, "w1": 1.0}
		"ss_strafe_4": # Strafe rapido a la derecha:
			base_prof = {"fwd": 0.0, "lat": 3.90, "spd": 1.00, "w0": 0.0, "w1": 1.0}

		# --- TRANSICIONES Y GUARDIA AGACHADA (CROUCH) ---
		"ss_crouch": # Agacharse en el sitio:
			base_prof = {"fwd": -0.50, "lat": 0.0, "spd": 1.0, "w0": 0.0, "w1": 0.8}
		"ss_crouching_1": # Levantarse desde guardia baja con pequeno paso al frente:
			base_prof = {"fwd": 0.85, "lat": 0.0, "spd": 1.0, "w0": 0.1, "w1": 0.9}
		"ss_crouching_2": # Paso corto hacia atras agachado:
			base_prof = {"fwd": -0.95, "lat": 0.0, "spd": 1.0, "w0": 0.1, "w1": 0.9}
		"ss_crouching_3", "ss_crouch_idle", "ss_crouch_block_idle":
			base_prof = {"fwd": 0.0, "lat": 0.0, "spd": 1.0, "w0": 0.0, "w1": 1.0}

		# --- ATAQUES CON DESPLAZAMIENTO FRONTAL (LUNGE / COMBOS) ---
		"golpe_cargado": # Estocada/golpe pesado que avanza 1.77 unidades en el FBX:
			base_prof = {"fwd": 4.10, "lat": 0.0, "spd": 1.24, "w0": 0.14, "w1": 0.72, "windup_end": 0.36, "commit_end": 0.76, "hits": [0.46], "heavy": true}
		"golpe_espada": # Tajo con paso corto al frente (0.23 unidades):
			base_prof = {"fwd": 1.35, "lat": 0.0, "spd": 1.30, "w0": 0.12, "w1": 0.62, "windup_end": 0.22, "commit_end": 0.65, "hits": [0.26], "heavy": false}
		"ss_attack_1": # Ataque largo con avance frontal (1.91 unidades):
			base_prof = {"fwd": 4.10, "lat": 0.0, "spd": 1.24, "w0": 0.12, "w1": 0.75, "windup_end": 0.36, "commit_end": 0.76, "hits": [0.46], "heavy": true}
		"ss_attack_2": # Ataque con embestida diagonal (1.43 Z, 0.58 X):
			base_prof = {"fwd": 4.20, "lat": -1.35, "spd": 1.18, "w0": 0.10, "w1": 0.74, "windup_end": 0.30, "commit_end": 0.72, "hits": [0.38], "heavy": false}
		"ss_attack_3": # Ataque doble con avance medio (1.27 unidades):
			base_prof = {"fwd": 3.60, "lat": 0.0, "spd": 1.20, "w0": 0.10, "w1": 0.76, "windup_end": 0.22, "commit_end": 0.78, "hits": [0.24, 0.52], "heavy": false}
		"ss_slash_2": # Giro con tajo pesado avanzando (1.28 unidades):
			base_prof = {"fwd": 3.30, "lat": 0.0, "spd": 1.38, "w0": 0.12, "w1": 0.78, "windup_end": 0.24, "commit_end": 0.80, "hits": [0.28, 0.62], "heavy": true}
		"ss_slash_4": # Tajo con paso medio (0.54 unidades):
			base_prof = {"fwd": 2.05, "lat": 0.0, "spd": 1.28, "w0": 0.15, "w1": 0.70, "windup_end": 0.36, "commit_end": 0.76, "hits": [0.50], "heavy": false}
		"nuevo_combo_espada": # Combinacion de 3 ataques avanzando (1.60 unidades):
			base_prof = {"fwd": 3.15, "lat": 0.0, "spd": 1.42, "w0": 0.08, "w1": 0.86, "windup_end": 0.20, "commit_end": 0.86, "hits": [0.22, 0.52, 0.80], "heavy": true}

		# --- SALTOS (AVANCE EN ARCO Y SALTO VERTICAL EN EL SITIO) ---
		"nuevo_gran_salto_espada": # Gran salto frontal (1.69 unidades):
			base_prof = {"fwd": 6.40, "lat": 0.0, "spd": 1.18, "w0": 0.08, "w1": 0.78, "windup_end": 0.28, "commit_end": 0.82, "hits": [0.54], "heavy": true}
		"ss_jump_1": # Salto de asalto frontal (1.37 unidades):
			base_prof = {"fwd": 6.10, "lat": 0.0, "spd": 1.16, "w0": 0.08, "w1": 0.80, "windup_end": 0.28, "commit_end": 0.82, "hits": [0.56], "heavy": true}
		"ss_jump_2": # Salto vertical en el sitio (0.0 unidades horizontales):
			base_prof = {"fwd": 0.0, "lat": 0.0, "spd": 1.15, "w0": 0.0, "w1": 1.0, "windup_end": 0.28, "commit_end": 0.80, "hits": [0.52], "heavy": true}

		# --- ATAQUES ESTACIONARIOS CALIBRADOS EN EL SITIO ---
		"golpe_punio":
			base_prof = {"fwd": 0.65, "lat": 0.0, "spd": 1.38, "w0": 0.10, "w1": 0.55, "windup_end": 0.26, "commit_end": 0.72, "hits": [0.34], "heavy": false}
		"ss_kick":
			base_prof = {"fwd": 0.45, "lat": 0.0, "spd": 1.22, "w0": 0.10, "w1": 0.55, "windup_end": 0.24, "commit_end": 0.70, "hits": [0.28], "heavy": false}
		"ss_attack_4":
			base_prof = {"fwd": 0.40, "lat": 0.0, "spd": 1.16, "w0": 0.10, "w1": 0.60, "windup_end": 0.25, "commit_end": 0.72, "hits": [0.34], "heavy": false}
		"ss_slash_1":
			base_prof = {"fwd": 0.50, "lat": 0.0, "spd": 1.22, "w0": 0.12, "w1": 0.65, "windup_end": 0.28, "commit_end": 0.74, "hits": [0.36], "heavy": false}
		"ss_slash_3":
			base_prof = {"fwd": 0.55, "lat": 0.0, "spd": 1.22, "w0": 0.14, "w1": 0.68, "windup_end": 0.30, "commit_end": 0.75, "hits": [0.42], "heavy": false}
		"ss_slash_5":
			base_prof = {"fwd": 0.50, "lat": 0.0, "spd": 1.20, "w0": 0.12, "w1": 0.65, "windup_end": 0.28, "commit_end": 0.74, "hits": [0.42], "heavy": false}

		# --- OTRAS ACCIONES ESTACIONARIAS EN EL SITIO (0.0 m/s, PIES PLANTADOS) ---
		_:
			base_prof = {"fwd": 0.0, "lat": 0.0, "spd": 1.20, "w0": 0.0, "w1": 1.0, "windup_end": 0.35, "commit_end": 0.75, "hits": [0.40], "heavy": false}

	var mult: float = _get_phase_speed_multiplier()
	base_prof["fwd"] = float(base_prof["fwd"]) * mult
	base_prof["lat"] = float(base_prof["lat"]) * mult
	base_prof["spd"] = float(base_prof["spd"]) * mult
	return base_prof

# --- FASES 2, 3, 4 Y 5: EL COLOSO OSCURO (ARBOL DE COMPORTAMIENTO DINAMICO) ---
func _process_coloso_phases(delta: float) -> void:
	if not player:
		return
	_get_gestor_ia().tick(self, delta)

# Elige adaptativamente la animacion de desplazamiento lateral (ss_strafe_1..4) segun la velocidad lateral del jugador y la fase:
# - ss_strafe_1: caminar a la derecha (+X) | ss_strafe_2: caminar a la izquierda (-X)
# - ss_strafe_3: correr a la izquierda (-X) | ss_strafe_4: correr a la derecha (+X)
func _select_adaptive_strafe_idx(player_lat_speed: float) -> int:
	var use_fast_strafe: bool = (current_phase >= 4 and (abs(player_lat_speed) > 1.8 or (attack_cycle_idx % 2 == 0)))
	if abs(player_lat_speed) > 0.6:
		if player_lat_speed > 0.0:
			return 4 if use_fast_strafe else 1
		else:
			return 3 if use_fast_strafe else 2
	var fallback_cycle: Array[int] = [1, 2, 3, 4]
	return fallback_cycle[attack_cycle_idx % fallback_cycle.size()]

# Selecciona y ejecuta de forma adaptativa el ataque cuerpo a cuerpo o habilidad especial mas adecuado
# evaluando la distancia exacta, el angulo de flanqueo, si el jugador retrocede o presiona y la postura activa:
func _execute_phase_melee_attack(dist_to_player: float, angle_diff: float = 0.0, player_lat_speed: float = 0.0, player_radial_speed: float = 0.0) -> void:
	var chosen_atk: String = "golpe_punio"
	attack_cycle_idx += 1
	is_blocking = false
	block_cooldown_timer = max(block_cooldown_timer, 0.45)
	strafe_timer = 1.35
	strafe_anim_idx = _select_adaptive_strafe_idx(player_lat_speed)

	if current_phase == 2:
		# Fase 2 (Coloso Desarmado): adapta entre patada a quemarropa, punietazo, salto vertical de onda y salto de asalto:
		if dist_to_player < 1.85:
			chosen_atk = "ss_kick" if (attack_cycle_idx % 2 == 0) else "golpe_punio"
		elif dist_to_player > 2.55 or player_radial_speed > 1.2:
			chosen_atk = "ss_jump_1" if (attack_cycle_idx % 2 == 0) else "golpe_punio"
		else:
			var p2_pool: Array[String] = ["golpe_punio", "ss_kick", "ss_jump_2", "golpe_punio", "ss_jump_1"]
			chosen_atk = p2_pool[attack_cycle_idx % p2_pool.size()]
		if chosen_atk == "ss_jump_1" or chosen_atk == "ss_jump_2":
			_start_jump_attack(chosen_atk)
			attack_timer = attack_cooldown
			return
	else:
		# Fases 3, 4 y 5: Si el escudo se rompio (not has_shield), desactiva guardia agachada y usa exclusivamente animaciones de Solo Espada:
		if not has_shield:
			is_crouching_mode = false
			if dist_to_player < 1.85:
				var sword_close_pool: Array[String] = ["ss_slash_1", "ss_slash_3", "ss_slash_5", "golpe_espada", "ss_slash_2", "ss_kick"]
				chosen_atk = sword_close_pool[attack_cycle_idx % sword_close_pool.size()]
			elif abs(angle_diff) > deg_to_rad(32.0) or abs(player_lat_speed) > 2.1:
				var sword_flank_pool: Array[String] = ["ss_slash_2", "golpe_espada", "ss_slash_4", "ss_attack_2", "ss_attack_3", "nuevo_combo_espada"]
				chosen_atk = sword_flank_pool[attack_cycle_idx % sword_flank_pool.size()]
			elif dist_to_player > 2.65 or player_radial_speed > 1.2:
				var sword_reach_pool: Array[String] = ["golpe_cargado", "nuevo_combo_espada", "nuevo_gran_salto_espada", "ss_attack_1", "ss_attack_3", "ss_slash_2", "ss_jump_1"]
				if current_phase >= 4:
					sword_reach_pool.append_array(["ss_casting_1", "ss_casting_2"])
				chosen_atk = sword_reach_pool[attack_cycle_idx % sword_reach_pool.size()]
			else:
				var sword_duel_pool: Array[String] = [
					"golpe_espada", "golpe_cargado", "nuevo_combo_espada", "nuevo_gran_salto_espada",
					"ss_slash_1", "ss_slash_2", "ss_slash_3", "ss_slash_4", "ss_slash_5",
					"ss_attack_1", "ss_attack_2", "ss_attack_3"
				]
				if current_phase >= 4:
					sword_duel_pool.append_array(["ss_casting_1", "ss_casting_2"])
				chosen_atk = sword_duel_pool[attack_cycle_idx % sword_duel_pool.size()]
		# Con escudo intacto (has_shield == true):
		# A) Si esta en postura agachada (is_crouching_mode), usa el repertorio completo de guardia baja:
		elif is_crouching_mode:
			if dist_to_player < 1.80:
				# Si el jugador lo presiona muy de cerca estando agachado, da un paso atras agachado o lanza el tajo bajo:
				chosen_atk = "ss_crouching_2" if (attack_cycle_idx % 2 == 0) else "ss_slash_5"
			elif dist_to_player > 2.75 or (attack_cycle_idx % 3 == 0):
				# Se incorpora con paso al frente (ss_crouching_1) para volver a guardia alta:
				chosen_atk = "ss_crouching_1"
				is_crouching_mode = false
			else:
				chosen_atk = "ss_slash_5"
		# B) Quemarropa (< 1.85 m): prioriza golpes rapidos con espada y escudo sin punietazos desarmados:
		elif dist_to_player < 1.85:
			var close_pool: Array[String] = ["ss_kick", "ss_attack_4", "ss_slash_1", "ss_slash_3", "golpe_espada", "ss_jump_2"]
			if current_phase >= 4:
				close_pool.append("ss_slash_2")
			chosen_atk = close_pool[attack_cycle_idx % close_pool.size()]
		# C) Jugador flanqueando o rodeando rapidamente en circulo (angulo > 32 grados o alta velocidad lateral):
		elif abs(angle_diff) > deg_to_rad(32.0) or abs(player_lat_speed) > 2.1:
			var flank_pool: Array[String] = ["ss_attack_2", "ss_slash_2", "golpe_espada", "ss_slash_4", "ss_attack_3"]
			if current_phase >= 5:
				flank_pool.append("nuevo_combo_espada")
			chosen_atk = flank_pool[attack_cycle_idx % flank_pool.size()]
		# D) Jugador retrocediendo o en el limite exterior del alcance (> 2.65 m): usa estocadas largas, combos y saltos:
		elif dist_to_player > 2.65 or player_radial_speed > 1.2:
			var reach_pool: Array[String] = ["ss_attack_1", "golpe_cargado", "ss_attack_3", "ss_slash_2"]
			if current_phase >= 4:
				reach_pool.append_array(["ss_casting_1", "ss_casting_2", "ss_jump_1"])
			if current_phase >= 5:
				reach_pool.append_array(["nuevo_combo_espada", "nuevo_gran_salto_espada"])
			chosen_atk = reach_pool[attack_cycle_idx % reach_pool.size()]
		# E) Distancia media de duelo (1.85 m a 2.65 m): despliega toda la variedad de ataques, tajos y guardia agachada:
		else:
			var duel_pool: Array[String] = [
				"ss_attack_1", "ss_attack_2", "ss_attack_3", "ss_attack_4",
				"golpe_espada", "ss_slash_1", "ss_slash_3", "ss_crouch"
			]
			if current_phase >= 4:
				duel_pool.append_array(["ss_slash_2", "ss_slash_4", "golpe_cargado", "ss_casting_1", "ss_casting_2"])
			if current_phase >= 5:
				duel_pool.append_array(["nuevo_combo_espada", "nuevo_gran_salto_espada", "nuevo_combo_espada"])
			chosen_atk = duel_pool[attack_cycle_idx % duel_pool.size()]
			if chosen_atk == "ss_crouch":
				is_crouching_mode = true

		# Disparo de acciones especiales si fueron seleccionadas adaptativamente:
		if chosen_atk == "ss_casting_1" or chosen_atk == "ss_casting_2":
			_cast_dark_magic(chosen_atk)
			attack_timer = attack_cooldown
			return
		elif chosen_atk == "nuevo_gran_salto_espada" or chosen_atk == "ss_jump_1" or chosen_atk == "ss_jump_2":
			_start_jump_attack(chosen_atk)
			attack_timer = attack_cooldown
			return
		elif chosen_atk == "nuevo_combo_espada":
			is_combo_moving = true

	var prof: Dictionary = _get_anim_motion_profile(chosen_atk)
	var anim_len: float = 1.25
	if anim_player and anim_player.has_animation(chosen_atk):
		anim_len = anim_player.get_animation(chosen_atk).length / max(0.1, prof["spd"])

	# La accion se reproduce completa; la sacudida de camara y el impacto se disparan sincronizados cuando baja el arma:
	play_action(chosen_atk, prof["spd"], anim_len + 0.12)
	attack_timer = maxf(0.45, attack_cooldown * 0.55)

# Gestiona la locomocion adaptativa y ultra-fluida del Coloso sincronizando la orientacion exacta
# con el vector de desplazamiento fisico sin saltos de angulo ni posturas de lado indeseadas:
func _process_coloso_movement(move_dir: Vector3, right_dir: Vector3, dist_to_player: float, player_lat_speed: float = 0.0, player_radial_speed: float = 0.0, delta: float = 0.016) -> void:
	var move_anim: String = "caminar"
	var run_threshold: float = 6.2 - float(current_phase - 2) * 0.45
	if not has_shield and has_weapons:
		run_threshold -= 1.0 # Sin escudo es mas agresivo y corre hacia el jugador desde menor distancia.
	if player_radial_speed > 1.2:
		run_threshold -= 1.0 # Si el jugador huye, empieza a correr antes para alcanzarlo.

	var is_currently_running: bool = current_locomotion_anim in ["correr", "ss_run_1", "nuevo_carrera_espada_escudo", "nuevo_carrera_espada_solo"]
	var is_currently_walking: bool = current_locomotion_anim in ["caminar", "ss_walk_1", "ss_walk_heavy", "caminar_molesto"]
	var effective_run_threshold: float = (run_threshold - 0.85) if is_currently_running else run_threshold

	# 1. En postura agachada (solo si conserva el escudo en Fases 3 a 5): avanza acechando con ss_crouching_3 o se incorpora con ss_crouching_1:
	if is_crouching_mode and has_weapons and has_shield:
		if dist_to_player > 4.6:
			is_crouching_mode = false
			var rise_prof: Dictionary = _get_anim_motion_profile("ss_crouching_1")
			play_action("ss_crouching_1", rise_prof["spd"], 0.48)
			return
		else:
			move_anim = "ss_crouching_3"
			visuals.rotation.y = lerp_angle(visuals.rotation.y, atan2(move_dir.x, move_dir.z), 8.0 * delta)
	# 2. Carrera pesada hacia el jugador (prioridad absoluta cuando la distancia supera el umbral de carrera con histeresis):
	elif dist_to_player > effective_run_threshold:
		strafe_timer = 0.0 # Cancela cualquier strafe residual para que la carrera sea 100% directa y continua
		if not has_weapons or current_phase == 2:
			move_anim = "correr"
		elif not has_shield:
			# Mantiene la misma animacion de carrera armada durante todo el sprint continuo sin volver a clips desarmados:
			if is_currently_running and current_locomotion_anim in ["nuevo_carrera_espada_solo", "ss_run_1"]:
				move_anim = current_locomotion_anim
			else:
				var sword_run_pool: Array[String] = ["nuevo_carrera_espada_solo", "ss_run_1"]
				move_anim = sword_run_pool[run_variant_idx % sword_run_pool.size()]
		else:
			if block_hold_timer > 0.0:
				move_anim = "nuevo_carrera_espada_escudo"
			elif is_currently_running and current_locomotion_anim in ["nuevo_carrera_espada_escudo", "ss_run_1"]:
				move_anim = current_locomotion_anim
			else:
				var run_pool: Array[String] = ["nuevo_carrera_espada_escudo", "ss_run_1"]
				move_anim = run_pool[run_variant_idx % run_pool.size()]

		# Al correr, alinea el cuerpo de forma ultra-fluida con la direccion real de desplazamiento:
		var target_yaw: float = atan2(move_dir.x, move_dir.z)
		visuals.rotation.y = lerp_angle(visuals.rotation.y, target_yaw, (9.0 + float(current_phase) * 1.5) * delta)
	# 3. Desplazamiento lateral tactico exclusivamente en rango de duelo cercano (< 3.8 m) mientras strafe_timer esta activo:
	elif strafe_timer > 0 and dist_to_player < 3.8 and current_phase >= 2:
		strafe_anim_idx = _select_adaptive_strafe_idx(player_lat_speed)
		var st_anim: String = "ss_strafe_%d" % strafe_anim_idx
		var st_prof: Dictionary = _get_anim_motion_profile(st_anim)
		var lat_vec: Vector3 = right_dir * (st_prof["lat"] * 0.65)
		var fwd_vec: Vector3 = move_dir * (1.20 * _get_phase_speed_multiplier())
		velocity.x = lat_vec.x + fwd_vec.x
		velocity.z = lat_vec.z + fwd_vec.z
		visuals.rotation.y = lerp_angle(visuals.rotation.y, atan2(move_dir.x, move_dir.z), 9.0 * delta)
		_play_smooth(st_anim, st_prof["spd"], 0.22)
		return
	# 4. Caminata hacia el jugador en rango medio:
	else:
		if not has_weapons or current_phase == 2:
			if is_currently_walking and current_locomotion_anim in ["caminar", "caminar_molesto"]:
				move_anim = current_locomotion_anim
			else:
				move_anim = "caminar" if (walk_variant_idx % 2 == 0) else "caminar_molesto"
		else:
			if is_currently_walking and current_locomotion_anim in ["ss_walk_1", "ss_walk_heavy"]:
				move_anim = current_locomotion_anim
			else:
				var walk_pool: Array[String] = ["ss_walk_1", "ss_walk_heavy"]
				move_anim = walk_pool[(walk_variant_idx + current_phase) % walk_pool.size()]
		var target_yaw: float = atan2(move_dir.x, move_dir.z)
		visuals.rotation.y = lerp_angle(visuals.rotation.y, target_yaw, (8.0 + float(current_phase) * 1.0) * delta)

	# Histeresis de locomocion: evita parpadeos en el umbral entre caminar y correr:
	var is_run_anim: bool = move_anim in ["correr", "ss_run_1", "nuevo_carrera_espada_escudo", "nuevo_carrera_espada_solo"]
	if locomotion_commit_timer > 0.0 and current_locomotion_anim != "" and current_locomotion_anim != move_anim:
		if not is_run_anim or dist_to_player <= run_threshold + 0.35:
			move_anim = current_locomotion_anim
	else:
		if current_locomotion_anim != move_anim:
			current_locomotion_anim = move_anim
			locomotion_commit_timer = 0.42

	var prof: Dictionary = _get_anim_motion_profile(move_anim)
	var move_spd: float = prof["fwd"] if abs(prof["fwd"]) > 0.1 else (1.85 * _get_phase_speed_multiplier())
	velocity.x = move_dir.x * move_spd
	velocity.z = move_dir.z * move_spd
	_play_smooth(move_anim, prof["spd"], 0.24)

# Reproduce cualquier animacion con interpolacion suave (cross-fade blend) sin usar anim_player.stop():
func _play_smooth(anim_name: String, speed: float = 1.0, blend_time: float = 0.20, force_restart: bool = false) -> void:
	if not anim_player or not anim_player.has_animation(anim_name):
		return
	anim_player.speed_scale = speed
	if anim_player.current_animation == anim_name:
		if force_restart:
			anim_player.seek(0.0, true)
		return
	anim_player.play(anim_name, blend_time)

# Reproduce la postura de guardia / bloqueo en reposo apropiada para la fase activa:
func _play_phase_idle() -> void:
	if not anim_player or is_acting:
		return
	if current_phase == 1:
		_play_smooth("idle", BOSS_SPEED_SCALE_FACTOR, 0.20)
		return

	var cur: String = anim_player.current_animation
	if is_blocking and has_weapons and has_shield:
		var blk_idle: String = "ss_crouch_block_idle" if is_crouching_mode else "ss_block_idle"
		_play_smooth(blk_idle, BOSS_SPEED_SCALE_FACTOR, 0.16)
		return

	if is_crouching_mode and has_weapons and has_shield:
		if cur != "ss_crouch_idle":
			_play_smooth("ss_crouch_idle", BOSS_SPEED_SCALE_FACTOR, 0.22)
		return

	if cur.begins_with("ss_idle_") or (not has_weapons and cur == "guardia"):
		return

	if not has_weapons or current_phase == 2:
		var p2_idles: Array[String] = ["guardia", "ss_idle_1", "ss_idle_2"]
		_play_smooth(p2_idles[idle_variant_idx % p2_idles.size()], BOSS_SPEED_SCALE_FACTOR, 0.24)
	else:
		var armed_idles: Array[String] = ["ss_idle_1", "ss_idle_2", "ss_idle_3", "ss_idle_4"]
		_play_smooth(armed_idles[idle_variant_idx % armed_idles.size()], BOSS_SPEED_SCALE_FACTOR, 0.24)

# Inicia el Gran Ataque de Salto con Espada Sola o los saltos tacticos (apuntando con prediccion de movimiento):
func _start_jump_attack(jump_anim: String = "nuevo_gran_salto_espada") -> void:
	charge_cooldown = 5.0
	is_jump_attacking = true
	is_blocking = false
	is_crouching_mode = false
	var target_pos: Vector3 = _get_smart_target_pos()
	charge_target = target_pos
	var dur: float = (1.35 if jump_anim == "nuevo_gran_salto_espada" else 0.82) / BOSS_SPEED_SCALE_FACTOR
	play_action(jump_anim, 1.18 * BOSS_SPEED_SCALE_FACTOR, dur)

	var land_delay: float = (0.82 if jump_anim == "nuevo_gran_salto_espada" else 0.48) / BOSS_SPEED_SCALE_FACTOR
	var tw = create_tween()
	tw.tween_interval(land_delay)
	tw.tween_callback(func():
		if current_health > 0 and is_jump_attacking:
			_trigger_shockwave()
			if player:
				if player.has_method("shake_camera"):
					player.shake_camera(0.55, 0.60)
				if player.has_method("on_boss_attack_impact") and global_position.distance_to(player.global_position) <= 5.2:
					player.on_boss_attack_impact(global_position, 19.0)
	)

# Pre-instancia una sola vez 4 copias de cada uno de los 4 circulos magicos (16 en total) y las 5 espadas proyectil en la escena (ocultos) para eliminar 100% el lag al usarlos:
func _asegurar_pools_efectos_magicos() -> void:
	if _pools_efectos_listos or Engine.is_editor_hint() or not is_inside_tree():
		return
	var container: Node = get_parent() if get_parent() else get_tree().current_scene
	if not container:
		return
	_pools_efectos_listos = true

	for col_id in ["azul", "rojo", "amarillo", "verde"]:
		var lista_color: Array[Node3D] = []
		if _pool_circulos_magicos.has(col_id) and _pool_circulos_magicos[col_id] is Array:
			for existente in _pool_circulos_magicos[col_id]:
				if is_instance_valid(existente):
					lista_color.append(existente)
		while lista_color.size() < 4:
			var idx_c: int = lista_color.size()
			var circ := AtaqueCirculoMagicoScript.new()
			circ.name = "PoolCirculoMagico_%s_%d" % [col_id, idx_c + 1]
			container.add_child(circ)
			circ.inicializar_en_pool(col_id)
			lista_color.append(circ)
		_pool_circulos_magicos[col_id] = lista_color

	while _pool_espadas_proyectil.size() < 5:
		var idx: int = _pool_espadas_proyectil.size()
		var esp := EspadaProyectilJefeScript.new()
		esp.name = "PoolEspadaInvocada_%d" % (idx + 1)
		container.add_child(esp)
		esp.inicializar_en_pool()
		_pool_espadas_proyectil.append(esp)


# Calcula con probabilidad progresiva cuantos circulos encadenar segun la fase (en Fase 5 prioriza el maximo de 4):
func _elegir_cantidad_circulos_por_fase() -> int:
	var r: float = randf()
	if current_phase <= 2:
		return 1
	elif current_phase == 3:
		return 2 if r < 0.60 else 1
	elif current_phase == 4:
		if r < 0.55:
			return 3
		elif r < 0.85:
			return 2
		return 1
	else:
		# Fase 5 (Ultima Fase): 85% de probabilidad de desplegar todos los 4 circulos posibles (y 15% de 3):
		return 4 if r < 0.85 else 3


# Calcula con probabilidad progresiva cuantas espadas invocar segun la fase (en Fase 5 prioriza el maximo de 5):
func _elegir_cantidad_espadas_por_fase() -> int:
	var r: float = randf()
	if current_phase <= 3:
		if r < 0.50:
			return 3
		elif r < 0.85:
			return 2
		return 1
	elif current_phase == 4:
		if r < 0.55:
			return 4
		elif r < 0.85:
			return 3
		return 2
	else:
		# Fase 5 (Ultima Fase): 85% de probabilidad de invocar todas las 5 espadas posibles (y 15% de 4):
		return 5 if r < 0.85 else 4


# Canaliza hechiceria lanzando circulos magicos en secuencia (uno tras otro) con probabilidad creciente por fase:
func _cast_dark_magic(cast_anim: String = "", color_forzado: String = "", cantidad_forzada: int = -1, permitir_combo_fase5: bool = true) -> Array[Node3D]:
	var circulos_lanzados: Array[Node3D] = []
	charge_cooldown = 3.2 if current_phase >= 5 else 4.6
	is_blocking = false
	is_crouching_mode = false
	if cast_anim == "":
		cast_anim = "ss_casting_1" if (attack_cycle_idx % 2 == 0) else "ss_casting_2"
	play_action(cast_anim, 1.35 * BOSS_SPEED_SCALE_FACTOR, 1.25 / BOSS_SPEED_SCALE_FACTOR)

	var colores_disponibles: Array[String] = ["azul", "rojo", "amarillo", "verde"]
	var color_base: String = color_forzado.to_lower()
	if not (color_base in colores_disponibles):
		color_base = colores_disponibles[magic_circle_color_idx % colores_disponibles.size()]
		magic_circle_color_idx += 1

	var cantidad_circulos: int = cantidad_forzada if cantidad_forzada > 0 else _elegir_cantidad_circulos_por_fase()
	cantidad_circulos = clampi(cantidad_circulos, 1, 4)

	var usar_mismo_color: bool = (color_forzado != "") or (randf() < 0.45)
	var target_origin: Vector3 = _get_smart_target_pos() if player else global_position
	var intervalo_secuencia: float = (0.45 if current_phase >= 5 else 0.58) / BOSS_SPEED_SCALE_FACTOR

	for i in range(cantidad_circulos):
		var col_i: String = color_base
		if not usar_mismo_color:
			col_i = colores_disponibles[(magic_circle_color_idx + i) % colores_disponibles.size()]

		var delay_i: float = float(i) * intervalo_secuencia
		var c_node := _lanzar_circulo_magico_ataque(col_i, target_origin, 7.2, 2.0 / BOSS_SPEED_SCALE_FACTOR, delay_i)
		if c_node:
			circulos_lanzados.append(c_node)

	# En la ultima fase (Fase 5), tiene alta probabilidad (45%) de combinar la secuencia de circulos con la bateria de 5 espadas:
	if permitir_combo_fase5 and cantidad_forzada <= 0 and current_phase >= 5 and randf() < 0.45:
		_invocar_y_lanzar_espadas(-1, false)

	return circulos_lanzados


# Activa desde el pool pre-instanciado una instancia libre del circulo magico del color indicado sobre el suelo (0 lag):
func _lanzar_circulo_magico_ataque(color_id: String, origin: Vector3, diameter_meters: float = 7.2, duration_sec: float = 2.0, delay_aparicion: float = 0.0) -> Node3D:
	if not is_inside_tree():
		return null
	_asegurar_pools_efectos_magicos()

	var col_key: String = color_id.to_lower()
	if not _pool_circulos_magicos.has(col_key):
		col_key = "azul"

	var ground_pos: Vector3 = Vector3(origin.x, 0.05, origin.z)
	var world_3d := get_world_3d()
	if world_3d and world_3d.direct_space_state:
		var exclude: Array[RID] = [get_rid()]
		if player and is_instance_valid(player):
			exclude.append(player.get_rid())
		var query := PhysicsRayQueryParameters3D.create(origin + Vector3(0.0, 2.0, 0.0), origin + Vector3(0.0, -14.0, 0.0))
		query.exclude = exclude
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(query)
		if hit.has("position"):
			ground_pos = (hit["position"] as Vector3) + Vector3(0.0, 0.05, 0.0)

	var lista_pool: Array = _pool_circulos_magicos[col_key]
	var circulo_elegido: Node3D = null
	for cand in lista_pool:
		if is_instance_valid(cand) and not cand._playing:
			circulo_elegido = cand
			break
	if not circulo_elegido and not lista_pool.is_empty():
		circulo_elegido = lista_pool[0]

	if circulo_elegido and is_instance_valid(circulo_elegido):
		circulo_elegido.global_position = ground_pos
		circulo_elegido.configurar_y_lanzar(col_key, player, duration_sec, diameter_meters, delay_aparicion)
	return circulo_elegido


# Invoca de 1 a 5 espadas desde el pool pre-instanciado (con probabilidad creciente por fase y hasta las 5 espadas en Fase 5):
func _invocar_y_lanzar_espadas(cantidad_forzada: int = -1, permitir_combo_fase5: bool = true) -> Array[Node3D]:
	var espadas_creadas: Array[Node3D] = []
	if not is_inside_tree():
		return espadas_creadas
	_asegurar_pools_efectos_magicos()

	charge_cooldown = 3.2 if current_phase >= 5 else 4.8
	is_blocking = false
	is_crouching_mode = false

	var cantidad: int = cantidad_forzada if cantidad_forzada > 0 else _elegir_cantidad_espadas_por_fase()
	cantidad = clampi(cantidad, 1, mini(5, _pool_espadas_proyectil.size()))

	var cast_anim: String = "ss_casting_1" if (attack_cycle_idx % 2 == 0) else "ss_casting_2"
	play_action(cast_anim, 1.40 * BOSS_SPEED_SCALE_FACTOR, 1.15 / BOSS_SPEED_SCALE_FACTOR)

	var yaw: float = visuals.rotation.y if visuals else 0.0
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(fwd.z, 0.0, -fwd.x)

	for i in range(cantidad):
		var t_norm: float = 0.0 if cantidad == 1 else (float(i) / float(cantidad - 1)) * 2.0 - 1.0
		var lateral_offset: float = t_norm * 1.95
		var height_offset: float = 2.85 + (1.0 - absf(t_norm)) * 0.65
		var back_offset: float = -0.35 - absf(t_norm) * 0.25
		var spawn_pos: Vector3 = global_position + right * lateral_offset + Vector3(0.0, height_offset, 0.0) + fwd * back_offset

		var espada: Node3D = _pool_espadas_proyectil[i]
		if espada and is_instance_valid(espada):
			var delay_disparo: float = (0.32 + float(i) * 0.11) / BOSS_SPEED_SCALE_FACTOR
			espada.configurar_y_lanzar(self, player, spawn_pos, delay_disparo)
			espadas_creadas.append(espada)

	# En la ultima fase (Fase 5), tiene alta probabilidad (45%) de encadenar ademas la secuencia de los 4 circulos magicos:
	if permitir_combo_fase5 and cantidad_forzada <= 0 and current_phase >= 5 and randf() < 0.45:
		_cast_dark_magic(cast_anim, "", -1, false)

	return espadas_creadas

# Inicia la preparacion de la embestida y lanza la carrera:
func _start_charge() -> void:
	charge_windup = true
	charge_cooldown = 5.5
	charge_elapsed = 0.0
	is_crouching_mode = false
	velocity = Vector3.ZERO

	var target_pos: Vector3 = _get_smart_target_pos()
	charge_target = target_pos

	var windup_anim: String = "ss_power_up" if (current_phase == 4 and attack_cycle_idx % 2 == 0) else "grito_guerra"
	play_action(windup_anim, 1.85 * BOSS_SPEED_SCALE_FACTOR, 0.65 / BOSS_SPEED_SCALE_FACTOR)
	if player and player.has_method("shake_camera"):
		player.shake_camera(0.22, 0.30)

	if evolution_light:
		evolution_light.light_color = Color(1.0, 0.35, 0.1)
	var tween = create_tween()
	tween.tween_property(evolution_light, "light_energy", 4.0, 0.52 / BOSS_SPEED_SCALE_FACTOR)
	tween.tween_callback(Callable(self, "_launch_charge"))

# Dispara la carrera pesada hacia el jugador (con probabilidad de cubrirse con el escudo en nuevo_carrera_espada_escudo):
func _launch_charge() -> void:
	if current_health <= 0 or is_evolving or is_summoning_weapons:
		return
	charge_windup = false
	is_acting = false
	is_charging = true
	charge_elapsed = 0.0
	run_variant_idx += 1
	var run_anim: String = "correr"
	if has_weapons:
		if not has_shield:
			# Modo Solo Espada: usa exclusivamente las animaciones de carrera con espada:
			var charge_solo_pool: Array[String] = ["nuevo_carrera_espada_solo", "ss_run_1"]
			run_anim = charge_solo_pool[run_variant_idx % charge_solo_pool.size()]
			is_blocking = false
		elif current_phase >= 5:
			run_anim = "nuevo_carrera_espada_escudo"
			is_blocking = (randf() < _get_phase_block_probability())
		elif current_phase == 4:
			var charge_p4_pool: Array[String] = ["nuevo_carrera_espada_escudo", "ss_run_1"]
			run_anim = charge_p4_pool[run_variant_idx % charge_p4_pool.size()]
			is_blocking = (run_anim == "nuevo_carrera_espada_escudo" and randf() < _get_phase_block_probability())
		else:
			run_anim = "nuevo_carrera_espada_escudo" if (run_variant_idx % 2 == 0) else "ss_run_1"
			is_blocking = (run_anim == "nuevo_carrera_espada_escudo" and randf() < _get_phase_block_probability())

	_play_smooth(run_anim, _get_anim_motion_profile(run_anim)["spd"], 0.24)
	evolution_light.light_energy = 0.0

# Remate al finalizar la carrera de embestida al llegar junto al jugador:
func _slam_ground() -> void:
	is_charging = false
	is_blocking = false
	block_cooldown_timer = 0.45
	velocity = Vector3.ZERO
	var slam_anim: String = "golpe_cargado"
	var slam_dur: float = 1.35 / BOSS_SPEED_SCALE_FACTOR
	if not has_weapons:
		slam_anim = "ss_kick" if (attack_cycle_idx % 2 == 0) else "golpe_punio"
		slam_dur = 1.1 / BOSS_SPEED_SCALE_FACTOR
	elif current_phase == 5 and (attack_cycle_idx % 2 == 0):
		slam_anim = "nuevo_combo_espada"
		slam_dur = 2.45 / BOSS_SPEED_SCALE_FACTOR
	var prof: Dictionary = _get_anim_motion_profile(slam_anim)
	is_combo_moving = (prof.get("fwd", 0.0) > 0.0)
	play_action(slam_anim, prof.get("spd", 1.15 * BOSS_SPEED_SCALE_FACTOR), slam_dur)
	_trigger_shockwave()
	if player:
		if player.has_method("shake_camera"):
			player.shake_camera(0.50, 0.60)
		if player.has_method("on_boss_attack_impact") and global_position.distance_to(player.global_position) <= 5.2:
			player.on_boss_attack_impact(global_position, 19.0)

# Despliega el anillo de onda expansiva en el suelo mediante interpolacion (tween).
func _trigger_shockwave() -> void:
	if not shockwave_ring:
		return
	shockwave_ring.visible = true
	shockwave_ring.scale = Vector3(0.2, 0.2, 0.2)
	var mat = shockwave_ring.get_active_material(0)
	if mat is StandardMaterial3D:
		mat.albedo_color.a = 0.9

	var tw = create_tween()
	tw.tween_property(shockwave_ring, "scale", Vector3(16.0, 0.4, 16.0), 0.6)
	if mat is StandardMaterial3D:
		tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.6)
	tw.tween_callback(func(): shockwave_ring.visible = false)

# Instancia el circulo magico de fuego en 3D apoyado sobre la superficie del suelo:
func _spawn_fire_magic_circle(origin: Vector3, diameter_meters: float = 8.5, duration_sec: float = 1.8) -> void:
	var circle_scene: PackedScene = _get_fire_magic_circle_scene()
	if not is_inside_tree() or not circle_scene:
		return
	var container: Node = get_parent() if get_parent() else get_tree().current_scene
	if not container:
		return
	var fx := circle_scene.instantiate()
	if not fx:
		return

	var ground_pos: Vector3 = origin + Vector3(0.0, 0.05, 0.0)
	var world_3d := get_world_3d()
	if world_3d and world_3d.direct_space_state:
		var exclude: Array[RID] = [get_rid()]
		if player and is_instance_valid(player):
			exclude.append(player.get_rid())
		var query := PhysicsRayQueryParameters3D.create(origin + Vector3(0.0, 1.5, 0.0), origin + Vector3(0.0, -12.0, 0.0))
		query.exclude = exclude
		var hit: Dictionary = world_3d.direct_space_state.intersect_ray(query)
		if hit.has("position"):
			ground_pos = (hit["position"] as Vector3) + Vector3(0.0, 0.05, 0.0)

	container.add_child(fx)
	if fx is Node3D:
		(fx as Node3D).global_position = ground_pos
	if fx.has_method("play"):
		fx.play(duration_sec, diameter_meters)

# Reproduce una animacion de accion con mezcla suave (cross-fade) sin cortes bruscos ni interrupciones a medias:
func play_action(anim_name: String, speed_scale: float = 1.0, max_duration: float = -1.0, uninterruptible: bool = false) -> void:
	if anim_player and anim_player.has_animation(anim_name):
		is_acting = true
		is_uninterruptible = uninterruptible
		action_elapsed = 0.0
		current_action_name = anim_name
		_current_action_base_speed = speed_scale
		attack_hit_delivered = false
		attack_hits_delivered_mask = 0

		# Calcula la duracion fisica real de la animacion para garantizar que siempre se reproduzca completa:
		var anim_res: Animation = anim_player.get_animation(anim_name)
		var real_dur: float = 1.0
		if anim_res:
			real_dur = anim_res.length / max(0.05, speed_scale)

		# Nunca recorta una animacion por debajo de su duracion real:
		if max_duration <= 0.0 or max_duration < real_dur:
			action_max_time = real_dur + 0.12
		else:
			action_max_time = max_duration + 0.12

		var prof: Dictionary = _get_anim_motion_profile(anim_name)
		if abs(prof.get("fwd", 0.0)) < 0.05 and abs(prof.get("lat", 0.0)) < 0.05:
			velocity.x = 0.0
			velocity.z = 0.0
		if player:
			action_start_player_pos = player.global_position
		var blend_t: float = 0.20
		if anim_name.begins_with("ss_block") or anim_name.begins_with("ss_crouch_block") or anim_name.begins_with("ss_impact"):
			blend_t = 0.12
		elif bool(prof.get("heavy", false)):
			blend_t = 0.24
		else:
			blend_t = 0.16
		_play_smooth(anim_name, speed_scale, blend_t, true)

# Responde al evento de finalizacion de animaciones:
func _on_animation_finished(anim_name: String) -> void:
	if current_health <= 0:
		# Al terminar la unica animacion de derrota (ss_death_1.res), permanece en el suelo sin encadenar otra.
		is_acting = true
		velocity = Vector3.ZERO
		return

	var prev_action: String = anim_name
	_cancel_current_action()

	if is_evolving:
		return

	# Encadenamiento breve al invocar armas en Fase 3: invocar_armas -> desenvainar (ss_sheath_1).
	if prev_action == "invocar_armas":
		is_summoning_weapons = false
		play_action("ss_sheath_1", 1.35 * BOSS_SPEED_SCALE_FACTOR)
		return

	# Si es el baile de victoria, lo repite en bucle.
	if prev_action == "baile_victoria":
		if anim_player:
			_play_smooth("baile_victoria", BOSS_SPEED_SCALE_FACTOR, 0.18, true)
		return

	# Garantiza una breve pausa natural de recuperacion en guardia antes de encadenar el siguiente golpe:
	attack_timer = maxf(attack_timer, 0.42 / BOSS_SPEED_SCALE_FACTOR)
	idle_variant_idx += 1
	walk_variant_idx += 1
	run_variant_idx += 1
	if player and is_instance_valid(player) and global_position.distance_to(player.global_position) > (attack_range + 0.65):
		var to_p: Vector3 = player.global_position - global_position
		to_p.y = 0.0
		var move_dir: Vector3 = to_p.normalized() if to_p.length_squared() > 0.001 else Vector3.BACK
		var right_dir: Vector3 = Vector3(-move_dir.z, 0.0, move_dir.x)
		_process_coloso_movement(move_dir, right_dir, global_position.distance_to(player.global_position), 0.0, 0.0, 0.016)
	else:
		_play_phase_idle()

# Funcion receptora de danio cuando un disparo o golpe no fue bloqueado por el escudo:
func take_damage(amount: int, _hit_pos: Vector3 = Vector3.ZERO, _is_critical: bool = false) -> void:
	if not is_boss_summoned or is_evolving or is_summoning_weapons:
		return

	blocked_shots_streak = 0
	var prev_hp: int = current_health
	current_health = max(0, current_health - amount)
	var actual_dmg: int = prev_hp - current_health
	if actual_dmg > 0:
		ds_combo_damage += actual_dmg
		ds_combo_reset_timer = 1.8
		ds_trail_delay = 0.45

	hits_taken_since_react += 1
	_update_label()

	# Al agotarse la salud:
	if current_health <= 0:
		_die()
		return

	# Evaluacion Dinamica de Transiciones de Fase por Arbol de Comportamiento (Salud + Defensa):
	if _evaluar_transiciones_dinamicas_fase():
		return

	# Tras recibir golpes directos en Fases 3-5, si conserva el escudo evalua probabilisticamente si lo levanta para cubrirse:
	if current_phase >= 3 and has_weapons and has_shield and not is_charging and not is_jump_attacking and not is_combo_moving:
		if hits_taken_since_react >= 2 and not is_acting and block_cooldown_timer <= 0.0:
			hits_taken_since_react = 0
			if randf() < _get_phase_block_probability():
				is_blocking = true
				block_hold_timer = 0.52
				block_cooldown_timer = 0.65
				var blk_react: String = ("ss_crouch_block_1" if (attack_cycle_idx % 2 == 0) else "ss_crouch_block_2") if is_crouching_mode else ("ss_block_1" if (attack_cycle_idx % 2 == 0) else "ss_block_2")
				play_action(blk_react, 1.5 * _get_phase_speed_multiplier(), 0.42)
				return

	if current_phase >= 2 and hits_taken_since_react >= 3 and not is_acting and not is_charging and not is_jump_attacking:
		hits_taken_since_react = 0
		var imp_pool: Array[String] = ["ss_impact_1", "ss_impact_2", "ss_impact_3"]
		var imp_anim: String = imp_pool[(attack_cycle_idx + current_phase) % imp_pool.size()]
		play_action(imp_anim, 1.5 * _get_phase_speed_multiplier(), 0.42)

# Evaluacion Dinamica de Transiciones de Fase mediante el Arbol de Comportamiento:
# Analiza de forma heuristica y adaptativa las variables criticas de Salud y Defensa:
func _evaluar_transiciones_dinamicas_fase() -> bool:
	if is_evolving or is_summoning_weapons:
		return false
	# Si el jefe ya esta a mitad de un tajo/salto en tiempo real, deja que complete el golpe antes de cambiar de fase:
	if is_boss_striking() and action_elapsed > 0.05 and (action_elapsed / maxf(0.1, action_max_time)) < 0.78:
		return false
	var ia = _get_gestor_ia()
	ia.pizarra.actualizar(self, 0.016)

	# 1. Transicion a Fase 3 (Acorazado):
	if current_phase == 2:
		if current_health <= PHASE_3_THRESHOLD or ds_combo_damage >= 70:
			_enter_phase_3_tactical()
			return true

	# 2. Transicion a Fase 4 (Cazador Implacable):
	# Si la salud baja del umbral tradicional O SI EL ESCUDO SE ROMPIO PREMATURAMENTE
	# o el Indice de Vulnerabilidad combinada supera el 52%:
	elif current_phase == 3:
		if current_health <= PHASE_4_THRESHOLD or is_shield_broken or shield_health <= 0 or ia.pizarra.indice_vulnerabilidad >= 0.52:
			_enter_phase_4_relentless()
			return true

	# 3. Transicion a Fase 5 (Furia Berserker / Solo Espada):
	# Si la salud baja de 180 HP, O SI EL ESCUDO ESTA ROTO Y HP <= 250, o vulnerabilidad extrema >= 0.70:
	elif current_phase == 4:
		if current_health <= PHASE_5_THRESHOLD or (is_shield_broken and current_health <= 250) or ia.pizarra.indice_vulnerabilidad >= 0.70:
			_enter_phase_5_berserker()
			return true

	return false

# --- TRANSICION A FASE 3: CABALLERO ACORAZADO (Invoca espada y escudo y activa el Escudo Fisico Real) ---
func _enter_phase_3_tactical() -> void:
	_ensure_weapons_ready_sync()
	_cancel_current_action()
	is_charging = false
	current_phase = 3
	is_summoning_weapons = true
	velocity = Vector3.ZERO
	move_speed = 1.63
	attack_range = 3.3
	attack_cooldown = 1.95

	if player:
		var target_pos: Vector3 = Vector3(player.global_position.x, global_position.y, player.global_position.z)
		var look_dir: Vector3 = (target_pos - global_position).normalized()
		visuals.rotation.y = atan2(look_dir.x, look_dir.z)

	if ds_name_label:
		ds_name_label.text = "Gaius"
	if label_hp:
		label_hp.text = "GAIUS"
		label_hp.modulate = Color(1.0, 0.8, 0.1)

	play_action("invocar_armas", 1.35 * BOSS_SPEED_SCALE_FACTOR, 1.8 / BOSS_SPEED_SCALE_FACTOR, true)
	_spawn_fire_magic_circle(global_position, 8.8, 1.8 / BOSS_SPEED_SCALE_FACTOR)

	var tw = create_tween()
	tw.tween_interval(1.15 / BOSS_SPEED_SCALE_FACTOR)
	tw.tween_callback(Callable(self, "_materialize_weapons"))

# Hace aparecer la espada y el escudo (con su barra de vida de escudo) y habilita el colisionador fisico del escudo:
func _materialize_weapons() -> void:
	_ensure_weapons_ready_sync()
	if sword_node and is_instance_valid(sword_node):
		sword_node.visible = true
	if not is_shield_broken:
		shield_health = shield_max_health
		has_shield = true
		ds_shield_ratio = 1.0
		ds_shield_trail_ratio = 1.0
		if shield_node and is_instance_valid(shield_node):
			shield_node.visible = true
		if shield_collision_shape and is_instance_valid(shield_collision_shape):
			shield_collision_shape.set_deferred("disabled", false)
	else:
		has_shield = false
		if shield_node and is_instance_valid(shield_node):
			shield_node.visible = false
		if shield_collision_shape and is_instance_valid(shield_collision_shape):
			shield_collision_shape.set_deferred("disabled", true)
	has_weapons = true
	is_summoning_weapons = false
	_sync_sword_grip_state()

	if evolution_light:
		evolution_light.light_color = Color(1.0, 0.35, 0.1)
		evolution_light.light_energy = 5.0
		var tw_light = create_tween()
		tw_light.tween_property(evolution_light, "light_energy", 0.0, 0.8)

	_trigger_shockwave()
	if player and player.has_method("shake_camera"):
		player.shake_camera(0.45, 0.60)

	_update_label()

# --- TRANSICION A FASE 4: CAZADOR IMPLACABLE (IA Predictiva, Parry + Contraataque y Hechiceria) ---
func _enter_phase_4_relentless() -> void:
	_cancel_current_action()
	is_charging = false
	if not has_weapons:
		_materialize_weapons()
	current_phase = 4
	is_crouching_mode = false
	move_speed = 1.78
	attack_range = 3.5
	attack_cooldown = 1.73
	velocity = Vector3.ZERO

	play_action("ss_power_up", 1.5 * BOSS_SPEED_SCALE_FACTOR, 1.05 / BOSS_SPEED_SCALE_FACTOR)
	_spawn_fire_magic_circle(global_position, 9.68, 1.8)
	_trigger_shockwave()
	if player and player.has_method("shake_camera"):
		player.shake_camera(0.48, 0.60)
	_update_label()

# --- TRANSICION A FASE 5: FURIA BERSERKER (IA Maestra: Prediccion Total, Escudo en Carrera y Ataques Supremos) ---
func _enter_phase_5_berserker() -> void:
	_cancel_current_action()
	is_charging = false
	if not has_weapons:
		_materialize_weapons()
	current_phase = 5
	is_crouching_mode = false
	move_speed = 1.97
	attack_range = 3.6
	attack_cooldown = 1.52
	charge_cooldown = 1.95
	velocity = Vector3.ZERO

	play_action("ss_sheath_2", 1.45 * BOSS_SPEED_SCALE_FACTOR, 0.70 / BOSS_SPEED_SCALE_FACTOR)
	_spawn_fire_magic_circle(global_position, 10.65, 1.8)
	_trigger_shockwave()
	if player and player.has_method("shake_camera"):
		player.shake_camera(0.55, 0.70)
	_start_final_phase_music_loop()
	_update_label()

# Inicia la invocacion cinematica de Gaius desde el circulo rojo interactuable.
func trigger_summon() -> void:
	if is_boss_summoned or is_evolving:
		return
	_cancel_current_action()
	is_evolving = true
	is_acting = true
	is_uninterruptible = true
	velocity = Vector3.ZERO

	if summon_prompt_panel:
		summon_prompt_panel.visible = false

	var circle_pos: Vector3 = summon_circle_root.global_position if (summon_circle_root and is_instance_valid(summon_circle_root)) else _get_summon_circle_ground_pos()
	_spawn_fire_magic_circle(circle_pos, SUMMON_CIRCLE_DIAMETER, 1.9)

	if player and player.has_method("shake_camera"):
		player.shake_camera(0.22, 1.1)

	if evolution_light:
		evolution_light.light_color = Color(1.0, 0.25, 0.1)
	var tween = create_tween()
	if evolution_light:
		tween.tween_property(evolution_light, "light_energy", 10.0, 0.85)
	else:
		tween.tween_interval(0.85)
	if summon_circle_root and is_instance_valid(summon_circle_root):
		tween.parallel().tween_property(summon_circle_root, "scale", summon_circle_root.scale * 1.18, 0.85)
	tween.tween_callback(Callable(self, "_finish_summoning_boss"))

func _start_evolution() -> void:
	trigger_summon()

# Culmina la invocacion: retira el circulo interactuable, activa colision y muestra a Gaius listo para combatir.
func _finish_summoning_boss() -> void:
	_ensure_soldier_ready_sync()
	if summon_circle_root and is_instance_valid(summon_circle_root):
		summon_circle_root.queue_free()
		summon_circle_root = null
	if summon_prompt_panel:
		summon_prompt_panel.visible = false
	if body_collision_shape:
		body_collision_shape.disabled = false
	if soldier_model:
		soldier_model.visible = true
	if player and visuals:
		var target_pos: Vector3 = Vector3(player.global_position.x, global_position.y, player.global_position.z)
		var look_dir: Vector3 = (target_pos - global_position).normalized()
		if look_dir.length_squared() > 0.001:
			visuals.rotation.y = atan2(look_dir.x, look_dir.z)

	has_weapons = false
	has_shield = false
	is_shield_broken = false
	shield_health = shield_max_health
	ds_shield_ratio = 1.0
	ds_shield_trail_ratio = 1.0
	is_summoning_weapons = false
	is_crouching_mode = false
	_sync_sword_grip_state()
	if sword_node and is_instance_valid(sword_node):
		sword_node.visible = false
	if shield_node and is_instance_valid(shield_node):
		shield_node.visible = false
	if shield_collision_shape and is_instance_valid(shield_collision_shape):
		shield_collision_shape.disabled = true
		shield_collision_shape.set_deferred("disabled", true)

	if evolution_burst:
		evolution_burst.restart()
	_trigger_shockwave()
	if player and player.has_method("shake_camera"):
		player.shake_camera(0.55, 0.85)

	anim_player = anim_player_soldier
	is_boss_summoned = true
	current_phase = 2
	max_health = COLOSO_MAX_HP
	current_health = COLOSO_MAX_HP
	ds_hp_ratio = 1.0
	ds_trail_ratio = 1.0
	ds_combo_damage = 0
	if ds_damage_label:
		ds_damage_label.text = ""
	if ds_bar_root:
		ds_bar_root.visible = true
	move_speed = 1.53
	attack_range = 3.1
	attack_cooldown = 2.09

	if evolution_light:
		var tween = create_tween()
		tween.tween_property(evolution_light, "light_energy", 0.0, 0.8)

	is_evolving = false
	_cancel_current_action()
	_update_label()
	if anim_player and anim_player.has_animation("grito_guerra"):
		play_action("grito_guerra", 1.5 * BOSS_SPEED_SCALE_FACTOR, 1.05 / BOSS_SPEED_SCALE_FACTOR)

func _finish_evolution() -> void:
	_finish_summoning_boss()

# Actualiza la barra de vida inferior estilo Dark Souls (y mantiene sincronizado el nodo Label3D para el editor):
func _update_label() -> void:
	# 1. Actualizacion de la barra de salud inferior estilo Dark Souls:
	if ds_bar_root:
		ds_hp_ratio = clamp(float(current_health) / float(max(1, max_health)), 0.0, 1.0)
		if ds_hp_fill:
			ds_hp_fill.anchor_right = ds_hp_ratio
		if ds_trail_ratio < ds_hp_ratio:
			ds_trail_ratio = ds_hp_ratio
			if ds_trail_fill:
				ds_trail_fill.anchor_right = ds_trail_ratio

		# Restaura el borde de piedra/bronce cuando no esta destellando por bloqueo de escudo:
		if ds_frame_style and shield_flash_timer <= 0.0:
			ds_frame_style.border_color = Color(0.46, 0.40, 0.30, 0.95)
		if ds_damage_label and shield_flash_timer <= 0.0 and ds_combo_reset_timer <= 0.0:
			ds_damage_label.text = ""

		# Muestra las marcas de umbral en las fases del Coloso (Fases 2 a 5):
		for tick in ds_phase_ticks:
			if is_instance_valid(tick):
				tick.visible = (current_phase >= 2)

		# Actualiza la Barra de Vida del Escudo:
		if ds_shield_root:
			if has_weapons and (has_shield or shield_broken_banner_timer > 0.0) and current_health > 0:
				ds_shield_root.visible = true
				ds_shield_ratio = clamp(float(shield_health) / float(max(1, shield_max_health)), 0.0, 1.0)
				if ds_shield_fill:
					ds_shield_fill.anchor_right = ds_shield_ratio
				if ds_shield_trail_ratio < ds_shield_ratio:
					ds_shield_trail_ratio = ds_shield_ratio
					if ds_shield_trail_fill:
						ds_shield_trail_fill.anchor_right = ds_shield_trail_ratio
				if ds_shield_label:
					if has_shield and shield_health > 0:
						ds_shield_label.text = "ESCUDO: %d / %d" % [shield_health, shield_max_health]
						ds_shield_label.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0, 1.0))
					else:
						ds_shield_label.text = "ESCUDO DESTRUIDO — SOLO ESPADA"
						ds_shield_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.22, 1.0))
			else:
				ds_shield_root.visible = false

		if ds_name_label:
			ds_name_label.text = "Gaius"

	# 2. Mantiene actualizado el texto de Label3D por compatibilidad (oculto en partida):
	if label_hp and not is_evolving and not is_summoning_weapons:
		var bars: int = int(ceil(float(current_health) / float(max_health) * 10.0))
		var bar_str: String = ""
		for i in range(10):
			bar_str += "█" if i < bars else "░"

		var title_3d: String = "GAIUS"
		label_hp.text = "%s\n[%s] %d / %d HP" % [title_3d, bar_str, current_health, max_health]
		match current_phase:
			1:
				label_hp.modulate = Color(1.0, 0.35, 0.35)
			2:
				label_hp.modulate = Color(1.0, 0.6, 0.2)
			3:
				label_hp.modulate = Color(1.0, 0.8, 0.15)
			4:
				label_hp.modulate = Color(0.95, 0.3, 0.15)
			5:
				label_hp.modulate = Color(0.95, 0.1, 0.25)

# Secuencia final de muerte al ser derrotado el jefe: reproduce exclusivamente ss_death_1.res (donde se tira al suelo).
func _die() -> void:
	if is_defeated:
		return
	is_defeated = true
	_cancel_current_action()
	_play_defeat_music_crescendo()
	is_acting = true
	is_uninterruptible = true
	is_charging = false
	velocity = Vector3.ZERO
	if shield_collision_shape and is_instance_valid(shield_collision_shape):
		shield_collision_shape.set_deferred("disabled", true)
	if label_hp:
		label_hp.text = "JEFE DERROTADO"
		label_hp.modulate = Color(1.0, 0.85, 0.2)

	# Desvanece la barra inferior tras vaciarse y muestra el cartel estilo Dark Souls ("JEFE DERROTADO"):
	if ds_hp_fill:
		ds_hp_fill.anchor_right = 0.0
	if ds_bar_root:
		var tw_bar = create_tween()
		tw_bar.tween_interval(1.2)
		tw_bar.tween_property(ds_bar_root, "modulate:a", 0.0, 1.0)
	if ds_victory_banner:
		ds_victory_banner.visible = true
		var tw_vic = create_tween()
		tw_vic.tween_property(ds_victory_banner, "modulate:a", 1.0, 0.8)
		tw_vic.tween_interval(3.0)
		tw_vic.tween_property(ds_victory_banner, "modulate:a", 0.0, 1.2)

	if anim_player and anim_player.has_animation("derrota"):
		_play_smooth("derrota", BOSS_SPEED_SCALE_FACTOR, 0.18, true)

# Teletransporta al jefe de regreso a su ubicacion inicial en caso de caida accidental al vacio:
func _teleport_boss_to_initial_position() -> void:
	if initial_spawn_position != Vector3.ZERO:
		global_position = initial_spawn_position + Vector3(0.0, 0.25, 0.0)
	else:
		global_position = Vector3(1.8, 2.5, -0.6)
	velocity = Vector3.ZERO
	is_charging = false
	is_jump_attacking = false
	is_acting = false
	is_uninterruptible = false


# Devuelve una instantanea serializable del estado del jefe para el sistema de guardado/carga:
func obtener_estado_guardado() -> Dictionary:
	return {
		"is_boss_summoned": is_boss_summoned,
		"current_phase": current_phase,
		"current_health": current_health,
		"shield_health": shield_health,
		"is_shield_broken": is_shield_broken,
		"has_weapons": has_weapons,
		"has_shield": has_shield,
		"pos": global_position,
		"rot_y": visuals.rotation.y if visuals else 0.0,
	}


# Restaura por completo el estado visual, fisico, HUD y fase del jefe desde una instantanea guardada:
func aplicar_estado_guardado(datos: Dictionary) -> void:
	_cancel_current_action()
	is_defeated = false
	is_evolving = false
	is_summoning_weapons = false
	is_charging = false
	is_jump_attacking = false
	is_crouching_mode = false
	shield_broken_banner_timer = 0.0
	velocity = Vector3.ZERO

	if not bool(datos.get("is_boss_summoned", false)):
		_stop_final_phase_music()
		is_boss_summoned = false
		current_phase = 2
		max_health = COLOSO_MAX_HP
		current_health = COLOSO_MAX_HP
		has_weapons = false
		has_shield = false
		is_shield_broken = false
		shield_health = shield_max_health
		ds_hp_ratio = 1.0
		ds_trail_ratio = 1.0
		ds_shield_ratio = 1.0
		ds_shield_trail_ratio = 1.0
		if soldier_model and is_instance_valid(soldier_model):
			soldier_model.visible = false
		if sword_node and is_instance_valid(sword_node):
			sword_node.visible = false
		if shield_node and is_instance_valid(shield_node):
			shield_node.visible = false
		if body_collision_shape and is_instance_valid(body_collision_shape):
			body_collision_shape.disabled = true
			body_collision_shape.set_deferred("disabled", true)
		if shield_collision_shape and is_instance_valid(shield_collision_shape):
			shield_collision_shape.disabled = true
			shield_collision_shape.set_deferred("disabled", true)
		if ds_bar_root:
			ds_bar_root.visible = false
		if initial_spawn_position != Vector3.ZERO:
			global_position = initial_spawn_position
		_sync_sword_grip_state()
		_setup_summon_circle()
		_update_label()
		return

	_ensure_soldier_ready_sync()
	_ensure_weapons_ready_sync()
	if summon_circle_root and is_instance_valid(summon_circle_root):
		summon_circle_root.queue_free()
		summon_circle_root = null
	if summon_prompt_panel:
		summon_prompt_panel.visible = false

	if body_collision_shape and is_instance_valid(body_collision_shape):
		body_collision_shape.disabled = false
		body_collision_shape.set_deferred("disabled", false)
	if soldier_model and is_instance_valid(soldier_model):
		soldier_model.visible = true

	anim_player = anim_player_soldier
	is_boss_summoned = true

	if datos.has("pos") and datos["pos"] is Vector3:
		global_position = datos["pos"]
	if visuals and datos.has("rot_y"):
		visuals.rotation.y = float(datos["rot_y"])

	current_phase = clampi(int(datos.get("current_phase", 2)), 2, 5)
	max_health = COLOSO_MAX_HP
	current_health = clampi(int(datos.get("current_health", COLOSO_MAX_HP)), 1, COLOSO_MAX_HP)
	ds_hp_ratio = float(current_health) / float(max(1, max_health))
	ds_trail_ratio = ds_hp_ratio
	ds_combo_damage = 0
	if ds_damage_label:
		ds_damage_label.text = ""
	if ds_bar_root:
		ds_bar_root.visible = true
		ds_bar_root.modulate.a = 1.0

	match current_phase:
		2:
			move_speed = 1.53
			attack_range = 3.1
			attack_cooldown = 2.09
		3:
			move_speed = 1.63
			attack_range = 3.3
			attack_cooldown = 1.95
		4:
			move_speed = 1.78
			attack_range = 3.5
			attack_cooldown = 1.73
		5:
			move_speed = 1.97
			attack_range = 3.6
			attack_cooldown = 1.52
			charge_cooldown = 1.95

	var wants_weapons: bool = (current_phase >= 3) or bool(datos.get("has_weapons", false))
	is_shield_broken = bool(datos.get("is_shield_broken", false))
	shield_health = clampi(int(datos.get("shield_health", shield_max_health)), 0, shield_max_health)

	if wants_weapons:
		has_weapons = true
		if sword_node and is_instance_valid(sword_node):
			sword_node.visible = true
		if not is_shield_broken and shield_health > 0:
			has_shield = true
			ds_shield_ratio = float(shield_health) / float(max(1, shield_max_health))
			ds_shield_trail_ratio = ds_shield_ratio
			if shield_node and is_instance_valid(shield_node):
				shield_node.visible = true
			if shield_collision_shape and is_instance_valid(shield_collision_shape):
				shield_collision_shape.disabled = false
				shield_collision_shape.set_deferred("disabled", false)
		else:
			has_shield = false
			ds_shield_ratio = 0.0
			ds_shield_trail_ratio = 0.0
			if shield_node and is_instance_valid(shield_node):
				shield_node.visible = false
			if shield_collision_shape and is_instance_valid(shield_collision_shape):
				shield_collision_shape.disabled = true
				shield_collision_shape.set_deferred("disabled", true)
	else:
		has_weapons = false
		has_shield = false
		if sword_node and is_instance_valid(sword_node):
			sword_node.visible = false
		if shield_node and is_instance_valid(shield_node):
			shield_node.visible = false
		if shield_collision_shape and is_instance_valid(shield_collision_shape):
			shield_collision_shape.disabled = true
			shield_collision_shape.set_deferred("disabled", true)

	attack_timer = 0.85
	_sync_sword_grip_state()
	if current_phase == 5:
		_start_final_phase_music_loop()
	else:
		_stop_final_phase_music()
	_update_label()
	_play_phase_idle()


func _ensure_final_music_player() -> AudioStreamPlayer:
	if _final_music_player == null or not is_instance_valid(_final_music_player):
		_final_music_player = AudioStreamPlayer.new()
		_final_music_player.name = "MusicaFaseFinal"
		_final_music_player.bus = &"Master"
		_final_music_player.process_mode = Node.PROCESS_MODE_INHERIT
		add_child(_final_music_player)
	if _final_music_stream == null:
		var loaded := ResourceLoader.load(FINAL_PHASE_MUSIC_PATH)
		if loaded is AudioStreamMP3:
			_final_music_stream = (loaded as AudioStreamMP3).duplicate() as AudioStreamMP3
	if _final_music_stream != null and _final_music_player.stream != _final_music_stream:
		_final_music_player.stream = _final_music_stream
	return _final_music_player


func _cancel_final_music_tween() -> void:
	if _final_music_tween != null and is_instance_valid(_final_music_tween):
		_final_music_tween.kill()
	_final_music_tween = null


func _start_final_phase_music_loop() -> void:
	var player_audio := _ensure_final_music_player()
	if _final_music_stream == null:
		return
	_cancel_final_music_tween()
	var already_looping: bool = player_audio.playing and _final_music_stream.loop
	_final_music_stream.loop = true
	if not already_looping:
		player_audio.stop()
		player_audio.volume_db = -14.0
		player_audio.play(0.0)
	_final_music_tween = create_tween()
	_final_music_tween.tween_property(player_audio, "volume_db", -2.0, 1.2)


func _play_defeat_music_crescendo() -> void:
	var player_audio := _ensure_final_music_player()
	if _final_music_stream == null:
		return
	_cancel_final_music_tween()
	player_audio.stop()
	_final_music_stream.loop = false
	player_audio.volume_db = -20.0
	player_audio.play(0.0)
	_final_music_tween = create_tween()
	_final_music_tween.tween_property(player_audio, "volume_db", 1.5, 18.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_final_phase_music() -> void:
	_cancel_final_music_tween()
	if _final_music_player != null and is_instance_valid(_final_music_player):
		_final_music_player.stop()
