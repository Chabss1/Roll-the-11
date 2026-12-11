class_name GameJuice
extends Node

@export var kill_hitstop_sec: float = 0.04
@export var kill_points: int = 10
@export var score_font_path: String = "res://Asset/UI/Minecraft.ttf"
@export var score_font_size: int = 16

var _score_font: Font


func _ready() -> void:
	if not score_font_path.is_empty() and ResourceLoader.exists(score_font_path):
		_score_font = load(score_font_path) as Font
	elif not score_font_path.is_empty():
		push_warning("GameJuice: score font not found at '%s'." % score_font_path)


func on_enemy_killed(world_pos: Vector2, points: int = kill_points) -> void:
	_spawn_floating_score(world_pos, points)
	_do_kill_hitstop()


func _do_kill_hitstop() -> void:
	if get_tree().paused or kill_hitstop_sec <= 0.0:
		return
	var prev_scale := Engine.time_scale
	Engine.time_scale = 0.001
	# process_always = true, process_in_physics = false, ignore_time_scale = true
	await get_tree().create_timer(kill_hitstop_sec, true, false, true).timeout
	if not get_tree().paused and Engine.time_scale < 0.05:
		Engine.time_scale = prev_scale if prev_scale > 0.05 else 1.0


func _spawn_floating_score(world_pos: Vector2, points: int) -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return

	var label := Label.new()
	label.text = "+%d" % points
	label.global_position = world_pos + Vector2(-14, -18)
	label.z_index = 50
	if _score_font != null:
		label.add_theme_font_override(&"font", _score_font)
	label.add_theme_font_size_override(&"font_size", score_font_size)
	label.add_theme_color_override("font_color", Color('white'))
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.12))
	label.add_theme_constant_override("outline_size", 4)
	scene_root.add_child(label)

	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y - 28.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.55).set_delay(0.15)
	tween.chain().tween_callback(label.queue_free)


func spawn_hit_sparks(
	world_pos: Vector2,
	normal: Vector2 = Vector2.UP,
	color: Color = Color(1.0, 0.85, 0.25, 1.0)
) -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return

	var p := CPUParticles2D.new()
	p.global_position = world_pos
	p.z_index = 20
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 8
	p.lifetime = 0.22
	p.direction = normal.normalized() if normal.length() > 0.001 else Vector2.UP
	p.spread = 50.0
	p.initial_velocity_min = 70.0
	p.initial_velocity_max = 175.0
	p.damping_min = 250.0
	p.damping_max = 350.0
	p.gravity = Vector2.ZERO
	p.scale_amount_min = 2.0
	p.scale_amount_max = 3.5
	p.color = color
	parent.add_child(p)
	p.emitting = true

	var timer := get_tree().create_timer(p.lifetime + 0.15)
	timer.timeout.connect(p.queue_free)


func spawn_death_burst(
	world_pos: Vector2,
	color: Color = Color("#bd1414"),
	amount: int = 20
) -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return

	var p := CPUParticles2D.new()
	p.global_position = world_pos
	p.z_index = 25
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 0.38
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 55.0
	p.initial_velocity_max = 190.0
	p.damping_min = 220.0
	p.damping_max = 320.0
	p.gravity = Vector2.ZERO
	p.scale_amount_min = 3.0
	p.scale_amount_max = 5.5
	p.color = color
	parent.add_child(p)
	p.emitting = true

	var timer := get_tree().create_timer(p.lifetime + 0.2)
	timer.timeout.connect(p.queue_free)