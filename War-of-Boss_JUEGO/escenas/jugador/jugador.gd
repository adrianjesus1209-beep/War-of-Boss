extends CharacterBody3D

# Controlador principal del protagonista Soldado/Caballero en tercera persona:
# gestiona movimiento armado, salto con fases limpias, esquiva (Roll), bloqueo sostenido
# con escudo, combo de 3 ataques con espada y camara dinamica de seguimiento al objetivo
# adaptada de war-of-boss/scripts/camara.gd.

@export var walk_speed: float = 5.83
@export var sprint_speed: float = 9.35
@export var jump_velocity: float = 4.6
@export var acceleration: float = 11.0
@export var mouse_sensitivity: float = 0.003
@export var rotation_speed: float = 10.5
@export var roll_fallback_speed: float = 10.2
@export var fall_limit_y: float = -12.0
@export var respawn_safety_offset: Vector3 = Vector3(0.0, 0.25, 0.0)

# Parametros de la camara interna original (war-of-boss/scripts/camara.gd):
@export var cam_follow_speed: float = 15.0
@export var cam_rotation_speed: float = 10.0
@export var cam_distance_behind: float = 4.0
@export var cam_height_offset: float = 2.0

signal fell_into_abyss(respawn_pos: Vector3)

const SWORD_SCENE: PackedScene = preload("res://escenas/jugador/espada_jugador.tscn")
const SHIELD_SCENE: PackedScene = preload("res://escenas/jugador/escudo_jugador.tscn")

# Animaciones pulidas de combate, defensa, locomocion, salto y esquiva:
const ANIM_IDLE_ARMADO: Animation = preload("res://modelos/jugador/animaciones/idle_armado.anim")
const ANIM_ATAQUE_A: Animation = preload("res://modelos/jugador/animaciones/ataque_A.anim")
const ANIM_ATAQUE_A_REC: Animation = preload("res://modelos/jugador/animaciones/ataque_A_rec.anim")
const ANIM_ATAQUE_B: Animation = preload("res://modelos/jugador/animaciones/ataque_B.anim")
const ANIM_ATAQUE_B_REC: Animation = preload("res://modelos/jugador/animaciones/ataque_B_rec.anim")
const ANIM_ATAQUE_C: Animation = preload("res://modelos/jugador/animaciones/ataque_C.anim")

const ANIM_DEFENSA_SUBIR: Animation = preload("res://modelos/jugador/animaciones/defensa_subir.anim")
const ANIM_DEFENSA_MANTENER: Animation = preload("res://modelos/jugador/animaciones/defensa_mantener.anim")
const ANIM_DEFENSA_CAMINAR: Animation = preload("res://modelos/jugador/animaciones/defensa_caminar.anim")
const ANIM_DEFENSA_BAJAR: Animation = preload("res://modelos/jugador/animaciones/defensa_bajar.anim")

const ANIM_CAMINAR_ARMADO: Animation = preload("res://modelos/jugador/animaciones/caminar_armado.anim")
const ANIM_CORRER_ARMADO: Animation = preload("res://modelos/jugador/animaciones/correr_armado.anim")

const ANIM_SALTO_INICIO: Animation = preload("res://modelos/jugador/animaciones/salto_inicio.anim")
const ANIM_SALTO_AIRE: Animation = preload("res://modelos/jugador/animaciones/salto_aire.anim")
const ANIM_SALTO_ATERRIZAJE: Animation = preload("res://modelos/jugador/animaciones/salto_aterrizaje.anim")

const ANIM_RODAR_ARMADO: Animation = preload("res://modelos/jugador/animaciones/rodar_armado.anim")

const SWORD_BONE_ATTACHMENT_XFORM := Transform3D(
	Vector3(-0.3428377, 0.6302349, -0.69661),
	Vector3(-0.63038766, -0.7041395, -0.326801),
	Vector3(-0.6964721, 0.3270949, 0.6386979),
	Vector3(-0.23526579, 0.96749216, -0.49425977)
)
const SWORD_IN_HAND_XFORM := Transform3D(
	Vector3(-1.0274131, 0.41846222, 1.0096081),
	Vector3(-1.082783, -0.5778236, -0.86238045),
	Vector3(0.14833415, -1.3194726, 0.69784373),
	Vector3(0.38387245, 0.3316826, 0.32993644)
)
const SHIELD_BONE_ATTACHMENT_XFORM := Transform3D(
	Vector3(-0.6243342, -0.5621834, -0.54236156),
	Vector3(-0.104788445, -0.6277553, 0.77132446),
	Vector3(-0.7740963, 0.5383979, 0.33301908),
	Vector3(0.3241859, 0.87459105, 0.3343573)
)
const SHIELD_IN_HAND_XFORM := Transform3D(
	Vector3(-0.97636944, 0.22872764, -0.65907985),
	Vector3(-0.57655066, 0.3737543, 0.9838176),
	Vector3(0.39280018, 1.1171354, -0.19420765),
	Vector3(-0.07053709, -0.025842309, -0.0022810698)
)

const ATTACK_DAMAGES: Dictionary = {
	1: 22,
	2: 26,
	3: 38,
}
const SOLDIER_ANIM_SPEED_SCALE: float = 1.21
const SPACE_DOUBLE_TAP_WINDOW: float = 0.22
const ROLL_DISTANCE_MULTIPLIER: float = 1.38

var initial_spawn_position: Vector3 = Vector3.ZERO
var initial_spawn_rotation_y: float = 0.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var visuals: Node3D = $Visuals
@onready var modelo_soldado: Node3D = $Visuals/ModeloSoldado
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D

var skeleton: Skeleton3D = null
var anim_player: AnimationPlayer = null
var anim_tree: AnimationTree = null
var state_machine: AnimationNodeStateMachinePlayback = null
var sword_instance: Node3D = null
var sword_hitbox: Area3D = null
var shield_instance: Node3D = null

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var shake_intensity: float = 0.0
var shake_timer: float = 0.0

# Estado de combate, combo, defensa y esquiva:
var is_blocking: bool = false
var block_active_timer: float = 0.0
var is_dodging: bool = false
var dodge_timer: float = 0.0
var dodge_cooldown: float = 0.0
var dodge_dir: Vector3 = Vector3.FORWARD
var _space_double_tap_timer: float = 0.0
var _pending_single_jump: bool = false

