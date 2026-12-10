extends Node


signal score_changed(new_score: int)


@export var wave_clear_bonus: int = 50

var score: int = 0
var kills: int = 0
var wave: int = 0
var survival_time: float = 0.0  

var _running: bool = true


func _ready() -> void:
	add_to_group("game_stats")

	
	var arena := get_parent()
	if arena != null:
		if arena.has_signal("wave_started"):
			arena.wave_started.connect(func(w: int) -> void: wave = w)
		if arena.has_signal("wave_cleared"):
			arena.wave_cleared.connect(func(_w: int) -> void: add_points(wave_clear_bonus))


func _process(delta: float) -> void:
	
	if _running:
		survival_time += delta


func add_kill(points: int = 10) -> void:
	kills += 1
	add_points(points)


func add_points(points: int) -> void:
	score += points
	score_changed.emit(score)


func stop() -> void:
	_running = false


func minutes() -> int:
	return floori(survival_time / 60.0)


func seconds_part() -> int:
	return int(survival_time) % 60


func time_text() -> String:
	return "%d:%02d" % [minutes(), seconds_part()]