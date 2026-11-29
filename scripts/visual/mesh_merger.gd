@tool
extends RefCounted
class_name MeshMerger

## Milestone 18 performance: models built from many small boxes (the parked car and
## truck, bystanders, the paramedic avatar) cost one draw call per box. merge_children()
## combines a node's direct MeshInstance3D children into one mesh per material, so each
## model costs a handful of draw calls instead of 15 to 30.
##
##   - Only direct children are merged, so moving parts under other nodes (vehicle
##     wheels under VehicleWheel3D) stay separate and keep moving.
##   - Parts are grouped by material AND render layers AND shadow setting, so the cab
##     glass layer and the avatar layer keep working.
##   - Parts with a visibility range (distance-limited props) are left alone, and so are
##     parts named in keep (ones other code finds by name).

static func merge_children(parent: Node3D, keep: Array[String] = []) -> int:
	var groups: Dictionary = {}
	var merged_parts: Array[MeshInstance3D] = []
	for child in parent.get_children():
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.visibility_range_end > 0.0 or part.get_child_count() > 0:
			continue
		if keep.has(str(part.name)):
			continue
		var material := part.material_override
		var key := "%d|%d|%d" % [material.get_instance_id() if material != null else 0, part.layers, int(part.cast_shadow)]
		if not groups.has(key):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = {"tool": tool, "material": material, "layers": part.layers, "shadow": part.cast_shadow}
		(groups[key]["tool"] as SurfaceTool).append_from(part.mesh, 0, part.transform)
		merged_parts.append(part)
	if merged_parts.size() < 2:
		return merged_parts.size()
	for part in merged_parts:
		parent.remove_child(part)
		part.queue_free()
	var index := 0
	for key in groups:
		var group: Dictionary = groups[key]
		var merged := MeshInstance3D.new()
		merged.name = "Merged%d" % index
		merged.mesh = (group["tool"] as SurfaceTool).commit()
		merged.material_override = group["material"]
		merged.layers = group["layers"]
		merged.cast_shadow = group["shadow"]
		parent.add_child(merged)
		index += 1
	return groups.size()
