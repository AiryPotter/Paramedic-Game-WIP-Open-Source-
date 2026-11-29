@tool
extends Node3D
class_name TownDrivingMap

## Built-in low-poly town street loop around the training yard.

const GENERATED_NAME := "GeneratedTown"
const HOSPITAL_BAY_MIN := Vector2(85.0, -6.0) # world X,Z
const HOSPITAL_BAY_MAX := Vector2(100.0, 6.0)
const HOSPITAL_BAY_MARGIN: float = 0.5


func _ready() -> void:
	if get_node_or_null(GENERATED_NAME) == null:
		_build_town()


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var ambulance := get_tree().get_first_node_in_group("ambulance") as AmbulanceController
	if ambulance == null or ambulance.arrived_at_hospital:
		return
	if not ambulance.has_loaded_stretcher() or not ambulance.is_stopped():
		return
	if is_in_hospital_bay(ambulance.get_center_position()):
		ambulance.arrived_at_hospital = true
		GameState.record_event("ambulance_arrived_at_hospital")


func is_in_hospital_bay(world_position: Vector3) -> bool:
	return (
		world_position.x >= HOSPITAL_BAY_MIN.x - HOSPITAL_BAY_MARGIN
		and world_position.x <= HOSPITAL_BAY_MAX.x + HOSPITAL_BAY_MARGIN
		and world_position.z >= HOSPITAL_BAY_MIN.y - HOSPITAL_BAY_MARGIN
		and world_position.z <= HOSPITAL_BAY_MAX.y + HOSPITAL_BAY_MARGIN
	)


func get_hospital_bay_center() -> Vector3:
	var center := (HOSPITAL_BAY_MIN + HOSPITAL_BAY_MAX) * 0.5
	return Vector3(center.x, 0.0, center.y)


func _build_town() -> void:
	var generated := Node3D.new()
	generated.name = GENERATED_NAME
	add_child(generated)

	var asphalt := _make_material(Color(0.105, 0.12, 0.13, 1.0), 0.96)
	var sidewalk := _make_material(Color(0.55, 0.56, 0.53, 1.0), 0.9)
	var lane_paint := _make_material(Color(0.94, 0.82, 0.32, 1.0), 0.72)
	var crosswalk_paint := _make_material(Color(0.88, 0.9, 0.87, 1.0), 0.76)
	var window_material := _make_material(Color(0.12, 0.23, 0.29, 1.0), 0.3)

	# Four-sided town loop with a service street that connects the training yard.
	_add_road(generated, "NorthStreet", Vector3(80, 0.02, 7), Vector3(0, 0.005, -28), asphalt)
	_add_road(generated, "SouthStreet", Vector3(80, 0.02, 7), Vector3(0, 0.005, 28), asphalt)
	_add_road(generated, "WestStreet", Vector3(7, 0.02, 63), Vector3(-36, 0.005, 0), asphalt)
	_add_road(generated, "EastStreet", Vector3(7, 0.02, 63), Vector3(36, 0.005, 0), asphalt)
	_add_road(generated, "YardConnector", Vector3(6, 0.02, 63), Vector3(14, 0.005, 0), asphalt)
	_add_road(generated, "EastCrossStreet", Vector3(22, 0.02, 6), Vector3(25, 0.005, 0), asphalt)

	# Raised sidewalks and curbs around the town loop.
	_add_box(generated, "NorthSidewalk", Vector3(80, 0.14, 1.8), Vector3(0, 0.07, -33.2), sidewalk)
	_add_box(generated, "SouthSidewalk", Vector3(80, 0.14, 1.8), Vector3(0, 0.07, 33.2), sidewalk)
	_add_box(generated, "WestSidewalk", Vector3(1.8, 0.14, 63), Vector3(-41.2, 0.07, 0), sidewalk)
	_add_box(generated, "EastSidewalk", Vector3(1.8, 0.14, 63), Vector3(41.2, 0.07, 0), sidewalk)

	for x_position in range(-34, 35, 6):
		_add_box(
			generated,
			"NorthLaneDash",
			Vector3(2.2, 0.012, 0.16),
			Vector3(float(x_position), 0.022, -28),
			lane_paint
		)
		_add_box(
			generated,
			"SouthLaneDash",
			Vector3(2.2, 0.012, 0.16),
			Vector3(float(x_position), 0.022, 28),
			lane_paint
		)
	for z_position in range(-25, 26, 6):
		_add_box(
			generated,
			"WestLaneDash",
			Vector3(0.16, 0.012, 2.2),
			Vector3(-36, 0.022, float(z_position)),
			lane_paint
		)
		_add_box(
			generated,
			"EastLaneDash",
			Vector3(0.16, 0.012, 2.2),
			Vector3(36, 0.022, float(z_position)),
			lane_paint
		)
		_add_box(
			generated,
			"ConnectorLaneDash",
			Vector3(0.16, 0.012, 2.2),
			Vector3(14, 0.022, float(z_position)),
			lane_paint
		)
	for x_position in range(17, 35, 6):
		_add_box(
			generated,
			"CrossStreetLaneDash",
			Vector3(2.2, 0.012, 0.16),
			Vector3(float(x_position), 0.022, 0),
			lane_paint
		)

	_add_crosswalk(generated, Vector3(14, 0.022, -28), crosswalk_paint, true)
	_add_crosswalk(generated, Vector3(14, 0.022, 28), crosswalk_paint, true)
	_add_crosswalk(generated, Vector3(36, 0.022, 0), crosswalk_paint, false)

	_add_building(generated, "NorthWestShop", Vector3(-22, 2.6, -15), Vector3(14, 5.2, 14), Color(0.62, 0.57, 0.46, 1), window_material)
	_add_building(generated, "SouthWestShop", Vector3(-22, 2.6, 15), Vector3(14, 5.2, 14), Color(0.55, 0.64, 0.65, 1), window_material)
	_add_building(generated, "NorthEastShop", Vector3(24, 2.6, -15), Vector3(14, 5.2, 14), Color(0.68, 0.58, 0.49, 1), window_material)
	_add_building(generated, "SouthEastShop", Vector3(24, 2.6, 15), Vector3(14, 5.2, 14), Color(0.57, 0.63, 0.52, 1), window_material)

	_add_road_cone(generated, Vector3(10.7, 0.32, 11.0))
	_add_road_cone(generated, Vector3(10.7, 0.32, 14.2))
	_add_road_cone(generated, Vector3(10.7, 0.32, 17.4))
	_add_road_cone(generated, Vector3(17.3, 0.32, -11.0))
	_add_road_cone(generated, Vector3(17.3, 0.32, -14.2))
	_add_road_cone(generated, Vector3(17.3, 0.32, -17.4))
	_build_hospital_approach(generated)
	_build_hospital(generated)


