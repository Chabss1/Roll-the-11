extends CanvasLayer

@export var sheet: Texture2D

@export var ui_scale: int = 3

@export var margin: Vector2 = Vector2(16, 16)

@export var smooth_time: float = 0.25

@export_range(0.0, 1.0) var low_health_fraction: float = 0.34
@export var low_health_tint: Color = Color(1.0, 0.5, 0.5)


const FRAME_REGION := Rect2(24, 9, 86, 19)   
const FILL_REGION := Rect2(32, 42, 67, 10)   
const FILL_OFFSET := Vector2(8, 5)           

@onready var _root: Control = $Root
@onready var _bar: TextureProgressBar = $Root/Bar
@onready var _frame: TextureRect = $Root/Frame

var _value_tween: Tween
var _shake_tween: Tween
var _flash_tween: Tween
var _last_value: float = -1.0


func _ready() -> void:
	_setup_textures()
	_root.scale = Vector2.ONE * ui_scale
	_root.position = margin

	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		push_warning("HealthBar: no node in the 'player' group found.")
		return

	if player.has_signal("health_changed"):
		player.health_changed.connect(_on_health_changed)
	# The player may have set its health before this HUD was ready.
	if "current_health" in player and "max_health" in player:
		_on_health_changed(player.current_health, player.max_health)


func _setup_textures() -> void:
	if sheet == null:
		push_warning("HealthBar: assign skulls.png to the Sheet slot in the Inspector.")
		return

	var frame_tex := AtlasTexture.new()
	frame_tex.atlas = sheet
	frame_tex.region = FRAME_REGION
	frame_tex.filter_clip = true

	var fill_tex := AtlasTexture.new()
	fill_tex.atlas = sheet
	fill_tex.region = FILL_REGION
	fill_tex.filter_clip = true

	_frame.texture = frame_tex
	_frame.position = Vector2.ZERO

	_bar.texture_under = fill_tex   # dark "empty" part (tinted in the scene)
	_bar.texture_progress = fill_tex
	_bar.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	_bar.position = FILL_OFFSET


func _on_health_changed(current: int, maximum: int) -> void:
	_bar.max_value = maximum
	var target := float(current)
	var first := _last_value < 0.0
	var lost_health := not first and target < _last_value
	_last_value = target

	if first:
		_bar.value = target
	else:
		if _value_tween != null and _value_tween.is_valid():
			_value_tween.kill()
		_value_tween = create_tween()
		_value_tween.tween_property(_bar, "value", target, smooth_time)

	var low := maximum > 0 and float(current) / float(maximum) <= low_health_fraction
	_bar.tint_progress = low_health_tint if low else Color.WHITE

	if lost_health:
		_hurt_feedback()


func _hurt_feedback() -> void:
	# Quick red flash and a little shake of the whole bar.
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_root.modulate = Color(1.0, 0.45, 0.45)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_root, "modulate", Color.WHITE, 0.25)

	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	for i in 5:
		var jitter := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 4.0 * (1.0 - i / 5.0)
		_shake_tween.tween_property(_root, "position", margin + jitter, 0.03)
	_shake_tween.tween_property(_root, "position", margin, 0.03)