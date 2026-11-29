class_name DoorLight
extends Polygon2D

@export var open_event: StringName = &"front_door_opened"
@export var needs_flag: StringName = &"creature_accepted"
@export var done_event: StringName = &"door_bloomed"

@export_group("Outro Video")
@export var video: VideoStream = preload("res://assets/sprites/Animations/outro_video.ogv")
@export var white_seconds: float = 1.0
@export var video_fade_seconds: float = 1.0
@export var video_length_fallback: float = 13.0
@export_range(0.0, 1.0) var grow_until: float = 0.75
@export_range(0.0, 1.0) var video_center_x: float = 0.67
@export_range(0.0, 1.0) var screen_center_y: float = 0.5
@export_range(0.0, 0.2) var video_trim_y: float = 0.03

var _room: Room
var _player: VideoStreamPlayer
var _screen: Polygon2D
var _start_uv := PackedVector2Array()
var _video_size := Vector2.ZERO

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
		await fade_in.finished
		var length := _player.get_stream_length()
		if length <= 0.0:
			length = video_length_fallback
		var grow := create_tween()
		grow.tween_method(_set_grow, 0.0, 1.0, maxf(length * grow_until - video_fade_seconds, 0.1)) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await grow.finished
	Events.story_event.emit(done_event)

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
	_video_size = vid_texture.get_size() if vid_texture and vid_texture.get_size().x > 0.0 else Vector2(720.0, 1080.0)
	_start_uv = _door_uv()
	_screen = Polygon2D.new()
	_screen.polygon = polygon
	_screen.texture = vid_texture
	_screen.uv = _start_uv
	_screen.modulate.a = 0.0
	add_child(_screen)

func _bounds() -> Rect2:
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	return bounds

func _door_uv() -> PackedVector2Array:
	var bounds := _bounds()
	var top := _video_size.y * video_trim_y
	var height := _video_size.y - top * 2.0
	var width := minf(height * bounds.size.x / bounds.size.y, _video_size.x)
	var left := clampf(_video_size.x * video_center_x - width * 0.5, 0.0, _video_size.x - width)
	var door_uv := PackedVector2Array()
	for point in polygon:
		var t := (point - bounds.position) / bounds.size
		door_uv.append(Vector2(left + t.x * width, top + t.y * height))
	return door_uv

func _cover_uv(area: Vector2, focus: Vector2) -> Rect2:
	var top := _video_size.y * video_trim_y
	var usable := _video_size.y - top * 2.0
	var aspect := area.x / maxf(area.y, 1.0)
	var size := Vector2(usable * aspect, usable)
	if size.x > _video_size.x:
		size = Vector2(_video_size.x, _video_size.x / aspect)
	var middle := Vector2(clampf(focus.x, size.x * 0.5, _video_size.x - size.x * 0.5),
		clampf(focus.y, top + size.y * 0.5, top + usable - size.y * 0.5))
	return Rect2(middle - size * 0.5, size)

func _set_grow(t: float) -> void:
	if _screen == null:
		return
	var view := get_viewport().get_visible_rect()
	var canvas_to_local := get_global_transform_with_canvas().affine_inverse()
	var screen_area := Rect2(canvas_to_local * view.position, Vector2.ZERO).expand(canvas_to_local * view.end)
	var door := _bounds()
	var lead := 1.0 - pow(1.0 - t, 2.0)
	var window := Rect2()
	window.position = Vector2(lerpf(door.position.x, screen_area.position.x, t * t), lerpf(door.position.y, screen_area.position.y, t))
	window.end = Vector2(lerpf(door.end.x, screen_area.end.x, lead), lerpf(door.end.y, screen_area.end.y, t))
	var start_focus := Vector2(_video_size.x * video_center_x, _video_size.y * 0.5)
	var end_focus := Vector2(_video_size.x * 0.5, _video_size.y * screen_center_y)
	var crop := _cover_uv(window.size, start_focus.lerp(end_focus, t))
	var square := smoothstep(0.0, 0.3, t)
	var center := door.get_center()
	var points := PackedVector2Array()
	var grown_uv := PackedVector2Array()
	for i in polygon.size():
		var point := polygon[i]
		var right := point.x > center.x
		var bottom := point.y > center.y
		var corner := Vector2(window.end.x if right else window.position.x, window.end.y if bottom else window.position.y)
		var uv_corner := Vector2(crop.end.x if right else crop.position.x, crop.end.y if bottom else crop.position.y)
		points.append(point.lerp(corner, square))
		grown_uv.append(_start_uv[i].lerp(uv_corner, square))
	_screen.polygon = points
	_screen.uv = grown_uv

func _process(_delta: float) -> void:
	if not visible or _room == null:
		return
	var tint := _room.get_tint()
	modulate = Color(
		1.0 / maxf(tint.r, 0.01),
		1.0 / maxf(tint.g, 0.01),
		1.0 / maxf(tint.b, 0.01)
	)
