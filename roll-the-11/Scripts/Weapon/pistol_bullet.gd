class_name Projectile
extends Area2D
## Attach to the ROOT of your bullet scene (root must be an Area2D).
## Scene layout:  Pistol_bullet (Area2D + this script)
##                 |- Sprite2D
##                 '- CollisionShape2D
## If the scene has no CollisionShape2D (e.g. spawned from code), a circle is built automatically.

var direction: Vector2 = Vector2.RIGHT
var speed: float = 400.0
var damage: int = 1
var pierce: int = 0
var lifetime: float = 1.0
# Only used by the code-built fallback bullet:
var radius: float = 5.0
var color: Color = Color(1.0, 0.9, 0.3)

var _is_fallback: bool = false


func _ready() -> void:
	var has_shape := false
	for c in get_children():
		if c is CollisionShape2D:
			has_shape = true
			break

	if not has_shape:
		_is_fallback = true
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = radius
		shape.shape = circle
		add_child(shape)
		queue_redraw()

	rotation = direction.angle()
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	position += direction * speed * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _draw() -> void:
	if _is_fallback:
		draw_circle(Vector2.ZERO, radius, color)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		return

	if body.is_in_group("enemies") and body.has_method("take_damage"):
		if body.has_method("is_dead") and body.is_dead():
			return
		body.take_damage(damage, global_position)
		if pierce <= 0:
			queue_free()
		else:
			pierce -= 1
		return

	# Anything else solid (walls) stops the bullet.
	queue_free()