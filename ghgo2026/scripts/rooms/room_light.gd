class_name RoomLight
extends PointLight2D

const DAY_NIGHT := preload("res://resources/day_night_palette.tres")

@export var on_energy: float = 1.0
@export_range(0.0, 1.0) var day_strength: float = 0.0
@export var lit_hours := Vector2(0.0, 24.0)
@export var needs_activity: String = ""
@export var fade_speed: float = 4.0
@export var tv_flicker: bool = false
@export var tv_colors := PackedColorArray([
	Color(0.55, 0.75, 1.0),
	Color(1.0, 0.85, 0.7),
	Color(0.75, 1.0, 0.8),
	Color(1.0, 1.0, 1.0),
	Color(0.9, 0.6, 0.9),
	Color(0.5, 0.6, 0.9)
])
@export var shot_seconds := Vector2(0.6, 3.0)
@export var power_target: StringName
@export var cut_by_power: StringName = &"static"
@export var off_when_asleep_sober: bool = false
@export var on_sound: AudioStream
@export var off_sound: AudioStream
@export var on_while_awake: StringName
@export var on_loop: AudioStream
@export var hall_loop_db: float = -8.0
@export var switch_volume_db: float = 0.0
@export var loop_volume_db: float = -12.0
@export var loop_fade_db: float = 60.0

var _room_id: StringName
var _level := 0.0
var _cut := false
var _shot_left := 0.0
var _shot_color := Color.WHITE
var _shot_energy := 1.0
var _flicker_energy := 1.0
var _was_on := false
var _switch_sound: AudioStreamPlayer
var _loop: AudioStreamPlayer
var _room: Room

func _ready() -> void:
	var node := get_parent()
	while node and not node is Room:
		node = node.get_parent()
	if node:
		_room_id = (node as Room).room_id
		_room = node as Room
	Events.power_used.connect(_on_power_used)
	GameState.parent_activity_changed.connect(
		func(_parent_id: StringName, _activity: StringName) -> void:
			_cut = false
	)
	_level = 1.0 if _is_switched_on() else 0.0
	_was_on = _is_switched_on()
	if on_loop:
		_loop = AudioStreamPlayer.new()
		_loop.stream = on_loop
		_loop.bus = &"SFX"
		_loop.volume_db = -60.0
		add_child(_loop)
	if on_sound or off_sound:
		_switch_sound = AudioStreamPlayer.new()
		_switch_sound.bus = &"SFX"
		_switch_sound.volume_db = switch_volume_db
		add_child(_switch_sound)

func _process(delta: float) -> void:
	var switched_on := _is_switched_on()
	if switched_on != _was_on:
		_was_on = switched_on
		_play_switch(switched_on)
	_update_loop(switched_on, delta)
	_level = move_toward(_level, 1.0 if switched_on else 0.0, delta * fade_speed)
	var daylight := DAY_NIGHT.sun_energy.sample(GameClock.get_day_fraction())
	var strength := on_energy * _level * lerpf(1.0, day_strength, daylight) * (1.0 - DayNight.astral_amount)
	if tv_flicker:
		strength *= _flicker(delta)
	energy = strength
	visible = energy > 0.001

func _is_switched_on() -> bool:
	if _cut:
		return false
	if on_while_awake != &"" and GameState.get_parent_location(on_while_awake) == _room_id \
		and GameState.is_kept_awake(on_while_awake):
			return true
	var hour := GameClock.get_day_fraction() * 24.0
	var in_hours := (hour >= lit_hours.x and hour < lit_hours.y) if lit_hours.x <= lit_hours.y \
		else (hour >- lit_hours.x or hour < lit_hours.y)
	if not in_hours:
		return false
	if needs_activity == "":
		return true
	for parent_id in GameState.parent_activities:
		if GameState.get_parent_location(parent_id) == _room_id \
			and String(GameState.get_parent_activity(parent_id)).contains(needs_activity) \
			and not _dozed_off(parent_id):
				return true
	return false

func _dozed_off(parent_id: StringName) -> bool:
	if not off_when_asleep_sober or not GameState.is_parent_asleep(parent_id):
		return false
	return not GameState.has_flag(StringName("%s_sedated" % parent_id))

func _update_loop(switched_on: bool, delta: float) -> void:
	if _loop == null:
		return
	var inside := _room != null and not _room.is_preview and GameState.current_room == _room_id
	var from_hall := _room != null and _room.is_preview and not GameState.is_in_room()
	var wanted := switched_on and (inside or from_hall) and not MusicBoxView.showing
	_loop.bus = Speaker.sfx_doorway_bus() if from_hall else &"SFX"
	if wanted and not _loop.playing:
		_loop.play(fmod(Time.get_ticks_msec() / 1000.0, on_loop.get_length()))
	var level := loop_volume_db + (hall_loop_db if from_hall else 0.0)
	_loop.volume_db = move_toward(_loop.volume_db, level if wanted else -60.0, loop_fade_db * delta)
	if not wanted and _loop.playing and _loop.volume_db <= -59.0:
		_loop.stop()

func _play_switch(switched_on: bool) -> void:
	var stream := on_sound if switched_on else off_sound
	if stream == null or _switch_sound == null or GameState.current_room != _room_id:
		return
	_switch_sound.stream = stream
	_switch_sound.play()

func _flicker(delta: float) -> float:
	_shot_left -= delta
	if _shot_left <= 0.0 and not tv_colors.is_empty():
		var shot_range := shot_seconds
		if Settings.reduce_flashing:
			shot_range = Vector2(maxf(shot_seconds.x, 2.0), maxf(shot_seconds.y, 5.0))
		_shot_left = randf_range(shot_range.x, shot_range.y)
		_shot_color = tv_colors[randi() % tv_colors.size()]
		_shot_energy = randf_range(0.6, 1.3)
	var ease_in := minf(delta * (2.5 if Settings.reduce_flashing else 10.0), 1.0)
	color = color.lerp(_shot_color, ease_in)
	_flicker_energy = lerpf(_flicker_energy, _shot_energy, ease_in)
	return _flicker_energy * (1.0 if Settings.reduce_flashing else randf_range(0.96, 1.04))

func _on_power_used(power_id: StringName, id: StringName) -> void:
	if power_target != &"" and id == power_target and power_id == cut_by_power:
		_cut = true
		_level = 0.0
