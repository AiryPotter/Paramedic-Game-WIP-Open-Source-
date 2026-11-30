@tool
extends Node3D
class_name DriveWorld

## Everything outside the 24 x 24 m training lot: grass, a small town around the lot, the
## road to the hospital, cones, a sign, and the hospital with its ambulance bay. Built from
## code at start (like the parked vehicles), so it also shows in the editor. Early form:
## details such as bins, street lights and traffic poles come in Milestone 16b
## (documentation/GAME_DESIGN.md).
##
## Layout, in world metres (the lot is x and z from -12 to 12; vehicles face -Z):
##   - Town loop (the layout ChatGPT designed on the iPad, 2026-11-28): four 7 m streets
##     around the lot, North z = -28, South z = 28, West x = -36, East x = 36; a 6 m yard
##     connector along the lot's east side (x = 14); a cross street (z = 0) from it to East
##     Street; raised sidewalks around the outside; four shops in the blocks.
##   - North road: 8 m wide, x = 0, from the lot's north edge (z = -12) through the town's
##     North Street to z = -92.
##   - Corner at (0, -96), then the east road along z = -96 to x = 84.
##   - Hospital forecourt x 84..104; ambulance bay (yellow box) x 87..97, z -98.6..-93.4.
##   - Stopping with the loaded stretcher inside the bay completes the mission
##     (event "ambulance_arrived_at_hospital").
##
## Keeping the iPad's load small ("render only what you look at"):
##   - Godot already skips drawing anything outside the camera's view (frustum culling),
##     but only per object. So the grass and road are split into 40 m tiles: tiles
##     behind or beside the camera are not drawn at all.
##   - Small things (cones, signs, bay markings) also stop drawing beyond a set distance
##     (visibility_range_end), and the cameras see no further than 320 m. Fog hides
##     where things stop.
##   - Everything shares a handful of materials, so the GPU switches state rarely.

const TILE_SIZE: float = 40.0
const GRASS_MIN: Vector2 = Vector2(-60.0, -160.0)   ## x, z of the grass's corner
const GRASS_TILES: Vector2i = Vector2i(5, 5)        ## 200 x 200 m
const ROAD_WIDTH: float = 8.0
const NORTH_ROAD_START_Z: float = -12.0
const CORNER_CENTER: Vector2 = Vector2(0.0, -96.0)
const EAST_ROAD_END_X: float = 84.0
const BAY_MIN: Vector2 = Vector2(87.0, -98.6)       ## x, z
const BAY_MAX: Vector2 = Vector2(97.0, -93.4)
const BAY_MARGIN: float = 0.4                       ## how far the center may sit outside
const TOWN_STREET_WIDTH: float = 7.0
const CONNECTOR_WIDTH: float = 6.0
const TOWN_NORTH_Z: float = -28.0
const TOWN_SOUTH_Z: float = 28.0
const TOWN_WEST_X: float = -36.0
const TOWN_EAST_X: float = 36.0
const CONNECTOR_X: float = 14.0
const SIDEWALK_HEIGHT: float = 0.12                 ## low kerb: wheels and feet roll over it
const TOWN_SPEED_LIMIT_KMH: float = 30.0            ## matches the 30 sign (Milestone 16b)
const SPEEDING_TOLERANCE_KMH: float = 2.0
const SPEEDING_GRACE: float = 2.0                   ## s over the limit before it counts
const SPEEDING_COOLDOWN: float = 10.0               ## s between logged speeding events
const SMALL_PROP_RANGE: float = 90.0                ## m; cones and markings stop drawing
const SIGN_RANGE: float = 140.0

const ROAD_SHADER: Shader = preload("res://shaders/road.gdshader")
const GRASS_SHADER: Shader = preload("res://shaders/grass.gdshader")

var _road_material: ShaderMaterial
var _grass_material: ShaderMaterial
var _arrival_recorded: bool = false


func _ready() -> void:
	_road_material = ShaderMaterial.new()
	_road_material.shader = ROAD_SHADER
	_grass_material = ShaderMaterial.new()
	_grass_material.shader = GRASS_SHADER
	_build_ground()
	_build_roads()
	_build_town()
	_build_cones()
	_build_signs()
	_build_hospital()
	_build_street_details()
	if not Engine.is_editor_hint():
		_build_traffic()


# ======================================================================================
# Mission: arrival in the hospital bay
# ======================================================================================

var _speeding_time: float = 0.0
var _speeding_cooldown: float = 0.0


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_check_town_speeding(delta)
	if _arrival_recorded:
		return
	var ambulance := get_tree().get_first_node_in_group("ambulance") as AmbulanceController
	if ambulance == null or not ambulance.has_loaded_stretcher() or not ambulance.is_stopped():
		return
	if is_in_hospital_bay(ambulance.get_center_position()):
		_arrival_recorded = true
		ambulance.arrived_at_hospital = true
		GameState.record_event("ambulance_arrived_at_hospital")
		_request_hospital_transition()


## Milestone 16: a moment to read "Mission complete", then fade into the hospital
## interior. Only when this world is the running game (not inside the QA runner, which
## counts the request instead).
var hospital_transition_requests: int = 0
const ARRIVAL_PAUSE: float = 2.0


func _request_hospital_transition() -> void:
	hospital_transition_requests += 1
	if get_tree().current_scene != owner:
		return
	get_tree().create_timer(ARRIVAL_PAUSE).timeout.connect(GameState.go_to_hospital)