func _build_hospital_approach(parent: Node3D) -> void:
	# Continue the east cross-street beyond the original 120 m training floor.
	var extended_ground := StaticBody3D.new()
	extended_ground.name = "HospitalGroundCollision"
	parent.add_child(extended_ground)
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(80.0, 0.2, 120.0)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(100.0, -0.1, 0.0)
	extended_ground.add_child(ground_shape)
	var grass_material := _make_material(Color(0.28, 0.37, 0.29, 1.0), 0.96)
	_add_box(parent, "HospitalGroundVisual", Vector3(80.0, 0.2, 120.0), Vector3(100.0, -0.1, 0.0), grass_material)

	var asphalt := _make_material(Color(0.105, 0.12, 0.13, 1.0), 0.96)
	_add_road(parent, "HospitalApproach", Vector3(50.0, 0.02, 8.0), Vector3(61.0, 0.005, 0.0), asphalt)
	var lane_paint := _make_material(Color(0.94, 0.82, 0.32, 1.0), 0.72)
	for x_position in range(42, 85, 6):
		_add_box(parent, "HospitalApproachDash", Vector3(2.2, 0.012, 0.16), Vector3(float(x_position), 0.022, 0.0), lane_paint)


func _build_hospital(parent: Node3D) -> void:
	var hospital := Node3D.new()
	hospital.name = "Hospital"
	parent.add_child(hospital)
	var concrete := _make_material(Color(0.68, 0.69, 0.66, 1.0), 0.92)
	_add_box(hospital, "Forecourt", Vector3(28.0, 0.025, 34.0), Vector3(98.0, 0.012, 0.0), concrete)

	var yellow := _make_material(Color(0.96, 0.76, 0.12, 1.0), 0.72)
	var bay_width := HOSPITAL_BAY_MAX.x - HOSPITAL_BAY_MIN.x
	var bay_depth := HOSPITAL_BAY_MAX.y - HOSPITAL_BAY_MIN.y
	var bay_center_x := (HOSPITAL_BAY_MIN.x + HOSPITAL_BAY_MAX.x) * 0.5
	_add_box(hospital, "BayLineNorth", Vector3(bay_width, 0.015, 0.14), Vector3(bay_center_x, 0.035, HOSPITAL_BAY_MIN.y), yellow)
	_add_box(hospital, "BayLineSouth", Vector3(bay_width, 0.015, 0.14), Vector3(bay_center_x, 0.035, HOSPITAL_BAY_MAX.y), yellow)
	_add_box(hospital, "BayLineWest", Vector3(0.14, 0.015, bay_depth), Vector3(HOSPITAL_BAY_MIN.x, 0.035, 0.0), yellow)
	_add_box(hospital, "BayLineEast", Vector3(0.14, 0.015, bay_depth), Vector3(HOSPITAL_BAY_MAX.x, 0.035, 0.0), yellow)

	var building := StaticBody3D.new()
	building.name = "HospitalBuilding"
	hospital.add_child(building)
	var building_mesh := BoxMesh.new()
	building_mesh.size = Vector3(20.0, 12.0, 36.0)
	var facade := MeshInstance3D.new()
	facade.name = "Facade"
	facade.mesh = building_mesh
	facade.material_override = _make_material(Color(0.84, 0.84, 0.8, 1.0), 0.9)
	facade.position = Vector3(116.0, 6.0, 0.0)
	building.add_child(facade)
	var building_shape := CollisionShape3D.new()
	building_shape.name = "BuildingCollision"
	var building_box := BoxShape3D.new()
	building_box.size = building_mesh.size
	building_shape.shape = building_box
	building_shape.position = facade.position
	building.add_child(building_shape)

	var entrance := BoxMesh.new()
	entrance.size = Vector3(0.12, 2.8, 4.0)
	var entrance_visual := MeshInstance3D.new()
	entrance_visual.name = "EmergencyEntrance"
	entrance_visual.mesh = entrance
	entrance_visual.position = Vector3(105.92, 1.4, 0.0)
	entrance_visual.material_override = _make_material(Color(0.22, 0.42, 0.52, 1.0), 0.3)
	hospital.add_child(entrance_visual)

	var canopy_material := _make_material(Color(0.12, 0.3, 0.55, 1.0), 0.34)
	_add_box(hospital, "BayCanopy", Vector3(15.0, 0.35, 15.0), Vector3(94.0, 5.6, 0.0), canopy_material)
	var pillar_material := _make_material(Color(0.72, 0.73, 0.7, 1.0), 0.88)
	for z_position in [-6.5, 6.5]:
		_add_box(hospital, "BayPillar", Vector3(0.4, 5.4, 0.4), Vector3(87.0, 2.7, z_position), pillar_material)
		_add_box(hospital, "BayPillar", Vector3(0.4, 5.4, 0.4), Vector3(101.0, 2.7, z_position), pillar_material)
	var sign_label := Label3D.new()
	sign_label.name = "EmergencySign"
	sign_label.text = "EMERGENCY"
	sign_label.font_size = 72
	sign_label.position = Vector3(105.75, 9.5, 0.0)
	sign_label.rotation.y = -PI * 0.5
	sign_label.modulate = Color(0.78, 0.08, 0.06, 1.0)
	hospital.add_child(sign_label)


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _add_road(parent: Node3D, part_name: String, box_size: Vector3, part_position: Vector3, material: Material) -> void:
	_add_box(parent, part_name, box_size, part_position, material)


