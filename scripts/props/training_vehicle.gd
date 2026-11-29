@tool
extends DrivableVehicle
class_name TrainingVehicleProp

## The parked car and pickup truck in the training lot. Both are drivable: the body is
## built from simple boxes in code (so it also shows in the editor), on four real wheels.
## Driving, cameras and getting in and out come from DrivableVehicle
## (scripts/vehicles/drivable_vehicle.gd); this script only sets each style's size,
## weight, speed and seat positions.

@export_enum("car", "pickup_truck") var vehicle_style: String = "car"

const WHEEL_RADIUS: float = 0.34
const WHEEL_CENTER_Y: float = 0.36       ## wheel center height when parked
const SUSPENSION_REST: float = 0.15
const SUSPENSION_SAG: float = 0.04       ## how far the springs settle under the weight


func _ready() -> void:
	_set_driving_values()
	_build_vehicle()
	MeshMerger.merge_children(self)  # body boxes only; the wheels stay separate and turn
	super._ready()


## Per-style tuning. Values scale with weight so the car, truck and ambulance feel alike.
func _set_driving_values() -> void:
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	if vehicle_style == "pickup_truck":
		display_name = "TRUCK"
		mass = 1900.0
		center_of_mass = Vector3(0.0, 0.5, 0.0)
		engine_force_max = 3400.0
		reverse_force_max = 2600.0
		brake_max = 55.0
		parking_brake = 40.0
		top_speed = 18.0
		steer_angle_low_speed = 0.55
		steer_angle_high_speed = 0.15
		driver_seat_local = Vector3(-0.42, 1.1, -0.6)
		driver_exit_local = Vector3(-2.0, 0.05, -0.6)
		driver_eye_local = Vector3(-0.42, 1.55, -0.75)
		center_local = Vector3.ZERO
		chase_distance = 8.5
		chase_height = 3.4
	else:
		display_name = "CAR"
		mass = 1400.0
		center_of_mass = Vector3(0.0, 0.45, 0.0)
		engine_force_max = 2800.0
		reverse_force_max = 2100.0
		brake_max = 40.0
		parking_brake = 30.0
		top_speed = 19.4
		steer_angle_low_speed = 0.6
		steer_angle_high_speed = 0.18
		driver_seat_local = Vector3(-0.4, 1.0, -0.1)
		driver_exit_local = Vector3(-1.9, 0.05, -0.1)
		driver_eye_local = Vector3(-0.4, 1.45, -0.2)
		center_local = Vector3.ZERO
		chase_distance = 7.5
		chase_height = 3.0


func _build_vehicle() -> void:
	if vehicle_style == "pickup_truck":
		_build_pickup_truck()
	else:
		_build_car()


