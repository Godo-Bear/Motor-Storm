class_name LandingReport
extends RefCounted

enum Grade { UNGRADED, CLEAN, SKETCHY, BAD }

var grade: Grade = Grade.UNGRADED
var angle_deg: float = 0.0
var impact_speed: float = 0.0
var air_time: float = 0.0
var flips: Vector3i = Vector3i.ZERO


## Grades a touchdown from the angle between the vehicle's up vector and the terrain normal, plus
## how hard it hit along that normal.
static func evaluate(up: Vector3, normal: Vector3, velocity: Vector3, time_in_air: float, config: LandingConfig) -> LandingReport:
	var report: LandingReport = LandingReport.new()
	report.angle_deg = rad_to_deg(up.angle_to(normal))
	report.impact_speed = maxf(-velocity.dot(normal), 0.0)
	report.air_time = time_in_air
	if time_in_air < config.min_air_time:
		return report
	if report.angle_deg > config.sketchy_max_angle_deg or report.impact_speed > config.fatal_impact_speed:
		report.grade = Grade.BAD
	elif report.angle_deg > config.clean_max_angle_deg or report.impact_speed > config.hard_impact_speed:
		report.grade = Grade.SKETCHY
	else:
		report.grade = Grade.CLEAN
	return report
