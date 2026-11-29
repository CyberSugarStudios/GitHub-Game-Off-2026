class_name DoorLight
extends Polygon2D

@export var open_event: StringName = &"front_door_opened"
@export var needs_flag: StringName = &"creature_accepted"
@export var bloom_seconds: float = 3.0
@export var bloom_scale := Vector2(18.0, 2.0)
@export var bloom_color := Color(1.0, 0.97, 0.86)
@export var done_event: StringName = &"door_bloomed"

@export_group("Outro Video")
@export var video: VideoStream = preload("res://assets/sprites/Animations/outro_video.ogv")
@export var white_seconds: float = 1.0
@export var video_fade_seconds: float = 1.0
@export_range(0.0, 1.0) var sweep_at: float = 0.5
@export_range(0.0, 1.0) var video_center_x: float = 0.67
@export_range(0.0, 0.2) var video_trim_y: float = 0.03
@export var grow_zoom: float = 1.5
@export var grow_widen: float = 0.0
@export_range(-1.0, 1.0) var grow_anchor_x: float = 0.6

var _room: Room
var _player: VideoStreamPlayer
var _screen: Polygon2D
var _sweep: Polygon2D
var _bounds: Rect2
var _crop: Rect2
var _video_size: Vector2

func _ready() -> void:
	visible = false
	var node := get_parent()
	while node and not node is Room:
		node = node.get_parent()
	_room = node as Room
	Events.story_event.connect(_on_story_event)

func _on_story_event(id: StringName) -> void:
	if id != open_event or not GameState.has_flag(needs_flag):
		return
	_play_outro()

func _play_outro() -> void:
	visible = true
	color = Color(1.0, 1.0, 1.0, 0.0)
	var tween := create_tween()
	tween.tween_property(self, "color:a", 1.0, white_seconds)
	await tween.finished
	if video:
		await _start_video()
		var fade_in := create_tween()
		fade_in.tween_property(_screen, "modulate:a", 1.0, video_fade_seconds)
		var grow_time := _player.get_stream_length() * sweep_at
		var grow := create_tween()
		grow.tween_method(_set_grow, 0.0, 1.0, grow_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await get_tree().create_timer(grow_time).timeout
	_start_sweep()

func _start_video() -> void:
	_player = VideoStreamPlayer.new()
	_player.stream = video
	_player.volume_db = -80.0
	_player.modulate.a = 0.0
	add_child(_player)
	_player.play()
	var vid_texture := _player.get_video_texture()
	for i in 30:
		if vid_texture and vid_texture.get_size().x > 0.0:
			break
		await get_tree().process_frame
		vid_texture = _player.get_video_texture()
	_screen = Polygon2D.new()
	_screen.polygon = polygon
	_screen.texture = vid_texture
	_screen.uv = _crop_uv(vid_texture.get_size() if vid_texture else Vector2(720.0, 1080.0))
	_screen.modulate.a = 0.0
	add_child(_screen)

func _crop_uv(size: Vector2) -> PackedVector2Array:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	var top := size.y * video_trim_y
	var height := size.y - top * 2.0
	var width := minf(height * bounds.size.x / bounds.size.y, size.x)
	var left := clampf(size.x * video_center_x - width * 0.5, 0.0, size.x - width)
	_bounds = bounds
	_crop = Rect2(left, top, width, height)
	_video_size = size
	var _uv := PackedVector2Array()
	for point in polygon:
		var t := (point - bounds.position) / bounds.size
		_uv.append(Vector2(left + t.x * width, top + t.y * height))
	return _uv

func _set_grow(t: float) -> void:
	if _screen == null or _crop.size.x <= 0.0:
		return
	var max_widen := _video_size.x / _crop.size.x if grow_widen <= 0.0 else grow_widen
	var widen := lerpf(1.0, max_widen, t)
	var zoom := lerpf(1.0, grow_zoom, t)
	var reveal := inverse_lerp(1.0, max_widen, widen) if max_widen > 1.0 else 0.0
	var crop_center := lerpf(_crop.get_center().x, _video_size.x * 0.5, reveal)
	var center := _bounds.get_center()
	var shift := _bounds.size.x * 0.5 * (zoom * widen - 1.0) * grow_anchor_x
	var points := PackedVector2Array()
	var grown_uv := PackedVector2Array()
	for point in polygon:
		var grow_offset := point - center
		points.append(center + Vector2(grow_offset.x * zoom * widen + shift, grow_offset.y * zoom))
		grown_uv.append(Vector2(crop_center + grow_offset.x / _bounds.size.x * _crop.size.x * widen,
			_crop.position.y + (point.y - _bounds.position.y) / _bounds.size.y * _crop.size.y))
	_screen.polygon = points
	_screen.uv = grown_uv

func _start_sweep() -> void:
	_sweep = Polygon2D.new()
	_sweep.polygon = _screen.polygon if _screen else polygon
	_sweep.color = Color(bloom_color, 0.0)
	add_child(_sweep)
	var tween := create_tween().set_parallel()
	tween.tween_property(_sweep, "color:a", 1.0, bloom_seconds * 0.3)
	tween.tween_property(_sweep, "scale", bloom_scale, bloom_seconds) \
		.from(Vector2.ONE).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await tween.finished
	Events.story_event.emit(done_event)

func _process(_delta: float) -> void:
	if not visible or _room == null:
		return
	var tint := _room.get_tint()
	modulate = Color(
		1.0 / maxf(tint.r, 0.01),
		1.0 / maxf(tint.g, 0.01),
		1.0 / maxf(tint.b, 0.01)
	)