func _build_car() -> void:
	var paint := SurfaceMaterials.paint(Color(0.06, 0.38, 0.78, 1.0))
	var glass := SurfaceMaterials.glass()
	var dark := SurfaceMaterials.rubber(Color(0.08, 0.1, 0.12, 1.0))
	var chrome := SurfaceMaterials.metal(Color(0.7, 0.74, 0.76, 1.0))
	var headlight := SurfaceMaterials.lamp(Color(1.0, 0.88, 0.56, 1.0), 0.5)
	var taillight := SurfaceMaterials.lamp(Color(0.86, 0.08, 0.05, 1.0), 0.5)

	_add_box("LowerBody", Vector3(1.95, 0.55, 3.6), Vector3(0.0, 0.67, 0.0), paint)
	_add_box("Hood", Vector3(1.84, 0.28, 1.1), Vector3(0.0, 0.98, -1.12), paint)
	_add_box("Trunk", Vector3(1.84, 0.28, 0.72), Vector3(0.0, 0.98, 1.38), paint)
	_add_box("Cabin", Vector3(1.5, 0.78, 1.62), Vector3(0.0, 1.28, 0.05), paint)
	_add_box("Roof", Vector3(1.5, 0.12, 1.14), Vector3(0.0, 1.72, 0.05), paint)
	_add_box("Windshield", Vector3(1.36, 0.43, 0.055), Vector3(0.0, 1.36, -0.78), glass, Vector3(-0.32, 0.0, 0.0))
	_add_box("RearWindow", Vector3(1.34, 0.4, 0.055), Vector3(0.0, 1.36, 0.88), glass, Vector3(0.32, 0.0, 0.0))
	_add_box("LeftWindow", Vector3(0.055, 0.42, 0.78), Vector3(-0.76, 1.36, 0.05), glass)
	_add_box("RightWindow", Vector3(0.055, 0.42, 0.78), Vector3(0.76, 1.36, 0.05), glass)
	_add_box("FrontBumper", Vector3(1.95, 0.16, 0.14), Vector3(0.0, 0.4, -1.84), dark)
	_add_box("RearBumper", Vector3(1.95, 0.16, 0.14), Vector3(0.0, 0.4, 1.84), dark)
	_add_box("FrontGrille", Vector3(0.72, 0.23, 0.06), Vector3(0.0, 0.72, -1.84), dark)
	_add_box("HeadlightLeft", Vector3(0.3, 0.17, 0.07), Vector3(-0.68, 0.83, -1.84), headlight)
	_add_box("HeadlightRight", Vector3(0.3, 0.17, 0.07), Vector3(0.68, 0.83, -1.84), headlight)
	_add_box("TailLightLeft", Vector3(0.25, 0.2, 0.07), Vector3(-0.7, 0.82, 1.84), taillight)
	_add_box("TailLightRight", Vector3(0.25, 0.2, 0.07), Vector3(0.7, 0.82, 1.84), taillight)
	_add_wheels(1.0, 1.08, 1.08, chrome)

	_add_collision_box("BodyCollision", Vector3(1.98, 0.78, 3.7), Vector3(0.0, 0.68, 0.0))
	_add_collision_box("CabinCollision", Vector3(1.52, 0.8, 1.65), Vector3(0.0, 1.27, 0.05))


func _build_pickup_truck() -> void:
	var paint := SurfaceMaterials.paint(Color(0.82, 0.16, 0.08, 1.0))
	var glass := SurfaceMaterials.glass()
	var dark := SurfaceMaterials.rubber(Color(0.08, 0.1, 0.12, 1.0))
	var chrome := SurfaceMaterials.metal(Color(0.7, 0.74, 0.76, 1.0))
	var headlight := SurfaceMaterials.lamp(Color(1.0, 0.88, 0.56, 1.0), 0.5)
	var taillight := SurfaceMaterials.lamp(Color(0.86, 0.08, 0.05, 1.0), 0.5)

	_add_box("LowerBody", Vector3(2.0, 0.56, 4.2), Vector3(0.0, 0.66, 0.0), paint)
	_add_box("Hood", Vector3(1.9, 0.3, 1.15), Vector3(0.0, 0.98, -1.42), paint)
	_add_box("Cab", Vector3(1.68, 0.92, 1.55), Vector3(0.0, 1.32, -0.62), paint)
	_add_box("CabRoof", Vector3(1.68, 0.13, 1.25), Vector3(0.0, 1.84, -0.62), paint)
	_add_box("Windshield", Vector3(1.5, 0.46, 0.055), Vector3(0.0, 1.42, -1.4), glass, Vector3(-0.28, 0.0, 0.0))
	_add_box("RearWindow", Vector3(1.42, 0.4, 0.055), Vector3(0.0, 1.43, 0.17), glass)
	_add_box("LeftWindow", Vector3(0.055, 0.48, 0.66), Vector3(-0.85, 1.44, -0.62), glass)
	_add_box("RightWindow", Vector3(0.055, 0.48, 0.66), Vector3(0.85, 1.44, -0.62), glass)

	_add_box("BedFloor", Vector3(1.76, 0.12, 1.58), Vector3(0.0, 1.0, 1.25), paint)
	_add_box("BedRailLeft", Vector3(0.12, 0.38, 1.72), Vector3(-0.88, 1.22, 1.25), paint)
	_add_box("BedRailRight", Vector3(0.12, 0.38, 1.72), Vector3(0.88, 1.22, 1.25), paint)
	_add_box("Tailgate", Vector3(1.76, 0.38, 0.12), Vector3(0.0, 1.22, 2.05), paint)
	_add_box("FrontBumper", Vector3(2.08, 0.17, 0.14), Vector3(0.0, 0.4, -2.14), dark)
	_add_box("RearBumper", Vector3(2.08, 0.17, 0.14), Vector3(0.0, 0.4, 2.14), dark)
	_add_box("FrontGrille", Vector3(0.8, 0.25, 0.06), Vector3(0.0, 0.73, -2.14), dark)
	_add_box("HeadlightLeft", Vector3(0.3, 0.18, 0.07), Vector3(-0.72, 0.84, -2.14), headlight)
	_add_box("HeadlightRight", Vector3(0.3, 0.18, 0.07), Vector3(0.72, 0.84, -2.14), headlight)
	_add_box("TailLightLeft", Vector3(0.24, 0.22, 0.07), Vector3(-0.8, 0.84, 2.14), taillight)
	_add_box("TailLightRight", Vector3(0.24, 0.22, 0.07), Vector3(0.8, 0.84, 2.14), taillight)
	_add_wheels(1.05, 1.35, 1.35, chrome)

	_add_collision_box("BodyCollision", Vector3(2.05, 0.82, 4.25), Vector3(0.0, 0.68, 0.0))
	_add_collision_box("CabCollision", Vector3(1.7, 0.94, 1.58), Vector3(0.0, 1.32, -0.62))
	_add_collision_box("BedCollision", Vector3(1.76, 0.14, 1.58), Vector3(0.0, 1.0, 1.25))


