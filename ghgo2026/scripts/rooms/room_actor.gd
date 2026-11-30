class_name RoomActor
extends Node2D

signal arrived

const PARENT_SCALES := {&"david": 0.55, &"leanne": 0.52}
const BASE_MARKER := "DoorwayBase"
const CANVAS_HEIGHTS := {
	&"david": {&"idle": 2111.0, &"sitting": 1525.0, &"sleeping": 1525.0},
	&"leanne": {&"idle": 1901.0, &"reading": 1450.0, &"sleeping": 1449.0},
}
const CANVAS_SHIFTS := {
	&"leanne": {&"sleeping": 37.0},
}
const STEPS: Dictionary[StringName, AudioStream] = {
	&"leanne": preload("res://assets/audio/sfx/footsteps/leanne_steps.tres"),
	&"david": preload("res://assets/audio/sfx/footsteps/david_steps.tres"),
}

@export var parent_id: StringName = &"leanne"
@export var frames: SpriteFrames
@export var spots: Node2D
@export var height: float = 1500.0
@export var walk_speed: float = 500.0
@export var side_faces_right: bool = false
@export var idle_faces_right: bool = false
@export var walk_animation: StringName = &"walk_side"
@export var idle_animation: StringName = &"idle"
@export var step_stride: float = 450.0
@export var step_volume_db: float = -14.0
@export var animation_heights: Dictionary[StringName, float] = {}
@export var room_scale: float = 1.0
@export var fallback_spot: StringName
@export var hold_spot: StringName
@export var exit_animation: StringName = &"walk_front"
@export var exit_lead: float = 140.0

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var placeholder: CanvasItem = get_node_or_null("Placeholder")

var _room_id: StringName
var _target := Vector2.ZERO
var _walking := false
var _shown_pose := ""
var _pose_offset := Vector2.ZERO
var _snap_target := Vector2.ZERO
var _snap_after := false
var _last_pose_id: StringName
var _room: Room
var _steps: AudioStreamPlayer
var _walked := 0.0
var _leaving := false
var _home := Vector2.ZERO
var _base_scale := 1.0
var _spot_scale := 1.0
var _exit_point := Vector2.ZERO
var _exit_turned := false
var _leanne_frames := preload("res://assets/sprites/Animations/frames/mom/leanne_frames.tres")
var _david_frames := preload("res://assets/sprites/Animations/frames/dad/david_frames.tres")

func _ready() -> void:
	add_to_group("room_actors")
	_home = position
	_base_scale = float(PARENT_SCALES.get(parent_id, scale.x)) * room_scale
	scale = Vector2.ONE * _base_scale
	GameClock.hour_changed.connect(func(_day: int, _hour: int) -> void:
		if visible and not _walking:
			_stand())
	GameState.flag_set.connect(func(id: StringName) -> void:
		if id == StringName("hugged_%s" % parent_id) and visible and not _walking:
			_stand())
	var node := get_parent()
	while node and not node is Room:
		node = node.get_parent()
	if node:
		_room_id = (node as Room).room_id
		_room = node as Room
	if spots == null and node:
		spots = node.get_node_or_null("RoomSpots") as Node2D
	_steps = AudioStreamPlayer.new()
	_steps.stream = STEPS.get(parent_id)
	_steps.bus = &"SFX"
	_steps.volume_db = step_volume_db
	_steps.max_polyphony = 2
	add_child(_steps)
	if parent_id == &"leanne":
		frames = _leanne_frames
	else:
		frames = _david_frames
	sprite.sprite_frames = frames
	sprite.visible = frames != null
	if placeholder:
		placeholder.visible = frames == null
	_fit_click_areas()
	var click_area := get_node_or_null("ClickArea") as RoomHotspot
	if click_area:
		click_area.interacted.connect(
			func() -> void:
				Powers.set_target(parent_id, [], click_area)
		)
	GameState.parent_location_changed.connect(_on_parent_changed)
	GameState.parent_activity_changed.connect(_on_parent_changed)
	Events.time_skipped.connect(_refresh.bind(false))
	_refresh(false)

func _on_parent_changed(id: StringName, _value: StringName) -> void:
	if id == parent_id:
		_refresh(true)