## Debrief (Milestone 17): driving over the town limit for more than a moment.
func _check_town_speeding(delta: float) -> void:
	_speeding_cooldown = maxf(_speeding_cooldown - delta, 0.0)
	var vehicle: DrivableVehicle = null
	for node in get_tree().get_nodes_in_group("drivable_vehicle"):
		var candidate := node as DrivableVehicle
		if candidate != null and candidate.is_being_driven():
			vehicle = candidate
	if vehicle == null or not is_in_town(vehicle.global_position):
		_speeding_time = 0.0
		return
	var speed_kmh := absf(vehicle.get_speed_kmh())
	if speed_kmh <= TOWN_SPEED_LIMIT_KMH + SPEEDING_TOLERANCE_KMH:
		_speeding_time = 0.0
		return
	_speeding_time += delta
	if _speeding_time >= SPEEDING_GRACE and _speeding_cooldown <= 0.0:
		_speeding_cooldown = SPEEDING_COOLDOWN
		GameState.record_event("speeding_in_town", {"vehicle": vehicle.display_name, "speed_kmh": roundi(speed_kmh)})


## Milestone 20: four simple cars loop the town streets, two each way, spread out.
func _build_traffic() -> void:
	var traffic := Node3D.new()
	traffic.name = "Traffic"
	add_child(traffic)
	var clockwise := PackedVector3Array([
		Vector3(TOWN_WEST_X, 0.0, TOWN_NORTH_Z), Vector3(TOWN_EAST_X, 0.0, TOWN_NORTH_Z),
		Vector3(TOWN_EAST_X, 0.0, TOWN_SOUTH_Z), Vector3(TOWN_WEST_X, 0.0, TOWN_SOUTH_Z),
	])
	var anticlockwise := clockwise.duplicate()
	anticlockwise.reverse()
	var cars := [
		[clockwise, 20.0, Color(0.85, 0.82, 0.2)],
		[clockwise, 148.0, Color(0.2, 0.55, 0.35)],
		[anticlockwise, 84.0, Color(0.55, 0.2, 0.6)],
		[anticlockwise, 212.0, Color(0.85, 0.85, 0.88)],
	]
	for index in range(cars.size()):
		var car := TrafficCar.new()
		car.name = "TrafficCar%d" % index
		# Set up (and placed on its lane) BEFORE it enters the world: added first, its body
		# would sit at the origin for one physics step, on top of the stretcher, and shove
		# the stretcher down through the floor.
		car.setup(cars[index][0], cars[index][1], cars[index][2])
		traffic.add_child(car)


func is_in_town(world_position: Vector3) -> bool:
	var half := TOWN_STREET_WIDTH * 0.5 + 2.0
	return (
		world_position.x >= TOWN_WEST_X - half and world_position.x <= TOWN_EAST_X + half
		and world_position.z >= TOWN_NORTH_Z - half and world_position.z <= TOWN_SOUTH_Z + half
	)


func is_in_hospital_bay(world_position: Vector3) -> bool:
	return (
		world_position.x >= BAY_MIN.x - BAY_MARGIN and world_position.x <= BAY_MAX.x + BAY_MARGIN
		and world_position.z >= BAY_MIN.y - BAY_MARGIN and world_position.z <= BAY_MAX.y + BAY_MARGIN
	)


## Middle of the bay at ground level (used by the QA tests to park there).
func get_hospital_bay_center() -> Vector3:
	var center := (BAY_MIN + BAY_MAX) * 0.5
	return Vector3(center.x, 0.0, center.y)


# ======================================================================================
# Ground: one collision box, grass drawn as tiles, invisible walls at the edge
# ======================================================================================

func _build_ground() -> void:
	var size := Vector2(GRASS_TILES) * TILE_SIZE
	var center := GRASS_MIN + size * 0.5
	var ground := StaticBody3D.new()
	ground.name = "GroundCollision"
	add_child(ground)
	_add_box_collision(ground, Vector3(size.x, 0.2, size.y), Vector3(center.x, -0.1, center.y))
	# Invisible walls so nobody walks or drives off the edge of the world.
	var walls := StaticBody3D.new()
	walls.name = "EdgeWalls"
	add_child(walls)
	_add_box_collision(walls, Vector3(size.x, 6.0, 1.0), Vector3(center.x, 3.0, GRASS_MIN.y))
	_add_box_collision(walls, Vector3(size.x, 6.0, 1.0), Vector3(center.x, 3.0, GRASS_MIN.y + size.y))
	_add_box_collision(walls, Vector3(1.0, 6.0, size.y), Vector3(GRASS_MIN.x, 3.0, center.y))
	_add_box_collision(walls, Vector3(1.0, 6.0, size.y), Vector3(GRASS_MIN.x + size.x, 3.0, center.y))

	var tiles := Node3D.new()
	tiles.name = "GrassTiles"
	add_child(tiles)
	var tile_mesh := PlaneMesh.new()
	tile_mesh.size = Vector2(TILE_SIZE, TILE_SIZE)
	for tile_x in range(GRASS_TILES.x):
		for tile_z in range(GRASS_TILES.y):
			var tile := MeshInstance3D.new()
			tile.name = "Grass_%d_%d" % [tile_x, tile_z]
			tile.mesh = tile_mesh
			tile.material_override = _grass_material
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Just under the lot (whose top is y = 0) so the two never flicker.
			tile.position = Vector3(
				GRASS_MIN.x + (tile_x + 0.5) * TILE_SIZE,
				-0.02,
				GRASS_MIN.y + (tile_z + 0.5) * TILE_SIZE
			)
			tiles.add_child(tile)


# ======================================================================================
# Roads: 40 m tiles of road shader (asphalt, edge lines, dashed center line)
# ======================================================================================

