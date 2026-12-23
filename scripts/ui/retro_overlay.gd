extends CanvasLayer

@onready var screen_rect: ColorRect = $ScreenRect
@onready var vhs_top: Label = $VHSTopLabel
@onready var vhs_bottom: Label = $VHSBottomLabel

var _dread: float = 0.0
var _t: float = 0.0
var _hospital_mode: bool = false
var _freeze_amt: float = 0.0

func _ready() -> void:
	GameState.dread_changed.connect(_on_dread_changed)
	GameState.time_freeze_changed.connect(_on_time_freeze_changed)
	_on_dread_changed(GameState.dread_level)
	set_warp_level(0.0)
	set_eyelid_open(1.0)
	set_time_freeze(1.0 if GameState.is_time_frozen else 0.0)

func _on_time_freeze_changed(frozen: bool) -> void:
	var tw: Tween = create_tween()
	tw.tween_method(set_time_freeze, _freeze_amt, 1.0 if frozen else 0.0, 0.28)

func set_time_freeze(level: float) -> void:
	_freeze_amt = clampf(level, 0.0, 1.0)
	if screen_rect != null and screen_rect.material is ShaderMaterial:
		(screen_rect.material as ShaderMaterial).set_shader_parameter("time_freeze", _freeze_amt)

func _on_dread_changed(level: float) -> void:
	_dread = level
	if screen_rect != null and screen_rect.material is ShaderMaterial:
		(screen_rect.material as ShaderMaterial).set_shader_parameter("dread_level", level)

func set_warp_level(level: float) -> void:
	if screen_rect != null and screen_rect.material is ShaderMaterial:
		(screen_rect.material as ShaderMaterial).set_shader_parameter("warp_level", clampf(level, 0.0, 1.0))

func set_eyelid_open(level: float) -> void:
	if screen_rect != null and screen_rect.material is ShaderMaterial:
		(screen_rect.material as ShaderMaterial).set_shader_parameter("eyelid_open", clampf(level, 0.0, 1.0))

func set_hospital_mode(active: bool) -> void:
	_hospital_mode = active

func _process(delta: float) -> void:
	if not GameState.is_time_frozen:
		_t += delta
	if vhs_top == null or vhs_bottom == null:
		return
	if GameState.is_time_frozen:
		var secs_f: int = int(_t) % 60
		var mins_f: int = (42 + int(_t / 60.0)) % 60
		vhs_top.text = "PAUSE  ❚❚"
		vhs_bottom.text = "STILL   AUG 14 1999   05:%02d:%02d PM" % [mins_f, secs_f]
		vhs_top.modulate = Color(0.84, 0.96, 1.0, 0.72)
		vhs_bottom.modulate = Color(0.80, 0.92, 0.98, 0.66)
		return
	if _hospital_mode:
		var blink_h: bool = fmod(_t, 1.18) < 0.65
		var secs_h: int = int(_t) % 60
		vhs_top.text = "REC  ●" if blink_h else "REC"
		vhs_bottom.text = "ST. MERCY ICU   NOV 03 2004   06:14:%02d AM   RM-402" % secs_h
		vhs_top.modulate = Color(0.86, 0.96, 0.90, 0.42)
		vhs_bottom.modulate = Color(0.76, 0.90, 0.84, 0.40)
		return

	if _dread < 0.15:
		# Dreamy nostalgic 1999 home-video VHS playback on the coastal island!
		var secs: int = int(_t) % 60
		var mins: int = (42 + int(_t / 60.0)) % 60
		vhs_top.text = "PLAY  ►"
		vhs_bottom.text = "SP   AUG 14 1999   05:%02d:%02d PM" % [mins, secs]
		vhs_top.modulate = Color(0.95, 0.97, 1.0, 0.56)
		vhs_bottom.modulate = Color(0.95, 0.97, 1.0, 0.52)
	elif _dread < 0.65:
		# Inside apartment hallway / rooms: tape clock stalls & glitches eerily!
		var blink: bool = fmod(_t, 1.4) < 0.95
		vhs_top.text = "PLAY  ►" if blink else "PLAY"
		vhs_bottom.text = "SP   AUG -- 1999   --:--:--"
		vhs_top.modulate = Color(0.96, 0.93, 0.78, 0.54)
		vhs_bottom.modulate = Color(0.96, 0.93, 0.78, 0.50)
	else:
		# Deep stairs & Backrooms: tape signal degrades into November 2004 ICU bleed-through!
		var gl: bool = sin(_t * 17.0) > 0.82
		vhs_top.text = "REC  ●" if (fmod(_t, 1.0) < 0.6) else "REC"
		vhs_bottom.text = "EP   NOV 03 2004   RM-402" if gl else "EP   --/--/----   00:00:00"
		vhs_top.modulate = Color(0.96, 0.42, 0.34, 0.62)
		vhs_bottom.modulate = Color(0.92, 0.95, 0.72, 0.54)
