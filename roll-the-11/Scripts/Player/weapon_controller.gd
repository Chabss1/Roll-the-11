class_name WeaponController
extends Node2D

@export var hold_offset: Vector2 = Vector2.ZERO
@export var fire_action: StringName = &"attack"
@export var debug_fire_log: bool = true

@export_group("Recoil & Muzzle Flash")
@export var recoil_kick_px: float = 5.5
@export var recoil_out_time: float = 0.04
@export var recoil_return_time: float = 0.09
@export var muzzle_flash_color: Color = Color(1.0, 0.94, 0.6, 1.0)
@export var muzzle_flash_radius: float = 7.0
@export var muzzle_flash_duration: float = 0.06

var data: WeaponData
var _sfx_players: Array[AudioStreamPlayer] = []
const SFX_POOL_SIZE := 6
var _last_shot_ms: int = 0
var _held: Node2D
var _cooldown: float = 0.0
var _aim_dir: Vector2 = Vector2.RIGHT
var _recoil_offset: float = 0.0
var _recoil_tween: Tween


func _ready() -> void:
	# A few players so fast weapons can overlap their own sounds.
	for i in SFX_POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)


func _play_shot_sound() -> void:
	if data == null or data.shoot_sound == null:
		return
	var player := _sfx_players[0]
	for p in _sfx_players:
		if not p.playing:
			player = p
			break
	player.stream = data.shoot_sound
	player.volume_db = data.sound_volume_db
	player.pitch_scale = randf_range(1.0 - data.sound_pitch_variation, 1.0 + data.sound_pitch_variation)
	player.play()


func equip(new_data: WeaponData) -> void:
	data = new_data
	_recoil_offset = 0.0
	if _recoil_tween != null and _recoil_tween.is_valid():
		_recoil_tween.kill()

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
		if debug_fire_log:
			var now := Time.get_ticks_msec()
			print("FIRE | ", data.display_name, " (", data.number, ") | fire_rate: ", data.fire_rate, " | expected gap: ", snappedf(_cooldown, 0.01), "s | actual gap: ", snappedf((now - _last_shot_ms) / 1000.0, 0.01), "s")
			_last_shot_ms = now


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
	# Kick backward along the held weapon's local -X axis (which matches -dir in world space).
	_held.position = hold_offset + Vector2(-_recoil_offset, 0.0)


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


func _trigger_recoil() -> void:
	if _held == null or recoil_kick_px <= 0.0:
		return
	if _recoil_tween != null and _recoil_tween.is_valid():
		_recoil_tween.kill()
	_recoil_tween = create_tween()
	_recoil_tween.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_recoil_tween.tween_property(self, "_recoil_offset", recoil_kick_px, recoil_out_time)
	_recoil_tween.chain().tween_property(self, "_recoil_offset", 0.0, recoil_return_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _spawn_muzzle_flash(world_pos: Vector2, aim_dir: Vector2) -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return

	# If the weapon scene itself has a visible/animated flash node named "MuzzleFlash", pop it instead.
	if _held != null:
		var custom_flash := _held.get_node_or_null("MuzzleFlash") as CanvasItem
		if custom_flash != null:
			custom_flash.visible = true
			custom_flash.modulate = Color(1.0, 1.0, 1.0, 1.0)
			custom_flash.scale = Vector2.ONE * 1.3
			var ct := create_tween()
			ct.set_parallel(true)
			ct.tween_property(custom_flash, "scale", Vector2.ONE * 0.7, muzzle_flash_duration)
			ct.tween_property(custom_flash, "modulate:a", 0.0, muzzle_flash_duration)
			ct.chain().tween_callback(func() -> void:
				custom_flash.visible = false
			)
			return

	# Fallback procedural flash burst at the barrel tip so every weapon works out of the box.
	var flash := Node2D.new()
	flash.global_position = world_pos
	flash.rotation = aim_dir.angle()
	flash.z_index = 15
	parent.add_child(flash)

	var core := Polygon2D.new()
	var pts := PackedVector2Array([
		Vector2(0.0, -muzzle_flash_radius * 0.45),
		Vector2(muzzle_flash_radius * 1.65, 0.0),
		Vector2(0.0, muzzle_flash_radius * 0.45),
		Vector2(-muzzle_flash_radius * 0.4, 0.0)
	])
	core.polygon = pts
	core.color = muzzle_flash_color
	flash.add_child(core)

	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(flash, "scale", Vector2(1.35, 0.65), muzzle_flash_duration)
	t.tween_property(flash, "modulate:a", 0.0, muzzle_flash_duration)
	t.chain().tween_callback(flash.queue_free)


func _fire(base_dir: Vector2) -> void:
	var count := maxi(data.projectiles, 1)
	var spawn_pos := _muzzle_position()
	_play_shot_sound()  # once per shot, even for a multi-pellet shotgun
	_trigger_recoil()
	_spawn_muzzle_flash(spawn_pos, base_dir)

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