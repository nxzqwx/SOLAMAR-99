extends Node3D

@onready var camera: Camera3D = $BedCamera
@onready var hosp_room: Node3D = $HospitalRoom
@onready var ecg_light: OmniLight3D = $Lights/ECGMonitorLight
@onready var retro_overlay: CanvasLayer = $RetroOverlay
@onready var fade_rect: ColorRect = $CreditsLayer/FadeBlack
@onready var credits_box: VBoxContainer = $CreditsLayer/CreditsBox
@onready var letters_row: HBoxContainer = $CreditsLayer/CreditsBox/SolamarLetters
@onready var year_lbl: Label = $CreditsLayer/CreditsBox/YearLabel
@onready var subtitle_lbl: Label = $CreditsLayer/WakeSubtitle
@onready var return_btn: Button = $CreditsLayer/CreditsBox/ReturnButton

var _t: float = 0.0
var _yaw: float = 0.0
var _pitch: float = -5.5
var _ecg_mat: ShaderMaterial = null
var _credits_shown: bool = false
var _letter_labels: Array[Label] = []

const BEAT_PERIOD: float = 1.18
const FADE_START_SEC: float = 21.5
const FADE_DURATION_SEC: float = 3.5
const LETTER_START_SEC: float = 25.2
const LETTER_STAGGER: float = 0.42
const LETTER_FADE_DUR: float = 1.15

func _ready() -> void:
	GameState.set_dread_level(0.32)
	AudioManager.set_hospital_mix()
	# Wait 10 full seconds so the hospital bed visual & heart monitor sink in before MC speaks!
	AudioManager.play_voice_once("vo_09_hospital_wakeup", 10.0)

	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if fade_rect != null:
		fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	if credits_box != null:
		credits_box.visible = false
	if subtitle_lbl != null:
		subtitle_lbl.modulate.a = 0.0
	if return_btn != null:
		return_btn.pressed.connect(_on_return_title)

	_build_solamar_letters()

	if retro_overlay != null:
		if retro_overlay.has_method("set_hospital_mode"):
			retro_overlay.call("set_hospital_mode", true)
		if retro_overlay.has_method("set_warp_level"):
			retro_overlay.call("set_warp_level", 0.0)
		if retro_overlay.has_method("set_eyelid_open"):
			retro_overlay.call("set_eyelid_open", 0.0)

	var ecg_mesh: MeshInstance3D = _find_mesh(hosp_room, "ECGScreenMesh")
	var ecg_sh: Shader = load("res://shaders/ecg_monitor.gdshader") as Shader
	if ecg_mesh != null and ecg_sh != null:
		_ecg_mat = ShaderMaterial.new()
		_ecg_mat.shader = ecg_sh
		_ecg_mat.set_shader_parameter("beat_period", BEAT_PERIOD)
		ecg_mesh.material_override = _ecg_mat

	_apply_camera_rot()

func _build_solamar_letters() -> void:
	if letters_row == null:
		return
	for c in letters_row.get_children():
		c.queue_free()
	_letter_labels.clear()

	var serif: SystemFont = SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "Palatino Linotype", "Serif"])

	var word: String = "SOLAMAR"
	for i in range(word.length()):
		var lbl: Label = Label.new()
		lbl.text = word.substr(i, 1)
		lbl.add_theme_font_override("font", serif)
		lbl.add_theme_font_size_override("font_size", 68)
		lbl.add_theme_color_override("font_color", Color(0.96, 0.93, 0.84, 1.0))
		lbl.modulate.a = 0.0
		letters_row.add_child(lbl)
		_letter_labels.append(lbl)

func _find_mesh(node: Node, target_name: String) -> MeshInstance3D:
	if node == null:
		return null
	if node is MeshInstance3D and node.name.begins_with(target_name):
		return node as MeshInstance3D
	for child in node.get_children():
		var res: MeshInstance3D = _find_mesh(child, target_name)
		if res != null:
			return res
	return null

func _unhandled_input(event: InputEvent) -> void:
	if _credits_shown:
		if _t > LETTER_START_SEC + 3.2:
			if event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
				_on_return_title()
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_yaw = clampf(_yaw - mm.relative.x * 0.11, -48.0, 48.0)
		_pitch = clampf(_pitch - mm.relative.y * 0.09, -22.0, 18.0)
		_apply_camera_rot()
	elif event.is_action_pressed("ui_cancel"):
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _apply_camera_rot() -> void:
	if camera != null:
		camera.rotation_degrees = Vector3(_pitch, _yaw, sin(_t * 0.45) * 0.45)