func _refresh(walk_in: bool) -> void:
	var was_here := visible
	visible = GameState.get_parent_location(parent_id) == _room_id
	if not visible:
		_walking = false
		_leaving = false
		modulate.a = 1.0
		return
	if _leaving:
		if walk_in:
			return
		_leaving = false
	modulate.a = 1.0
	var pose_id := _pose_spot_id(GameState.get_parent_activity(parent_id))
	_target = _spot(pose_id, _spot(&"default", position if was_here else _home))
	_snap_after = false
	var approach := _approach_for(pose_id)
	var same_approach := approach != null and was_here and _approach_for(_last_pose_id) == approach
	_last_pose_id = pose_id
	if same_approach and _walking and walk_in:
		_snap_target = _target
		_snap_after = true
		_target = (get_parent() as Node2D).to_local(approach.global_position)
		return
	if not walk_in or same_approach:
		position = _target
		_walking = false
		_stand()
		return
	if not was_here:
		position = _entry_point(pose_id)
	if approach and position.distance_to(_target) > 1.0:
		_snap_target = _target
		_snap_after = true
		_target = (get_parent() as Node2D).to_local(approach.global_position)
	_walking = position.distance_to(_target) > 1.0
	_walked = step_stride * 0.5
	if _walking:
		_place_doorway_base(&"")
	if not _walking:
		_stand()

func _process(delta: float) -> void:
	if not visible:
		return
	if not _walking:
		if _pose_key() != _shown_pose:
			_refresh(false)
		return
	_pose_offset = Vector2.ZERO
	_spot_scale = 1.0
	if GameState.is_parent_held(parent_id):
		_animate(idle_animation, sprite.flip_h)
		return
	var to_target := _target - position
	var step := walk_speed * GameClock.world_speed * delta
	if to_target.length() <= step:
		position = _target
		if _leaving:
			if not _exit_turned:
				_exit_turned = true
				_target = _exit_point
				return
			_leaving = false
			_walking = false
			Events.parent_reached_door.emit(parent_id, _room_id)
			if visible:
				_refresh(true)
			return
		if _snap_after:
			_snap_after = false
			_target = _snap_target
			position = _target
		_walking = false
		_stand()
		arrived.emit()
		return
	position += to_target.normalized() * step
	_count_step(step)
	if _leaving and _exit_turned:
		modulate.a = clampf(position.distance_to(_exit_point) / maxf(exit_lead, 1.0), 0.0, 1.0)
		_animate(exit_animation, false)
	else:
		_animate(walk_animation, (to_target.x > 0.0) != side_faces_right)

func _count_step(distance: float) -> void:
	_walked += distance
	if _walked < step_stride:
		return
	_walked -= step_stride
	if _room == null or _steps.stream == null:
		return
	if not _room.is_preview:
		_steps.play()
	elif not GameState.is_in_room():
		var view := _room.get_parent().get_parent() as DoorwayView
		if view:
			view.play_step(_steps.stream, global_position, step_volume_db)

func _stand() -> void:
	var activity := _pose_spot_id(GameState.get_parent_activity(parent_id))
	_shown_pose = _pose_key()
	var pose_spot := _spot_node(activity)
	_spot_scale = (pose_spot as RoomSpot).actor_scale if pose_spot is RoomSpot else 1.0
	var anim := _spot_animation(activity)
	if anim == &"" or frames == null or not frames.has_animation(anim):
		anim = activity if frames and frames.has_animation(activity) else idle_animation
	if GameState.is_kept_awake(parent_id) and String(anim).contains("sleep"):
		anim = idle_animation
	_pose_offset = _night_offset(activity, anim)
	_animate(anim, _standing_flip(activity))
	_place_doorway_base(activity)

func _height_for(anim: StringName) -> float:
	if animation_heights.has(anim):
		return animation_heights[anim]
	var canvas: Dictionary = CANVAS_HEIGHTS.get(parent_id, {})
	if canvas.has(anim) and canvas.has(idle_animation):
		return height * float(canvas[anim]) / float(canvas[idle_animation])
	return height

func _place_doorway_base(activity: StringName) -> void:
	var spot := _spot_node(activity)
	var seat: Node2D = spot.get("seat") if spot is RoomSpot else null
	for marker_name in [BASE_MARKER, "DoorwayLeft", "DoorwayRight"]:
		var holder: Node = seat if seat and marker_name != BASE_MARKER else spot
		var source := holder.get_node_or_null(marker_name) as Node2D if holder else null
		var marker := sprite.get_node_or_null(marker_name) as Node2D
		if source == null:
			if marker:
				marker.free()
			continue
		if marker == null:
			marker = Marker2D.new()
			marker.name = marker_name
			sprite.add_child(marker)
		marker.global_position = source.global_position

func _spot_animation(activity: StringName) -> StringName:
	var spot := _spot_node(activity)
	if spot == null:
		spot = _spot_node(&"default")
	if not spot is RoomSpot:
		return &""
	if GameState.is_kept_awake(parent_id):
		return (spot as RoomSpot).animation
	return (spot as RoomSpot).animation_now()