var combo_step: int = 0
var attack_state_elapsed: float = 0.0
var _last_tracked_node: StringName = &""
var _swing_hit_ids: Dictionary = {}
var _last_attack_input_msec: int = 0

# Empuje (Knockback) ante golpes bloqueados o circulos magicos del jefe:
var knockback_velocity: Vector3 = Vector3.ZERO
var knockback_timer: float = 0.0
var knockback_cooldown: float = 0.0
var ultimo_efecto_circulo: String = ""

var _was_in_air: bool = false
var _air_time: float = 0.0
var _land_lock_timer: float = 0.0
var _last_cam_dir_to_enemy: Vector3 = Vector3.FORWARD
var _cam_yaw: float = 0.0
var _cam_pitch: float = deg_to_rad(-14.0)


func _ready() -> void:
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_setup_knight_rig_and_animations()

	initial_spawn_position = global_position
	if visuals:
		initial_spawn_rotation_y = visuals.rotation.y

	if spring_arm:
		var cam_sphere := SphereShape3D.new()
		cam_sphere.radius = 0.24
		spring_arm.shape = cam_sphere
		spring_arm.spring_length = cam_distance_behind
		spring_arm.margin = 0.25
		spring_arm.collision_mask = 1
		spring_arm.add_excluded_object(get_rid())
		var boss_body := get_tree().get_first_node_in_group("boss") as CollisionObject3D if get_tree() else null
		if boss_body:
			spring_arm.add_excluded_object(boss_body.get_rid())

	if camera_pivot:
		camera_pivot.top_level = true
		call_deferred("_snap_tracking_camera_immediate")


func _snap_tracking_camera_immediate() -> void:
	if not camera_pivot or not is_inside_tree():
		return
	var boss_node := get_tree().get_first_node_in_group("boss") as Node3D if get_tree() else null
	if boss_node and is_instance_valid(boss_node):
		var diff := Vector3(boss_node.global_position.x - global_position.x, 0.0, boss_node.global_position.z - global_position.z)
		if diff.length_squared() > 0.01:
			_last_cam_dir_to_enemy = diff.normalized()
			_cam_yaw = atan2(-_last_cam_dir_to_enemy.x, -_last_cam_dir_to_enemy.z)
	_cam_pitch = deg_to_rad(-14.0)
	camera_pivot.global_position = global_position + Vector3(0.0, 1.65, 0.0)
	camera_pivot.global_rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)


func _get_camera_focus_point(boss_node: Node3D) -> Vector3:
	var focus_y: float = 1.0
	if "is_boss_summoned" in boss_node and bool(boss_node.get("is_boss_summoned")):
		focus_y = clampf(boss_node.global_position.y + 1.15, 0.85, 4.2)
	else:
		focus_y = maxf(1.0, boss_node.global_position.y + 0.9)
	return Vector3(boss_node.global_position.x, focus_y, boss_node.global_position.z)


func _process(delta: float) -> void:
	_update_tracking_camera(delta)


func _update_tracking_camera(delta: float) -> void:
	if not camera_pivot or not is_inside_tree():
		return
	var target_pivot_pos: Vector3 = global_position + Vector3(0.0, 1.65, 0.0)
	camera_pivot.global_position = camera_pivot.global_position.lerp(target_pivot_pos, clampf(cam_follow_speed * delta, 0.0, 1.0))
	camera_pivot.global_rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)