func _build_roads() -> void:
	var roads := Node3D.new()
	roads.name = "Roads"
	add_child(roads)
	# North road, lot edge to the corner, crossing the town's North Street.
	var north_end := CORNER_CENTER.y + ROAD_WIDTH * 0.5
	var crossing_south := TOWN_NORTH_Z + TOWN_STREET_WIDTH * 0.5
	var crossing_north := TOWN_NORTH_Z - TOWN_STREET_WIDTH * 0.5
	_add_road_run(roads, Vector2(0.0, NORTH_ROAD_START_Z), Vector2(0.0, crossing_south), Vector2(0.0, -1.0))
	_add_road_run(roads, Vector2(0.0, crossing_north), Vector2(0.0, north_end), Vector2(0.0, -1.0))
	_add_junction(roads, Vector2(0.0, TOWN_NORTH_Z), Vector2(ROAD_WIDTH, TOWN_STREET_WIDTH))
	# East road, corner to the hospital forecourt.
	var east_start := CORNER_CENTER.x + ROAD_WIDTH * 0.5
	_add_road_run(roads, Vector2(east_start, CORNER_CENTER.y), Vector2(EAST_ROAD_END_X, CORNER_CENTER.y), Vector2(1.0, 0.0))
	# The corner square: plain asphalt (no center line).
	_add_road_tile(roads, "Corner", CORNER_CENTER, Vector2(0.0, -1.0), ROAD_WIDTH, false)


## Splits a straight run into tiles of at most TILE_SIZE so each can be culled.
func _add_road_run(parent: Node3D, from: Vector2, to: Vector2, direction: Vector2, width: float = ROAD_WIDTH) -> void:
	var length := from.distance_to(to)
	var count := ceili(length / TILE_SIZE)
	var piece := length / count
	for index in range(count):
		var center := from + direction * piece * (index + 0.5)
		_add_road_tile(parent, "Road_%d_%d" % [roundi(center.x), roundi(center.y)], center, direction, piece, true, width)


func _add_road_tile(
	parent: Node3D,
	tile_name: String,
	center: Vector2,
	direction: Vector2,
	length: float,
	center_line: bool,
	width: float = ROAD_WIDTH
) -> void:
	var tile := MeshInstance3D.new()
	tile.name = tile_name
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)   # x across the road, z along it
	tile.mesh = plane
	tile.material_override = _road_material
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.position = Vector3(center.x, 0.004, center.y)
	tile.rotation.y = atan2(-direction.x, -direction.y)   # plane's -Z along the road
	tile.set_instance_shader_parameter("road_direction", direction)
	tile.set_instance_shader_parameter("road_width", width)
	tile.set_instance_shader_parameter("center_line", 1.0 if center_line else 0.0)
	tile.set_instance_shader_parameter("edge_lines", 1.0 if center_line else 0.0)
	parent.add_child(tile)


## Plain asphalt where roads meet, so their painted lines don't cross each other.
func _add_junction(parent: Node3D, center: Vector2, size: Vector2) -> void:
	var tile := MeshInstance3D.new()
	tile.name = "Junction_%d_%d" % [roundi(center.x), roundi(center.y)]
	var plane := PlaneMesh.new()
	plane.size = size
	tile.mesh = plane
	tile.material_override = _road_material
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.position = Vector3(center.x, 0.004, center.y)
	tile.set_instance_shader_parameter("road_width", size.x)
	tile.set_instance_shader_parameter("center_line", 0.0)
	tile.set_instance_shader_parameter("edge_lines", 0.0)
	parent.add_child(tile)


# ======================================================================================
# Town: street loop, yard connector, cross street, sidewalks and shops
# ======================================================================================

