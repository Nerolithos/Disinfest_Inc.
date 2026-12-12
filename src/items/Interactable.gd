class_name Interactable
extends Node3D
## Universal interactive world entity: Receptionist, Security Turnstiles, Pickups,
## Locked Doors, Office Terminals, Printers, Breakers, Stairwells, and Boss Portals.

signal triggered(interactable: Interactable, player: Node)

var prompt_text: String = "[E] 交互"
var kind: String = "generic"
var data: Dictionary = {}
var enabled: bool = true
var one_shot: bool = false
var _used: bool = false


func _ready() -> void:
	add_to_group("interactables")


func can_interact() -> bool:
	return enabled and (not one_shot or not _used)


func get_prompt() -> String:
	return prompt_text


func interact(player: Node) -> void:
	if not can_interact():
		return
	if one_shot:
		_used = true
	emit_signal("triggered", self, player)
