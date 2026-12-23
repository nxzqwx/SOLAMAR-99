extends CanvasLayer

@onready var prompt_label: Label = $PromptLabel
@onready var dusk_alert_box: VBoxContainer = $DuskAlertBox
@onready var dusk_alert_title: Label = $DuskAlertBox/DuskAlertTitle
@onready var dusk_timer_label: Label = $DuskAlertBox/DuskTimerLabel
@onready var notes_counter: Label = $TopBar/LeftInfo/NotesCounter
@onready var inventory_label: Label = $TopBar/LeftInfo/InventoryLabel
@onready var status_label: Label = $StatusLabel

# Offscreen SubViewports powering the REAL 3D Handheld Nokia Phone Screen!
@onready var phone_cam_viewport: SubViewport = $PhoneCamViewport
@onready var phone_live_cam: Camera3D = $PhoneCamViewport/PhoneLiveCam
@onready var nokia_lcd_viewport: SubViewport = $NokiaLCDViewport

@onready var phone_home_page: VBoxContainer = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneHomePage
@onready var live_translate_lbl: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneHomePage/LiveTranslateLbl
@onready var uploads_lbl: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneHomePage/UploadsLbl

@onready var phone_translate_page: VBoxContainer = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneTranslatePage
@onready var cam_zoom_lbl: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneTranslatePage/CamHeaderRow/CamZoomLbl
@onready var cam_feed_rect: TextureRect = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneTranslatePage/CamFeedWrap/CamFeedRect
@onready var scan_reticle: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneTranslatePage/CamFeedWrap/ScanReticle
@onready var phone_scan_flash: ColorRect = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneTranslatePage/CamFeedWrap/PhoneScanFlash
@onready var scan_status_bar: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneTranslatePage/ScanStatusBar

@onready var phone_uploads_page: VBoxContainer = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneUploadsPage
@onready var sms_index_lbl: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneUploadsPage/SmsHeaderRow/SmsIndexLbl
@onready var sms_meta_lbl: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneUploadsPage/SmsMetaLbl
@onready var sms_subj_lbl: Label = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneUploadsPage/SmsSubjLbl
@onready var sms_body_text: RichTextLabel = $NokiaLCDViewport/LCDScreen/LCDPad/LCDVBox/PhoneUploadsPage/SmsBodyText

# Note & Padlock overlays
@onready var note_panel: PanelContainer = $NoteOverlay/NotePanel
@onready var note_overlay: ColorRect = $NoteOverlay
@onready var note_title: Label = $NoteOverlay/NotePanel/Margin/VBox/TitleLabel
@onready var note_date: Label = $NoteOverlay/NotePanel/Margin/VBox/DateLabel
@onready var note_body: RichTextLabel = $NoteOverlay/NotePanel/Margin/VBox/BodyText
@onready var note_hint: Label = $NoteOverlay/NotePanel/Margin/VBox/HintLabel
@onready var close_btn: Button = $NoteOverlay/NotePanel/Margin/VBox/CloseButton

@onready var padlock_overlay: ColorRect = $PadlockOverlay
@onready var pad_title: Label = $PadlockOverlay/PadlockPanel/Margin/VBox/PadTitle
@onready var pad_hint: Label = $PadlockOverlay/PadlockPanel/Margin/VBox/PadHint
@onready var dials_row: HBoxContainer = $PadlockOverlay/PadlockPanel/Margin/VBox/DialsRow
@onready var pad_error: Label = $PadlockOverlay/PadlockPanel/Margin/VBox/PadError
@onready var unlock_btn: Button = $PadlockOverlay/PadlockPanel/Margin/VBox/BtnRow/UnlockBtn
@onready var cancel_btn: Button = $PadlockOverlay/PadlockPanel/Margin/VBox/BtnRow/CancelBtn

const ZOOM_FOVS: Array[float] = [52.0, 32.0, 20.0]
const ZOOM_LABELS: Array[String] = ["1.0x", "1.6x", "2.4x"]

