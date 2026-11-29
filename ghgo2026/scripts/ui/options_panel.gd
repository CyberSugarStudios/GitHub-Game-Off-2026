class_name OptionsPanel
extends VBoxContainer

signal closed

enum SectionLayout { COLUMNS, TABS }

const VOLUME_SLIDERS := {
	&"Master": "MasterVolume",
	&"Music": "MusicVolume",
	&"MP3": "Mp3Volume",
	&"Voices": "VoicesVolume",
	&"SFX": "SfxVolume",
	&"Ambience": "AmbienceVolume",
}

const TEST_TAP := preload("res://assets/audio/sfx/footsteps/leanne_steps.tres")
const TAP_GAP_MS := 200
const HOLD_MS := 1500
const PREVIEW_FADE := 0.6
const ASIDE_FADE := 0.15
const CONTROLS_GUIDE := preload("res://scenes/ui/controls_guide.tscn")

@export var section_layout: SectionLayout = SectionLayout.COLUMNS
@export var font_size: int = 26
@export var close_text: String = ""
@export var previews: Dictionary[StringName, AudioStream] = {}

@onready var _tabs: TabBar = %Tabs
@onready var _sections: Array[Control] = [%SoundSection, %DisplaySection, %ControlsSection]

var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _fades: Dictionary[StringName, Tween] = {}
var _hold_until: Dictionary[StringName, int] = {}
var _aside := false
var _last_tap_ms := 0
var _seen_tabs: Dictionary[int, bool] = {}

func _ready() -> void:
	_apply_font_size()
	_apply_layout()
	_load_values()
	for bus: StringName in VOLUME_SLIDERS:
		var row := get_node("%" + VOLUME_SLIDERS[bus]) as SettingSlider
		row.changed.connect(func(value: float) -> void:
			Settings.set_volume(bus, value)
			_play_test_sound(bus)
			Settings.request_save())
	_bind_slider(%Brightness, func(value: float) -> void: Settings.brightness = value)
	_bind_slider(%Contrast, func(value: float) -> void: Settings.contrast = value)
	_bind_slider(%Gamma, func(value: float) -> void: Settings.gamma = value)
	_bind_slider(%Sensitivity, func(value: float) -> void: Settings.look_speed = value)
	_bind_check(%ReduceFlashing, func(on: bool) -> void: Settings.reduce_flashing = on)
	_bind_check(%InvertY, func(on: bool) -> void: Settings.invert_y = on)
	_bind_check(%HoldToStruggle, func(on: bool) -> void: Settings.hold_to_struggle = on)
	_bind_check(%AlwaysShowHints, func(on: bool) -> void: Settings.always_show_hints = on)
	(%HowToPlayButton as BaseButton).pressed.connect(_open_guide)
	(%ResetButton as BaseButton).pressed.connect(_reset)
	var close_button := %CloseOptionsButton as TitleButton
	if close_text != "":
		close_button.text = close_text
	close_button.pressed.connect(_on_close_pressed)

func _apply_layout() -> void:
	var tabbed := section_layout == SectionLayout.TABS
	_tabs.visible = tabbed
	if not tabbed:
		return
	for heading in find_children("*Heading", "Label", true, false):
		(heading as Control).visible = false
	var tallest := 0.0
	for section in _sections:
		tallest = maxf(tallest, section.get_combined_minimum_size().y)
	(%Columns as Control).custom_minimum_size.y = tallest
	_tabs.tab_changed.connect(_show_tab)
	_show_tab(_tabs.current_tab)

func _show_tab(index: int) -> void:
	_seen_tabs[index] = true
	for i in _sections.size():
		_sections[i].visible = i == index
	var column := _sections[index].get_parent()
	(%LeftColumn as Control).visible = column == %LeftColumn
	(%RightColumn as Control).visible = column == %RightColumn