func _build_town() -> void:
	var town := Node3D.new()
	town.name = "Town"
	add_child(town)
	var half := TOWN_STREET_WIDTH * 0.5
	var connector_half := CONNECTOR_WIDTH * 0.5
	var east := Vector2(1.0, 0.0)
	var south := Vector2(0.0, 1.0)

	# Streets, broken at every junction.
	for street_z in [TOWN_NORTH_Z, TOWN_SOUTH_Z]:
		var west_start := TOWN_WEST_X + half
		var east_end := TOWN_EAST_X - half
		if street_z == TOWN_NORTH_Z:
			# The north road crosses here (its junction is built with the roads).
			_add_road_run(town, Vector2(west_start, street_z), Vector2(-ROAD_WIDTH * 0.5, street_z), east, TOWN_STREET_WIDTH)
			_add_road_run(town, Vector2(ROAD_WIDTH * 0.5, street_z), Vector2(CONNECTOR_X - connector_half, street_z), east, TOWN_STREET_WIDTH)
		else:
			_add_road_run(town, Vector2(west_start, street_z), Vector2(CONNECTOR_X - connector_half, street_z), east, TOWN_STREET_WIDTH)
		_add_road_run(town, Vector2(CONNECTOR_X + connector_half, street_z), Vector2(east_end, street_z), east, TOWN_STREET_WIDTH)
		_add_junction(town, Vector2(CONNECTOR_X, street_z), Vector2(CONNECTOR_WIDTH, TOWN_STREET_WIDTH))
		_add_junction(town, Vector2(TOWN_WEST_X, street_z), Vector2(TOWN_STREET_WIDTH, TOWN_STREET_WIDTH))
		_add_junction(town, Vector2(TOWN_EAST_X, street_z), Vector2(TOWN_STREET_WIDTH, TOWN_STREET_WIDTH))
	var north_inner := TOWN_NORTH_Z + half
	var south_inner := TOWN_SOUTH_Z - half
	_add_road_run(town, Vector2(TOWN_WEST_X, north_inner), Vector2(TOWN_WEST_X, south_inner), south, TOWN_STREET_WIDTH)
	# East Street and the yard connector meet the cross street at z = 0.
	for street in [[TOWN_EAST_X, TOWN_STREET_WIDTH], [CONNECTOR_X, CONNECTOR_WIDTH]]:
		var x: float = street[0]
		var width: float = street[1]
		_add_road_run(town, Vector2(x, north_inner), Vector2(x, -connector_half), south, width)
		_add_road_run(town, Vector2(x, connector_half), Vector2(x, south_inner), south, width)
		_add_junction(town, Vector2(x, 0.0), Vector2(width, CONNECTOR_WIDTH))
	_add_road_run(town, Vector2(CONNECTOR_X + connector_half, 0.0), Vector2(TOWN_EAST_X - half, 0.0), east, CONNECTOR_WIDTH)

	# Raised sidewalks around the outside of the loop, open where the north road passes.
	var kerb_body := _static_body(town)
	kerb_body.name = "Sidewalks"
	var pavement := SurfaceMaterials.concrete(Color(0.6, 0.6, 0.57))
	var outer_x := TOWN_EAST_X + half + 0.9
	var outer_z := TOWN_SOUTH_Z + half + 0.9
	var gap := ROAD_WIDTH * 0.5 + 0.3
	_add_sidewalk(town, kerb_body, Vector3(outer_x - gap, 0.0, 1.8), Vector3((-outer_x - gap) * 0.5, 0.0, -outer_z), pavement)
	_add_sidewalk(town, kerb_body, Vector3(outer_x - gap, 0.0, 1.8), Vector3((outer_x + gap) * 0.5, 0.0, -outer_z), pavement)
	_add_sidewalk(town, kerb_body, Vector3(outer_x * 2.0, 0.0, 1.8), Vector3(0.0, 0.0, outer_z), pavement)
	_add_sidewalk(town, kerb_body, Vector3(1.8, 0.0, outer_z * 2.0), Vector3(-outer_x, 0.0, 0.0), pavement)
	_add_sidewalk(town, kerb_body, Vector3(1.8, 0.0, outer_z * 2.0), Vector3(outer_x, 0.0, 0.0), pavement)

	# Shops in the four blocks (sizes and colours from the iPad layout).
	var shops := [
		["NorthWestShop", Vector3(-22.0, 0.0, -15.0), Color(0.62, 0.57, 0.46)],
		["SouthWestShop", Vector3(-22.0, 0.0, 15.0), Color(0.55, 0.64, 0.65)],
		["NorthEastShop", Vector3(25.0, 0.0, -15.0), Color(0.68, 0.58, 0.49)],
		["SouthEastShop", Vector3(25.0, 0.0, 15.0), Color(0.57, 0.63, 0.52)],
	]
	for shop in shops:
		_add_shop(town, shop[0], shop[1], Vector3(13.0, 5.2, 13.0), shop[2])


