extends CharacterBody2D

signal health_changed(current: int, maximum: int)
signal died

const SPEED = 200.0
@export var max_health: int = 5
@export var hit_cooldown: float = 0.5
## Prints who damages the player. Turn off once the mystery damage is found.
@export var debug_damage_log: bool = true

var current_health: int
var _can_take_damage: bool = true

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurt_audio: AudioStreamPlayer2D = $AudioStreamPlayer2D

func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)


func _physics_process(_delta: float) -> void:
	var direction := Input.get_vector("left", "right", "up", "down")

	# Lock movement to 4 cardinal directions (no diagonals)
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


func take_damage(amount: int = 1) -> void:
	get_tree().call_group("camera_shake", "shake", 4.0, 0.2)
	hurt_audio.play()
	if debug_damage_log:
		print("--- Player.take_damage(", amount, ") called. can_take: ", _can_take_damage, " hp: ", current_health)
		print_stack() # shows exactly which function called this

	if not _can_take_damage or current_health <= 0:
		return

	_can_take_damage = false
	current_health = clampi(current_health - amount, 0, max_health)
	health_changed.emit(current_health, max_health)

	# Quick hit flash without granting invulnerability
	anim.modulate = Color(1.0, 0.3, 0.3)

	if current_health == 0:
		died.emit()
		queue_free()
		return

	await get_tree().create_timer(0.12).timeout
	if is_instance_valid(self):
		anim.modulate = Color.WHITE

	await get_tree().create_timer(maxf(hit_cooldown - 0.12, 0.0)).timeout
	if is_instance_valid(self):
		_can_take_damage = true

		# Re-check if an enemy is still touching DetectionArea
		if has_node("DetectionArea"):
			for body in $DetectionArea.get_overlapping_bodies():
				if body.is_in_group("enemies"):
					take_damage()
					break


func _on_detection_area_body_entered(body: Node2D) -> void:
	if debug_damage_log:
		print("Player area entered by: ", body.name, " | groups: ", body.get_groups())
	if body.is_in_group("enemies"):
		take_damage()