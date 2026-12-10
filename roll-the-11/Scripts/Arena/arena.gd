extends Node2D
 
signal wave_started(wave: int)
signal wave_cleared(wave: int)
 
@export var enemy_scenes: Array[PackedScene] = []
## Area (in arena coordinates) where enemies can spawn.
@export var spawn_rect: Rect2 = Rect2(32, 32, 456, 256)
@export var min_distance_from_player: float = 120.0
 
@export_group("Waves")
@export var base_enemies: int = 4
@export var extra_enemies_per_wave: int = 2
## Seconds between each enemy spawn inside a wave.
@export var spawn_interval: float = 0.8
## Spawning pauses while this many enemies are alive.
@export var max_alive: int = 8
@export var first_wave_delay: float = 1.0
## Pause after the last enemy dies, before the roll.
@export var intermission_delay: float = 1.5
## Optional. If assigned, a roll happens after every wave.
@export var roll_manager: RollManager
## Weapon used for wave 1, before the first roll.
@export var starting_weapon: WeaponData
## If ticked, the player spins the roll for their first weapon before wave 1 starts.
@export var roll_before_first_wave: bool = false
 
var wave: int = 0
var _remaining_to_spawn: int = 0
var _alive: int = 0
var _wave_active: bool = false
 
@onready var tile_map: Node2D = get_node_or_null("TileMap")
 
 
func _ready() -> void:
	_connect_weapons()
	# The "false" makes the timer stop while the game is paused.
	await get_tree().create_timer(first_wave_delay, false).timeout
	if roll_before_first_wave and roll_manager != null:
		await roll_manager.spin()
	start_next_wave()
 
 
func _connect_weapons() -> void:
	var player := get_tree().get_first_node_in_group("player")
	var controller := player.get_node_or_null("WeaponController") as WeaponController if player else null
	if controller == null:
		push_warning("Arena: no WeaponController found under the player. Add one named 'WeaponController'.")
		return
 
	if starting_weapon != null:
		controller.equip(starting_weapon)
	if roll_manager != null:
		roll_manager.weapon_rolled.connect(func(_number: int, weapon: WeaponData) -> void:
			if weapon != null:
				controller.equip(weapon)
		)
 
 
func start_next_wave() -> void:
	wave += 1
	_remaining_to_spawn = base_enemies + (wave - 1) * extra_enemies_per_wave
	_wave_active = true
	wave_started.emit(wave)
	_spawn_loop()
 
 
func _spawn_loop() -> void:
	while _remaining_to_spawn > 0:
		if _alive < max_alive:
			_spawn_enemy()
			_remaining_to_spawn -= 1
		await get_tree().create_timer(spawn_interval, false).timeout
		if not is_inside_tree():
			return
 
 
func _spawn_enemy() -> void:
	var scene := _pick_enemy_scene()
	if scene == null:
		push_warning("Arena: enemy_scenes is empty. Add at least one scene in the Inspector.")
		_remaining_to_spawn = 0
		return
 
	# Position BEFORE add_child so the enemy never exists at (0, 0) on top of the player.
	var enemy := scene.instantiate() as Node2D
	enemy.position = to_local(_get_random_spawn_point())
	add_child(enemy)
	_alive += 1
	enemy.tree_exited.connect(_on_enemy_removed)
 
 
func _on_enemy_removed() -> void:
	if not is_inside_tree():
		return
	_alive -= 1
	if _wave_active and _remaining_to_spawn <= 0 and _alive <= 0:
		_wave_active = false
		_finish_wave()
 
 
func _finish_wave() -> void:
	wave_cleared.emit(wave)
	await get_tree().create_timer(intermission_delay, false).timeout
	if roll_manager != null:
		await roll_manager.spin()
	start_next_wave()
 
 
func _pick_enemy_scene() -> PackedScene:
	var valid: Array[PackedScene] = []
	for s in enemy_scenes:
		if s != null:
			valid.append(s)
	if valid.is_empty():
		return null
	return valid.pick_random()
 
 
func _get_random_spawn_point() -> Vector2:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var point := Vector2.ZERO
	for i in 20:
		point = to_global(Vector2(
			randf_range(spawn_rect.position.x, spawn_rect.end.x),
			randf_range(spawn_rect.position.y, spawn_rect.end.y)
		))
		var far_enough := player == null or point.distance_to(player.global_position) >= min_distance_from_player
		if far_enough and not _is_on_wall(point):
			return point
	return point
 
 
func _is_on_wall(global_pos: Vector2) -> bool:
	if tile_map == null:
		return false
	if tile_map is TileMapLayer:
		var layer := tile_map as TileMapLayer
		var cell := layer.local_to_map(layer.to_local(global_pos))
		var tile_data := layer.get_cell_tile_data(cell)
		return tile_data == null or tile_data.get_collision_polygons_count(0) > 0
	if tile_map is TileMap:
		var tm := tile_map as TileMap
		for layer_idx in tm.get_layers_count():
			var cell := tm.local_to_map(tm.to_local(global_pos))
			var tile_data := tm.get_cell_tile_data(layer_idx, cell)
			if tile_data != null and tile_data.get_collision_polygons_count(0) > 0:
				return true
	return false
 