class_name RollManager
extends Node

## Fired many times while spinning so your UI can flicker the numbers.
signal spin_tick(number: int)
## Fired once when the spin lands. Hook your player's equip logic to this.
signal weapon_rolled(number: int, weapon: WeaponData)

@export var weapons: Array[WeaponData] = []
## Chance to roll the 11. Otherwise you get 1-10 evenly.
@export_range(0.0, 1.0) var eleven_chance: float = 0.08
@export var spin_ticks: int = 20
## How long the result stays on screen before the next wave starts.
@export var result_hold_time: float = 1.2


func spin() -> void:
	var result := _roll_number()

	# Slot-machine style: ticks start fast and slow down.
	var delay := 0.04
	for i in spin_ticks:
		spin_tick.emit(randi_range(1, 11))
		await get_tree().create_timer(delay, false).timeout
		delay *= 1.12

	spin_tick.emit(result)
	weapon_rolled.emit(result, _weapon_for(result))
	await get_tree().create_timer(result_hold_time, false).timeout


func _roll_number() -> int:
	if randf() < eleven_chance:
		return 11
	return randi_range(1, 10)


func _weapon_for(n: int) -> WeaponData:
	# Exact match first, otherwise the closest lower number you've defined.
	var best: WeaponData = null
	for w in weapons:
		if w == null:
			continue
		if w.number == n:
			return w
		if w.number < n and (best == null or w.number > best.number):
			best = w
	return best