var _player_ref: PlayerController = null
var _status_timer: float = 0.0
var _dial_digits: Array[int] = [0, 0, 0]
var _dial_labels: Array[Label] = []
var _dial_panels: Array[PanelContainer] = []
var _type_cursor: int = 0

var _home_selected: int = 0
var _sms_idx: int = 0
var _dissolve_active: bool = false
var _dissolve_t: float = 0.0
var _dissolve_note_id: String = ""
var _dissolve_zh: String = ""
var _dissolve_en: String = ""
var _dissolve_zh_title: String = ""
var _dissolve_en_title: String = ""
var _dissolve_timestamp: String = "17:42"
var _scan_banner_timer: float = 0.0
var _target_cam_fov: float = 32.0

var _normal_note_style: StyleBoxFlat = null
var _blood_note_style: StyleBox = null
var _nokia_sel_style: StyleBoxFlat = null
var _nokia_unsel_style: StyleBoxFlat = null

func _ready() -> void:
	note_overlay.visible = false
	padlock_overlay.visible = false
	phone_scan_flash.visible = false
	if dusk_alert_box != null:
		dusk_alert_box.visible = false
	prompt_label.text = ""
	status_label.text = ""
	status_label.modulate.a = 0.0

	# Wire live 3D camera viewport -> TextureRect inside the 3D Nokia LCD viewport!
	if phone_cam_viewport != null:
		phone_cam_viewport.world_3d = get_viewport().world_3d
		phone_cam_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if cam_feed_rect != null:
			cam_feed_rect.texture = phone_cam_viewport.get_texture()
	if nokia_lcd_viewport != null:
		nokia_lcd_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	_normal_note_style = note_panel.get_theme_stylebox("panel") as StyleBoxFlat

	var blood_paper_tex: Texture2D = load("res://assets/textures/note_paper_bloodied.png") as Texture2D
	if blood_paper_tex != null:
		var st: StyleBoxTexture = StyleBoxTexture.new()
		st.texture = blood_paper_tex
		_blood_note_style = st
	else:
		var bf: StyleBoxFlat = StyleBoxFlat.new()
		bf.bg_color = Color(0.86, 0.78, 0.68, 0.97)
		_blood_note_style = bf

	_nokia_sel_style = StyleBoxFlat.new()
	_nokia_sel_style.bg_color = Color(0.07, 0.14, 0.05, 0.98)
	_nokia_sel_style.corner_radius_top_left = 3
	_nokia_sel_style.corner_radius_top_right = 3
	_nokia_sel_style.corner_radius_bottom_left = 3
	_nokia_sel_style.corner_radius_bottom_right = 3

	_nokia_unsel_style = StyleBoxFlat.new()
	_nokia_unsel_style.bg_color = Color(0.50, 0.61, 0.39, 0.72)
	_nokia_unsel_style.border_width_left = 2
	_nokia_unsel_style.border_width_top = 2
	_nokia_unsel_style.border_width_right = 2
	_nokia_unsel_style.border_width_bottom = 2
	_nokia_unsel_style.border_color = Color(0.14, 0.22, 0.10, 0.75)
	_nokia_unsel_style.corner_radius_top_left = 3
	_nokia_unsel_style.corner_radius_top_right = 3
	_nokia_unsel_style.corner_radius_bottom_left = 3
	_nokia_unsel_style.corner_radius_bottom_right = 3

	_build_padlock_dials()
	_update_notes_counter(GameState.get_island_notes_count(), GameState.ISLAND_NOTES_TOTAL)
	_update_inventory_hud()
	_refresh_phone_home_menu()
	_on_phone_zoom_changed(GameState.phone_zoom_idx)

	GameState.note_opened.connect(_on_note_opened)
	GameState.note_closed.connect(_on_note_closed)
	GameState.notes_count_changed.connect(_update_notes_counter)
	GameState.key_inventory_changed.connect(_update_inventory_hud)
	GameState.status_message.connect(_on_status_message)
	GameState.padlock_ui_opened.connect(_on_padlock_opened)
	GameState.padlock_ui_closed.connect(_on_padlock_closed)
	GameState.dusk_countdown_updated.connect(_on_dusk_countdown_updated)
	GameState.phone_state_changed.connect(_on_phone_state_changed)
	GameState.phone_zoom_changed.connect(_on_phone_zoom_changed)
	GameState.time_freeze_changed.connect(_on_time_freeze_changed)

	close_btn.pressed.connect(func() -> void: GameState.close_note())
	unlock_btn.pressed.connect(_on_padlock_submit)
	cancel_btn.pressed.connect(func() -> void: GameState.close_padlock_ui())

	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if players.size() > 0 and players[0] is PlayerController:
		_player_ref = players[0] as PlayerController
		_player_ref.hover_changed.connect(_on_hover_changed)
		if _player_ref.has_method("bind_nokia_lcd_texture") and nokia_lcd_viewport != null:
			_player_ref.call("bind_nokia_lcd_texture", nokia_lcd_viewport.get_texture())

