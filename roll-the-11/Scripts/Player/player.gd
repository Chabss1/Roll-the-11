extends CharacterBody2D

const SPEED = 200.0

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D

func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("left", "right", "up", "down")
	
	# Lock to 4 directions (prevent diagonal movement)
	if direction.x != 0:
		direction.y = 0
	elif direction.y != 0:
		direction.x = 0
		
	velocity = direction.normalized() * SPEED
	move_and_slide()
	
	update_animation(direction)

func update_animation(dir: Vector2) -> void:
	if dir == Vector2.ZERO:
		anim.play("Idle")
	elif dir.x > 0:
		anim.play("walk_right")
	elif dir.x < 0:
		anim.play("walk_left")
	elif dir.y > 0:
		anim.play("walk_down")
	elif dir.y < 0:
		anim.play("walk_up")