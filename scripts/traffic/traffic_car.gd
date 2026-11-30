extends AnimatableBody3D
class_name TrafficCar

## Milestone 20: a simple traffic car looping the town streets.
##
##   - Kinematic: it follows its lane exactly (no physics fights, cheap on the iPad). Other
##     bodies collide with it as with a moving wall; it never gets pushed.
##   - Drives on the right of its route at TOWN cruise speed (under the 30 sign), slows
##     for corners, and stops for anything in front of it (other cars, the player, the
##     ambulance). It checks a car-wide box ahead each physics tick, not a single ray: a
##     ray at one height passed over the ambulance's low cargo floor into its open rear.
##   - With the ambulance's siren on and the ambulance within PULL_OVER_DISTANCE, it pulls
##     to the kerb and waits; once the siren is off or the ambulance is far enough away,
##     it carries on. Logged once per pull-over as "traffic_pulled_over".
## Spawned by DriveWorld._build_traffic() with a closed route of corner points.

enum State { DRIVING, PULLED_OVER }

const CRUISE_SPEED: float = 8.0          ## m/s (29 km/h)
const CORNER_SPEED: float = 4.0
const CORNER_SLOWDOWN_DISTANCE: float = 9.0
const ACCELERATION: float = 3.0
const BRAKING: float = 7.0
const LANE_OFFSET: float = 1.75          ## m right of the street's center line
const KERB_OFFSET: float = 2.8           ## m when pulled over
const SIDE_STEP_SPEED: float = 1.5       ## m/s toward the kerb and back
const LOOK_AHEAD: float = 7.0            ## m checked in front for obstacles
const STOP_GAP: float = 2.5              ## m it keeps from what is in front
const PULL_OVER_DISTANCE: float = 30.0
const RESUME_DISTANCE: float = 40.0
const TURN_SMOOTHING: float = 4.0        ## m either side used to round the corners

var state: State = State.DRIVING
var speed: float = 0.0
var distance_along: float = 0.0
var lane_offset: float = LANE_OFFSET
var stopped_for_obstacle: bool = false

var _route: PackedVector3Array = PackedVector3Array()
var _segment_starts: PackedFloat32Array = PackedFloat32Array()
var _route_length: float = 0.0
var _ahead_box: BoxShape3D = BoxShape3D.new()
var _ahead_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()


func setup(route: PackedVector3Array, start_distance: float, color: Color) -> void:
	_route = route
	_segment_starts.clear()
	_route_length = 0.0
	for index in range(_route.size()):
		_segment_starts.append(_route_length)
		_route_length += _route[index].distance_to(_route[(index + 1) % _route.size()])
	distance_along = fposmod(start_distance, _route_length)
	_build_body(color)
	_place()


func _physics_process(delta: float) -> void:
	if _route.size() < 2:
		return
	var ambulance := get_tree().get_first_node_in_group("ambulance") as AmbulanceController
	var near_siren := (
		ambulance != null and ambulance.siren_on
		and ambulance.global_position.distance_to(global_position) < PULL_OVER_DISTANCE
	)
	if state == State.DRIVING and near_siren:
		state = State.PULLED_OVER
		GameState.record_event("traffic_pulled_over", {"car": str(name)})
	elif state == State.PULLED_OVER:
		var still_close := (
			ambulance != null and ambulance.siren_on
			and ambulance.global_position.distance_to(global_position) < RESUME_DISTANCE
		)
		if not still_close:
			state = State.DRIVING

	var target_speed := _cruise_speed_here()
	var target_offset := LANE_OFFSET
	if state == State.PULLED_OVER:
		target_speed = 0.0
		target_offset = KERB_OFFSET
	stopped_for_obstacle = _something_ahead()
	if stopped_for_obstacle:
		target_speed = 0.0
	var rate := ACCELERATION if target_speed > speed else BRAKING
	speed = move_toward(speed, target_speed, rate * delta)
	lane_offset = move_toward(lane_offset, target_offset, SIDE_STEP_SPEED * delta)
	distance_along = fposmod(distance_along + speed * delta, _route_length)
	_place()


## Slower near the corners of the route.
func _cruise_speed_here() -> float:
	var to_corner := INF
	for start in _segment_starts:
		var ahead := fposmod(start - distance_along, _route_length)
		to_corner = minf(to_corner, ahead)
	return CORNER_SPEED if to_corner < CORNER_SLOWDOWN_DISTANCE else CRUISE_SPEED


