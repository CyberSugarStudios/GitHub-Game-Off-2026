class_name HallActivitySound
extends AudioStreamPlayer3D

@export var parent_id: StringName = &"david"
@export var location: StringName = &"garage"
@export var activity_contains: String = ""
@export var every_seconds := Vector2(4.0, 10.0)
@export var muffled: bool = true

var _wait := 0.0

func _ready() -> void:
	bus = Speaker.sfx_muffled_bus() if muffled else &"SFX"

func _process(delta: float) -> void:
	if not _active():
		if playing and GameState.is_in_room():
			stop()
		return
	if playing:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = randf_range(every_seconds.x, every_seconds.y)
	pitch_scale = randf_range(0.95, 1.05)
	play()

func _active() -> bool:
	if GameState.is_in_room() or GameState.get_parent_location(parent_id) != location:
		return false
	return activity_contains == "" or String(GameState.get_parent_activity(parent_id)).contains(activity_contains)