func _setup_knight_rig_and_animations() -> void:
	if not modelo_soldado:
		return

	skeleton = modelo_soldado.find_child("Skeleton3D", true, false) as Skeleton3D
	anim_player = modelo_soldado.find_child("AnimationPlayer", true, false) as AnimationPlayer

	if skeleton:
		var hand_r_idx: int = skeleton.find_bone("hand_r")
		if hand_r_idx >= 0:
			var attach_r := BoneAttachment3D.new()
			attach_r.name = "ArmAttachmentR"
			attach_r.bone_name = "hand_r"
			attach_r.bone_idx = hand_r_idx
			attach_r.transform = SWORD_BONE_ATTACHMENT_XFORM
			skeleton.add_child(attach_r)
			sword_instance = SWORD_SCENE.instantiate() as Node3D
			if sword_instance:
				sword_instance.name = "EspadaJugador"
				sword_instance.transform = SWORD_IN_HAND_XFORM
				sword_instance.scale *= 0.84
				attach_r.add_child(sword_instance)
				sword_hitbox = sword_instance.get_node_or_null("Hitbox") as Area3D
				if sword_hitbox:
					sword_hitbox.monitoring = false
					sword_hitbox.monitorable = false

		var hand_l_idx: int = skeleton.find_bone("hand_l")
		if hand_l_idx >= 0:
			var attach_l := BoneAttachment3D.new()
			attach_l.name = "ArmAttachmentL"
			attach_l.bone_name = "hand_l"
			attach_l.bone_idx = hand_l_idx
			attach_l.transform = SHIELD_BONE_ATTACHMENT_XFORM
			skeleton.add_child(attach_l)
			shield_instance = SHIELD_SCENE.instantiate() as Node3D
			if shield_instance:
				shield_instance.name = "EscudoJugador"
				shield_instance.transform = SHIELD_IN_HAND_XFORM
				shield_instance.scale *= 0.90
				attach_l.add_child(shield_instance)

	if not anim_player:
		return

	# Registra libreria "personaje" con todos los clips cocinados sin costuras:
	var lib_name: StringName = &"personaje"
	var combat_lib := AnimationLibrary.new()
	var custom_clips: Dictionary = {
		&"idle_armado": [ANIM_IDLE_ARMADO, true],
		&"ataque_A": [ANIM_ATAQUE_A, false],
		&"ataque_A_rec": [ANIM_ATAQUE_A_REC, false],
		&"ataque_B": [ANIM_ATAQUE_B, false],
		&"ataque_B_rec": [ANIM_ATAQUE_B_REC, false],
		&"ataque_C": [ANIM_ATAQUE_C, false],
		&"defensa_subir": [ANIM_DEFENSA_SUBIR, false],
		&"defensa_mantener": [ANIM_DEFENSA_MANTENER, true],
		&"defensa_caminar": [ANIM_DEFENSA_CAMINAR, true],
		&"defensa_bajar": [ANIM_DEFENSA_BAJAR, false],
		&"caminar_armado": [ANIM_CAMINAR_ARMADO, true],
		&"correr_armado": [ANIM_CORRER_ARMADO, true],
		&"salto_inicio": [ANIM_SALTO_INICIO, false],
		&"salto_aire": [ANIM_SALTO_AIRE, true],
		&"salto_aterrizaje": [ANIM_SALTO_ATERRIZAJE, false],
		&"rodar_armado": [ANIM_RODAR_ARMADO, false],
	}
	for clip_name: StringName in custom_clips.keys():
		var entry: Array = custom_clips[clip_name]
		var src_anim: Animation = entry[0] as Animation
		var should_loop: bool = bool(entry[1])
		if src_anim:
			var anim_copy := src_anim.duplicate() as Animation
			anim_copy.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE
			combat_lib.add_animation(clip_name, anim_copy)

	if anim_player.has_animation_library(lib_name):
		anim_player.remove_animation_library(lib_name)
	anim_player.add_animation_library(lib_name, combat_lib)

	# Asegura loop continuo tambien en el Sword_Idle original:
	var idle_name: StringName = _resolve_anim_name(&"Sword_Idle", &"Idle")
	if anim_player.has_animation(idle_name):
		anim_player.get_animation(idle_name).loop_mode = Animation.LOOP_LINEAR

	# Construye AnimationTree y StateMachine limpia:
	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	anim_tree.root_motion_track = NodePath("Armature/Skeleton3D:root")

	var sm := AnimationNodeStateMachine.new()

	# 1. Locomocion armada (0.0 idle_armado, 0.5 caminar_armado, 1.0 correr_armado):
	var move_bs := AnimationNodeBlendSpace1D.new()
	move_bs.min_space = 0.0
	move_bs.max_space = 1.0
	move_bs.add_blend_point(_make_anim_node(&"personaje/idle_armado"), 0.0, -1, &"IdleArmado")
	move_bs.add_blend_point(_make_anim_node(&"personaje/caminar_armado"), 0.5, -1, &"CaminarArmado")
	move_bs.add_blend_point(_make_anim_node(&"personaje/correr_armado"), 1.0, -1, &"CorrerArmado")
	sm.add_node(&"Movement", move_bs, Vector2(200, 120))

	# 2. Combo x3:
	sm.add_node(&"Attack1", _make_anim_node(&"personaje/ataque_A"), Vector2(460, -20))
	sm.add_node(&"Attack1Rec", _make_anim_node(&"personaje/ataque_A_rec"), Vector2(460, 120))
	sm.add_node(&"Attack2", _make_anim_node(&"personaje/ataque_B"), Vector2(680, -20))
	sm.add_node(&"Attack2Rec", _make_anim_node(&"personaje/ataque_B_rec"), Vector2(680, 120))
	sm.add_node(&"Attack3", _make_anim_node(&"personaje/ataque_C"), Vector2(900, -20))

	# 3. Defensa sostenida con escudo (Subir -> Mantener/Caminar -> Bajar):
	sm.add_node(&"DefenseEnter", _make_anim_node(&"personaje/defensa_subir"), Vector2(220, 260))
	var def_hold_bs := AnimationNodeBlendSpace1D.new()
	def_hold_bs.min_space = 0.0
	def_hold_bs.max_space = 1.0
	def_hold_bs.add_blend_point(_make_anim_node(&"personaje/defensa_mantener"), 0.0, -1, &"DefensaMantener")
	def_hold_bs.add_blend_point(_make_anim_node(&"personaje/defensa_caminar"), 1.0, -1, &"DefensaCaminar")
	sm.add_node(&"DefenseHold", def_hold_bs, Vector2(400, 260))
	sm.add_node(&"DefenseExit", _make_anim_node(&"personaje/defensa_bajar"), Vector2(560, 260))

	# 4. Salto armado limpio (Inicio -> Aire -> Aterrizaje):
	sm.add_node(&"Jump_Start", _make_anim_node(&"personaje/salto_inicio"), Vector2(0, -20))
	sm.add_node(&"Jump_Air", _make_anim_node(&"personaje/salto_aire"), Vector2(-140, 110))
	sm.add_node(&"Jump_Land", _make_anim_node(&"personaje/salto_aterrizaje"), Vector2(0, 240))

	# 5. Esquiva armada (Roll limpio sin cola congelada):
	var roll_bt := AnimationNodeBlendTree.new()
	var n_roll := _make_anim_node(&"personaje/rodar_armado")
	var n_roll_ts := AnimationNodeTimeScale.new()
	roll_bt.add_node(&"Anim", n_roll, Vector2(-120, 0))
	roll_bt.add_node(&"TimeScale", n_roll_ts, Vector2(100, 0))
	roll_bt.connect_node(&"TimeScale", 0, &"Anim")
	roll_bt.connect_node(&"output", 0, &"TimeScale")
	sm.add_node(&"Roll", roll_bt, Vector2(200, -60))

	# Transiciones:
	sm.add_transition(&"Start", &"Movement", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.0, true, &""))

	# Defensa:
	sm.add_transition(&"Movement", &"DefenseEnter", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.06, false, &""))
	sm.add_transition(&"Jump_Land", &"DefenseEnter", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.08, false, &""))
	sm.add_transition(&"DefenseEnter", &"DefenseHold", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.06, true, &""))
	sm.add_transition(&"DefenseEnter", &"DefenseExit", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.08, false, &""))
	sm.add_transition(&"DefenseHold", &"DefenseExit", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.08, false, &""))
	sm.add_transition(&"DefenseExit", &"DefenseEnter", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.08, false, &""))
	sm.add_transition(&"DefenseExit", &"Movement", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.16, true, &""))

	# Salto:
	sm.add_transition(&"Movement", &"Jump_Start", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.06, false, &""))
	sm.add_transition(&"Movement", &"Jump_Air", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.14, false, &""))
	sm.add_transition(&"Jump_Land", &"Jump_Start", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.06, false, &""))
	sm.add_transition(&"Jump_Start", &"Jump_Air", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.14, true, &""))
	sm.add_transition(&"Jump_Start", &"Jump_Land", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.10, false, &""))
	sm.add_transition(&"Jump_Air", &"Jump_Land", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.10, false, &""))
	sm.add_transition(&"Movement", &"Jump_Land", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.10, false, &""))
	sm.add_transition(&"Jump_Land", &"Movement", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.16, true, &""))

	# Esquiva:
	sm.add_transition(&"Movement", &"Roll", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.06, false, &""))
	sm.add_transition(&"Roll", &"Movement", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.16, true, &""))

	# Combo x3:
	sm.add_transition(&"Movement", &"Attack1", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.06, false, &""))
	sm.add_transition(&"Jump_Land", &"Attack1", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.06, false, &""))
	var t_a1_a2 := _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.06, true, &"atacar_2")
	t_a1_a2.priority = 0
	sm.add_transition(&"Attack1", &"Attack2", t_a1_a2)
	var t_a1_rec := _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.06, true, &"")
	t_a1_rec.priority = 2
	sm.add_transition(&"Attack1", &"Attack1Rec", t_a1_rec)
	sm.add_transition(&"Attack1Rec", &"Attack2", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.07, true, &"atacar_2"))
	var t_rec1_mov := _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.18, true, &"salir_rec")
	sm.add_transition(&"Attack1Rec", &"Movement", t_rec1_mov)
	sm.add_transition(&"Attack1Rec", &"DefenseEnter", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.08, false, &""))

	var t_a2_a3 := _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.06, true, &"atacar_3")
	t_a2_a3.priority = 0
	sm.add_transition(&"Attack2", &"Attack3", t_a2_a3)
	var t_a2_rec := _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.06, true, &"")
	t_a2_rec.priority = 2
	sm.add_transition(&"Attack2", &"Attack2Rec", t_a2_rec)
	sm.add_transition(&"Attack2Rec", &"Attack3", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.07, true, &"atacar_3"))
	var t_rec2_mov := _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.18, true, &"salir_rec")
	sm.add_transition(&"Attack2Rec", &"Movement", t_rec2_mov)
	sm.add_transition(&"Attack2Rec", &"DefenseEnter", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.08, false, &""))

	sm.add_transition(&"Attack3", &"Movement", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END, 0.18, true, &""))

	# Cancelacion rapida hacia Roll desde cualquier estado terrestre, de combate o inicio de salto:
	for state_name: StringName in [&"Attack1", &"Attack1Rec", &"Attack2", &"Attack2Rec", &"Attack3", &"DefenseEnter", &"DefenseHold", &"DefenseExit", &"Jump_Land", &"Jump_Start", &"Jump_Air"]:
		sm.add_transition(state_name, &"Roll", _make_trans(AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE, 0.06, false, &""))

	var root_bt := AnimationNodeBlendTree.new()
	root_bt.add_node(&"StateMachine", sm, Vector2(0, 0))
	var global_ts := AnimationNodeTimeScale.new()
	root_bt.add_node(&"GlobalTimeScale", global_ts, Vector2(260, 0))
	root_bt.connect_node(&"GlobalTimeScale", 0, &"StateMachine")
	root_bt.connect_node(&"output", 0, &"GlobalTimeScale")

	anim_tree.tree_root = root_bt
	modelo_soldado.add_child(anim_tree)
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	anim_tree.set(&"parameters/GlobalTimeScale/scale", SOLDIER_ANIM_SPEED_SCALE)
	anim_tree.set(&"parameters/StateMachine/Roll/TimeScale/scale", 1.05)
	state_machine = anim_tree.get(&"parameters/StateMachine/playback") as AnimationNodeStateMachinePlayback


