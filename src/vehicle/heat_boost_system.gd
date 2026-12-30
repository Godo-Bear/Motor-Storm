class_name HeatBoostSystem
extends RefCounted
## Boost thrust and engine thermodynamics. Heat runs 0..1; reaching 1 blows the engine.

var heat: float = 0.0
var heat_rate: float = 0.0
var boosting: bool = false
var in_warning: bool = false
var ambient: float = 0.0
var ambient_heat_scale: float = 1.0

var _config: HeatBoostConfig
var _since_boost: float = 100.0


func _init(config: VehicleConfig) -> void:
	_config = config.heat


func reset(new_heat: float) -> void:
	heat = maxf(new_heat, ambient)
	heat_rate = 0.0
	boosting = false
	_since_boost = 100.0
	in_warning = false


## Advances heat. Returns true on the tick the engine reaches critical heat.
func step(wants_boost: bool, rpm_fraction: float, speed: float, surface_heat: float, water: WaterZone, water_depth: float, delta: float) -> bool:
	boosting = wants_boost
	var gain: float = 0.0
	if boosting:
		_since_boost = 0.0
		gain = _config.heat_rate * surface_heat * ambient_heat_scale
		gain *= 1.0 + _config.rpm_heat_gain * rpm_fraction * rpm_fraction
		gain *= 1.0 + _config.hot_heat_gain * heat * heat
	else:
		_since_boost += delta
		if _since_boost > _config.cooling_delay:
			var airflow: float = clampf(speed / _config.airflow_reference_speed, 0.0, 1.0)
			gain = -(_config.cooling_rate + _config.airflow_cooling * airflow) * clampf((heat - ambient) * 4.0, 0.0, 1.0)
	if water != null:
		gain -= water.cooling_at(water_depth) * _config.water_cooling_scale
	heat_rate = gain
	heat = maxf(heat + gain * delta, minf(ambient, heat))
	in_warning = heat >= _config.warning_threshold
	if heat >= 1.0:
		heat = 1.0
		boosting = false
		return true
	return false


func dump(amount: float) -> void:
	heat = maxf(heat - amount, minf(ambient, heat))


func thrust(speed: float) -> float:
	if not boosting:
		return 0.0
	return _config.boost_acceleration * (1.0 - smoothstep(_config.boost_fade_start, _config.boost_top_speed, speed))


func torque_scale() -> float:
	return _config.boost_torque_multiplier if boosting else 1.0
