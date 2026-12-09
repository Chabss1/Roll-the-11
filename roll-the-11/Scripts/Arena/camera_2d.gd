extends Camera2D
## Attach to the Camera2D in the Player scene.
## Anything can shake it with:  get_tree().call_group("camera_shake", "shake", strength, duration)

## Hard cap so lots of rapid hits can't shake the screen too violently (pixels).
@export var max_strength: float = 8.0

var _strength: float = 0.0
var _duration: float = 0.01
var _time_left: float = 0.0


func _ready() -> void:
	add_to_group("camera_shake")


## strength = how far the camera jitters (pixels); duration = how long it takes to settle.
func shake(strength: float, duration: float = 0.15) -> void:
	strength = minf(strength, max_strength)
	# A weaker shake never cuts off a stronger one that's still going.
	if strength >= _current_strength():
		_strength = strength
		_duration = maxf(duration, 0.01)
		_time_left = _duration


func _current_strength() -> float:
	if _time_left <= 0.0:
		return 0.0
	return _strength * (_time_left / _duration)


func _process(delta: float) -> void:
	if _time_left > 0.0:
		_time_left -= delta
		var fade := maxf(_time_left, 0.0) / _duration
		offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _strength * fade
	elif offset != Vector2.ZERO:
		offset = Vector2.ZERO