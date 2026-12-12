class_name SeedRNG
extends RefCounted
## Deterministic PRNG combining global_seed, floor_number, generator_version, and salt.
## Guarantees reproducible floors across runs with zero external dependencies.

var _rng := RandomNumberGenerator.new()
var combined_seed: int = 0


func _init(global_seed: int, floor_number: int, generator_version: String = "1.0.0", salt: int = 0) -> void:
	combined_seed = compute_floor_seed(global_seed, floor_number, generator_version, salt)
	_rng.seed = combined_seed


static func compute_floor_seed(global_seed: int, floor_number: int, generator_version: String = "1.0.0", salt: int = 0) -> int:
	var ver_hash: int = generator_version.hash()
	var h: int = (global_seed * 2654435761) ^ (floor_number * 2246822519) ^ (ver_hash * 3266489917) ^ (salt * 668265263)
	h = abs(h)
	if h == 0:
		h = 13374209
	return h


func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


func randf() -> float:
	return _rng.randf()


func randf_range(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


func pick(arr: Array):
	if arr.is_empty():
		return null
	return arr[_rng.randi_range(0, arr.size() - 1)]


func shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