func get_phone_lcd_texture() -> ViewportTexture:
	return nokia_lcd_viewport.get_texture() if nokia_lcd_viewport != null else null

func _open_phone_app(mode: String) -> void:
	AudioManager.play_sfx("sfx_padlock_click", -9.0, 1.32, 1.42)
	GameState.set_phone_screen(mode)

func confirm_phone_home_selection() -> void:
	if _home_selected == 0:
		_open_phone_app("translate")
	else:
		_open_phone_app("uploads")

func toggle_phone_home_selection() -> void:
	_home_selected = 1 - _home_selected
	_refresh_phone_home_menu()
	AudioManager.play_sfx("sfx_padlock_click", -10.0, 1.35, 1.45)

func step_phone_sms(delta_i: int) -> void:
	_step_sms(delta_i)

func _refresh_phone_home_menu() -> void:
	var msg_count: int = GameState.uploaded_messages.size()
	if _home_selected == 0:
		live_translate_lbl.text = " ▶ 1. TRANSLATE"
		uploads_lbl.text = "   2. UPLOADS (%d)" % msg_count
		live_translate_lbl.add_theme_stylebox_override("normal", _nokia_sel_style)
		live_translate_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.52, 1.0))
		uploads_lbl.add_theme_stylebox_override("normal", _nokia_unsel_style)
		uploads_lbl.add_theme_color_override("font_color", Color(0.06, 0.12, 0.04, 1.0))
	else:
		live_translate_lbl.text = "   1. TRANSLATE"
		uploads_lbl.text = " ▶ 2. UPLOADS (%d)" % msg_count
		live_translate_lbl.add_theme_stylebox_override("normal", _nokia_unsel_style)
		live_translate_lbl.add_theme_color_override("font_color", Color(0.06, 0.12, 0.04, 1.0))
		uploads_lbl.add_theme_stylebox_override("normal", _nokia_sel_style)
		uploads_lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.52, 1.0))

func _on_phone_zoom_changed(z_idx: int) -> void:
	var i: int = clampi(z_idx, 0, ZOOM_FOVS.size() - 1)
	_target_cam_fov = ZOOM_FOVS[i]
	if cam_zoom_lbl != null:
		cam_zoom_lbl.text = "ZOOM " + ZOOM_LABELS[i]
	AudioManager.play_sfx("sfx_padlock_click", -11.0, 1.15 + float(i) * 0.14, 1.20 + float(i) * 0.14)

func _on_time_freeze_changed(_frozen: bool) -> void:
	_update_inventory_hud()

func trigger_phone_scan_flash(banner_msg: String = "✓ UPLOADED TO SMS!") -> void:
	_scan_banner_timer = 1.6
	if scan_status_bar != null:
		scan_status_bar.text = banner_msg
	if phone_scan_flash == null:
		return
	phone_scan_flash.visible = true
	phone_scan_flash.color = Color(0.92, 1.0, 0.84, 0.92)
	var tw: Tween = create_tween()
	tw.tween_property(phone_scan_flash, "color:a", 0.0, 0.30)
	tw.tween_callback(func() -> void: phone_scan_flash.visible = false)