## A car-wide box from the front bumper forward: 0.15 m to 1.15 m high, so it misses
## the road and kerbs but finds bodies, people and vehicles (open backs included).
func _something_ahead() -> bool:
	var reach := minf(STOP_GAP + speed * 0.6 + 1.0, LOOK_AHEAD)
	_ahead_box.size = Vector3(1.6, 1.0, reach)
	var forward := -global_basis.z
	_ahead_query.shape = _ahead_box
	_ahead_query.transform = Transform3D(global_basis, global_position + Vector3(0.0, 0.65, 0.0) + forward * (1.9 + reach * 0.5))
	_ahead_query.exclude = [get_rid()]
	_ahead_query.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(_ahead_query, 1).is_empty()


## Puts the car on its lane at distance_along, facing along the (rounded) route.
func _place() -> void:
	var center := _point_at(distance_along)
	var direction := (_point_at(distance_along + TURN_SMOOTHING) - _point_at(distance_along - TURN_SMOOTHING))
	direction.y = 0.0
	direction = direction.normalized()
	var right := Vector3(-direction.z, 0.0, direction.x)
	var spot := center + right * lane_offset
	# The Traffic node sits at the world origin, so local = world; this also works before
	# the car is in the tree (DriveWorld places it before adding it).
	transform = Transform3D(Basis.looking_at(direction, Vector3.UP), Vector3(spot.x, 0.0, spot.z))


func _point_at(distance: float) -> Vector3:
	var d := fposmod(distance, _route_length)
	for index in range(_route.size()):
		var start := _segment_starts[index]
		var a := _route[index]
		var b := _route[(index + 1) % _route.size()]
		var length := a.distance_to(b)
		if d <= start + length:
			return a.lerp(b, (d - start) / maxf(length, 0.001))
	return _route[0]


## A small hatchback from boxes, merged into one mesh per material, and its collision.
func _build_body(color: Color) -> void:
	var paint := SurfaceMaterials.paint(color)
	var glass := SurfaceMaterials.glass()
	var dark := SurfaceMaterials.rubber()
	var parts := [
		[Vector3(1.8, 0.5, 3.6), Vector3(0.0, 0.62, 0.0), paint],
		[Vector3(1.5, 0.5, 1.9), Vector3(0.0, 1.1, 0.25), paint],
		[Vector3(1.4, 0.38, 0.05), Vector3(0.0, 1.12, -0.72), glass],
		[Vector3(1.4, 0.34, 0.05), Vector3(0.0, 1.12, 1.21), glass],
		[Vector3(1.85, 0.14, 0.14), Vector3(0.0, 0.42, -1.82), dark],
		[Vector3(1.85, 0.14, 0.14), Vector3(0.0, 0.42, 1.82), dark],
		[Vector3(0.3, 0.14, 0.06), Vector3(-0.62, 0.74, -1.81), SurfaceMaterials.lamp(Color(1.0, 0.9, 0.6), 0.5)],
		[Vector3(0.3, 0.14, 0.06), Vector3(0.62, 0.74, -1.81), SurfaceMaterials.lamp(Color(1.0, 0.9, 0.6), 0.5)],
		[Vector3(0.28, 0.14, 0.06), Vector3(-0.62, 0.74, 1.81), SurfaceMaterials.lamp(Color(0.9, 0.08, 0.05), 0.5)],
		[Vector3(0.28, 0.14, 0.06), Vector3(0.62, 0.74, 1.81), SurfaceMaterials.lamp(Color(0.9, 0.08, 0.05), 0.5)],
	]
	for wheel_x in [-0.85, 0.85]:
		for wheel_z in [-1.15, 1.15]:
			parts.append([Vector3(0.22, 0.6, 0.6), Vector3(wheel_x, 0.3, wheel_z), dark])
	for part in parts:
		var instance := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		instance.mesh = box
		instance.position = part[1]
		instance.material_override = part[2]
		add_child(instance)
	MeshMerger.merge_children(self)
	var shape := CollisionShape3D.new()
	var collision_box := BoxShape3D.new()
	collision_box.size = Vector3(1.85, 1.2, 3.7)
	shape.shape = collision_box
	shape.position = Vector3(0.0, 0.75, 0.0)
	add_child(shape)