func _resolve_anim_name(primary: StringName, fallback: StringName) -> StringName:
	if anim_player:
		if anim_player.has_animation(primary):
			return primary
		if anim_player.has_animation(fallback):
			return fallback
	return primary


func _make_anim_node(anim_name: StringName) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = anim_name
	return n


func _make_trans(switch_mode: AnimationNodeStateMachineTransition.SwitchMode, xfade: float, auto_adv: bool, cond: StringName) -> AnimationNodeStateMachineTransition:
	var t := AnimationNodeStateMachineTransition.new()
	t.switch_mode = switch_mode
	t.xfade_time = xfade
	t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO if auto_adv else AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	if cond != &"":
		t.advance_condition = cond
	return t


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_cam_yaw -= mm.relative.x * mouse_sensitivity
		_cam_pitch = clampf(_cam_pitch - mm.relative.y * mouse_sensitivity, deg_to_rad(-55.0), deg_to_rad(32.0))
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				handle_attack_input()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				block_active_timer = 0.32
				_set_blocking_state(true)
				_try_reactive_block_push()
			elif block_active_timer <= 0.0:
				_set_blocking_state(false)
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if k.physical_keycode == KEY_SPACE:
				if _space_double_tap_timer > 0.0:
					_space_double_tap_timer = 0.0
					_pending_single_jump = false
					start_dodge_roll(true)
				else:
					_space_double_tap_timer = SPACE_DOUBLE_TAP_WINDOW
					_pending_single_jump = true
			elif k.physical_keycode == KEY_F:
				handle_attack_input()


func handle_attack_input() -> void:
	if is_blocking or is_dodging or not is_on_floor():
		return
	var now_msec: int = Time.get_ticks_msec()
	if now_msec - _last_attack_input_msec < 140:
		return
	_last_attack_input_msec = now_msec
	var current_node := _get_current_anim_node()
	if combo_step == 0 and current_node in [&"Movement", &"Jump_Land", &"DefenseExit", &""]:
		combo_step = 1
		attack_state_elapsed = 0.0
		_swing_hit_ids.clear()
		_face_combat_target_or_camera()
		if anim_tree:
			anim_tree.set(&"parameters/StateMachine/conditions/atacar_2", false)
			anim_tree.set(&"parameters/StateMachine/conditions/atacar_3", false)
			anim_tree.set(&"parameters/StateMachine/conditions/salir_rec", false)
		if state_machine:
			state_machine.travel(&"Attack1")
	elif current_node == &"Attack1Rec" or (current_node == &"Attack1" and _last_tracked_node == &"Attack1" and attack_state_elapsed >= 0.16 / SOLDIER_ANIM_SPEED_SCALE):
		if anim_tree:
			anim_tree.set(&"parameters/StateMachine/conditions/atacar_2", true)
	elif current_node == &"Attack2Rec" or (current_node == &"Attack2" and _last_tracked_node == &"Attack2" and attack_state_elapsed >= 0.18 / SOLDIER_ANIM_SPEED_SCALE):
		if anim_tree:
			anim_tree.set(&"parameters/StateMachine/conditions/atacar_3", true)