## A kerb-height strip of pavement. size.y is ignored (always SIDEWALK_HEIGHT).
func _add_sidewalk(parent: Node3D, body: StaticBody3D, size: Vector3, center: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(size.x, SIDEWALK_HEIGHT, size.z)
	var walk_position := Vector3(center.x, SIDEWALK_HEIGHT * 0.5, center.z)
	var walk := _add_mesh(parent, box, walk_position, material, 0.0)
	walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_box_collision(body, box.size, walk_position)


## A plain shop: walls, a band of windows front and back, and a door facing north.
func _add_shop(parent: Node3D, shop_name: String, ground_center: Vector3, size: Vector3, wall_color: Color) -> void:
	var shop := Node3D.new()
	shop.name = shop_name
	shop.position = ground_center
	parent.add_child(shop)
	var walls := BoxMesh.new()
	walls.size = size
	_add_mesh(shop, walls, Vector3(0.0, size.y * 0.5, 0.0), SurfaceMaterials.concrete(wall_color), 0.0)
	_add_box_collision(_static_body(shop), size, Vector3(0.0, size.y * 0.5, 0.0))
	var window := BoxMesh.new()
	window.size = Vector3(2.1, 1.2, 0.06)
	for side in [-1.0, 1.0]:
		for index in range(3):
			var window_position := Vector3(-4.0 + index * 4.0, 2.8, side * (size.z * 0.5 + 0.03))
			_add_mesh(shop, window, window_position, SurfaceMaterials.glass(), SIGN_RANGE)
	var door := BoxMesh.new()
	door.size = Vector3(1.4, 2.2, 0.06)
	_add_mesh(shop, door, Vector3(0.0, 1.1, -(size.z * 0.5 + 0.035)), SurfaceMaterials.plastic(Color(0.25, 0.2, 0.16)), SIGN_RANGE)


# ======================================================================================
# Cones around the outside of the corner, and the HOSPITAL sign
# ======================================================================================

func _build_cones() -> void:
	var cones := Node3D.new()
	cones.name = "Cones"
	add_child(cones)
	var outer_x := CORNER_CENTER.x - ROAD_WIDTH * 0.5 - 0.6
	var outer_z := CORNER_CENTER.y - ROAD_WIDTH * 0.5 - 0.6
	var spots: Array[Vector2] = []
	for step in range(4):
		spots.append(Vector2(outer_x, CORNER_CENTER.y + 3.0 - step * 2.0))
	for step in range(4):
		spots.append(Vector2(CORNER_CENTER.x - 2.0 + step * 2.2, outer_z))
	# Beside the yard connector street (the iPad town's cones).
	for z in [11.0, 14.2, 17.4]:
		spots.append(Vector2(CONNECTOR_X - CONNECTOR_WIDTH * 0.5 - 0.4, z))
		spots.append(Vector2(CONNECTOR_X + CONNECTOR_WIDTH * 0.5 + 0.4, -z))
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.04
	cone_mesh.bottom_radius = 0.17
	cone_mesh.height = 0.55
	cone_mesh.radial_segments = 12
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(0.38, 0.04, 0.38)
	var stripe_mesh := CylinderMesh.new()
	stripe_mesh.top_radius = 0.085
	stripe_mesh.bottom_radius = 0.115
	stripe_mesh.height = 0.1
	stripe_mesh.radial_segments = 12
	for index in range(spots.size()):
		# Light rigid bodies: the ambulance knocks them over instead of stopping dead.
		var cone := RigidBody3D.new()
		cone.name = "Cone%d" % index
		cone.mass = 3.0
		cone.position = Vector3(spots[index].x, 0.0, spots[index].y)
		cones.add_child(cone)
		_add_mesh(cone, cone_mesh, Vector3(0.0, 0.3, 0.0), SurfaceMaterials.plastic(Color(0.95, 0.38, 0.05)), SMALL_PROP_RANGE)
		_add_mesh(cone, stripe_mesh, Vector3(0.0, 0.33, 0.0), SurfaceMaterials.lamp(Color(0.95, 0.95, 0.92), 0.15), SMALL_PROP_RANGE)
		_add_mesh(cone, base_mesh, Vector3(0.0, 0.02, 0.0), SurfaceMaterials.rubber(), SMALL_PROP_RANGE)
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.15
		cylinder.height = 0.58
		shape.shape = cylinder
		shape.position.y = 0.29
		cone.add_child(shape)


func _build_signs() -> void:
	# Beside the north road before the corner, facing drivers coming from the lot.
	var post := Node3D.new()
	post.name = "HospitalSign"
	post.position = Vector3(ROAD_WIDTH * 0.5 + 1.2, 0.0, CORNER_CENTER.y + 14.0)
	add_child(post)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.05
	pole.height = 2.6
	_add_mesh(post, pole, Vector3(0.0, 1.3, 0.0), SurfaceMaterials.metal(Color(0.7, 0.72, 0.74)), SIGN_RANGE)
	var board := BoxMesh.new()
	board.size = Vector3(2.2, 0.8, 0.06)
	_add_mesh(post, board, Vector3(0.0, 2.5, 0.0), SurfaceMaterials.plastic(Color(0.1, 0.3, 0.62)), SIGN_RANGE)
	var label := _add_label(post, "HOSPITAL  →", Vector3(0.0, 2.5, 0.04), 56, Color(1, 1, 1))
	label.visibility_range_end = SIGN_RANGE
	_add_box_collision(_static_body(post), Vector3(0.12, 2.6, 0.12), Vector3(0.0, 1.3, 0.0))


# ======================================================================================
# Hospital: building, canopy over the ambulance bay, forecourt and bay markings
# ======================================================================================

func _build_hospital() -> void:
	var hospital := Node3D.new()
	hospital.name = "Hospital"
	add_child(hospital)
	var bay_center := (BAY_MIN + BAY_MAX) * 0.5

	# Forecourt: pale concrete from the end of the road to the building.
	var forecourt := PlaneMesh.new()
	forecourt.size = Vector2(20.0, 26.0)
	var forecourt_instance := _add_mesh(hospital, forecourt, Vector3(94.0, 0.006, bay_center.y), SurfaceMaterials.concrete(Color(0.62, 0.62, 0.6)), 0.0)
	forecourt_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Ambulance bay: yellow outline and a painted AMBULANCE word.
	var paint := SurfaceMaterials.plastic(Color(0.95, 0.75, 0.1))
	var bay_size := BAY_MAX - BAY_MIN
	var long_line := BoxMesh.new()
	long_line.size = Vector3(bay_size.x, 0.01, 0.15)
	var short_line := BoxMesh.new()
	short_line.size = Vector3(0.15, 0.01, bay_size.y)
	_add_mesh(hospital, long_line, Vector3(bay_center.x, 0.012, BAY_MIN.y), paint, SMALL_PROP_RANGE)
	_add_mesh(hospital, long_line, Vector3(bay_center.x, 0.012, BAY_MAX.y), paint, SMALL_PROP_RANGE)
	_add_mesh(hospital, short_line, Vector3(BAY_MIN.x, 0.012, bay_center.y), paint, SMALL_PROP_RANGE)
	_add_mesh(hospital, short_line, Vector3(BAY_MAX.x, 0.012, bay_center.y), paint, SMALL_PROP_RANGE)
	var word := _add_label(hospital, "AMBULANCE", Vector3(BAY_MIN.x + 1.4, 0.02, bay_center.y), 96, Color(0.95, 0.75, 0.1))
	word.rotation = Vector3(-PI * 0.5, -PI * 0.5, 0.0)   # flat on the ground, read on arrival
	word.visibility_range_end = SMALL_PROP_RANGE

	# Building: one block with a glass entrance and a red EMERGENCY sign.
	var building_body := _static_body(hospital)
	var block := BoxMesh.new()
	block.size = Vector3(26.0, 13.0, 44.0)
	var block_position := Vector3(113.0, 6.5, -96.0)
	_add_mesh(hospital, block, block_position, SurfaceMaterials.concrete(Color(0.86, 0.85, 0.8)), 0.0)
	_add_box_collision(building_body, block.size, block_position)
	var window_band := BoxMesh.new()
	window_band.size = Vector3(0.1, 1.4, 40.0)
	for floor_index in range(3):
		_add_mesh(hospital, window_band, Vector3(99.96, 4.8 + floor_index * 3.2, -96.0), SurfaceMaterials.glass(), 0.0)
	var doors := BoxMesh.new()
	doors.size = Vector3(0.12, 2.6, 4.0)
	_add_mesh(hospital, doors, Vector3(99.95, 1.3, bay_center.y), SurfaceMaterials.glass(), 0.0)
	var sign_board := BoxMesh.new()
	sign_board.size = Vector3(0.2, 1.1, 7.0)
	_add_mesh(hospital, sign_board, Vector3(99.9, 9.6, bay_center.y), SurfaceMaterials.plastic(Color(0.96, 0.96, 0.94)), 0.0)
	var emergency := _add_label(hospital, "EMERGENCY", Vector3(99.78, 9.6, bay_center.y), 200, Color(0.8, 0.08, 0.06))
	emergency.rotation.y = -PI * 0.5   # facing the road (-X)

	# Canopy over the bay: four pillars and a roof, high enough for the ambulance.
	var pillar := BoxMesh.new()
	pillar.size = Vector3(0.4, 5.6, 0.4)
	var canopy_body := _static_body(hospital)
	for pillar_x in [86.0, 99.0]:
		for pillar_z in [BAY_MIN.y - 2.0, BAY_MAX.y + 2.0]:
			var pillar_position := Vector3(pillar_x, 2.8, pillar_z)
			_add_mesh(hospital, pillar, pillar_position, SurfaceMaterials.concrete(Color(0.8, 0.8, 0.78)), 0.0)
			_add_box_collision(canopy_body, pillar.size, pillar_position)
	var roof := BoxMesh.new()
	roof.size = Vector3(14.5, 0.35, (BAY_MAX.y - BAY_MIN.y) + 5.2)
	_add_mesh(hospital, roof, Vector3(92.5, 5.75, bay_center.y), SurfaceMaterials.paint(Color(0.12, 0.3, 0.55)), 0.0)


# ======================================================================================
# Milestone 16b: low-cost town and hospital road details
# ======================================================================================

func _build_street_details() -> void:
	_build_roadside_sidewalks()
	_build_streetlights()
	_build_traffic_control()
	_build_street_bins()
	_build_roadside_buildings()


## Sidewalk strips along the hospital road, with a gap at the town crossing.
func _build_roadside_sidewalks() -> void:
	var sidewalks := Node3D.new()
	sidewalks.name = "RoadsideSidewalks"
	add_child(sidewalks)
	var collision := _static_body(sidewalks)
	collision.name = "SidewalkCollision"
	var material := SurfaceMaterials.concrete(Color(0.6, 0.6, 0.57))
	var sidewalk_width := 1.6
	var north_road_x := ROAD_WIDTH * 0.5 + sidewalk_width * 0.5 + 0.35
	var north_segments := [[NORTH_ROAD_START_Z, TOWN_NORTH_Z + TOWN_STREET_WIDTH * 0.5], [TOWN_NORTH_Z - TOWN_STREET_WIDTH * 0.5, CORNER_CENTER.y + ROAD_WIDTH * 0.5]]
	for side in [-1.0, 1.0]:
		for segment in north_segments:
			var z_start: float = segment[0]
			var z_end: float = segment[1]
			var length := absf(z_end - z_start)
			var center_z := (z_start + z_end) * 0.5
			_add_sidewalk(
				sidewalks,
				collision,
				Vector3(sidewalk_width, 0.0, length),
				Vector3(side * north_road_x, 0.0, center_z),
				material
			)

	# Continue both verges beside the east road, stopping before the hospital forecourt.
	var east_length := EAST_ROAD_END_X - ROAD_WIDTH * 0.5
	for side in [-1.0, 1.0]:
		_add_sidewalk(
			sidewalks,
			collision,
			Vector3(east_length, 0.0, sidewalk_width),
			Vector3((ROAD_WIDTH * 0.5 + EAST_ROAD_END_X) * 0.5, 0.0, CORNER_CENTER.y + side * (ROAD_WIDTH * 0.5 + sidewalk_width * 0.5 + 0.35)),
			material
		)


## Emissive lamp meshes only: no Light3D nodes or per-frame scripts.
func _build_streetlights() -> void:
	var lights := Node3D.new()
	lights.name = "StreetLights"
	add_child(lights)
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.055
	pole_mesh.bottom_radius = 0.085
	pole_mesh.height = 5.2
	pole_mesh.radial_segments = 8
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(1.35, 0.1, 0.1)
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.55, 0.16, 0.32)
	var pole_material := SurfaceMaterials.metal(Color(0.28, 0.31, 0.32))
	var arm_material := SurfaceMaterials.metal(Color(0.34, 0.36, 0.36))
	var lamp_material := SurfaceMaterials.lamp(Color(1.0, 0.82, 0.48), 0.3)

	# Alternate sides so the poles stay clear of the road and loading route.
	var north_zs := [-18.0, -40.0, -56.0, -72.0]
	for index in range(north_zs.size()):
		var side := -1.0 if index % 2 == 0 else 1.0
		_add_streetlight(
			lights,
			"NorthRoadLight%d" % index,
			Vector3(side * 5.7, 0.0, north_zs[index]),
			Vector3(-side, 0.0, 0.0),
			pole_mesh,
			arm_mesh,
			head_mesh,
			pole_material,
			arm_material,
			lamp_material
		)
	# One extra lamp marks the bend itself without crowding either signal pole.
	_add_streetlight(
		lights,
		"CornerLight",
		Vector3(-5.7, 0.0, -101.2),
		Vector3(0.0, 0.0, 1.0),
		pole_mesh,
		arm_mesh,
		head_mesh,
		pole_material,
		arm_material,
		lamp_material
	)
	var east_positions := [[14.0, -90.8], [32.0, -101.2], [50.0, -90.8], [68.0, -101.2]]
	for index in range(east_positions.size()):
		var side := -1.0 if index % 2 == 0 else 1.0
		_add_streetlight(
			lights,
			"EastRoadLight%d" % index,
			Vector3(east_positions[index][0], 0.0, east_positions[index][1]),
			Vector3(0.0, 0.0, side),
			pole_mesh,
			arm_mesh,
			head_mesh,
			pole_material,
			arm_material,
			lamp_material
		)