func set_phone_scan_target(mode_tag: String, note_label: String = "") -> void:
	# mode_tag: "none", "letter", "sun", "frozen"
	if scan_reticle == null or scan_status_bar == null:
		return
	if _scan_banner_timer > 0.0:
		return
	if mode_tag == "frozen":
		scan_reticle.text = "[ ❚❚ FROZEN ]"
		scan_reticle.add_theme_color_override("font_color", Color(0.76, 0.96, 1.0, 0.98))
		scan_status_bar.text = "TIME FROZEN • SCAN TO EXIT"
	elif mode_tag == "sun":
		scan_reticle.text = "[ ☀ SUN LOCK ]"
		scan_reticle.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36, 0.98))
		scan_status_bar.text = "SUN DETECTED • SCAN!"
	elif mode_tag == "letter":
		scan_reticle.text = "[ ● LOCKED ]"
		scan_reticle.add_theme_color_override("font_color", Color(1.0, 0.96, 0.44, 0.98))
		scan_status_bar.text = "LETTER FOUND • CLICK SCAN" if note_label != "" else "LETTER LOCKED • SCAN"
	else:
		scan_reticle.text = "[   +   ]"
		scan_reticle.add_theme_color_override("font_color", Color(0.84, 1.0, 0.74, 0.88))
		scan_status_bar.text = "AIM AT LETTER OR SUN"

func _on_phone_state_changed(screen_mode: String) -> void:
	var is_open: bool = screen_mode != "closed"
	phone_home_page.visible = (screen_mode == "home")
	phone_translate_page.visible = (screen_mode == "translate")
	phone_uploads_page.visible = (screen_mode == "uploads")

	if nokia_lcd_viewport != null:
		nokia_lcd_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_open else SubViewport.UPDATE_DISABLED

	if phone_cam_viewport != null:
		if screen_mode == "translate":
			if phone_cam_viewport.world_3d == null:
				phone_cam_viewport.world_3d = get_viewport().world_3d
			phone_cam_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			if phone_live_cam != null:
				phone_live_cam.fov = _target_cam_fov
			_sync_phone_live_camera()
		else:
			phone_cam_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

	if screen_mode == "home":
		_dissolve_active = false
		_refresh_phone_home_menu()
		prompt_label.text = ""
		AudioManager.play_sfx("sfx_padlock_click", -8.5, 1.25, 1.35)
	elif screen_mode == "translate":
		_dissolve_active = false
		prompt_label.text = ""
		set_phone_scan_target("frozen" if GameState.is_time_frozen else "none")
	elif screen_mode == "uploads":
		prompt_label.text = ""
		if GameState.uploaded_messages.size() > 0:
			_sms_idx = GameState.uploaded_messages.size() - 1
		else:
			_sms_idx = 0
		_render_sms_entry()
	else:
		_dissolve_active = false

func _sync_phone_live_camera() -> void:
	if phone_live_cam == null:
		return
	if _player_ref == null:
		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		if players.size() > 0 and players[0] is PlayerController:
			_player_ref = players[0] as PlayerController
	if _player_ref != null and _player_ref.camera != null:
		# Offset slightly forward of the held phone so the phone itself NEVER blocks its own rear lens!
		var fwd: Vector3 = -_player_ref.camera.global_transform.basis.z.normalized()
		phone_live_cam.global_transform = _player_ref.camera.global_transform
		phone_live_cam.global_position = _player_ref.camera.global_position + fwd * 0.36

func _step_sms(delta_i: int) -> void:
	var n: int = GameState.uploaded_messages.size()
	if n <= 1:
		return
	_sms_idx = (_sms_idx + delta_i + n) % n
	AudioManager.play_sfx("sfx_padlock_click", -9.0, 1.28, 1.38)
	_render_sms_entry()

