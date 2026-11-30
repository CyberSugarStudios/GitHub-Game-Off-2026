class_name MusicBoxView
extends CanvasLayer

signal closed

const REACTIONS := preload("res://dialogue/reactions.dialogue")
const KEY_PROMPT := preload("res://scenes/ui/key_prompt.tscn")

@export var lullaby: AudioStream = preload("res://assets/audio/music/lullaby.mp3")
@export var music_fade: float = 1.0
@export var opened_flag: StringName = &"music_box_seen"
@export var closed_flag: StringName = &"music_box_left"
@export var wind_seconds: float = 2.0
@export var wind_speed: float = 2.0
@export var wind_sound: AudioStream = preload("res://assets/audio/sfx/varied/winding.mp3")
@export var wind_volume_db: float = 6.0
@export var rewind_after_seconds: float = 0.0
@export var wind_sound_start: float = 0.6
@export var lullaby_fade_out: float = 1.5

@onready var art: AnimatedSprite2D = $TextureRect

static var showing := false

var _lullaby: AudioStreamPlayer
var _fade: Tween
var _tick: AudioStreamPlayer
var _wind_prompt: KeyPrompt
var _wind_ring: FocusRing
var _wound := 0.0
var _winding := false

func _ready() -> void:
	visible = false
	_lullaby = AudioStreamPlayer.new()
	_lullaby.stream = lullaby
	_lullaby.bus = &"MP3"
	add_child(_lullaby)
	_lullaby.finished.connect(_on_lullaby_finished)
	_tick = AudioStreamPlayer.new()
	_tick.stream = wind_sound
	_tick.bus = &"SFX"
	_tick.volume_db = wind_volume_db
	add_child(_tick)
	_wind_prompt = KEY_PROMPT.instantiate() as KeyPrompt
	_wind_prompt.font_size = 26
	_wind_prompt.show_prompt("W", "Wind it up", "Hold")
	_wind_prompt.visible = false
	add_child(_wind_prompt)
	var back := $BackButton as Control
	_wind_prompt.anchor_left = back.anchor_right
	_wind_prompt.anchor_right = back.anchor_right
	_wind_prompt.anchor_top = (back.anchor_top + back.anchor_bottom) * 0.5
	_wind_prompt.anchor_bottom = _wind_prompt.anchor_top
	_wind_prompt.offset_left = 40.0
	_wind_prompt.offset_right = 40.0
	_wind_prompt.offset_top = back.offset_top
	_wind_prompt.offset_bottom = back.offset_top
	_wind_prompt.grow_horizontal = Control.GROW_DIRECTION_END
	_wind_prompt.grow_vertical = Control.GROW_DIRECTION_BOTH
	_wind_ring = FocusRing.new()
	_wind_ring.listen_to_events = false
	_wind_ring.radius = 30.0
	_wind_prompt.get_node("Key").add_child(_wind_ring)
	_wind_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func open() -> void:
	if visible:
		return
	visible = true
	showing = true
	_wound = 0.0
	art.pause()
	GameState.set_controls_locked(true)
	_say_once("music_box_opened", opened_flag)

func close() -> void:
	if not visible:
		return
	visible = false
	showing = false
	_stop_winding()
	_wound = 0.0
	GameState.set_controls_locked(false)
	_stop_lullaby()
	_say_once("music_box_closed", closed_flag)
	closed.emit()

func _process(delta: float) -> void:
	if not visible:
		return
	var can_wind := _can_wind()
	_wind_prompt.visible = can_wind
	if can_wind and Input.is_action_pressed("move_forward"):
		_wound = minf(_wound + delta, wind_seconds)
		_start_winding()
		if _wound >= wind_seconds:
			_finish_winding()
	else:
		_wound = maxf(_wound - delta * 2.0, 0.0)
		_stop_winding()
	_wind_ring.set_progress(_wound / wind_seconds)

func _can_wind() -> bool:
	if not _lullaby.playing:
		return true
	return rewind_after_seconds > 0.0 and _lullaby.get_playback_position() >= rewind_after_seconds

func _start_winding() -> void:
	if _winding:
		return
	_winding = true
	_stop_lullaby()
	art.speed_scale = wind_speed
	art.play_backwards()
	_tick.play(wind_sound_start)

func _stop_winding() -> void:
	if not _winding:
		return
	_winding = false
	art.pause()
	_tick.stop()

func _finish_winding() -> void:
	_stop_winding()
	_wound = 0.0
	art.speed_scale = 1.0
	art.play()
	_play_lullaby()

func _play_lullaby() -> void:
	if _fade:
		_fade.kill()
	_lullaby.volume_db = 0.0
	Music.duck(true, music_fade)
	_lullaby.play()

func _stop_lullaby() -> void:
	if not _lullaby.playing:
		return
	_fade = create_tween()
	_fade.tween_property(_lullaby, "volume_linear", 0.0, lullaby_fade_out)
	_fade.tween_callback(_lullaby.stop)
	Music.duck(false, music_fade)

func _on_lullaby_finished() -> void:
	art.pause()
	Music.duck(false, music_fade)

func _say_once(cue: String, flag: StringName) -> void:
	if GameState.has_flag(flag):
		return
	GameState.set_flag(flag)
	Events.conversation_requested.emit(REACTIONS, cue, false)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("move_forward"):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("move_backward") or event.is_action_pressed("interact"):
		close()
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	showing = false
	if _lullaby and _lullaby.playing:
		Music.duck(false, 0.0)