func _add_streetlight(
	parent: Node3D,
	light_name: String,
	world_position: Vector3,
	arm_direction: Vector3,
	pole_mesh: CylinderMesh,
	arm_mesh: BoxMesh,
	head_mesh: BoxMesh,
	pole_material: Material,
	arm_material: Material,
	lamp_material: Material
) -> void:
	var light := Node3D.new()
	light.name = light_name
	light.position = world_position
	light.add_to_group("road_street_light")
	parent.add_child(light)
	_add_mesh(light, pole_mesh, Vector3(0.0, 2.6, 0.0), pole_material, SIGN_RANGE)
	var arm_angle := atan2(-arm_direction.z, arm_direction.x)
	var arm := _add_mesh(
		light,
		arm_mesh,
		arm_direction * 0.62 + Vector3(0.0, 5.0, 0.0),
		arm_material,
		SIGN_RANGE
	)
	arm.rotation.y = arm_angle
	_add_mesh(
		light,
		head_mesh,
		arm_direction * 1.28 + Vector3(0.0, 4.9, 0.0),
		lamp_material,
		SIGN_RANGE
	)


func _build_traffic_control() -> void:
	var traffic := Node3D.new()
	traffic.name = "TrafficControl"
	add_child(traffic)
	_add_traffic_signal(traffic, "NorthApproachSignal", Vector3(-5.8, 0.0, -90.6), 0.0)
	_add_traffic_signal(traffic, "EastApproachSignal", Vector3(8.5, 0.0, -101.4), -PI * 0.5)
	_add_road_sign(traffic, "NorthStopSign", Vector3(5.8, 0.0, -88.0), "STOP", Color(0.76, 0.08, 0.07), Color.WHITE, 0.0)
	_add_road_sign(traffic, "NorthSpeedSign", Vector3(-5.8, 0.0, -48.0), "30", Color(0.92, 0.94, 0.94), Color(0.08, 0.14, 0.18), 0.0)
	_add_road_sign(traffic, "HospitalGiveWaySign", Vector3(47.0, 0.0, -90.7), "GIVE\nWAY", Color(0.92, 0.94, 0.94), Color(0.72, 0.08, 0.06), -PI * 0.5)
	_add_road_sign(traffic, "EastSpeedSign", Vector3(29.0, 0.0, -101.3), "30", Color(0.92, 0.94, 0.94), Color(0.08, 0.14, 0.18), -PI * 0.5)