func start_dodge_roll(allow_early_jump_cancel: bool = false) -> void:
	var can_air_cancel: bool = allow_early_jump_cancel and _air_time <= 0.35
	if dodge_cooldown > 0.0 or is_dodging or (not is_on_floor() and not can_air_cancel):
		return
	_cancel_combo_state()
	_set_blocking_state(false)
	block_active_timer = 0.0
	if not is_on_floor():
		velocity.y = minf(velocity.y, 0.0)

	var move_input := _get_camera_relative_move_dir(_read_move_input_vector())
	if move_input.length_squared() > 0.01:
		dodge_dir = move_input.normalized()
	elif visuals:
		dodge_dir = -visuals.global_transform.basis.z
		dodge_dir.y = 0.0
		dodge_dir = dodge_dir.normalized() if dodge_dir.length_squared() > 0.001 else Vector3.FORWARD

	if visuals and dodge_dir.length_squared() > 0.001:
		visuals.rotation.y = atan2(-dodge_dir.x, -dodge_dir.z)

	is_dodging = true
	dodge_timer = 0.46 / SOLDIER_ANIM_SPEED_SCALE
	dodge_cooldown = 0.65
	if state_machine:
		state_machine.travel(&"Roll")


func _cancel_combo_state() -> void:
	combo_step = 0
	attack_state_elapsed = 0.0
	_swing_hit_ids.clear()
	if anim_tree:
		anim_tree.set(&"parameters/StateMachine/conditions/atacar_2", false)
		anim_tree.set(&"parameters/StateMachine/conditions/atacar_3", false)
		anim_tree.set(&"parameters/StateMachine/conditions/salir_rec", false)
	_set_sword_hitbox_enabled(false)


func _get_current_anim_node() -> StringName:
	if state_machine:
		return state_machine.get_current_node()
	return &""


func _read_move_input_vector() -> Vector2:
	var input_dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		input_dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		input_dir.y += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		input_dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		input_dir.x += 1.0
	return input_dir.normalized()


func _get_camera_relative_move_dir(input_dir: Vector2) -> Vector3:
	if input_dir == Vector2.ZERO or not camera_pivot:
		return Vector3.ZERO
	var cam_rot_y: float = camera_pivot.global_rotation.y
	var forward: Vector3 = -Vector3(sin(cam_rot_y), 0.0, cos(cam_rot_y)).normalized()
	var right: Vector3 = Vector3(cos(cam_rot_y), 0.0, -sin(cam_rot_y)).normalized()
	return (forward * -input_dir.y + right * input_dir.x).normalized()


func _face_combat_target_or_camera() -> void:
	if not visuals:
		return
	var target_dir := Vector3.ZERO
	var boss_node := get_tree().get_first_node_in_group("boss") as Node3D if get_tree() else null
	if boss_node and global_position.distance_to(boss_node.global_position) <= 6.5:
		target_dir = boss_node.global_position - global_position
	elif camera_pivot:
		var cam_rot_y: float = camera_pivot.global_rotation.y
		target_dir = -Vector3(sin(cam_rot_y), 0.0, cos(cam_rot_y))
	target_dir.y = 0.0
	if target_dir.length_squared() > 0.001:
		visuals.rotation.y = atan2(-target_dir.x, -target_dir.z)


