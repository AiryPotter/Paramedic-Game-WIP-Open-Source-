@tool
extends RefCounted
class_name SurfaceMaterials

## Shared surface "recipes" keep the training area visually consistent.
## Built-in materials only; each recipe/color pair is cached and shared.

static var _cache: Dictionary = {}


## Vehicle body paint with a light clear coat.
static func paint(color: Color) -> StandardMaterial3D:
	var key := "paint_%s" % color.to_html()
	if not _cache.has(key):
		var material := _base(color, 0.32, 0.0)
		material.clearcoat_enabled = true
		material.clearcoat = 0.6
		material.clearcoat_roughness = 0.15
		_cache[key] = material
	return _cache[key]


## Dark, glossy opaque vehicle glass.
static func glass() -> StandardMaterial3D:
	var key := "glass"
	if not _cache.has(key):
		_cache[key] = _base(Color(0.07, 0.13, 0.17), 0.06, 0.6)
	return _cache[key]


## Brushed metal for hubs, handles, and stretcher frames.
static func metal(color: Color) -> StandardMaterial3D:
	var key := "metal_%s" % color.to_html()
	if not _cache.has(key):
		_cache[key] = _base(color, 0.3, 0.85)
	return _cache[key]


## Tyres, bumpers, and dark trim.
static func rubber(color: Color = Color(0.06, 0.065, 0.07)) -> StandardMaterial3D:
	var key := "rubber_%s" % color.to_html()
	if not _cache.has(key):
		_cache[key] = _base(color, 0.82, 0.0)
	return _cache[key]


## Hard plastic for cases and small props.
static func plastic(color: Color) -> StandardMaterial3D:
	var key := "plastic_%s" % color.to_html()
	if not _cache.has(key):
		_cache[key] = _base(color, 0.45, 0.0)
	return _cache[key]


## Matte fabric with a subtle rim light.
static func fabric(color: Color) -> StandardMaterial3D:
	var key := "fabric_%s" % color.to_html()
	if not _cache.has(key):
		var material := _base(color, 0.92, 0.0)
		material.rim_enabled = true
		material.rim = 0.25
		material.rim_tint = 0.6
		_cache[key] = material
	return _cache[key]


## Satin skin with a slight rim light.
static func skin(color: Color) -> StandardMaterial3D:
	var key := "skin_%s" % color.to_html()
	if not _cache.has(key):
		var material := _base(color, 0.58, 0.0)
		material.rim_enabled = true
		material.rim = 0.3
		material.rim_tint = 0.4
		_cache[key] = material
	return _cache[key]


## Emissive lights and screens.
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