func _add_traffic_signal(parent: Node3D, signal_name: String, world_position: Vector3, facing_yaw: float) -> void:
	var signal_root := Node3D.new()
	signal_root.name = signal_name
	signal_root.position = world_position
	signal_root.add_to_group("road_traffic_signal")
	parent.add_child(signal_root)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.055
	pole.bottom_radius = 0.075
	pole.height = 4.2
	pole.radial_segments = 8
	_add_mesh(signal_root, pole, Vector3(0.0, 2.1, 0.0), SurfaceMaterials.metal(Color(0.25, 0.27, 0.28)), SIGN_RANGE)
	var housing := Node3D.new()
	housing.position = Vector3(0.0, 3.72, 0.0)
	housing.rotation.y = facing_yaw
	signal_root.add_child(housing)
	var casing := BoxMesh.new()
	casing.size = Vector3(0.42, 1.18, 0.3)
	_add_mesh(housing, casing, Vector3.ZERO, SurfaceMaterials.rubber(Color(0.025, 0.03, 0.035)), SIGN_RANGE)
	var lens := SphereMesh.new()
	lens.radius = 0.105
	lens.height = 0.12
	lens.radial_segments = 8
	lens.rings = 4
	var lens_positions := [Vector3(0.0, 0.34, 0.18), Vector3(0.0, 0.0, 0.18), Vector3(0.0, -0.34, 0.18)]
	var lens_colors := [Color(0.9, 0.08, 0.06), Color(0.95, 0.52, 0.04), Color(0.12, 0.72, 0.22)]
	for index in range(lens_positions.size()):
		_add_mesh(housing, lens, lens_positions[index], SurfaceMaterials.lamp(lens_colors[index], 0.22), SIGN_RANGE)


