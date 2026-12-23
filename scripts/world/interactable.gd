class_name Interactable
extends StaticBody3D

signal interacted(actor: Node)

@export var prompt_text: String = "[E] Read Note"
@export var interaction_type: String = "note"
@export var note_id: String = ""
@export var enabled: bool = true

var _highlight_mesh: MeshInstance3D = null
var _base_y: float = 0.0
var _time: float = 0.0

func _ready() -> void:
	# Strictly Physics Layer 3 (bit 4) so Player body (mask 3) NEVER collides/snags on notes or triggers!
	collision_layer = 4
	collision_mask = 0
	for child in get_children():
		if child is MeshInstance3D:
			_highlight_mesh = child as MeshInstance3D
			_base_y = _highlight_mesh.position.y
			break

func _process(delta: float) -> void:
	if interaction_type == "note" and _highlight_mesh != null:
		_time += delta
		_highlight_mesh.position.y = _base_y + sin(_time * 2.2) * 0.012

func get_prompt() -> String:
	if not enabled:
		return ""
	return prompt_text

func interact(actor: Node) -> void:
	if not enabled:
		return
	interacted.emit(actor)
	if interaction_type == "note" and note_id != "":
		AudioManager.play_sfx("sfx_paper", -3.0)
		GameState.open_note(note_id)
	elif interaction_type == "pickup_lobby_key":
		GameState.pickup_lobby_key()
		AudioManager.play_sfx("sfx_key_pickup", -2.5, 0.98, 1.02)
		GameState.show_status("Picked up: Solamar Lobby Key")
		AudioManager.play_voice_once("vo_04_found_lobby_key")
	elif interaction_type == "enter_apartment":
		if not GameState.has_lobby_key:
			AudioManager.play_sfx("sfx_door_locked", -3.5)
			GameState.show_status("Locked. Needs the Solamar Lobby Key.")
			AudioManager.play_voice_once("vo_02_locked_lobby", 0.15)
			return
		GameState.dusk_countdown_updated.emit(false, 0.0)
		AudioManager.play_sfx("sfx_padlock_unlock", -3.0, 0.98, 1.02)
		AudioManager.play_sfx("sfx_transition", -3.5)
		GameState.transition_to("res://scenes/apartment.tscn", "SOLAMAR APARTMENTS — 4TH FLOOR")
	elif interaction_type == "return_island":
		AudioManager.play_sfx("sfx_transition", -3.5)
		GameState.return_from_apartment = true
		GameState.transition_to("res://scenes/island.tscn", "SOLAMAR RESORT — AUGUST 1999")
