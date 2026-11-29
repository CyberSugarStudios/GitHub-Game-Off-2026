class_name ActivityToggle
extends Node

@export var parent_id: StringName = &"leanne"
@export var activities: Array[String] = []
@export var actor: RoomActor
@export var animations: Array[StringName] = []
@export var from_stage: int = -1
@export var show_when_on: Array[CanvasItem] = []
@export var hide_when_on: Array[CanvasItem] = []

var _room_id: StringName
var _on := -1

func _ready() -> void:
	var node := get_parent()
	while node and not node is Room:
		node = node.get_parent()
	if node:
		_room_id = (node as Room).room_id

func _process(_delta: float) -> void:
	var on := _is_on()
	if int(on) == _on:
		return
	_on = int(on)
	for item in show_when_on:
		item.visible = on
	for item in hide_when_on:
		item.visible = not on

func _is_on() -> bool:
	if from_stage >= 0 and GameState.story_stage >= from_stage:
		return true
	if actor and actor.visible and actor.sprite.animation in animations:
		return true
	if activities.is_empty() or GameState.get_parent_location(parent_id) != _room_id:
		return false
	var activity := String(GameState.get_parent_activity(parent_id))
	return activities.any(func(part: String) -> bool: return activity.contains(part))
