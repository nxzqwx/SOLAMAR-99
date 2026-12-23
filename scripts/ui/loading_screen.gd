extends Control

@onready var title_label: Label = $VBox/LocationLabel
@onready var sub_label: Label = $VBox/SubLabel

var _elapsed: float = 0.0
var _switched: bool = false

func _ready() -> void:
	GameState.set_dread_level(0.0)
	title_label.text = GameState.next_scene_label
	sub_label.text = "LOADING MEMORY..."

func _process(delta: float) -> void:
	_elapsed += delta
	if not _switched and _elapsed >= 0.85:
		_switched = true
		get_tree().change_scene_to_file(GameState.next_scene_path)
