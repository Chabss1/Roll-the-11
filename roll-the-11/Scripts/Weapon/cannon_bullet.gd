class_name CannonProjectile
extends Projectile

@export var explosion_radius: float = 48.0
@export_range(0.0, 1.0) var edge_damage_multiplier: float = 0.5
@export var explosion_duration: float = 0.25
@export var explosion_sound: AudioStream
@export var explosion_sound_volume_db: float = 0.0
@export var explosion_shake: float = 6.0

var _exploding: bool = false
var _explode_t: float = 0.0


func _process(delta: float) -> void:
	if _exploding:
		_explode_t += delta
		queue_redraw()
		if _explode_t >= explosion_duration:
			queue_free()
		return

	position += direction * speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		_explode()  # lands at max range and blows up


func _on_body_entered(body: Node2D) -> void:
	if _exploding or body.is_in_group("player"):
		return
	if body.is_in_group("enemies") and body.has_method("is_dead") and body.is_dead():
		return
	_explode()  # any enemy or wall triggers the blast


func _explode() -> void:
	if _exploding:
		return
	_exploding = true
	_explode_t = 0.0
	set_deferred("monitoring", false)
	get_tree().call_group("camera_shake", "shake", explosion_shake, 0.3)
	_play_explosion_sound()

	for c in get_children():
		if c is Sprite2D or c is AnimatedSprite2D:
			c.hide()

	for e in get_tree().get_nodes_in_group("enemies"):
		var enemy := e as Node2D
		if enemy == null or not enemy.has_method("take_damage"):
			continue
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var dist := global_position.distance_to(enemy.global_position)
		if dist > explosion_radius:
			continue
		var falloff := lerpf(1.0, edge_damage_multiplier, dist / explosion_radius)
		enemy.take_damage(maxi(1, roundi(damage * falloff)), global_position)

	queue_redraw()


func _play_explosion_sound() -> void:
	if explosion_sound == null:
		return
	
	var p := AudioStreamPlayer.new()
	p.stream = explosion_sound
	p.volume_db = explosion_sound_volume_db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.finished.connect(p.queue_free)
	get_tree().current_scene.add_child(p)
	p.play()


func _draw() -> void:
	if not _exploding:
		if _is_fallback:
			draw_circle(Vector2.ZERO, radius, color)
		return

	var t := clampf(_explode_t / explosion_duration, 0.0, 1.0)
	var r := lerpf(explosion_radius * 0.3, explosion_radius, t)
	var a := 1.0 - t
	draw_circle(Vector2.ZERO, r, Color(1.0, 0.55, 0.15, 0.55 * a))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(1.0, 0.9, 0.4, a), 2.0)