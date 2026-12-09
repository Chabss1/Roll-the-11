class_name WeaponController
extends Node2D
## Add as a child of the Player named "WeaponController".
## The equipped weapon sits on the player, points at the mouse, and fires while you hold the button.

## Where the held weapon sits relative to the player. (0, 0) = centered on the player.
@export var hold_offset: Vector2 = Vector2.ZERO
## Optional Input Map action for shooting. If it doesn't exist, left mouse button is used.
@export var fire_action: StringName = &"attack"

## Prints the real time between shots. Use it to check fire rates, then turn it off.
@export var debug_fire_log: bool = true

var data: WeaponData
var _last_shot_ms: int = 0
var _held: Node2D
var _cooldown: float = 0.0
var _aim_dir: Vector2 = Vector2.RIGHT


func equip(new_data: WeaponData) -> void:
	data = new_data
	# Keep the remaining cooldown so swapping weapons can't be used to skip it,
	# but never wait longer than the new weapon's own interval.
	if data != null:
		_cooldown = minf(_cooldown, 1.0 / maxf(data.fire_rate, 0.01))

	if _held != null:
		_held.queue_free()
		_held = null

	if data == null:
		return

	print("Equipped: ", data.display_name, " (", data.number, ")")

	if data.weapon_scene != null:
		_held = data.weapon_scene.instantiate() as Node2D
		if _held != null:
			_held.position = hold_offset
			add_child(_held)
			_aim(_aim_dir)


func _process(delta: float) -> void:
	if data == null:
		return

	_cooldown -= delta

	# Always aim at the mouse.
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length() > 1.0:
		_aim_dir = to_mouse.normalized()
	_aim(_aim_dir)

	# Fire only while the button is held (limited by fire rate).
	if _wants_to_fire() and _cooldown <= 0.0:
		_fire(_aim_dir)
		_cooldown = 1.0 / maxf(data.fire_rate, 0.01)
		# if debug_fire_log:
		# 	var now := Time.get_ticks_msec()
		# 	print("FIRE | ", data.display_name, " (", data.number, ") | fire_rate: ", data.fire_rate, " | expected gap: ", snappedf(_cooldown, 0.01), "s | actual gap: ", snappedf((now - _last_shot_ms) / 1000.0, 0.01), "s")
		# 	_last_shot_ms = now


func _wants_to_fire() -> bool:
	if InputMap.has_action(fire_action):
		return Input.is_action_pressed(fire_action)
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _aim(dir: Vector2) -> void:
	if _held == null:
		return
	_held.rotation = dir.angle()
	# Flip vertically when aiming left so the gun isn't upside down.
	_held.scale.y = -1.0 if dir.x < 0.0 else 1.0


func _muzzle_position() -> Vector2:
	if _held == null:
		return global_position

	# Prefer a node named "Muzzle", otherwise use the first Marker2D in the weapon scene.
	var muzzle := _held.get_node_or_null("Muzzle") as Node2D
	if muzzle == null:
		for c in _held.get_children():
			if c is Marker2D:
				muzzle = c as Node2D
				break

	return muzzle.global_position if muzzle != null else _held.global_position


func _fire(base_dir: Vector2) -> void:
	var count := maxi(data.projectiles, 1)
	var spawn_pos := _muzzle_position()

	for i in count:
		var angle := 0.0
		if count > 1:
			angle = deg_to_rad(lerpf(-data.spread_degrees * 0.5, data.spread_degrees * 0.5, float(i) / float(count - 1)))

		var p := _make_projectile()
		p.direction = base_dir.rotated(angle)
		p.speed = data.projectile_speed
		p.damage = data.damage
		p.pierce = data.pierce
		p.radius = data.projectile_radius
		p.color = data.projectile_color
		p.lifetime = data.attack_range / maxf(data.projectile_speed, 1.0)
		p.position = spawn_pos  # parent is the scene root at (0,0), so local == global
		get_tree().current_scene.add_child(p)


func _make_projectile() -> Projectile:
	if data.projectile_scene != null:
		var node := data.projectile_scene.instantiate()
		var p := node as Projectile
		if p != null:
			return p
		push_warning("WeaponController: the bullet scene's root needs projectile.gd attached (root must be an Area2D). Using a plain circle instead.")
		node.queue_free()
	return Projectile.new()
