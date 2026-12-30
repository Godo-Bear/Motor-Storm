class_name DebugOverlay
extends Control
## Toggleable telemetry: wheel loads, slip, landing angle, heat rate and frame timing.

@export var font: Font

var vehicle: VehicleController

const BAR_COLOR: Color = Color(1.0, 0.62, 0.2)
const SLIDE_COLOR: Color = Color(1.0, 0.25, 0.15)
const INK: Color = Color(0.93, 0.95, 0.9)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if vehicle == null:
		return
	var origin: Vector2 = Vector2(44, 180)
	draw_rect(Rect2(origin, Vector2(404, 520)), Color(0.03, 0.03, 0.03, 0.78))
	var y: float = origin.y + 28.0
	var speed: Vector3 = vehicle.linear_velocity
	var landing: LandingReport = vehicle.last_landing
	var heat: HeatBoostSystem = vehicle.heat_system
	var spin_rate: Vector3 = vehicle.angular_velocity * vehicle.global_transform.basis
	var rows: Array[String] = [
		"FPS %d    physics %d Hz    tick %d" % [Engine.get_frames_per_second(), Engine.physics_ticks_per_second, vehicle.tick],
		"speed %.1f m/s    vertical %.1f    body slip %.1f°" % [speed.length(), speed.y, rad_to_deg(vehicle.steering.body_slip)],
		"heat %.1f%%    rate %+.1f %%/s" % [heat.heat * 100.0, heat.heat_rate * 100.0],
		"landing angle %.1f°    impact %.1f m/s    %s" % [landing.angle_deg, landing.impact_speed, LandingReport.Grade.keys()[landing.grade]],
		"air %.2f s    spin P %.1f  Y %.1f  R %.1f" % [vehicle.air.air_time, spin_rate.x, spin_rate.y, spin_rate.z],
		"damage %.0f%%  stage %d    last hit %.1f m/s" % [vehicle.damage_system.damage * 100.0, vehicle.damage_system.stage, vehicle.damage_system.severity],
		"water depth %.2f m    drift %s" % [vehicle.water_depth, "yes" if vehicle.steering.is_drifting else "no"],
	]
	for row: String in rows:
		draw_string(font, Vector2(origin.x + 16, y), row, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
		y += 26.0
	y += 6.0
	var states: Array[WheelState] = vehicle.wheel_states()
	for i: int in states.size():
		var wheel: WheelState = states[i]
		var cell: Vector2 = Vector2(origin.x + 16 + (i % 2) * 192, y + (i / 2) * 152)
		_draw_wheel(cell, wheel)


func _draw_wheel(at: Vector2, wheel: WheelState) -> void:
	const HEIGHT: float = 92.0
	var share: float = clampf(wheel.load / (vehicle.config.tires.reference_load * 3.0), 0.0, 1.0)
	var travel: float = clampf(wheel.compression / wheel.axle.rest_length, 0.0, 1.0)
	draw_string(font, at + Vector2(0, 14), "%s  %s" % [String(wheel.name).trim_prefix("Wheel_"), wheel.surface.hud_label if wheel.grounded else "AIR"], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
	var box: Vector2 = at + Vector2(0, 24)
	for column: int in 2:
		var fill: float = share if column == 0 else travel
		var rect: Rect2 = Rect2(box + Vector2(column * 20, 0), Vector2(15, HEIGHT))
		draw_rect(rect, Color(1, 1, 1, 0.12))
		var color: Color = SLIDE_COLOR if wheel.slip_magnitude > 1.0 else BAR_COLOR
		draw_rect(Rect2(rect.position + Vector2(0, HEIGHT * (1.0 - fill)), Vector2(15, HEIGHT * fill)), color if column == 0 else Color(0.6, 0.8, 0.95))
	var lines: Array[String] = [
		"load %.1f kN" % (wheel.load / 1000.0),
		"travel %d mm" % roundi(wheel.compression * 1000.0),
		"angle %+.1f°" % rad_to_deg(wheel.slip_angle),
		"ratio %+.2f" % wheel.slip_ratio]
	for i: int in lines.size():
		draw_string(font, box + Vector2(48, 16 + i * 23), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, INK)
