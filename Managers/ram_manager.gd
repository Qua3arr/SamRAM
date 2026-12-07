extends Node

signal ram_changed(stolen_mb: int)
signal greed_changed(new_greed: int)

const MAX_RAM_MB: int = 4096
const BASE_STEAL_MB: int = 128
const MAX_GREED: int = 100

var stolen_ram: int = 0
var total_stolen_ram: int = 0
var greed: int = 0
var confiscations: int = 0


func can_steal() -> bool:
	return stolen_ram < MAX_RAM_MB


func get_steal_amount() -> int:
	return BASE_STEAL_MB + floori(greed / 25.0) * 64


func get_steal_chance() -> float:
	return 0.25 + float(greed) / 100.0 * 0.30


func steal_ram() -> int:
	var amount: int = mini(get_steal_amount(), MAX_RAM_MB - stolen_ram)

	if amount <= 0:
		return 0

	stolen_ram += amount
	total_stolen_ram += amount

	greed = mini(greed + 5, MAX_GREED)

	ram_changed.emit(stolen_ram)
	greed_changed.emit(greed)

	print("Sam stole ", amount, " MB")
	print("Stolen RAM: ", stolen_ram, " MB")
	print("Greed: ", greed, "%")

	return amount


func confiscate_ram() -> void:
	if stolen_ram == 0:
		return

	stolen_ram = 0
	confiscations += 1

	ram_changed.emit(stolen_ram)

	print("RAM confiscated!")
