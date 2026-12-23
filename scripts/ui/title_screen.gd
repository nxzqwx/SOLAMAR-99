extends Control

@onready var play_btn: Button = $TitleUI/TitleBlock/PlayButton
@onready var quit_btn: Button = $TitleUI/TitleBlock/QuitButton
@onready var cam: Camera3D = $BgViewportContainer/SubViewport/TitleCamera

var _selected: int = 0
var _t: float = 0.0
var _stick_cooldown: float = 0.0

func _ready() -> void:
	GameState.set_dread_level(0.0)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	AudioManager.set_island_mix(false)

	# Old-school static atmospheric locked camera framing the wooden pier & distant lighthouse at golden dusk!
	if cam != null:
		cam.position = Vector3(15.5, 2.05, 25.5)
		cam.look_at(Vector3(38.0, 7.2, 128.0), Vector3.UP)

	play_btn.pressed.connect(_on_play)
	quit_btn.pressed.connect(func() -> void: get_tree().quit())
	play_btn.mouse_entered.connect(func() -> void: _set_selected(0))
	quit_btn.mouse_entered.connect(func() -> void: _set_selected(1))
	_set_selected(0)

func _set_selected(idx: int) -> void:
	if _selected != idx:
		AudioManager.play_sfx("sfx_padlock_click", -9.0, 1.05, 1.12)
	_selected = idx
	play_btn.text = "▶   NEW GAME" if _selected == 0 else "     NEW GAME"
	quit_btn.text = "▶   QUIT" if _selected == 1 else "     QUIT"
	play_btn.modulate = Color(1.0, 0.94, 0.72, 1.0) if _selected == 0 else Color(0.76, 0.75, 0.72, 0.78)
	quit_btn.modulate = Color(1.0, 0.94, 0.72, 1.0) if _selected == 1 else Color(0.76, 0.75, 0.72, 0.78)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_forward"):
		_set_selected(0)
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_back"):
		_set_selected(1)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
		if _selected == 0:
			_on_play()
		else:
			get_tree().quit()
	elif event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_DPAD_UP:
				_set_selected(0)
			elif jb.button_index == JOY_BUTTON_DPAD_DOWN:
				_set_selected(1)
			elif jb.button_index == JOY_BUTTON_A or jb.button_index == JOY_BUTTON_START:
				if _selected == 0:
					_on_play()
				else:
					get_tree().quit()

func _process(delta: float) -> void:
	_t += delta
	if _stick_cooldown > 0.0:
		_stick_cooldown -= delta
	else:
		var pads: Array[int] = Input.get_connected_joypads()
		if not pads.is_empty():
			var ly: float = Input.get_joy_axis(pads[0], JOY_AXIS_LEFT_Y)
			if ly < -0.55 and _selected != 0:
				_set_selected(0)
				_stick_cooldown = 0.25
			elif ly > 0.55 and _selected != 1:
				_set_selected(1)
				_stick_cooldown = 0.25

func _on_play() -> void:
	AudioManager.play_sfx("sfx_transition", -4.0)
	GameState.reset_run()
	GameState.transition_to("res://scenes/island.tscn", "SOLAMAR RESORT — AUGUST 1999")
