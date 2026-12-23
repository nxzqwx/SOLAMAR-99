extends Node

signal note_opened(note_id: String)
signal note_closed(note_id: String)
signal notes_count_changed(read_count: int, total_count: int)
signal dread_changed(level: float)
signal status_message(text: String)
signal key_inventory_changed
signal padlock_ui_opened(room_num: int)
signal padlock_ui_closed
signal padlock_solved
signal tv_turned_on
@warning_ignore("unused_signal")
signal dusk_countdown_updated(active: bool, seconds_left: float)
signal phone_state_changed(screen_mode: String)
@warning_ignore("unused_signal")
signal phone_scan_requested
signal phone_zoom_changed(zoom_idx: int)
signal time_freeze_changed(frozen: bool)
signal photo_captured(note_id: String)
signal blood_trail_unlocked
@warning_ignore("unused_signal")
signal ending_triggered

const ISLAND_NOTES_TOTAL: int = 6

var notes_read: Dictionary = {}
var scanned_notes: Dictionary = {}
var translated_notes: Dictionary = {}
var uploaded_messages: Array[Dictionary] = []

var current_note_id: String = ""
var is_reading_note: bool = false
var is_padlock_open: bool = false
# Nokia phone screen states: "closed", "home", "translate", "uploads"
var phone_screen: String = "closed"
var phone_zoom_idx: int = 1 # 0 = 1.0x (52 deg), 1 = 1.6x (34 deg), 2 = 2.4x (22 deg)
var is_time_frozen: bool = false
var dread_level: float = 0.0

var chosen_room: int = 0
var blood_rooms: Array[int] = []
var blood_digits_found: Array[String] = ["_", "_", "_"]
var followed_blood_note: bool = false
var padlock_code: String = "402"

var has_lobby_key: bool = false
var key_bag_knocked_down: bool = false
var has_drawer_key: bool = false
var has_master_key: bool = false
var found_padlock_code: bool = false
var padlock_unlocked: bool = false
var tv_activated: bool = false
var voice_played: Dictionary = {}

var next_scene_path: String = "res://scenes/island.tscn"
var next_scene_label: String = "SOLAMAR RESORT — AUGUST 1999"
var ending_reached: bool = false
var return_from_apartment: bool = false

func _ready() -> void:
	randomize()
	_setup_controller_bindings()
	roll_random_apartment_room()

