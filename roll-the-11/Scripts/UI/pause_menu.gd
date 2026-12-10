extends CanvasLayer

@export_file("*.tscn") var main_menu_scene_path: String = "res://Scenes/UI/title_screen.tscn"

@onready var _root: Control = $Root
@onready var _resume_button: Button = $Root/Center/Box/ResumeButton
@onready var _restart_button: Button = $Root/Center/Box/RestartButton
@onready var _main_menu_button: Button = $Root/Center/Box/MainMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # must keep working while the game is paused
	add_to_group("pause_menu")
	_root.hide()

	_resume_button.pressed.connect(resume)
	_restart_button.pressed.connect(_on_restart_pressed)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _root.visible:
			resume()
		else:
			pause()
		get_viewport().set_input_as_handled()


func pause() -> void:
	# If the game is already paused by something else (like the game over screen), do nothing.
	if get_tree().paused:
		return
	get_tree().paused = true
	_root.show()
	_resume_button.grab_focus()


func resume() -> void:
	get_tree().paused = false
	_root.hide()


## Hides the menu without unpausing (used when the game over screen takes over).
func close() -> void:
	_root.hide()


func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_main_menu_pressed() -> void:
	get_tree().paused = false
	if main_menu_scene_path.is_empty() or not ResourceLoader.exists(main_menu_scene_path):
		push_warning("PauseMenu: invalid main menu scene path '%s'." % main_menu_scene_path)
		return
	get_tree().change_scene_to_file(main_menu_scene_path)