func _add_box(parent: Node3D, part_name: String, box_size: Vector3, part_position: Vector3, material: Material) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	var box := BoxMesh.new()
	box.size = box_size
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.position = part_position
	parent.add_child(mesh_instance)
	return mesh_instance


func _add_building(
	parent: Node3D,
	part_name: String,
	part_position: Vector3,
	box_size: Vector3,
	wall_color: Color,
	window_material: Material
) -> void:
	var building := StaticBody3D.new()
	building.name = part_name
	building.position = part_position
	parent.add_child(building)
	var wall_material := _make_material(wall_color, 0.94)
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = box_size
	var wall_instance := MeshInstance3D.new()
	wall_instance.name = "Facade"
	wall_instance.mesh = wall_mesh
	wall_instance.material_override = wall_material
	building.add_child(wall_instance)
	var collision_shape := CollisionShape3D.new()
	collision_shape.name = "BuildingCollision"
	var collision_box := BoxShape3D.new()
	collision_box.size = box_size
	collision_shape.shape = collision_box
	building.add_child(collision_shape)

	for window_index in range(3):
		var window := BoxMesh.new()
		window.size = Vector3(2.1, 1.2, 0.06)
		var window_instance := MeshInstance3D.new()
		window_instance.name = "FrontWindow%d" % window_index
		window_instance.mesh = window
		window_instance.material_override = window_material
		window_instance.position = Vector3(-4.0 + window_index * 4.0, 0.1, -box_size.z * 0.5 - 0.04)
		building.add_child(window_instance)


func _add_crosswalk(parent: Node3D, center: Vector3, material: Material, across_x: bool) -> void:
	for stripe_index in range(6):
		var offset := float(stripe_index) * 0.7 - 1.75
		var stripe_size := Vector3(0.55, 0.012, 0.22) if across_x else Vector3(0.22, 0.012, 0.55)
		var stripe_position := center + (Vector3(offset, 0.0, 0.0) if across_x else Vector3(0.0, 0.0, offset))
		_add_box(parent, "CrosswalkStripe", stripe_size, stripe_position, material)


func _add_road_cone(parent: Node3D, cone_position: Vector3) -> void:
	var cone_body := StaticBody3D.new()
	cone_body.name = "RoadCone"
	cone_body.position = cone_position
	parent.add_child(cone_body)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.035
	cone_mesh.bottom_radius = 0.24
	cone_mesh.height = 0.64
	cone_mesh.radial_segments = 10
	var cone_material := _make_material(Color(0.95, 0.32, 0.06, 1.0), 0.84)
	var cone_instance := MeshInstance3D.new()
	cone_instance.name = "ConeVisual"
	cone_instance.mesh = cone_mesh
	cone_instance.material_override = cone_material
	cone_body.add_child(cone_instance)
	var cone_shape := CollisionShape3D.new()
	cone_shape.name = "ConeCollision"
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.22
	cylinder.height = 0.64
	cone_shape.shape = cylinder
	cone_body.add_child(cone_shape)
