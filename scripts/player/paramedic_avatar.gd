@tool
extends Node3D
class_name ParamedicAvatar

## The player's paramedic, built from boxes in the blocky style of
## art/concept/paramedic-player.png: navy short-sleeved uniform with reflective bands,
## blue gloves, black duty belt and boots, chest radio, sunglasses, brown hair.
##
##   - Visual only: no collision (the Player's capsule does the physics).
##   - Every part is on render layer 2 (AVATAR_LAYER). The player's own first-person
##     camera skips that layer, so the avatar never fills the view; third person, the
##     stretcher view and everyone else's cameras draw it. See PlayerController.
##   - Origin at the feet, facing -Z, about 1.8 m tall.

const AVATAR_LAYER: int = 1 << 1

const NAVY := Color(0.07, 0.1, 0.2)
const REFLECTIVE := Color(0.82, 0.84, 0.88)
const GLOVE_BLUE := Color(0.16, 0.46, 0.95)
const BLACK := Color(0.06, 0.065, 0.07)
const SKIN := Color(0.86, 0.62, 0.46)
const HAIR := Color(0.3, 0.17, 0.09)
const PATCH_BLUE := Color(0.1, 0.35, 0.9)


func _ready() -> void:
	if get_child_count() > 0:
		return  # already built (the editor may call _ready again)
	var uniform := SurfaceMaterials.fabric(NAVY)
	var reflective := SurfaceMaterials.lamp(REFLECTIVE, 0.12)
	var gloves := SurfaceMaterials.plastic(GLOVE_BLUE)
	var black := SurfaceMaterials.rubber(BLACK)
	var skin := SurfaceMaterials.skin(SKIN)

	for side in [-1.0, 1.0]:
		# Boots, trouser legs with a reflective band and a cargo pocket.
		_box(Vector3(0.18, 0.13, 0.28), Vector3(side * 0.11, 0.065, -0.02), black)
		_box(Vector3(0.19, 0.78, 0.21), Vector3(side * 0.11, 0.52, 0.0), uniform)
		_box(Vector3(0.2, 0.05, 0.22), Vector3(side * 0.11, 0.3, 0.0), reflective)
		_box(Vector3(0.04, 0.16, 0.14), Vector3(side * 0.215, 0.58, 0.0), uniform)
		# Arms: sleeve with band, bare forearm, gloved hand.
		_box(Vector3(0.14, 0.24, 0.17), Vector3(side * 0.31, 1.33, 0.0), uniform)
		_box(Vector3(0.145, 0.04, 0.175), Vector3(side * 0.31, 1.22, 0.0), reflective)
		_box(Vector3(0.12, 0.24, 0.13), Vector3(side * 0.31, 1.08, 0.0), skin)
		_box(Vector3(0.13, 0.13, 0.14), Vector3(side * 0.31, 0.9, 0.0), gloves)
		# Shoulder patch (plain blue, no real emblem).
		_box(Vector3(0.02, 0.09, 0.09), Vector3(side * 0.385, 1.37, 0.0), SurfaceMaterials.plastic(PATCH_BLUE))
		# Belt pouches.
		_box(Vector3(0.1, 0.11, 0.08), Vector3(side * 0.18, 0.95, -0.15), black)

	# Torso, collar, duty belt and buckle.
	_box(Vector3(0.48, 0.52, 0.26), Vector3(0.0, 1.21, 0.0), uniform)
	_box(Vector3(0.3, 0.06, 0.28), Vector3(0.0, 1.48, 0.0), uniform)
	_box(Vector3(0.5, 0.09, 0.28), Vector3(0.0, 0.95, 0.0), black)
	_box(Vector3(0.08, 0.05, 0.02), Vector3(0.0, 0.95, -0.145), SurfaceMaterials.metal(Color(0.7, 0.72, 0.74)))
	# Chest radio with its antenna.
	_box(Vector3(0.07, 0.13, 0.05), Vector3(0.13, 1.33, -0.15), black)
	_box(Vector3(0.015, 0.1, 0.015), Vector3(0.15, 1.44, -0.15), black)

	# Head: neck, face, hair, sunglasses.
	_box(Vector3(0.12, 0.06, 0.12), Vector3(0.0, 1.52, 0.0), skin)
	_box(Vector3(0.25, 0.27, 0.25), Vector3(0.0, 1.67, 0.0), skin)
	_box(Vector3(0.27, 0.08, 0.27), Vector3(0.0, 1.82, 0.01), SurfaceMaterials.fabric(HAIR))
	_box(Vector3(0.27, 0.18, 0.06), Vector3(0.0, 1.73, 0.12), SurfaceMaterials.fabric(HAIR))
	_box(Vector3(0.26, 0.06, 0.02), Vector3(0.0, 1.7, -0.13), SurfaceMaterials.glass())
	MeshMerger.merge_children(self)  # 31 boxes → one mesh per material


func _box(box_size: Vector3, box_position: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = box_size
	instance.mesh = box
	instance.material_override = material
	instance.position = box_position
	instance.layers = AVATAR_LAYER
	add_child(instance)
