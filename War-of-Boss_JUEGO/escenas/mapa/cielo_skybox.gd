extends Node3D

## Controlador del domo 3D de cielo (cielo_skybox.glb):
## ajusta su escala dentro del plano lejano de la camara (radio ~750 m),
## desactiva sombras proyectadas y mantiene un giro atmosferico muy sutil de las nubes.

const ESCALA_DOMO_CIELO: float = 0.003


func _ready() -> void:
	scale = Vector3.ONE * ESCALA_DOMO_CIELO
	_configurar_mallas_cielo(self)


func _configurar_mallas_cielo(nodo: Node) -> void:
	if nodo is MeshInstance3D:
		var mi := nodo as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.extra_cull_margin = 16384.0
		var surf_count: int = mi.mesh.get_surface_count() if mi.mesh else 0
		for i in range(surf_count):
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				if sm.albedo_texture == null and sm.emission_texture != null:
					sm.albedo_color = Color.WHITE
					sm.albedo_texture = sm.emission_texture
	for hijo in nodo.get_children():
		_configurar_mallas_cielo(hijo)


func _process(delta: float) -> void:
	rotate_y(delta * 0.006)
