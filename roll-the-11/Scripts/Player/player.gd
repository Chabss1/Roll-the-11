extends CharacterBody2D

const SPEED = 300.0

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
var last_dir: Vector2 = Vector2.DOWN

func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("left", "right", "up", "down")
	velocity = direction * SPEED
	move_and_slide()

	if direction != Vector2.ZERO:
		last_dir = direction
		update_walk_animation(direction)
	else:
		anim.play("Idle")

func update_walk_animation(dir: Vector2) -> void:
	# Pick dominant axis so diagonal movement doesn't flicker
	if abs(dir.x) > abs(dir.y):
		anim.play("walk_right" if dir.x > 0 else "walk_left")
	else:
		anim.play("walk_down" if dir.y > 0 else "walk_up")