func set_preview_time(sec: float) -> void:
	_t = sec
	_update_sequence()

func _process(delta: float) -> void:
	_t += delta

	# Support controller Right-Stick looking around while lying in the hospital bed!
	if not _credits_shown:
		var pads: Array[int] = Input.get_connected_joypads()
		if not pads.is_empty():
			var rx: float = Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X)
			var ry: float = Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y)
			if absf(rx) > 0.15:
				_yaw = clampf(_yaw - rx * 48.0 * delta, -48.0, 48.0)
			if absf(ry) > 0.15:
				_pitch = clampf(_pitch - ry * 36.0 * delta, -22.0, 18.0)

	_update_sequence()

func _update_sequence() -> void:
	# 1. Groggy waking-up eyelids (0s -> 3.8s: slow part -> soft blink -> fully open)
	var lid: float = 1.0
	if _t < 1.5:
		lid = smoothstep(0.0, 1.5, _t) * 0.44
	elif _t < 2.2:
		lid = lerpf(0.44, 0.14, smoothstep(1.5, 2.2, _t))
	elif _t < 3.8:
		lid = lerpf(0.14, 1.0, smoothstep(2.2, 3.8, _t))
	if retro_overlay != null and retro_overlay.has_method("set_eyelid_open"):
		retro_overlay.call("set_eyelid_open", lid)

	if camera != null:
		camera.position.y = 1.20 + sin(_t * 0.95) * 0.012
		_apply_camera_rot()

	if _ecg_mat != null:
		_ecg_mat.set_shader_parameter("monitor_time", _t)
	if ecg_light != null:
		var beat_phase: float = fposmod(_t, BEAT_PERIOD) / BEAT_PERIOD
		var pulse: float = exp(-pow((beat_phase - 0.25) * 8.0, 2.0))
		ecg_light.light_energy = 0.52 + pulse * 0.65

	if subtitle_lbl != null:
		if _t > 4.5 and _t < 9.5:
			subtitle_lbl.text = "St. Mercy Memorial  —  Room 402"
			var a1: float = minf(smoothstep(4.5, 5.8, _t), 1.0 - smoothstep(8.2, 9.5, _t))
			subtitle_lbl.modulate.a = a1 * 0.85
		elif _t > 13.0 and _t < 20.5:
			subtitle_lbl.text = "Room 402.  The one door in the hallway you couldn't open."
			var a2: float = minf(smoothstep(13.0, 14.4, _t), 1.0 - smoothstep(19.0, 20.5, _t))
			subtitle_lbl.modulate.a = a2 * 0.90
		else:
			subtitle_lbl.modulate.a = 0.0

	# 2. Fade slowly to pure pitch black -> reveal S O L A M A R letter by letter!
	if _t >= FADE_START_SEC:
		var ft: float = clampf((_t - FADE_START_SEC) / FADE_DURATION_SEC, 0.0, 1.0)
		if fade_rect != null:
			fade_rect.color.a = ft
		if ft >= 0.95 and not _credits_shown:
			_credits_shown = true
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			if credits_box != null:
				credits_box.visible = true
		if _credits_shown:
			for i in range(_letter_labels.size()):
				var start_i: float = LETTER_START_SEC + float(i) * LETTER_STAGGER
				var lt: float = clampf((_t - start_i) / LETTER_FADE_DUR, 0.0, 1.0)
				_letter_labels[i].modulate.a = lt * lt * (3.0 - 2.0 * lt)
			var end_letters_t: float = LETTER_START_SEC + float(_letter_labels.size()) * LETTER_STAGGER + 0.5
			if year_lbl != null:
				year_lbl.modulate.a = clampf((_t - end_letters_t) / 1.2, 0.0, 1.0)
			if return_btn != null:
				return_btn.modulate.a = clampf((_t - (end_letters_t + 1.0)) / 1.2, 0.0, 1.0)

func _on_return_title() -> void:
	AudioManager.silence_all_music()
	GameState.reset_run()
	get_tree().change_scene_to_file("res://scenes/title_screen.tscn")