## Four VehicleWheel3D: the pair at -Z (the front) steers, the pair at +Z drives.
func _add_wheels(side_offset: float, rear_z: float, front_z: float, hub_material: Material) -> void:
	for side in [-1.0, 1.0]:
		_add_wheel(side * side_offset, rear_z, hub_material)
		_add_wheel(side * side_offset, -front_z, hub_material)


func _add_wheel(x: float, z: float, hub_material: Material) -> void:
	var wheel := VehicleWheel3D.new()
	wheel.name = "Wheel%s%s" % ["Left" if x < 0.0 else "Right", "Front" if z < 0.0 else "Rear"]
	# The suspension pulls the wheel down to the ground; its node sits that much higher.
	wheel.position = Vector3(x, WHEEL_CENTER_Y + SUSPENSION_REST - SUSPENSION_SAG, z)
	wheel.use_as_steering = z < 0.0
	wheel.use_as_traction = z > 0.0
	wheel.wheel_radius = WHEEL_RADIUS
	wheel.wheel_rest_length = SUSPENSION_REST
	wheel.suspension_travel = 0.15
	wheel.suspension_stiffness = 40.0
	wheel.suspension_max_force = mass * 9.8
	wheel.damping_compression = 0.9
	wheel.damping_relaxation = 1.1
	wheel.wheel_friction_slip = 4.0
	wheel.wheel_roll_influence = 0.35
	add_child(wheel)
	# Tire and hub turn and spin with the wheel.
	_add_cylinder("Tire", WHEEL_RADIUS, 0.2, Vector3.ZERO, SurfaceMaterials.rubber(), true, wheel)
	_add_cylinder("WheelHub", 0.16, 0.035, Vector3(signf(x) * 0.11, 0.0, 0.0), hub_material, true, wheel)


func _add_box(
	part_name: String,
	box_size: Vector3,
	part_position: Vector3,
	material: Material,
	part_rotation: Vector3 = Vector3.ZERO
) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = material
	mesh_instance.position = part_position
	mesh_instance.rotation = part_rotation
	if material == SurfaceMaterials.glass():
		mesh_instance.layers = DrivableVehicle.CAB_GLASS_LAYER  # see-through from the cab
	add_child(mesh_instance)


func _add_cylinder(
	part_name: String,
	radius: float,
	cylinder_height: float,
	part_position: Vector3,
	material: Material,
	rotate_to_axle: bool = false,
	parent: Node3D = null
) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	var cylinder_mesh := CylinderMesh.new()
	cylinder_mesh.top_radius = radius
	cylinder_mesh.bottom_radius = radius
	cylinder_mesh.height = cylinder_height
	cylinder_mesh.radial_segments = 24
	mesh_instance.mesh = cylinder_mesh
	mesh_instance.material_override = material
	mesh_instance.position = part_position
	if rotate_to_axle:
		mesh_instance.rotation.z = PI * 0.5
	(parent if parent != null else self).add_child(mesh_instance)


func _add_collision_box(shape_name: String, shape_size: Vector3, shape_position: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.name = shape_name
	var box_shape := BoxShape3D.new()
	box_shape.size = shape_size
	collision.shape = box_shape
	collision.position = shape_position
	add_child(collision)
