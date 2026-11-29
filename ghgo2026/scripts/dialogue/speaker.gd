class_name Speaker
extends Node3D

const MUFFLED_BUS := &"VoicesMuffled"
const DOORWAY_BUS := &"VoicesDoorway"
const SFX_DOORWAY_BUS := &"SFXDoorway"

@export var character_name: String = ""
@export var behind_door: bool = false

@onready var voice: AudioStreamPlayer3D = $Voice

func _ready() -> void:
	add_to_group("speakers")
	set_muffle(0)

func set_muffle(level: int) -> void:
	voice.bus = voice_bus(2 if behind_door else level)

static func voice_bus(level: int) -> StringName:
	match level:
		1:
			return doorway_bus()
		2:
			return muffled_bus()
	return &"Voices"

static func muffled_bus() -> StringName:
	return _filtered_bus(MUFFLED_BUS, &"Voices", 700.0, -6.0)

static func doorway_bus() -> StringName:
	return _filtered_bus(DOORWAY_BUS, &"Voices", 2500.0, -3.0)

static func sfx_muffled_bus() -> StringName:
	return _filtered_bus(&"SFXMuffled", &"SFX", 700.0, -6.0)

static func sfx_doorway_bus() -> StringName:
	return _filtered_bus(SFX_DOORWAY_BUS, &"SFX", 2000.0, -4.0)

static func _filtered_bus(bus_name: StringName, send: StringName, cutoff: float, db: float) -> StringName:
	if AudioServer.get_bus_index(bus_name) == -1:
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, send)
		AudioServer.set_bus_volume_db(index, db)
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = cutoff
		AudioServer.add_bus_effect(index, filter)
	return bus_name
