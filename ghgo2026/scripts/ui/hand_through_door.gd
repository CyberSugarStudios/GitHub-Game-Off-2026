class_name HandThroughDoor
extends CanvasLayer

const DESIGN_SIZE := Vector2(800.0, 450.0)

@export var hold_seconds: float = 0.5
@export var fade_seconds: float = 0.4
@export var handle_frame: int = 33
@export var handle_fade: float = 0.1

@onready var root: Control = $Root
@onready var hand: AnimatedSprite2D = $Root/Hand
@onready var handle: TextureRect = $Root/Handle

func _ready() -> void:
	hand.frame_changed.connect(_on_hand_frame)
	get_viewport().size_changed.connect(_fit_root)
	_fit_root()

func _fit_root() -> void:
	var screen := get_viewport().get_visible_rect().size
	var cover := maxf(screen.x / DESIGN_SIZE.x, screen.y / DESIGN_SIZE.y)
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	root.size = DESIGN_SIZE
	root.scale = Vector2.ONE * cover
	root.position = (screen - DESIGN_SIZE * cover) * 0.5

func _on_hand_frame() -> void:
	if hand.frame >= handle_frame and not handle.visible:
		handle.visible = true
		handle.modulate.a = 0.0
		create_tween().tween_property(handle, "modulate:a", 1.0, handle_fade)

func play() -> void:
	root.modulate.a = 0.0
	handle.visible = false
	hand.stop()
	hand.frame = 0
	visible = true
	var tween := create_tween()
	tween.tween_property(root, "modulate:a", 1.0, fade_seconds)
	await tween.finished
	hand.play()
	await hand.animation_finished
	await get_tree().create_timer(hold_seconds).timeout
	tween = create_tween()
	tween.tween_property(root, "modulate:a", 0.0, fade_seconds)
	await tween.finished
	visible = false
