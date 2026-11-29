@tool
extends RefCounted
class_name SurfaceMaterials

## Shared surface "recipes" so every object in the training area reads as one clean,
## stylised world: glossy paint, glass, metal, rubber, plastic, fabric, skin and lamps.
##
##   - Code-built props (scripts/props/) call these instead of making their own materials.
##   - Objects saved as .tscn scenes keep their own materials, set to the same numbers.
##     The table in documentation/ARCHITECTURE.md ("Look and lighting") lists them.
##   - Only features the Mobile renderer supports are used (no subsurface, no refraction).
##   - Each recipe + colour is built once and shared, which keeps draw calls cheap on iPad.

static var _cache: Dictionary = {}


## Car and ambulance body paint: smooth, with a light clear coat that catches the sky.
static func paint(color: Color) -> StandardMaterial3D:
	var key := "paint_%s" % color.to_html()
	if not _cache.has(key):
		var material := _base(color, 0.32, 0.0)
		material.clearcoat_enabled = true
		material.clearcoat = 0.6
		material.clearcoat_roughness = 0.15
		_cache[key] = material
	return _cache[key]


## Vehicle windows: dark, glossy and reflective (not see-through, so no transparency cost).
static func glass() -> StandardMaterial3D:
	var key := "glass"
	if not _cache.has(key):
		_cache[key] = _base(Color(0.07, 0.13, 0.17), 0.06, 0.6)
	return _cache[key]


## Brushed metal: wheel hubs, stretcher frame, handles.
static func metal(color: Color) -> StandardMaterial3D:
	var key := "metal_%s" % color.to_html()
	if not _cache.has(key):
		_cache[key] = _base(color, 0.3, 0.85)
	return _cache[key]


## Tyres, bumpers, grilles and other dark trim.
static func rubber(color: Color = Color(0.06, 0.065, 0.07)) -> StandardMaterial3D:
	var key := "rubber_%s" % color.to_html()
	if not _cache.has(key):
		_cache[key] = _base(color, 0.82, 0.0)
	return _cache[key]


## Concrete and painted render: kerbs, forecourts, buildings.
static func concrete(color: Color) -> StandardMaterial3D:
	var key := "concrete_%s" % color.to_html()
	if not _cache.has(key):
		_cache[key] = _base(color, 0.85, 0.0)
	return _cache[key]


## Hard plastic: equipment cases, shoes.
static func plastic(color: Color) -> StandardMaterial3D:
	var key := "plastic_%s" % color.to_html()
	if not _cache.has(key):
		_cache[key] = _base(color, 0.45, 0.0)
	return _cache[key]


## Clothing and bag fabric: matte, with a soft rim of light on the edges.
static func fabric(color: Color) -> StandardMaterial3D:
	var key := "fabric_%s" % color.to_html()
	if not _cache.has(key):
		var material := _base(color, 0.92, 0.0)
		material.rim_enabled = true
		material.rim = 0.25
		material.rim_tint = 0.6
		_cache[key] = material
	return _cache[key]


## Skin (and the training mannequin): satin, with a slight rim so faces don't look flat.
static func skin(color: Color) -> StandardMaterial3D:
	var key := "skin_%s" % color.to_html()
	if not _cache.has(key):
		var material := _base(color, 0.58, 0.0)
		material.rim_enabled = true
		material.rim = 0.3
		material.rim_tint = 0.4
		_cache[key] = material
	return _cache[key]


## Headlights, tail lights and screens: the colour glows a little (glow is on in main.tscn).
static func lamp(color: Color, glow: float = 0.6) -> StandardMaterial3D:
	var key := "lamp_%s_%.2f" % [color.to_html(), glow]
	if not _cache.has(key):
		var material := _base(color, 0.25, 0.0)
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
		_cache[key] = material
	return _cache[key]


static func _base(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