func _load_values() -> void:
	for bus: StringName in VOLUME_SLIDERS:
		(get_node("%" + VOLUME_SLIDERS[bus]) as SettingSlider).set_value(Settings.volumes.get(bus, 1.0))
	(%Brightness as SettingSlider).set_value(Settings.brightness)
	(%Contrast as SettingSlider).set_value(Settings.contrast)
	(%Gamma as SettingSlider).set_value(Settings.gamma)
	(%Sensitivity as SettingSlider).set_value(Settings.look_speed)
	(%ReduceFlashing as CheckBox).set_pressed_no_signal(Settings.reduce_flashing)
	(%InvertY as CheckBox).set_pressed_no_signal(Settings.invert_y)
	(%HoldToStruggle as CheckBox).set_pressed_no_signal(Settings.hold_to_struggle)
	(%AlwaysShowHints as CheckBox).set_pressed_no_signal(Settings.always_show_hints)

func _bind_slider(row: SettingSlider, apply: Callable) -> void:
	row.changed.connect(func(value: float) -> void:
		apply.call(value)
		Settings.request_save())

func _bind_check(box: CheckBox, apply: Callable) -> void:
	box.toggled.connect(func(on: bool) -> void:
		apply.call(on)
		Settings.request_save())

func _reset() -> void:
	Settings.reset_to_defaults()
	_load_values()

func _open_guide() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 200
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(layer)
	var guide := CONTROLS_GUIDE.instantiate() as ControlsGuide
	guide.next_scene = ""
	layer.add_child(guide)
	guide.closed.connect(layer.queue_free)

func _on_close_pressed() -> void:
	if section_layout == SectionLayout.TABS:
		for step in range(1, _sections.size()):
			var index := (_tabs.current_tab + step) % _sections.size()
			if not _seen_tabs.has(index):
				_tabs.current_tab = index
				_show_tab(index)
				return
	save_and_close()

func save_and_close() -> void:
	Settings.save_settings()
	closed.emit()

func focus_close() -> void:
	(%CloseOptionsButton as Control).grab_focus()

func _apply_font_size() -> void:
	for node in find_children("*", "", true, false):
		if node is CheckBox or (node is Label and not String(node.name).ends_with("Heading")):
			(node as Control).add_theme_font_size_override("font_size", font_size)

#region - TEST SOUNDS
func _play_test_sound(bus: StringName) -> void:
	var stream: AudioStream = previews.get(bus)
	if stream == null:
		_tap(bus)
		return
	if bus == &"Music" and Music.current_stream() == stream:
		return
	_silence_others(bus)
	var player := _player_for(bus)
	_hold_until[bus] = Time.get_ticks_msec() + HOLD_MS
	set_process(true)
	if _fades.has(bus):
		_fades[bus].kill()
		_fades.erase(bus)
	player.volume_linear = 1.0
	if not _aside:
		_aside = true
		Music.step_aside(true, ASIDE_FADE)
	if player.playing:
		return
	player.stream = stream
	player.play()

func _silence_others(bus: StringName) -> void:
	for other: StringName in _hold_until.keys():
		if other != bus:
			_hold_until.erase(other)
			_fade_out(other, ASIDE_FADE)

func _tap(bus: StringName) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_tap_ms < TAP_GAP_MS:
		return
	_last_tap_ms = now
	var player := _player_for(&"tap")
	player.bus = bus
	player.stream = TEST_TAP
	player.play()

func _player_for(key: StringName) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = _players.get(key)
	if not is_instance_valid(player):
		player = AudioStreamPlayer.new()
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		if key != &"tap":
			player.bus = key
		add_child(player)
		_players[key] = player
	return player

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	for bus: StringName in _hold_until.keys():
		if now >= _hold_until[bus]:
			_hold_until.erase(bus)
			_fade_out(bus)
	if _hold_until.is_empty() and _aside:
		_aside = false
		Music.step_aside(false)
	set_process(not _hold_until.is_empty())

func _fade_out(bus: StringName, seconds: float = PREVIEW_FADE) -> void:
	var player: AudioStreamPlayer = _players.get(bus)
	if is_instance_valid(player) and player.playing:
		var tween := create_tween()
		tween.tween_property(player, "volume_linear", 0.0, seconds)
		tween.tween_callback(player.stop)
		_fades[bus] = tween

func _exit_tree() -> void:
	if _aside:
		Music.step_aside(false)
#endregion