func _render_sms_entry() -> void:
	var n: int = GameState.uploaded_messages.size()
	if n == 0:
		sms_index_lbl.text = "0/0"
		sms_meta_lbl.text = "FROM: LIVE-TRANSLATE"
		sms_subj_lbl.text = "INBOX EMPTY"
		sms_body_text.text = "No scans yet.\nOpen [1] LIVE TRANSLATE and scan a letter."
		_dissolve_active = false
		return

	_sms_idx = clampi(_sms_idx, 0, n - 1)
	var rec: Dictionary = GameState.uploaded_messages[_sms_idx]
	var nid: String = str(rec.get("note_id", ""))
	var ts: String = str(rec.get("timestamp", "17:42"))
	var already_done: bool = bool(rec.get("dissolved", false)) or GameState.is_note_translated(nid)
	var data: Dictionary = NoteData.get_note(nid)

	sms_index_lbl.text = "%d/%d" % [_sms_idx + 1, n]
	_dissolve_note_id = nid
	_dissolve_timestamp = ts
	_dissolve_zh_title = str(data.get("zh_title", "紙條"))
	_dissolve_en_title = str(data.get("title", "LETTER"))
	_dissolve_zh = str(data.get("zh_body", ""))
	_dissolve_en = str(data.get("body", ""))

	if already_done:
		_dissolve_active = false
		sms_meta_lbl.text = "LIVE-TRANSLATE  %s [OK]" % ts
		sms_subj_lbl.text = _dissolve_en_title.to_upper()
		sms_body_text.text = _dissolve_en
	else:
		_dissolve_active = true
		_dissolve_t = 0.0
		sms_meta_lbl.text = "LIVE-TRANSLATE  %s [DECODE]" % ts
		sms_subj_lbl.text = _dissolve_zh_title
		sms_body_text.text = _dissolve_zh
		AudioManager.play_sfx("sfx_key_pickup", -7.5, 1.08, 1.16)

func _build_dissolved_string(zh: String, en: String, progress_01: float) -> String:
	var t: float = clampf(progress_01, 0.0, 1.0)
	if t >= 0.99:
		return en
	var en_len: int = en.length()
	var zh_len: int = zh.length()
	var reveal_count: int = int(floor(float(en_len) * t))
	var out_str: String = en.substr(0, reveal_count)
	var rem_ratio: float = 1.0 - t
	var zh_tail_len: int = int(ceil(float(zh_len) * rem_ratio))
	if zh_tail_len > 0 and zh_len > 0:
		var start_zh: int = maxi(0, zh_len - zh_tail_len)
		out_str += " " + zh.substr(start_zh, zh_tail_len)
	return out_str

func _build_padlock_dials() -> void:
	for child in dials_row.get_children():
		child.queue_free()
	_dial_labels.clear()
	_dial_panels.clear()

	var box_style: StyleBoxFlat = StyleBoxFlat.new()
	box_style.bg_color = Color(0.18, 0.16, 0.12, 1.0)
	box_style.border_width_left = 2
	box_style.border_width_right = 2
	box_style.border_width_top = 2
	box_style.border_width_bottom = 2
	box_style.border_color = Color(0.74, 0.58, 0.24, 0.95)
	box_style.corner_radius_top_left = 4
	box_style.corner_radius_top_right = 4
	box_style.corner_radius_bottom_left = 4
	box_style.corner_radius_bottom_right = 4

	for idx in range(3):
		var col: VBoxContainer = VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 6)

		var up_btn: Button = Button.new()
		up_btn.text = "▲"
		up_btn.custom_minimum_size = Vector2(64, 30)
		up_btn.pressed.connect(_step_dial.bind(idx, 1))
		col.add_child(up_btn)

		var num_panel: PanelContainer = PanelContainer.new()
		num_panel.custom_minimum_size = Vector2(64, 58)
		num_panel.add_theme_stylebox_override("panel", box_style)
		var lbl: Label = Label.new()
		lbl.text = "0"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 32)
		lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.68, 1.0))
		num_panel.add_child(lbl)
		col.add_child(num_panel)
		_dial_labels.append(lbl)
		_dial_panels.append(num_panel)

		var dn_btn: Button = Button.new()
		dn_btn.text = "▼"
		dn_btn.custom_minimum_size = Vector2(64, 30)
		dn_btn.pressed.connect(_step_dial.bind(idx, -1))
		col.add_child(dn_btn)

		dials_row.add_child(col)