func _animate(anim: StringName, flip: float) -> void:
	scale = Vector2.ONE * _base_scale * _spot_scale
	if frames == null:
		return
	if frames.has_animation(anim):
		if sprite.animation != anim or not sprite.is_playing():
			sprite.play(anim)
	elif frames.has_animation(walk_animation):
		anim = walk_animation
		sprite.play(anim)
		sprite.pause()
		sprite.frame = 0
	else:
		return
	sprite.flip_h = flip
	sprite.speed_scale = GameClock.world_speed
	var texture := frames.get_frame_texture(anim, 0)
	if texture:
		var anim_height := _height_for(anim)
		sprite.scale = Vector2.ONE * (anim_height / texture.get_height())
		sprite.position = Vector2(0.0, -anim_height * 0.5) + _pose_offset / scale.x
		var shift: float = CANVAS_SHIFTS.get(parent_id, {}).get(anim, 0.0)
		var canvas_height: float = CANVAS_HEIGHTS.get(parent_id, {}).get(anim, texture.get_height())
		sprite.offset.x = shift * texture.get_height() / canvas_height * (-1.0 if sprite.flip_h else 1.0)
	_fit_click_areas()

func is_walking() -> bool:
	return _walking

func walk_out(id: StringName, room_id: StringName) -> bool:
	if id != parent_id or room_id != _room_id or not visible:
		return false
	if _leaving:
		return true
	if _spot_node(&"door") == null:
		return false
	var approach := _approach_for(_last_pose_id)
	if approach:
		position = (get_parent() as Node2D).to_local(approach.global_position)
	_snap_after = false
	var door := _spot(&"door", position)
	_exit_point = door + Vector2(0.0, exit_lead)
	_exit_turned = position.distance_to(door) <= 1.0
	_target = _exit_point if _exit_turned else door
	_leaving = true
	_walking = true
	_walked = step_stride * 0.5
	_place_doorway_base(&"")
	return true

func walk_to(spot_name: StringName) -> void:
	_leaving = false
	_snap_after = false
	_target = _spot(spot_name, position)
	_walking = position.distance_to(_target) > 1.0
	if not _walking:
		_stand()
		arrived.emit()

func _spot_node(spot_name: StringName) -> Node2D:
	if spots == null or spot_name == &"":
		return null
	for child in spots.get_children():
		var spot := child as RoomSpot
		if spot and spot.matches(spot_name):
			return spot
	return spots.get_node_or_null(NodePath(spot_name)) as Node2D

func _pose_spot_id(activity: StringName) -> StringName:
	if hold_spot != &"" and GameState.is_parent_held(parent_id):
		return hold_spot
	if fallback_spot == &"":
		return activity
	var spot := _spot_node(activity)
	if spot == null:
		return fallback_spot
	if spot is RoomSpot and String((spot as RoomSpot).animation).contains("sleep") and GameState.is_kept_awake(parent_id):
		return fallback_spot
	return activity

func _approach_for(spot_id: StringName) -> Node2D:
	var spot := _spot_node(spot_id)
	return (spot as RoomSpot).approach if spot is RoomSpot else null

func _pose_key() -> String:
	return "%s %s" % [_pose_spot_id(GameState.get_parent_activity(parent_id)), GameState.is_kept_awake(parent_id)]

func _night_offset(activity: StringName, anim: StringName) -> Vector2:
	var spot := _spot_node(activity)
	if spot is RoomSpot and anim == (spot as RoomSpot).night_animation:
		return (spot as RoomSpot).night_offset
	return Vector2.ZERO

func _entry_point(pose_id: StringName) -> Vector2:
	var spot := _spot_node(pose_id)
	if spot is RoomSpot and (spot as RoomSpot).enter_from:
		return (get_parent() as Node2D).to_local((spot as RoomSpot).enter_from.global_position)
	return _spot(&"door", position)

func _spot(spot_name: StringName, fallback: Vector2) -> Vector2:
	var marker := _spot_node(spot_name)
	if marker == null:
		return fallback
	return (get_parent() as Node2D).to_local(marker.global_position)

func _standing_flip(activity: StringName) -> bool:
	var spot := _spot_node(activity)
	if spot == null:
		spot = _spot_node(&"default")
	var facing := (spot as RoomSpot).facing if spot is RoomSpot else RoomSpot.Facing.EITHER
	match facing:
		RoomSpot.Facing.LEFT:
			return idle_faces_right
		RoomSpot.Facing.RIGHT:
			return not idle_faces_right
	return randf() < 0.5

func _fit_click_areas() -> void:
	var rect := _drawn_rect()
	for child in get_children():
		var area := child as RoomHotspot
		if area:
			area.set_anchors_preset(Control.PRESET_TOP_LEFT)
			area.position = rect.position
			area.size = rect.size

func _drawn_rect() -> Rect2:
	var texture: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame) \
		if sprite.sprite_frames else null
	if texture == null:
		var width := height * 0.35
		return Rect2(-width * 0.5, -height, width, height)
	var size := texture.get_size() * sprite.scale
	return Rect2(sprite.position + sprite.offset * sprite.scale - size * 0.5, size)