func _physics_process(delta: float) -> void:
	if initial_spawn_position == Vector3.ZERO and global_position != Vector3.ZERO:
		initial_spawn_position = global_position
		if visuals:
			initial_spawn_rotation_y = visuals.rotation.y

	if global_position.y < fall_limit_y:
		teleport_to_initial_position()
		return

	if block_active_timer > 0.0:
		block_active_timer -= delta
	if knockback_cooldown > 0.0:
		knockback_cooldown -= delta
	if dodge_cooldown > 0.0:
		dodge_cooldown -= delta
	if _land_lock_timer > 0.0:
		_land_lock_timer -= delta

	# Sacudida de camara:
	if shake_timer > 0.0:
		shake_timer -= delta
		if camera:
			camera.h_offset = randf_range(-shake_intensity, shake_intensity)
			camera.v_offset = randf_range(-shake_intensity, shake_intensity)
	elif camera and (camera.h_offset != 0.0 or camera.v_offset != 0.0):
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	var current_node: StringName = _get_current_anim_node()
	_sync_combat_state_transitions(current_node, delta)

	# Actualiza defensa con clic derecho (solo si esta en suelo y sin atacar ni rodar):
	var holding_rmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var wants_block: bool = (holding_rmb or block_active_timer > 0.0) and is_on_floor() and combo_step == 0 and not is_dodging
	_set_blocking_state(wants_block)
	if is_blocking:
		_try_reactive_block_push()

	# Gravedad continua y estados de salto / aterrizaje:
	if not is_on_floor():
		velocity.y -= gravity * delta
		_was_in_air = true
		_air_time += delta
		if _air_time >= 0.16 and current_node == &"Movement" and combo_step == 0 and not is_dodging and not is_blocking and state_machine:
			state_machine.travel(&"Jump_Air")
	else:
		if _was_in_air:
			var air_dur: float = _air_time
			_was_in_air = false
			_air_time = 0.0
			if (air_dur >= 0.16 or current_node in [&"Jump_Start", &"Jump_Air"]) and combo_step == 0 and not is_dodging and not is_blocking and state_machine:
				state_machine.travel(&"Jump_Land")
				_land_lock_timer = 0.08

	# Empuje por bloqueo o circulo magico:
	if knockback_timer > 0.0:
		knockback_timer -= delta
		velocity.x = knockback_velocity.x
		velocity.z = knockback_velocity.z
		knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, 26.0 * delta)
		move_and_slide()
		if global_position.y < fall_limit_y:
			teleport_to_initial_position()
		return

	# Salto diferido: espera la ventana de doble toque para que doble Espacio gire sin saltar antes:
	if _space_double_tap_timer > 0.0:
		_space_double_tap_timer = maxf(0.0, _space_double_tap_timer - delta)
		if _space_double_tap_timer <= 0.0 and _pending_single_jump:
			_pending_single_jump = false
			if is_on_floor() and combo_step == 0 and not is_dodging and not is_blocking:
				velocity.y = jump_velocity
				if state_machine:
					state_machine.travel(&"Jump_Start")

	# Extrae root motion en espacio mundial para ataques y esquiva:
	var rm_world := Vector3.ZERO
	if anim_tree and delta > 0.0001 and (combo_step > 0 or is_dodging or current_node in [&"Attack1", &"Attack1Rec", &"Attack2", &"Attack2Rec", &"Attack3", &"Roll"]):
		var rm_local: Vector3 = anim_tree.get_root_motion_position()
		if visuals and modelo_soldado:
			rm_world = visuals.global_transform.basis * (modelo_soldado.transform.basis * rm_local)
		rm_world.y = 0.0

	if is_dodging:
		if modelo_soldado:
			modelo_soldado.rotation.z = lerp(modelo_soldado.rotation.z, 0.0, 14.0 * delta)
		dodge_timer -= delta
		var rm_vel := (rm_world / maxf(delta, 0.001)) * ROLL_DISTANCE_MULTIPLIER
		if rm_vel.length_squared() > 0.5:
			velocity.x = clampf(rm_vel.x, -16.0, 16.0)
			velocity.z = clampf(rm_vel.z, -16.0, 16.0)
		else:
			velocity.x = dodge_dir.x * roll_fallback_speed
			velocity.z = dodge_dir.z * roll_fallback_speed
		if dodge_timer <= 0.0 and current_node != &"Roll":
			is_dodging = false
		move_and_slide()
		if global_position.y < fall_limit_y:
			teleport_to_initial_position()
		return

	if combo_step > 0 or current_node in [&"Attack1", &"Attack1Rec", &"Attack2", &"Attack2Rec", &"Attack3"]:
		if modelo_soldado:
			modelo_soldado.rotation.z = lerp(modelo_soldado.rotation.z, 0.0, 14.0 * delta)
		if current_node in [&"Attack1Rec", &"Attack2Rec"] and anim_tree:
			var rec_move := _read_move_input_vector()
			var rec_dur := (0.44 if current_node == &"Attack1Rec" else 0.47) / SOLDIER_ANIM_SPEED_SCALE
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
				_cancel_combo_state()
				block_active_timer = 0.32
				_set_blocking_state(true)
			elif attack_state_elapsed >= rec_dur or (attack_state_elapsed >= 0.16 / SOLDIER_ANIM_SPEED_SCALE and rec_move != Vector2.ZERO and not bool(anim_tree.get(&"parameters/StateMachine/conditions/atacar_2")) and not bool(anim_tree.get(&"parameters/StateMachine/conditions/atacar_3"))):
				anim_tree.set(&"parameters/StateMachine/conditions/salir_rec", true)
				combo_step = 0
				_swing_hit_ids.clear()
				_set_sword_hitbox_enabled(false)
				return
		var atk_vel := rm_world / maxf(delta, 0.001)
		velocity.x = clampf(atk_vel.x, -8.5, 8.5)
		velocity.z = clampf(atk_vel.z, -8.5, 8.5)
		_process_active_melee_strike(current_node)
		move_and_slide()
		if global_position.y < fall_limit_y:
			teleport_to_initial_position()
		return

	# Locomocion normal y guardia con escudo:
	var input_dir: Vector2 = _read_move_input_vector()
	var move_direction: Vector3 = _get_camera_relative_move_dir(input_dir)
	var is_sprinting: bool = Input.is_physical_key_pressed(KEY_SHIFT) and not is_blocking and move_direction != Vector3.ZERO
	var current_speed: float = (walk_speed * 0.45) if is_blocking else (sprint_speed if is_sprinting else walk_speed)

	var target_bank: float = 0.0
	if move_direction != Vector3.ZERO and not is_blocking and visuals:
		var target_angle: float = atan2(-move_direction.x, -move_direction.z)
		var turn_delta: float = wrapf(target_angle - visuals.rotation.y, -PI, PI)
		if is_on_floor():
			target_bank = clampf(turn_delta * (0.28 if is_sprinting else 0.16), deg_to_rad(-6.0), deg_to_rad(6.0))
		visuals.rotation.y = lerp_angle(visuals.rotation.y, target_angle, rotation_speed * delta)
	if modelo_soldado:
		modelo_soldado.rotation.z = lerp(modelo_soldado.rotation.z, target_bank, 10.0 * delta)

	if is_blocking and visuals:
		var boss_node := get_tree().get_first_node_in_group("boss") as Node3D if get_tree() else null
		if boss_node:
			var to_boss: Vector3 = boss_node.global_position - global_position
			to_boss.y = 0.0
			if to_boss.length_squared() > 0.01:
				visuals.rotation.y = lerp_angle(visuals.rotation.y, atan2(-to_boss.x, -to_boss.z), 16.0 * delta)

	var target_vel_x: float = move_direction.x * current_speed
	var target_vel_z: float = move_direction.z * current_speed
	var move_rate: float = (acceleration if move_direction != Vector3.ZERO else 14.0) * delta * maxf(current_speed, 1.0)
	velocity.x = move_toward(velocity.x, target_vel_x, move_rate)
	velocity.z = move_toward(velocity.z, target_vel_z, move_rate)

	# Sincroniza BlendSpace1D Movement (0.0..1.0) con la velocidad real horizontal para 0 deslizamiento al arrancar/frenar:
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var target_blend: float = 0.0
	if not is_blocking and horiz_speed >= 0.15:
		if horiz_speed <= walk_speed:
			target_blend = clampf((horiz_speed / maxf(walk_speed, 0.1)) * 0.5, 0.0, 0.5)
		else:
			target_blend = 0.5 + clampf((horiz_speed - walk_speed) / maxf(0.1, sprint_speed - walk_speed), 0.0, 1.0) * 0.5
	var target_def_blend: float = 0.0
	if is_blocking and move_direction != Vector3.ZERO and horiz_speed > 0.25:
		target_def_blend = clampf(horiz_speed / maxf(walk_speed * 0.45, 0.1), 0.0, 1.0)

	if anim_tree:
		var cur_blend: float = float(anim_tree.get(&"parameters/StateMachine/Movement/blend_position"))
		anim_tree.set(&"parameters/StateMachine/Movement/blend_position", lerpf(cur_blend, target_blend, 1.0 - exp(-10.0 * delta)))
		var cur_def_blend: float = float(anim_tree.get(&"parameters/StateMachine/DefenseHold/blend_position"))
		anim_tree.set(&"parameters/StateMachine/DefenseHold/blend_position", lerpf(cur_def_blend, target_def_blend, 1.0 - exp(-12.0 * delta)))

	# Permite salir de Jump_Land inmediatamente al empezar a moverse tras el breve toque al suelo:
	if current_node == &"Jump_Land" and move_direction != Vector3.ZERO and _land_lock_timer <= 0.0 and state_machine:
		state_machine.travel(&"Movement")

	move_and_slide()
	if global_position.y < fall_limit_y:
		teleport_to_initial_position()


