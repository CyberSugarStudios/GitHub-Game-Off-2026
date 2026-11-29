class_name HallLightFixture
extends Node3D

@onready var off_mesh: Node3D = $HallLightOff
@onready var on_mesh: Node3D = $HallLightOn
@onready var astral_mesh: Node3D = $HallLightAstral

var _warm_frames := 3
var _warming := false

func _ready() -> void:
	add_to_group("astral_visibility")

func set_warmup(on: bool) -> void:
	_warming = on
	if on:
		off_mesh.visible = true
		on_mesh.visible = true
		astral_mesh.visible = true

func _process(_delta: float) -> void:
	if _warming:
		return
	if _warm_frames > 0:
		_warm_frames -= 1
		return
	var astral := DayNight.astral_amount > 0.5
	var lit := DayNight.lamp_level > 0.5
	astral_mesh.visible = astral
	on_mesh.visible = lit and not astral
	off_mesh.visible = not lit and not astral
