class_name TrackEvolution
extends Node
## Changes the track while it is being raced: ruts deepen, a storm rolls in, water rises and blocked
## shortcuts are blasted open. The rules run everywhere; looks and sounds only where there is a
## screen. Timing follows the leader, so every car meets the same track.

signal announced(title: String, detail: String)

const TEXTURE_INTERVAL: float = 0.4
const LOOK_INTERVAL: float = 0.12
const STORM_RATE: float = 0.09
const DUST_KIND: String = "dust"

class Blast:
	extends RefCounted
	var at: float
	var title: String
	var detour: int
	var body: StaticBody3D
	var spots: PackedVector3Array = PackedVector3Array()
	var is_open: bool = false

var storm: float = 0.0

var _track: TrackBuilder
var _race: RaceManager
var _scenery: TrackScenery
var _presenter: BiomePresenter
var _vfx: VehicleVfx
var _data: Dictionary
var _storm_data: Dictionary = {}
var _flood: float = 0.0
var _water_levels: PackedFloat32Array = PackedFloat32Array()
var _blasts: Array[Blast] = []
var _storm_announced: bool = false
var _flood_announced: bool = false
var _wear_texture: ImageTexture
var _texture_wait: float = 0.0
var _look_wait: float = 0.0


## Presentation parts are null when nothing is drawn.
func setup(track: TrackBuilder, race: RaceManager, scenery: TrackScenery, presenter: BiomePresenter, vfx: VehicleVfx) -> void:
	_track = track
	_race = race
	_scenery = scenery
	_presenter = presenter
	_vfx = vfx
	_data = track.data.get("evolution", {})
	_storm_data = _data.get("storm", {})
	_flood = _data.get("flood", 0.0)
	track.sampler.wear = TrackWear.new(track.extent())
	for zone: WaterZone in track.water_zones:
		_water_levels.append(zone.surface_height)
	for row: Dictionary in _data.get("blasts", []):
		_blasts.append(_make_blast(row))
	if _presenter != null:
		_wear_texture = ImageTexture.create_from_image(track.sampler.wear.image())
		_track.terrain_material.set_shader_parameter(&"wear_tex", _wear_texture)
		_track.terrain_material.set_shader_parameter(&"wear_span", track.sampler.wear.span())
		_track.terrain_material.set_shader_parameter(&"wear_origin", track.extent())
		if not _storm_data.is_empty():
			_presenter.prepare_storm(_storm_data["kind"])
	reset()


func reset() -> void:
	storm = 0.0
	_storm_announced = false
	_flood_announced = false
	_track.sampler.wear.clear()
	_track.sampler.weather_grip = 1.0
	_track.sampler.wind = Vector3.ZERO
	_track.closed_detours.clear()
	for blast: Blast in _blasts:
		_set_open(blast, false)
		_track.closed_detours[blast.detour] = true
	_apply_flood()
	_show()


func _physics_process(delta: float) -> void:
	if _race == null or _race.state != RaceManager.State.RACING:
		return
	_dig_ruts()
	var progress: float = _race.leader_progress()
	for blast: Blast in _blasts:
		if not blast.is_open and progress >= blast.at:
			_track.closed_detours.erase(blast.detour)
			_set_open(blast, true)
			announced.emit("SHORTCUT OPEN", blast.title)
	if _storm_data.is_empty():
		return
	var from: float = _storm_data["from"]
	var wanted: float = clampf(inverse_lerp(from, _storm_data["full"], progress), 0.0, 1.0)
	storm = move_toward(storm, wanted, STORM_RATE * delta)
	if storm > 0.0 and not _storm_announced:
		_storm_announced = true
		announced.emit(_storm_data["title"], _storm_data["detail"])
	if storm > 0.45 and _flood > 0.0 and not _flood_announced:
		_flood_announced = true
		announced.emit("WATER RISING", "THE FORDS ARE GETTING DEEPER")
	_track.sampler.weather_grip = lerpf(1.0, _storm_data["grip"], storm)
	var gust: float = 0.6 + 0.4 * sin(_race.elapsed * 0.9) * sin(_race.elapsed * 0.37)
	_track.sampler.wind = TrackBuilder.heading_vector(_storm_data.get("wind_deg", 60.0)) * float(_storm_data.get("wind", 0.0)) * storm * gust
	_apply_flood()


## Opens every shortcut at once; for tests and course checks.
func open_all() -> void:
	for blast: Blast in _blasts:
		_track.closed_detours.erase(blast.detour)
		_set_open(blast, true)


func _dig_ruts() -> void:
	var wear: TrackWear = _track.sampler.wear
	var id: int = 0
	for racer: RacerProgress in _race.racers:
		for wheel: WheelState in racer.vehicle.wheel_states():
			id += 1
			if wheel.grounded and wheel.surface.rut_depth > 0.0 and wheel.collider == _track.terrain_body:
				wear.dig(id, wheel.contact_point)


func _apply_flood() -> void:
	for i: int in _water_levels.size():
		_track.water_zones[i].surface_height = _water_levels[i] + _flood * smoothstep(0.2, 1.0, storm)


# --- Blasts ---------------------------------------------------------------------------------------

func _make_blast(row: Dictionary) -> Blast:
	var blast: Blast = Blast.new()
	blast.at = row["at"]
	blast.title = row["title"]
	blast.detour = int(row["detour"])
	blast.body = _scenery.build_barrier(row["rocks"], _presenter != null)
	for rock: Array in row["rocks"]:
		blast.spots.append(Vector3(rock[0], _track.height_at(rock[0], rock[1]) + 1.0, rock[1]))
	return blast


func _set_open(blast: Blast, open: bool) -> void:
	var is_news: bool = open and not blast.is_open
	blast.is_open = open
	blast.body.visible = not open
	blast.body.collision_layer = 0 if open else 0b001
	if is_news and _vfx != null:
		for spot: Vector3 in blast.spots:
			_vfx.blast(spot)


# --- Looks ----------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _presenter == null:
		return
	_texture_wait -= delta
	if _texture_wait <= 0.0 and _track.sampler.wear.is_dirty:
		_texture_wait = TEXTURE_INTERVAL
		_wear_texture.update(_track.sampler.wear.image())
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = LOOK_INTERVAL
		_show()


func _show() -> void:
	if _presenter == null:
		return
	if not _storm_data.is_empty():
		_presenter.set_storm(storm)
	if not _water_levels.is_empty() and _flood > 0.0:
		_scenery.set_water_rise(_track.water_zones[0].surface_height - _water_levels[0])