func _add_road_sign(
	parent: Node3D,
	sign_name: String,
	world_position: Vector3,
	text: String,
	board_color: Color,
	text_color: Color,
	facing_yaw: float
) -> void:
	var sign := Node3D.new()
	sign.name = sign_name
	sign.position = world_position
	sign.add_to_group("road_sign")
	parent.add_child(sign)
	var post := CylinderMesh.new()
	post.top_radius = 0.045
	post.bottom_radius = 0.06
	post.height = 2.3
	post.radial_segments = 8
	_add_mesh(sign, post, Vector3(0.0, 1.15, 0.0), SurfaceMaterials.metal(Color(0.62, 0.64, 0.63)), SIGN_RANGE)
	var board := BoxMesh.new()
	board.size = Vector3(1.0, 0.72, 0.1)
	var board_instance := _add_mesh(sign, board, Vector3(0.0, 2.0, 0.0), SurfaceMaterials.plastic(board_color), SIGN_RANGE)
	board_instance.rotation.y = facing_yaw
	var label := _add_label(sign, text, Vector3(0.0, 2.0, 0.065), 32, text_color)
	label.rotation.y = facing_yaw
	label.visibility_range_end = SIGN_RANGE


func _build_street_bins() -> void:
	var bins := Node3D.new()
	bins.name = "StreetBins"
	add_child(bins)
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.62, 0.82, 0.62)
	var lid_mesh := BoxMesh.new()
	lid_mesh.size = Vector3(0.68, 0.12, 0.7)
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.075
	wheel_mesh.bottom_radius = 0.075
	wheel_mesh.height = 0.07
	wheel_mesh.radial_segments = 8
	var positions := [
		Vector3(-6.3, 0.0, -42.0),
		Vector3(6.3, 0.0, -64.0),
		Vector3(38.0, 0.0, -90.8),
		Vector3(98.7, 0.0, -102.4),
		Vector3(98.7, 0.0, -89.6),
	]
	var bin_colors := [Color(0.12, 0.38, 0.23), Color(0.13, 0.25, 0.48), Color(0.13, 0.38, 0.25), Color(0.13, 0.38, 0.25), Color(0.13, 0.25, 0.48)]
	for index in range(positions.size()):
		var bin := Node3D.new()
		bin.name = "StreetBin%d" % index
		bin.position = positions[index]
		bin.add_to_group("street_bin")
		bins.add_child(bin)
		var material := SurfaceMaterials.plastic(bin_colors[index])
		_add_mesh(bin, body_mesh, Vector3(0.0, 0.48, 0.0), material, SIGN_RANGE)
		_add_mesh(bin, lid_mesh, Vector3(0.0, 0.95, 0.0), SurfaceMaterials.rubber(Color(0.07, 0.08, 0.08)), SIGN_RANGE)
		for side in [-1.0, 1.0]:
			var wheel := _add_mesh(bin, wheel_mesh, Vector3(side * 0.2, 0.12, 0.28), SurfaceMaterials.rubber(), SIGN_RANGE)
			wheel.rotation.x = PI * 0.5


func _build_roadside_buildings() -> void:
	var buildings := Node3D.new()
	buildings.name = "RoadsideBuildings"
	add_child(buildings)
	_add_roadside_building(
		buildings,
		"WestRoadsideBuilding",
		Vector3(-18.0, 0.0, -53.0),
		Vector3(12.0, 4.0, 14.0),
		1.0,
		Color(0.62, 0.59, 0.51)
	)
	_add_roadside_building(
		buildings,
		"EastRoadsideBuilding",
		Vector3(19.0, 0.0, -70.0),
		Vector3(10.0, 3.8, 12.0),
		-1.0,
		Color(0.52, 0.61, 0.62)
	)


func _add_roadside_building(
	parent: Node3D,
	building_name: String,
	ground_center: Vector3,
	size: Vector3,
	road_facing_side: float,
	wall_color: Color
) -> void:
	var building := Node3D.new()
	building.name = building_name
	building.position = ground_center
	building.add_to_group("roadside_building")
	parent.add_child(building)
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = size
	_add_mesh(building, wall_mesh, Vector3(0.0, size.y * 0.5, 0.0), SurfaceMaterials.concrete(wall_color), SIGN_RANGE)
	var collision := _static_body(building)
	_add_box_collision(collision, size, Vector3(0.0, size.y * 0.5, 0.0))
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(size.x + 0.35, 0.2, size.z + 0.35)
	_add_mesh(building, roof_mesh, Vector3(0.0, size.y + 0.1, 0.0), SurfaceMaterials.rubber(Color(0.22, 0.25, 0.26)), SIGN_RANGE)
	var window_mesh := BoxMesh.new()
	window_mesh.size = Vector3(0.08, 1.0, 1.8)
	for window_z in [-size.z * 0.28, 0.0, size.z * 0.28]:
		_add_mesh(
			building,
			window_mesh,
			Vector3(road_facing_side * (size.x * 0.5 + 0.045), size.y * 0.58, window_z),
			SurfaceMaterials.glass(),
			SIGN_RANGE
		)


# ======================================================================================
# Small helpers
# ======================================================================================

## A mesh with a shared material. range_end > 0 stops drawing it beyond that distance.
func _add_mesh(parent: Node3D, mesh: Mesh, mesh_position: Vector3, material: Material, range_end: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = mesh_position
	if range_end > 0.0:
		instance.visibility_range_end = range_end
		instance.visibility_range_end_margin = 8.0
		instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(instance)
	return instance


func _add_label(parent: Node3D, text: String, label_position: Vector3, font_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.01
	label.modulate = color
	label.outline_size = 0
	label.position = label_position
	label.double_sided = false
	parent.add_child(label)
	return label


func _static_body(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	parent.add_child(body)
	return body


func _add_box_collision(body: CollisionObject3D, box_size: Vector3, box_position: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	shape.position = box_position
	body.add_child(shape)
