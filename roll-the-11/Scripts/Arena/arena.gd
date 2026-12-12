extends Node2D

signal wave_announced(wave: int)
signal wave_started(wave: int)
signal wave_cleared(wave: int)
signal game_won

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

## Pause after the last enemy dies, before announcing the next wave & roll.
@export var intermission_delay: float = 1.5

## Banner entrance + hold duration.
@export var banner_lead_time: float = 2.5

## Optional. If assigned, a roll happens after every wave.
@export var roll_manager: RollManager

## Weapon used for wave 1, before the first roll.
@export var starting_weapon: WeaponData

## If ticked, the player spins the roll for their first weapon before wave 1 starts.
@export var roll_before_first_wave: bool = false


@export_group("Wave 11 Boss Goal")

@export var final_wave: int = 11
@export var boss_scene: PackedScene
@export var boss_wave_extra_enemies: int = 3


@export_group("Background Music")

@export var normal_wave_music: AudioStream
@export var boss_wave_music: AudioStream
@export var bgm_volume_db: float = -6.0
@export var bgm_crossfade_duration: float = 1.0
@export var stop_music_on_win: bool = false


var wave: int = 0
var _remaining_to_spawn: int = 0
var _alive: int = 0
var _wave_active: bool = false

var _bgm_player: AudioStreamPlayer
var _bgm_tween: Tween
var _active_bgm_mode: String = "" # "", "normal", "boss"

@onready var tile_map: Node2D = get_node_or_null("TileMap")
@onready var text: CanvasItem = get_node_or_null("Text")
@onready var text2: CanvasItem = get_node_or_null("Text2")
@onready var text3: CanvasItem = get_node_or_null("Text3")


func _ready() -> void:
	_setup_bgm_player()
	_connect_weapons()

	await get_tree().create_timer(first_wave_delay, false).timeout

	if not is_inside_tree():
		return

	if roll_before_first_wave and roll_manager != null:
		wave_announced.emit(1)

		await get_tree().create_timer(banner_lead_time, false).timeout

		if not is_inside_tree():
			return

		# Hide banner as the roulette starts.
		get_tree().call_group("wave_banner", "hide_wave")

		await roll_manager.spin()

		if not is_inside_tree():
			return

	start_next_wave()


func _setup_bgm_player() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMAudioPlayer"
	_bgm_player.bus = "Master" # Change to "Music" if you have a dedicated Music bus
	_bgm_player.volume_db = -80.0
	_bgm_player.finished.connect(_on_bgm_finished)
	add_child(_bgm_player)


func _on_bgm_finished() -> void:
	if is_inside_tree() and _active_bgm_mode != "" and _bgm_player != null and _bgm_player.stream != null:
		_bgm_player.play()


func _play_bgm(stream: AudioStream, mode: String, force_restart: bool = false) -> void:
	if _bgm_player == null:
		return

	if _active_bgm_mode == mode and _bgm_player.stream == stream and _bgm_player.playing and not force_restart:
		return

	_active_bgm_mode = mode

	if stream == null:
		_fade_out_bgm()
		return

	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()

	var fade_time := maxf(bgm_crossfade_duration, 0.05)

	if _bgm_player.playing:
		var out_tween := create_tween()
		out_tween.tween_property(_bgm_player, "volume_db", -80.0, fade_time * 0.5)
		await out_tween.finished
		if not is_inside_tree():
			return

	_bgm_player.stream = stream
	_bgm_player.volume_db = -80.0
	_bgm_player.play()

	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", bgm_volume_db, fade_time * 0.5)


func _fade_out_bgm() -> void:
	if _bgm_player == null or not _bgm_player.playing:
		return

	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()

	_active_bgm_mode = ""
	var fade_time := maxf(bgm_crossfade_duration, 0.05)
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", -80.0, fade_time)
	_bgm_tween.tween_callback(_bgm_player.stop)


func _update_bgm_for_wave(target_wave: int) -> void:
	if target_wave >= final_wave:
		_play_bgm(boss_wave_music, "boss")
	else:
		_play_bgm(normal_wave_music, "normal")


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
	_wave_active = true
	_update_bgm_for_wave(wave)

	get_tree().call_group("game_stats", "set_wave", wave)

	wave_started.emit(wave)

	if wave == 2:
		if text != null:
			text.visible = false
		if text2 != null:
			text2.visible = false
		if text3 != null:
			text3.visible = false

	if wave == final_wave:
		_remaining_to_spawn = boss_wave_extra_enemies
		_spawn_boss()
	else:
		_remaining_to_spawn = base_enemies + (wave - 1) * extra_enemies_per_wave

	_spawn_loop()


func _spawn_boss() -> void:
	if boss_scene == null:
		push_warning("Arena: assign 'boss_scene' in the Inspector for Wave %d." % final_wave)
		return

	var boss := boss_scene.instantiate() as Node2D

	boss.position = to_local(_get_random_spawn_point())

	add_child(boss)

	_alive += 1

	boss.tree_exited.connect(_on_enemy_removed)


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

	if wave >= final_wave:
		if stop_music_on_win:
			_fade_out_bgm()

		await get_tree().create_timer(0.8, false).timeout

		if is_inside_tree():
			game_won.emit()

		return

	await get_tree().create_timer(intermission_delay, false).timeout

	if not is_inside_tree():
		return

	var upcoming_wave := wave + 1

	if roll_manager != null:
		# Announce upcoming wave.
		wave_announced.emit(upcoming_wave)

		# Wait for banner entrance and hold.
		await get_tree().create_timer(banner_lead_time, false).timeout

		if not is_inside_tree():
			return

		# Banner slides out at the same moment the roulette starts.
		get_tree().call_group("wave_banner", "hide_wave")

		await roll_manager.spin()

		if not is_inside_tree():
			return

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