func _step_dial(idx: int, delta_val: int) -> void:
	_dial_digits[idx] = (_dial_digits[idx] + delta_val + 10) % 10
	_refresh_dials()
	AudioManager.play_sfx("sfx_padlock_click", -5.5, 0.92, 1.08)
	pad_error.text = ""

func _refresh_dials() -> void:
	for i in range(3):
		if i < _dial_labels.size():
			_dial_labels[i].text = str(_dial_digits[i])
		if i < _dial_panels.size():
			_dial_panels[i].modulate = Color(1.18, 1.12, 0.96, 1.0) if i == _type_cursor else Color(0.80, 0.80, 0.80, 1.0)

func _unhandled_input(event: InputEvent) -> void:
	if not GameState.is_padlock_open:
		return
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if not jb.pressed:
			return
		if jb.button_index == JOY_BUTTON_DPAD_LEFT:
			_type_cursor = (_type_cursor + 2) % 3
			_refresh_dials()
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_DPAD_RIGHT:
			_type_cursor = (_type_cursor + 1) % 3
			_refresh_dials()
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_DPAD_UP:
			_step_dial(_type_cursor, 1)
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_DPAD_DOWN:
			_step_dial(_type_cursor, -1)
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_A or jb.button_index == JOY_BUTTON_START:
			_on_padlock_submit()
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_B:
			GameState.close_padlock_ui()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		var typed: int = -1
		if ke.keycode >= KEY_0 and ke.keycode <= KEY_9:
			typed = ke.keycode - KEY_0
		elif ke.keycode >= KEY_KP_0 and ke.keycode <= KEY_KP_9:
			typed = ke.keycode - KEY_KP_0
		if typed >= 0:
			_dial_digits[_type_cursor] = typed
			_type_cursor = (_type_cursor + 1) % 3
			_refresh_dials()
			AudioManager.play_sfx("sfx_padlock_click", -5.5, 0.92, 1.08)
			pad_error.text = ""
			get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
			_on_padlock_submit()
			get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_BACKSPACE:
			_type_cursor = (_type_cursor + 2) % 3
			_dial_digits[_type_cursor] = 0
			_refresh_dials()
			get_viewport().set_input_as_handled()

func _on_padlock_opened(room_num: int) -> void:
	_type_cursor = 0
	pad_title.text = "ROOM %d — PADLOCK" % room_num
	pad_hint.text = "Three digits"
	pad_error.text = ""
	_refresh_dials()
	padlock_overlay.visible = true
	prompt_label.text = ""

func _on_padlock_closed() -> void:
	padlock_overlay.visible = false

func _on_padlock_submit() -> void:
	var attempt: String = "%d%d%d" % [_dial_digits[0], _dial_digits[1], _dial_digits[2]]
	if GameState.try_padlock_code(attempt):
		pad_error.text = ""
	else:
		AudioManager.play_sfx("sfx_door_locked", -4.0)
		pad_error.text = "The shackle won't budge. Wrong code."

func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.6:
			status_label.modulate.a = clampf(_status_timer / 0.6, 0.0, 1.0)
	else:
		status_label.modulate.a = 0.0

	if _scan_banner_timer > 0.0:
		_scan_banner_timer = maxf(0.0, _scan_banner_timer - delta)

	if GameState.phone_screen == "translate":
		_sync_phone_live_camera()
		if phone_live_cam != null:
			phone_live_cam.fov = lerpf(phone_live_cam.fov, _target_cam_fov, clampf(delta * 10.0, 0.0, 1.0))

	if _dissolve_active and GameState.phone_screen == "uploads":
		_dissolve_t += delta / 2.4
		var p: float = clampf(_dissolve_t, 0.0, 1.0)
		sms_subj_lbl.text = _dissolve_en_title.to_upper() if p > 0.52 else _dissolve_zh_title
		sms_body_text.text = _build_dissolved_string(_dissolve_zh, _dissolve_en, p)
		if p >= 1.0:
			_dissolve_active = false
			sms_meta_lbl.text = "LIVE-TRANSLATE  %s [OK]" % _dissolve_timestamp
			GameState.mark_note_translated(_dissolve_note_id)