func _sync_combat_state_transitions(current_node: StringName, delta: float) -> void:
	if current_node != _last_tracked_node:
		_last_tracked_node = current_node
		attack_state_elapsed = 0.0
		if current_node == &"Attack1":
			combo_step = 1
			_swing_hit_ids.clear()
		elif current_node == &"Attack2":
			combo_step = 2
			_swing_hit_ids.clear()
			_face_combat_target_or_camera()
			if anim_tree:
				anim_tree.set(&"parameters/StateMachine/conditions/atacar_2", false)
		elif current_node == &"Attack3":
			combo_step = 3
			_swing_hit_ids.clear()
			_face_combat_target_or_camera()
			if anim_tree:
				anim_tree.set(&"parameters/StateMachine/conditions/atacar_3", false)
		elif current_node == &"Movement":
			var had_c2 := bool(anim_tree.get(&"parameters/StateMachine/conditions/atacar_2")) if anim_tree else false
			var had_c3 := bool(anim_tree.get(&"parameters/StateMachine/conditions/atacar_3")) if anim_tree else false
			if anim_tree:
				anim_tree.set(&"parameters/StateMachine/conditions/salir_rec", false)
			if not had_c2 and not had_c3:
				combo_step = 0
				_swing_hit_ids.clear()
				_set_sword_hitbox_enabled(false)
			if is_dodging and dodge_timer <= 0.0:
				is_dodging = false
	else:
		attack_state_elapsed += delta

	if is_dodging and current_node != &"Roll" and dodge_timer <= 0.0:
		is_dodging = false


func _set_sword_hitbox_enabled(enabled: bool) -> void:
	if sword_hitbox:
		sword_hitbox.monitoring = enabled


func _process_active_melee_strike(current_node: StringName) -> void:
	var active := false
	var step_idx := 0
	if current_node == &"Attack1":
		step_idx = 1
		active = attack_state_elapsed >= (0.06 / SOLDIER_ANIM_SPEED_SCALE) and attack_state_elapsed <= (0.34 / SOLDIER_ANIM_SPEED_SCALE)
	elif current_node == &"Attack2":
		step_idx = 2
		active = attack_state_elapsed >= (0.08 / SOLDIER_ANIM_SPEED_SCALE) and attack_state_elapsed <= (0.39 / SOLDIER_ANIM_SPEED_SCALE)
	elif current_node == &"Attack3":
		step_idx = 3
		active = attack_state_elapsed >= (0.18 / SOLDIER_ANIM_SPEED_SCALE) and attack_state_elapsed <= (0.82 / SOLDIER_ANIM_SPEED_SCALE)

	_set_sword_hitbox_enabled(active)
	if not active or step_idx == 0 or not get_tree():
		return

	var dmg: int = int(ATTACK_DAMAGES.get(step_idx, 22))

	if sword_hitbox and sword_hitbox.monitoring:
		for body in sword_hitbox.get_overlapping_bodies():
			_try_apply_melee_hit_on_node(body, dmg)

	var boss_node := get_tree().get_first_node_in_group("boss") as Node3D
	if boss_node and is_instance_valid(boss_node):
		var to_boss := boss_node.global_position - global_position
		var flat_to_boss := Vector3(to_boss.x, 0.0, to_boss.z)
		var dist := flat_to_boss.length()
		var max_reach: float = 3.0 if step_idx == 3 else 2.65
		if dist <= max_reach and visuals:
			var forward := -visuals.global_transform.basis.z
			forward.y = 0.0
			forward = forward.normalized()
			var dir_flat := flat_to_boss.normalized() if dist > 0.001 else forward
			if forward.dot(dir_flat) >= 0.15:
				_try_apply_melee_hit_on_node(boss_node, dmg)


func _try_apply_melee_hit_on_node(node: Node, damage: int) -> void:
	if not node or not is_instance_valid(node):
		return
	var target: Node = node
	while target and not target.is_in_group("boss") and target.get_parent() != null and target != get_tree().root:
		if target.has_method("try_block_melee_attack") or target.has_method("take_damage"):
			break
		target = target.get_parent()

	if not target or target.is_in_group("player"):
		return
	var tid: int = target.get_instance_id()
	if _swing_hit_ids.has(tid):
		return
	if not (target.has_method("try_block_melee_attack") or target.has_method("take_damage")):
		return

	_swing_hit_ids[tid] = true
	var blocked_by_boss := false
	if target.has_method("try_block_melee_attack"):
		blocked_by_boss = bool(target.try_block_melee_attack(damage, global_position))
	elif target.has_method("take_damage"):
		target.take_damage(damage, global_position + Vector3(0.0, 1.3, 0.0))

	var impact_pos := sword_instance.global_position if sword_instance else (global_position + Vector3(0.0, 1.2, 0.0))
	if target is Node3D:
		impact_pos = (target as Node3D).global_position + Vector3(0.0, 1.35, 0.0)
	_spawn_melee_spark_effect(impact_pos, blocked_by_boss)
	shake_camera(0.10 if blocked_by_boss else 0.08, 0.10)


