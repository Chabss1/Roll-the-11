class_name EnemyFireball
extends Area2D


@export var sprite_angle_offset_degrees: float = -90.0

@export var fix_upside_down: bool = true


var direction: Vector2 = Vector2.ZERO
var speed: float = 160.0
var damage: int = 1
var lifetime: float = 4.0  

@onready var sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)

	var notifier := get_node_or_null("VisibleOnScreenNotifier2D") as VisibleOnScreenNotifier2D
	if notifier != null:
		notifier.screen_exited.connect(queue_free)

	if sprite != null:
		if sprite.sprite_frames.has_animation("fire"):
			sprite.play("fire")
		else:
			sprite.play()  # plays the current/default animation0
		if fix_upside_down and direction.x < 0.0:
			sprite.flip_v = true


func _process(delta: float) -> void:
	if direction == Vector2.ZERO:
		return

	
	position += direction * speed * delta

	# Face the direction of travel
	rotation = direction.angle() + deg_to_rad(sprite_angle_offset_degrees)

	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("enemies"):
		return  # passes through other enemies (including the imp that shot it)

	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage)

	queue_free()  # hit the player or a wall
