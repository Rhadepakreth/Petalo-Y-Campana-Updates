class_name CandleLightFlicker
extends OmniLight3D

# Lumière de bougie / veladora mexicaine localisée :
# - Vacillement organique en intensité et micro-mouvement (fait vivre les ombres sur les murs patinés)
# - Atténuation physique prononcée créant de vrais îlots chaleureux entourés de pénombre

@export var base_energy: float = 1.35
@export var flicker_amplitude: float = 0.26
@export var flicker_speed: float = 6.2
@export var sway_radius: float = 0.018

var _origin_pos: Vector3
var _seed_phase: float = 0.0
var _time_acc: float = 0.0

func _ready() -> void:
	_origin_pos = position
	_seed_phase = randf() * 100.0
	omni_attenuation = 1.65

func _process(delta: float) -> void:
	_time_acc += delta * flicker_speed
	var wave := (
		sin(_time_acc + _seed_phase) * 0.52
		+ sin(_time_acc * 2.37 + _seed_phase * 1.7) * 0.31
		+ cos(_time_acc * 4.13 + _seed_phase * 0.6) * 0.17
	)
	light_energy = maxf(0.15, base_energy + wave * flicker_amplitude)
	position = _origin_pos + Vector3(
		sin(_time_acc * 1.4 + _seed_phase) * sway_radius,
		cos(_time_acc * 1.9 + _seed_phase) * (sway_radius * 0.6),
		cos(_time_acc * 1.3 + _seed_phase * 1.4) * sway_radius
	)
