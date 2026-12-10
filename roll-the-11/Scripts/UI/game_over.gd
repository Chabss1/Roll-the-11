extends CanvasLayer
## Game over screen with score and time survived.
## Attach to the ROOT (GameOverMenu) of game_over_menu.tscn.
## It finds the player by the "player" group and listens for its "died" signal.

## The main menu scene to go back to.
@export var main_menu_scene: PackedScene
## Seconds to wait after the player dies before the screen appears.
@export var show_delay: float = 0.8

@onready var _root: Control = $Root
@onready var _score_label: Label = $Root/Center/Box/ScoreLabel
@onready var _time_label: Label = $Root/Center/Box/TimeLabel
@onready var _kills_label: Label = $Root/Center/Box/KillsLabel
@onready var _wave_label: Label = $Root/Center/Box/WaveLabel
@onready var _retry_button: Button = $Root/Center/Box/RetryButton
@onready var _main_menu_button: Button = $Root/Center/Box/MainMenuButton

var _shown: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.hide()

	_retry_button.pressed.connect(_on_retry_pressed)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)

	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_signal("died"):
		player.died.connect(_on_player_died)
	else:
		push_warning("GameOverMenu: no player with a 'died' signal found.")


func _on_player_died() -> void:
	if _shown:
		return
	_shown = true
	get_tree().call_group("game_stats", "stop")  # freeze the survival timer

	await get_tree().create_timer(show_delay, true).timeout
	_show_menu()


func _show_menu() -> void:
	var stats := get_tree().get_first_node_in_group("game_stats")
	if stats != null:
		_score_label.text = "Score: %d" % stats.score
		_time_label.text = "Survived: %d min %02d s" % [stats.minutes(), stats.seconds_part()]
		_kills_label.text = "Enemies defeated: %d" % stats.kills
		_wave_label.text = "Wave reached: %d" % stats.wave
	else:
		push_warning("GameOverMenu: add the GameStats node to the arena to see the score.")
		_score_label.text = "Score: 0"
		_time_label.text = "Survived: 0 min 00 s"
		_kills_label.text = ""
		_wave_label.text = ""

	get_tree().call_group("pause_menu", "close")
	get_tree().paused = true

	_root.modulate.a = 0.0
	_root.show()
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.4)
	_retry_button.grab_focus()


func _on_retry_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_main_menu_pressed() -> void:
	if main_menu_scene.is_empty():
		push_warning("GameOverMenu: set the Main Menu Scene in the Inspector.")
		return
	get_tree().paused = false
	get_tree().change_scene_to_packed(main_menu_scene)