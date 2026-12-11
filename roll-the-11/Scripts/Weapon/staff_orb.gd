class_name StaffOrb
extends Projectile

## Maximum travel distance (in pixels) before the orb detonates in mid-air.
@export var max_range: float = 360.0
@export var wipe_radius: float = 1500.0
## How fast the shockwave travels (pixels per second). Lower = a slower, more dramatic ripple.
@export var ripple_speed: float = 1400.0
@export var shockwave_color: Color = Color(1.0, 0.25, 0.95)
## Full-screen flash when the orb detonates.
@export var flash_color: Color = Color(1.0, 0.35, 0.96, 0.55)
@export var shake_strength: float = 10.0
## Sound played when the orb detonates (e.g. a big impact or dice_eleven_roll.wav).
@export var explosion_sound: AudioStream
@export var explosion_volume_db: float = 0.0

var _exploding: bool = false
var _elapsed: float = 0.0
var _origin: Vector2 = Vector2.ZERO
var _start_pos: Vector2 = Vector2.ZERO
var _traveled_distance: float = 0.0
var _ring_max: float = 200.0
var _ring_duration: float = 0.5
var _pending: Array = []  # enemies waiting for the shockwave to reach them


func _ready() -> void:
	_start_pos = global_position


func _process(delta: float) -> void:
	if _exploding:
		_update_wipe(delta)
		return

	var step: Vector2 = direction * speed * delta
	position += step
	_traveled_distance += step.length()

	if max_range > 0.0 and (_traveled_distance >= max_range or _start_pos.distance_to(global_position) >= max_range):
		_explode()  # reached max range: detonate in mid-air
		return

	lifetime -= delta
	if lifetime <= 0.0:
		_explode()  # safety timeout if speed is zero


func _on_body_entered(body: Node2D) -> void:
	if _exploding or body.is_in_group("player"):
		return
	if body.is_in_group("enemies") and body.has_method("is_dead") and body.is_dead():
		return
	_explode()  # any enemy or wall sets it off


func _explode() -> void:
	if _exploding:
		return
	_exploding = true
	_elapsed = 0.0
	_origin = global_position
	z_index = 50
	set_deferred("monitoring", false)

	for c in get_children():
		if c is Sprite2D or c is AnimatedSprite2D:
			c.hide()

	# Line up every enemy by how far the shockwave has to travel to reach it.
	var farthest := 0.0
	for e in get_tree().get_nodes_in_group("enemies"):
		var enemy := e as Node2D
		if enemy == null or not enemy.has_method("take_damage"):
			continue
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var dist := _origin.distance_to(enemy.global_position)
		if dist > wipe_radius:
			continue
		farthest = maxf(farthest, dist)
		_pending.append({"node": enemy, "t": dist / maxf(ripple_speed, 1.0)})
	_pending.sort_custom(func(a, b): return a["t"] < b["t"])

	_ring_max = clampf(farthest + 120.0, 200.0, wipe_radius)
	_ring_duration = _ring_max / maxf(ripple_speed, 1.0)

	# Enemy fireballs disappear too (fireball.gd joins the "enemy_projectiles" group).
	get_tree().call_group("enemy_projectiles", "queue_free")

	get_tree().call_group("camera_shake", "shake", shake_strength, 0.6)
	_play_sound()
	_screen_flash()
	queue_redraw()


func _update_wipe(delta: float) -> void:
	_elapsed += delta

	while not _pending.is_empty() and _pending[0]["t"] <= _elapsed:
		var item: Dictionary = _pending.pop_front()
		var enemy = item["node"]
		if is_instance_valid(enemy) and not (enemy.has_method("is_dead") and enemy.is_dead()):
			enemy.take_damage(damage, _origin)

	queue_redraw()
	if _pending.is_empty() and _elapsed >= _ring_duration:
		queue_free()


func _draw() -> void:
	if not _exploding:
		if _is_fallback:
			draw_circle(Vector2.ZERO, radius, color)
		return

	var t := clampf(_elapsed / maxf(_ring_duration, 0.01), 0.0, 1.0)
	var r := minf(ripple_speed * _elapsed, _ring_max)
	var a := 1.0 - t

	draw_circle(Vector2.ZERO, r, Color(shockwave_color.r, shockwave_color.g, shockwave_color.b, 0.10 * a))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 128, Color(shockwave_color.r, shockwave_color.g, shockwave_color.b, a), 8.0)
	draw_arc(Vector2.ZERO, maxf(r - 14.0, 0.0), 0.0, TAU, 128, Color(1, 1, 1, 0.7 * a), 3.0)
	# bright core at the point of impact
	draw_circle(Vector2.ZERO, 46.0 * (1.0 - t) + 4.0, Color(1, 1, 1, a))


func _play_sound() -> void:
	if explosion_sound == null:
		return
	# Its own player on the scene root, so it keeps playing after the orb is removed.
	var p := AudioStreamPlayer.new()
	p.stream = explosion_sound
	p.volume_db = explosion_volume_db
	p.finished.connect(p.queue_free)
	get_tree().current_scene.add_child(p)
	p.play()


func _screen_flash() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	get_tree().current_scene.add_child(layer)

	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = flash_color
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var tw := layer.create_tween()
	tw.tween_property(rect, "color:a", 0.0, 0.45)
	tw.tween_callback(layer.queue_free)