func _on_hover_changed(text: String) -> void:
	prompt_label.text = text

func _update_notes_counter(read_count: int, total_count: int) -> void:
	notes_counter.text = "NOTES FOUND: %d / %d" % [read_count, total_count]

func _update_inventory_hud() -> void:
	var items: Array[String] = []
	if GameState.is_time_frozen:
		items.append("TIME FROZEN")
	if GameState.uploaded_messages.size() > 0:
		items.append("SMS UPLOADS: %d" % GameState.uploaded_messages.size())
	if GameState.has_lobby_key:
		items.append("LOBBY KEY")
	if GameState.has_drawer_key:
		items.append("403 DESK KEY")
	if GameState.has_master_key:
		items.append("4F MASTER KEY")
	if items.is_empty():
		inventory_label.text = ""
	else:
		inventory_label.text = "   •   ".join(items)
	if GameState.phone_screen == "home":
		_refresh_phone_home_menu()

func _on_status_message(text: String) -> void:
	status_label.text = text
	status_label.modulate.a = 1.0
	_status_timer = 3.8

func _on_note_opened(note_id: String) -> void:
	var data: Dictionary = NoteData.get_note(note_id, GameState.padlock_code)
	var is_blood: bool = bool(data.get("is_bloodied", false))
	var is_zh: bool = bool(data.get("is_chinese", false)) and not GameState.is_note_translated(note_id)

	if is_blood and _blood_note_style != null:
		note_panel.add_theme_stylebox_override("panel", _blood_note_style)
		note_title.add_theme_color_override("font_color", Color(0.24, 0.14, 0.08, 1.0))
		note_date.add_theme_color_override("font_color", Color(0.42, 0.30, 0.18, 1.0))
		note_body.add_theme_color_override("default_color", Color(0.14, 0.10, 0.07, 1.0))
	elif _normal_note_style != null:
		note_panel.add_theme_stylebox_override("panel", _normal_note_style)
		note_title.add_theme_color_override("font_color", Color(0.16, 0.12, 0.08, 1.0))
		note_date.add_theme_color_override("font_color", Color(0.45, 0.36, 0.25, 1.0))
		note_body.add_theme_color_override("default_color", Color(0.14, 0.11, 0.08, 1.0))

	note_date.text = str(data.get("date", "1999"))
	if is_zh:
		note_title.text = str(data.get("zh_title", "紙條"))
		note_body.text = str(data.get("zh_body", ""))
		note_hint.visible = true
		if GameState.scanned_notes.has(note_id):
			note_hint.text = "Scanned! Pull out your Nokia phone → UPLOADS (G / Tab) to read the SMS."
		else:
			note_hint.text = "Pull out your Nokia phone (C / Right-Click / L2) → LIVE TRANSLATE to scan this letter."
	else:
		note_title.text = str(data.get("title", "NOTE"))
		note_body.text = str(data.get("body", ""))
		note_hint.visible = false

	note_overlay.visible = true
	prompt_label.text = ""

func _on_note_closed(_note_id: String) -> void:
	note_overlay.visible = false

func _on_dusk_countdown_updated(active: bool, seconds_left: float) -> void:
	if dusk_alert_box == null:
		return
	dusk_alert_box.visible = active
	if not active:
		return
	var sec_int: int = maxi(0, int(ceil(seconds_left)))
	var mm: int = int(floor(float(sec_int) / 60.0))
	var ss: int = sec_int % 60
	dusk_timer_label.text = "%02d:%02d" % [mm, ss]
	var pulse: float = 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.008)
	dusk_alert_title.modulate = Color(1.0, 0.24, 0.18, pulse)
	if sec_int <= 15:
		dusk_timer_label.modulate = Color(1.0, 0.32, 0.22, 1.0)
	else:
		dusk_timer_label.modulate = Color(1.0, 0.88, 0.72, 1.0)