func _spawn_melee_spark_effect(world_pos: Vector3, is_blocked: bool) -> void:
	if not get_tree() or not get_tree().current_scene:
		return
	var ring_inst := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.18
	torus.outer_radius = 0.28
	ring_inst.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.35, 0.85, 1.0, 0.92) if is_blocked else Color(1.0, 0.72, 0.28, 0.92)
	ring_inst.material_override = mat
	get_tree().current_scene.add_child(ring_inst)
	ring_inst.global_position = world_pos
	ring_inst.scale = Vector3(0.4, 0.4, 0.4)

	var tw := create_tween()
	tw.tween_property(ring_inst, "scale", Vector3(2.2, 2.2, 2.2), 0.18)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.18)
	tw.tween_callback(ring_inst.queue_free)


func _set_blocking_state(active: bool) -> void:
	if is_blocking == active:
		return
	is_blocking = active
	if state_machine and combo_step == 0 and not is_dodging:
		state_machine.travel(&"DefenseEnter" if active else &"DefenseExit")


func _try_reactive_block_push() -> void:
	if not is_blocking or knockback_cooldown > 0.0 or not get_tree():
		return
	var boss_node := get_tree().get_first_node_in_group("boss") as Node3D
	if boss_node and boss_node.has_method("is_boss_striking_near"):
		if boss_node.is_boss_striking_near(global_position, 4.8):
			if "attack_hit_delivered" in boss_node:
				boss_node.attack_hit_delivered = true
			trigger_block_knockback(boss_node.global_position, 17.0)


func on_boss_attack_impact(boss_pos: Vector3, push_force: float = 16.5) -> void:
	if is_dodging:
		return
	if is_blocking and knockback_cooldown <= 0.0:
		trigger_block_knockback(boss_pos, push_force)


func aplicar_efecto_circulo_magico(color_id: String, origen_circulo: Vector3 = Vector3.ZERO) -> void:
	ultimo_efecto_circulo = color_id.to_lower()
	_empujar_por_circulo_magico(origen_circulo, 16.0)


func _empujar_por_circulo_magico(origen_circulo: Vector3, push_force: float = 16.0) -> void:
	knockback_cooldown = 0.45
	knockback_timer = 0.46

	var away_dir: Vector3 = global_position - origen_circulo
	away_dir.y = 0.0
	if away_dir.length_squared() < 0.001 and visuals:
		away_dir = Vector3(sin(visuals.rotation.y), 0.0, cos(visuals.rotation.y))
	away_dir = away_dir.normalized()

	knockback_velocity = away_dir * push_force
	velocity.x = knockback_velocity.x
	velocity.z = knockback_velocity.z
	if is_on_floor() or velocity.y < 1.5:
		velocity.y = 3.8
	shake_camera(0.25, 0.24)


func trigger_block_knockback(boss_pos: Vector3, push_force: float = 16.5) -> void:
	knockback_cooldown = 0.65
	knockback_timer = 0.50

	var away_dir: Vector3 = global_position - boss_pos
	away_dir.y = 0.0
	if away_dir.length_squared() < 0.001 and visuals:
		away_dir = Vector3(sin(visuals.rotation.y), 0.0, cos(visuals.rotation.y))
	away_dir = away_dir.normalized()

	knockback_velocity = away_dir * push_force
	velocity.x = knockback_velocity.x
	velocity.z = knockback_velocity.z
	if is_on_floor() or velocity.y < 1.5:
		velocity.y = 4.0

	_spawn_block_push_wave()
	shake_camera(0.32, 0.28)


func _spawn_block_push_wave() -> void:
	if not get_tree() or not get_tree().current_scene:
		return
	var ring_inst := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.32
	torus.outer_radius = 0.46
	ring_inst.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.92, 1.0, 0.92)
	ring_inst.material_override = mat
	get_tree().current_scene.add_child(ring_inst)
	var wave_pos := shield_instance.global_position if shield_instance else (global_position + Vector3(0.0, 1.05, 0.0))
	ring_inst.global_position = wave_pos
	ring_inst.scale = Vector3(0.5, 0.5, 0.5)

	var tw := create_tween()
	tw.tween_property(ring_inst, "scale", Vector3(3.4, 3.4, 3.4), 0.26)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.26)
	tw.tween_callback(ring_inst.queue_free)


func shake_camera(intensity: float, duration: float) -> void:
	shake_intensity = intensity
	shake_timer = duration


func teleport_to_initial_position() -> void:
	var target_respawn: Vector3 = initial_spawn_position + respawn_safety_offset
	global_position = target_respawn

	velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	knockback_timer = 0.0
	block_active_timer = 0.0
	is_dodging = false
	dodge_timer = 0.0
	_was_in_air = false
	_air_time = 0.0
	_cancel_combo_state()
	_set_blocking_state(false)
	if state_machine:
		state_machine.travel(&"Movement")

	if visuals:
		visuals.rotation.y = initial_spawn_rotation_y

	_snap_tracking_camera_immediate()

	shake_timer = 0.0
	if camera:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	fell_into_abyss.emit(target_respawn)
	_spawn_respawn_teleport_effect()


func set_initial_spawn_position(new_pos: Vector3, new_rot_y: float = 0.0) -> void:
	initial_spawn_position = new_pos
	initial_spawn_rotation_y = new_rot_y


func _spawn_respawn_teleport_effect() -> void:
	if not get_tree() or not get_tree().current_scene:
		return
	var ring_inst := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.35
	torus.outer_radius = 0.55
	ring_inst.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.25, 0.85, 1.0, 0.85)
	ring_inst.material_override = mat
	get_tree().current_scene.add_child(ring_inst)
	ring_inst.global_position = global_position + Vector3(0.0, 0.2, 0.0)
	ring_inst.scale = Vector3(0.3, 0.3, 0.3)

	var tw := create_tween()
	tw.tween_property(ring_inst, "scale", Vector3(2.8, 2.8, 2.8), 0.30)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.tween_callback(ring_inst.queue_free)
