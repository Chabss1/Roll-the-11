extends Node2D

@export_file("*.tscn") var game_scene_path: String = "res://Scenes/Arena/arena.tscn"


func _ready() -> void:
	get_tree().paused = false


func _on_button_pressed() -> void:
	get_tree().paused = false
	if game_scene_path.is_empty() or not ResourceLoader.exists(game_scene_path):
		push_warning("MainMenu: invalid game scene path '%s'." % game_scene_path)
		return
	get_tree().change_scene_to_file(game_scene_path)