func _setup_controller_bindings() -> void:
	_add_joy_btn("interact", JOY_BUTTON_A)
	_add_joy_btn("interact", JOY_BUTTON_X)
	_add_joy_btn("flashlight", JOY_BUTTON_Y)
	_add_joy_btn("flashlight", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_btn("ui_cancel", JOY_BUTTON_B)
	_add_joy_btn("ui_accept", JOY_BUTTON_A)
	_add_joy_btn("ui_accept", JOY_BUTTON_START)

func _add_joy_btn(action: String, btn: JoyButton) -> void:
	if not InputMap.has_action(action):
		return
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == btn:
			return
	var jb: InputEventJoypadButton = InputEventJoypadButton.new()
	jb.button_index = btn
	InputMap.action_add_event(action, jb)

func reset_run() -> void:
	notes_read.clear()
	scanned_notes.clear()
	translated_notes.clear()
	uploaded_messages.clear()
	voice_played.clear()
	current_note_id = ""
	is_reading_note = false
	is_padlock_open = false
	phone_screen = "closed"
	phone_zoom_idx = 1
	is_time_frozen = false
	has_lobby_key = false
	key_bag_knocked_down = false
	has_drawer_key = false
	has_master_key = false
	found_padlock_code = false
	followed_blood_note = false
	blood_digits_found = ["_", "_", "_"]
	padlock_unlocked = false
	tv_activated = false
	ending_reached = false
	return_from_apartment = false
	set_dread_level(0.0)
	roll_random_apartment_room()
	notes_count_changed.emit(0, ISLAND_NOTES_TOTAL)
	key_inventory_changed.emit()

func roll_random_apartment_room() -> void:
	# 7-room hallway (401..407): 401=Key, 402=Hospital ICU, 403=Desk Clue, 404..407=3 Unique Clue Suites + 1 Random Stairs Room!
	var pool: Array[int] = [404, 405, 406, 407]
	chosen_room = pool[randi() % pool.size()]
	blood_rooms.clear()
	for r in pool:
		if r != chosen_room:
			blood_rooms.append(r)
	blood_rooms.sort()
	blood_digits_found = ["_", "_", "_"]
	var d0: int = randi() % 10
	var d1: int = randi() % 10
	var d2: int = randi() % 10
	padlock_code = "%d%d%d" % [d0, d1, d2]

func record_blood_digit(slot_idx: int, digit_char: String) -> void:
	if slot_idx < 0 or slot_idx >= 3:
		return
	if blood_digits_found[slot_idx] == digit_char:
		return
	blood_digits_found[slot_idx] = digit_char
	var all_found: bool = true
	for d in blood_digits_found:
		if d == "_":
			all_found = false
			break
	if all_found:
		found_padlock_code = true
	key_inventory_changed.emit()

func get_blood_digits_display() -> String:
	return "%s %s %s" % [blood_digits_found[0], blood_digits_found[1], blood_digits_found[2]]

func has_any_blood_digit() -> bool:
	for d in blood_digits_found:
		if d != "_":
			return true
	return false

func pickup_lobby_key() -> void:
	if has_lobby_key:
		return
	has_lobby_key = true
	key_inventory_changed.emit()

func pickup_drawer_key() -> void:
	if has_drawer_key:
		return
	has_drawer_key = true
	key_inventory_changed.emit()

func pickup_master_key() -> void:
	if has_master_key:
		return
	has_master_key = true
	key_inventory_changed.emit()

func is_phone_open() -> bool:
	return phone_screen != "closed"

func is_ui_blocking() -> bool:
	# 3D handheld Nokia phone lives right in the player's hand — player can still walk/look freely while holding it!
	return is_reading_note or is_padlock_open or ending_reached

func set_time_frozen(val: bool) -> void:
	if is_time_frozen == val:
		return
	is_time_frozen = val
	time_freeze_changed.emit(is_time_frozen)

func toggle_time_freeze() -> void:
	set_time_frozen(not is_time_frozen)

func step_phone_zoom(delta_step: int) -> void:
	var nxt: int = clampi(phone_zoom_idx + delta_step, 0, 2)
	if nxt == phone_zoom_idx:
		return
	phone_zoom_idx = nxt
	phone_zoom_changed.emit(phone_zoom_idx)

func set_phone_screen(mode: String) -> void:
	if (is_reading_note or is_padlock_open or ending_reached) and mode != "closed":
		return
	if phone_screen == mode:
		return
	phone_screen = mode
	if not is_reading_note and not is_padlock_open and not ending_reached:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	phone_state_changed.emit(phone_screen)

func toggle_phone() -> void:
	if is_reading_note or is_padlock_open or ending_reached:
		return
	if phone_screen == "closed":
		set_phone_screen("home")
	else:
		set_phone_screen("closed")

func open_phone_uploads() -> void:
	if is_reading_note or is_padlock_open or ending_reached:
		return
	if phone_screen == "uploads":
		set_phone_screen("closed")
	else:
		set_phone_screen("uploads")

func register_scanned_note(note_id: String) -> void:
	scanned_notes[note_id] = true
	for i in range(uploaded_messages.size()):
		if str(uploaded_messages[i].get("note_id", "")) == note_id:
			photo_captured.emit(note_id)
			key_inventory_changed.emit()
			return
	uploaded_messages.append({
		"note_id": note_id,
		"dissolved": false,
		"timestamp": "17:%02d" % (42 + uploaded_messages.size()),
	})
	photo_captured.emit(note_id)
	key_inventory_changed.emit()

func mark_note_translated(note_id: String) -> void:
	translated_notes[note_id] = true
	for rec in uploaded_messages:
		if str(rec.get("note_id", "")) == note_id:
			rec["dissolved"] = true

func is_note_translated(note_id: String) -> bool:
	return translated_notes.has(note_id)

func open_note(note_id: String) -> void:
	if is_reading_note or is_padlock_open:
		return
	if phone_screen != "closed":
		set_phone_screen("closed")
	current_note_id = note_id
	is_reading_note = true
	if not notes_read.has(note_id):
		notes_read[note_id] = true
		var island_count: int = get_island_notes_count()
		notes_count_changed.emit(island_count, ISLAND_NOTES_TOTAL)
	if note_id == "note_403" and not followed_blood_note:
		followed_blood_note = true
		blood_trail_unlocked.emit()
		key_inventory_changed.emit()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	note_opened.emit(note_id)

func close_note() -> void:
	if not is_reading_note:
		return
	var closed_id: String = current_note_id
	current_note_id = ""
	is_reading_note = false
	note_closed.emit(closed_id)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if closed_id == "note_final" and not tv_activated:
		tv_activated = true
		tv_turned_on.emit()

func open_padlock_ui(room_num: int) -> void:
	if is_reading_note or is_padlock_open or padlock_unlocked:
		return
	if phone_screen != "closed":
		set_phone_screen("closed")
	is_padlock_open = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	padlock_ui_opened.emit(room_num)

func close_padlock_ui() -> void:
	if not is_padlock_open:
		return
	is_padlock_open = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	padlock_ui_closed.emit()

func try_padlock_code(attempt: String) -> bool:
	if attempt == padlock_code:
		padlock_unlocked = true
		is_padlock_open = false
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		padlock_ui_closed.emit()
		padlock_solved.emit()
		key_inventory_changed.emit()
		return true
	return false

func get_island_notes_count() -> int:
	var count: int = 0
	for k in notes_read.keys():
		var key_str: String = str(k)
		if key_str.begins_with("note_") and key_str.length() == 6:
			count += 1
	return count

func set_dread_level(val: float) -> void:
	dread_level = clampf(val, 0.0, 1.0)
	dread_changed.emit(dread_level)

func show_status(text: String) -> void:
	status_message.emit(text)

func transition_to(scene_path: String, label: String) -> void:
	phone_screen = "closed"
	if is_time_frozen:
		is_time_frozen = false
		time_freeze_changed.emit(false)
	next_scene_path = scene_path
	next_scene_label = label
	get_tree().change_scene_to_file("res://scenes/loading_screen.tscn")
