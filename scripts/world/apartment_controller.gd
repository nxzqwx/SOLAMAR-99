extends Node3D

@onready var player: PlayerController = $Player
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var doors_container: Node3D = $DoorsContainer
@onready var chosen_mount: Node3D = $ChosenWingMount
@onready var flicker_dome: OmniLight3D = $HallwayLights/DomeLight_4
@onready var retro_overlay: CanvasLayer = $RetroOverlay

const DOOR_SCENE: PackedScene = preload("res://assets/models/apartment_door.glb")
const LOWER_FLOORS_SCENE: PackedScene = preload("res://assets/models/hotel_lower_floors.glb")
const STAIRS_BACKROOMS_SCENE: PackedScene = preload("res://assets/models/stairway_and_backrooms.glb")
const ROOM_401_SCENE: PackedScene = preload("res://assets/models/hotel_room_401.glb")
const ROOM_403_SCENE: PackedScene = preload("res://assets/models/hotel_room_403.glb")
const ROOM_CLUE_MIRROR_SCENE: PackedScene = preload("res://assets/models/hotel_room_clue_mirror.glb")
const ROOM_CLUE_CALENDAR_SCENE: PackedScene = preload("res://assets/models/hotel_room_clue_calendar.glb")
const ROOM_CLUE_PAINTING_SCENE: PackedScene = preload("res://assets/models/hotel_room_clue_painting.glb")
const DESK_DRAWER_SCENE: PackedScene = preload("res://assets/models/desk_drawer.glb")
const ITEM_KEY_SCENE: PackedScene = preload("res://assets/models/item_key.glb")
const PADLOCK_SCENE: PackedScene = preload("res://assets/models/padlock.glb")
const CRT_TV_SCENE: PackedScene = preload("res://assets/models/crt_tv_cart.glb")

# 7 clean rooms (408 removed!): 401=Key, 402=Hospital ICU, 403=Desk Clue, 404..407=3 Unique Clue Suites + 1 Random Stairs Room!
const ROOM_SPECS: Array[Dictionary] = [
	{"num": 401, "side": -1, "z":  7.5},
	{"num": 402, "side":  1, "z":  7.5},
	{"num": 403, "side": -1, "z":  2.5},
	{"num": 404, "side":  1, "z":  2.5},
	{"num": 405, "side": -1, "z": -2.5},
	{"num": 406, "side":  1, "z": -2.5},
	{"num": 407, "side": -1, "z": -7.5},
]

const ROMAN_SLOTS: Array[String] = ["I", "II", "III"]

var _swing_doors: Array[Dictionary] = []
var _chosen_door_pivot: Node3D = null
var _chosen_door_target_rot: float = 0.0
var _chosen_door_opened: bool = false
var _chosen_door_interact: Interactable = null
var _chosen_door_spec: Dictionary = {}
var _chosen_padlock_mesh: Node3D = null

var _room401_mount: Node3D = null
var _room403_mount: Node3D = null
var _blood_room_mounts: Dictionary = {} # room_num -> Node3D

var _drawer_key_trigger: Interactable = null
var _drawer_key_visual: Node3D = null
var _desk_drawer_node: Node3D = null
var _desk_drawer_opened: bool = false
var _desk_drawer_trigger: Interactable = null
var _note403_trigger: Interactable = null
var _master_key_visual: Node3D = null

var _hallway_door_groups: Dictionary = {} # room_num -> Array[Node]
var _inspected_clue_rooms: Dictionary = {} # room_num -> true
var _hallway_vanish_armed: bool = false
var _hallway_doors_vanished: bool = false

var _broken_tube_mesh: MeshInstance3D = null
var _broken_tube_mat: StandardMaterial3D = null
var _broken_tube_light: OmniLight3D = null

var _crt_tv_node: Node3D = null
var _crt_screen_mesh: MeshInstance3D = null
var _crt_static_mat: ShaderMaterial = null
var _crt_light: OmniLight3D = null
var _crt_doorway_light: OmniLight3D = null
var _crt_static_audio: AudioStreamPlayer3D = null
var _crt_trigger: Interactable = null
var _tv_is_on: bool = false
var _warp_active: bool = false
var _warp_time: float = 0.0
var _warp_start_cam_pos: Vector3 = Vector3.ZERO
var _warp_target_cam_pos: Vector3 = Vector3.ZERO
var _warp_look_target: Vector3 = Vector3.ZERO

var _flicker_time: float = 0.0
var _reading_final: bool = false
var _last_depth_mix_y: float = 999.0
var _lower_floors_root: Node3D = null
var _f3_flicker_light: OmniLight3D = null
var _vo05_played_on_f4: bool = false

func _ready() -> void:
	player.allow_flashlight = true
	player.global_position = Vector3(0.0, -10.72, 24.4)
	player.set_look_angles(0.0, -2.0)

	var valid_chosen: Array[int] = [404, 405, 406, 407]
	if not valid_chosen.has(GameState.chosen_room) or GameState.blood_rooms.size() != 3:
		GameState.roll_random_apartment_room()

	GameState.set_dread_level(0.02)
	GameState.dusk_countdown_updated.emit(false, 0.0)
	AudioManager.set_apartment_depth_mix(0.0, false, false)

	GameState.note_opened.connect(_on_note_opened)
	GameState.note_closed.connect(_on_note_closed)
	GameState.padlock_solved.connect(_on_padlock_solved)
	GameState.tv_turned_on.connect(_on_tv_turned_on)

	_add_hallway_colliders()
	_mount_lower_floors_building()
	_build_all_eight_doors()
	_mount_puzzle_room_401()
	_mount_puzzle_room_403()
	_mount_three_clue_rooms()
	_mount_random_stairway_and_backrooms()

func _add_hallway_colliders() -> void:
	# Rock-solid floor & 7-doorway hallway wall colliders matching the rebuilt apartment_hallway_shell.glb!
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "HallwaySolidColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var shapes: Array[Dictionary] = [
		{"pos": Vector3(0.0, -0.10, 1.5), "sz": Vector3(4.2, 0.20, 27.0)},    # Hallway Floor
		{"pos": Vector3(-1.54, 1.5, 14.52), "sz": Vector3(0.84, 3.1, 0.20)},  # South archway left jamb (open center connects to stairwell!)
		{"pos": Vector3( 1.54, 1.5, 14.52), "sz": Vector3(0.84, 3.1, 0.20)},  # South archway right jamb
		{"pos": Vector3(0.0, 1.5, -11.55), "sz": Vector3(4.2, 3.1, 0.20)},    # Far window wall
		# Left Wall (x = -1.96) segments between doors at z = +7.5 (401), +2.5 (403), -2.5 (405), -7.5 (407)
		{"pos": Vector3(-1.98, 1.5, 11.30), "sz": Vector3(0.20, 3.1, 6.45)},
		{"pos": Vector3(-1.98, 1.5,  5.00), "sz": Vector3(0.20, 3.1, 3.85)},
		{"pos": Vector3(-1.98, 1.5,  0.00), "sz": Vector3(0.20, 3.1, 3.85)},
		{"pos": Vector3(-1.98, 1.5, -5.00), "sz": Vector3(0.20, 3.1, 3.85)},
		{"pos": Vector3(-1.98, 1.5, -9.80), "sz": Vector3(0.20, 3.1, 3.45)},
		# Right Wall (x = +1.96) segments between doors at z = +7.5 (402), +2.5 (404), -2.5 (406) [408 REMOVED = SOLID!]
		{"pos": Vector3( 1.98, 1.5, 11.30), "sz": Vector3(0.20, 3.1, 6.45)},
		{"pos": Vector3( 1.98, 1.5,  5.00), "sz": Vector3(0.20, 3.1, 3.85)},
		{"pos": Vector3( 1.98, 1.5,  0.00), "sz": Vector3(0.20, 3.1, 3.85)},
		{"pos": Vector3( 1.98, 1.5, -7.30), "sz": Vector3(0.20, 3.1, 8.45)},
	]
	for sp in shapes:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = sp["sz"] as Vector3
		cs.shape = bx
		cs.position = sp["pos"] as Vector3
		body.add_child(cs)

func _mount_lower_floors_building() -> void:
	# Complete 3 lower floors + switchback stairwell south of Floor 4 (Godot Z in [+14.5, +26.3]):
	#   Floor 1 (y=-10.80): Sunlit Coastal Reception Lobby + Desk Note + Locked 101-103
	#   Floor 2 (y= -7.20): Fading Late-Afternoon Corridor + Locked 201-203
	#   Floor 3 (y= -3.60): Dim Cold Lonely Dusk Corridor (flickering lamp, wilted palm, suitcase) + Locked 301-303
	#   Floor 4 Landing (y=0.00): Connects seamlessly through south archway into the brooding Floor 4 hallway!
	_lower_floors_root = Node3D.new()
	_lower_floors_root.name = "LowerFloorsBuilding"
	add_child(_lower_floors_root)

	var bldg: Node3D = LOWER_FLOORS_SCENE.instantiate() as Node3D
	bldg.name = "HotelLowerFloorsMesh"
	_lower_floors_root.add_child(bldg)

	# 1) Rock-solid floor, wall, reception desk, landing & smooth sloped stair ramp colliders
	var col_body: StaticBody3D = StaticBody3D.new()
	col_body.name = "LowerFloorsColliders"
	col_body.collision_layer = 1
	col_body.collision_mask = 0
	_lower_floors_root.add_child(col_body)

	var box_shapes: Array[Dictionary] = [
		# Floor 1 Sunlit Reception Lobby (y = -10.80)
		{"pos": Vector3( 0.0,  -10.90, 20.35), "sz": Vector3(11.6, 0.20, 12.1)}, # F1 Floor
		{"pos": Vector3( 1.85,  -9.05, 14.40), "sz": Vector3( 7.8, 3.60,  0.20)}, # F1 North Wall
		{"pos": Vector3( 5.70,  -9.05, 20.35), "sz": Vector3( 0.20, 3.60, 12.1)}, # F1 East Wall
		{"pos": Vector3(-5.70,  -9.05, 24.35), "sz": Vector3( 0.20, 3.60,  4.1)}, # F1 West Wall (south of shaft)
		{"pos": Vector3( 0.0,   -9.05, 26.32), "sz": Vector3(11.6, 3.60,  0.20)}, # F1 South Entrance Wall + Glass Doors
		{"pos": Vector3( 1.55, -10.22, 18.45), "sz": Vector3( 3.65, 1.24,  0.68)}, # Reception Desk Front
		{"pos": Vector3(-0.10, -10.22, 17.65), "sz": Vector3( 0.58, 1.24,  1.88)}, # Reception Desk Side
		{"pos": Vector3(-4.40, -10.35, 23.60), "sz": Vector3( 1.05, 0.90,  2.00)}, # Lobby Sofa
		{"pos": Vector3(-3.10, -10.58, 23.60), "sz": Vector3( 0.72, 0.46,  1.28)}, # Lobby Coffee Table
		{"pos": Vector3( 4.15,  -9.95, 16.55), "sz": Vector3( 0.84, 1.85,  1.18)}, # Brass Bellhop Luggage Cart
		{"pos": Vector3(-1.92,  -9.65, 19.40), "sz": Vector3( 0.18, 2.30,  6.20)}, # Under-stair side barrier (guides to stairs at z=15.3)
		# Stairwell Outer Shaft Enclosure (y = -10.80..+3.10)
		{"pos": Vector3(-5.70,  -3.85, 18.50), "sz": Vector3( 0.20, 14.2,  8.40)}, # Shaft West Wall
		{"pos": Vector3(-3.75,  -3.85, 14.40), "sz": Vector3( 4.00, 14.2,  0.20)}, # Shaft North Wall
		{"pos": Vector3(-3.75,  -3.85, 22.60), "sz": Vector3( 4.00, 14.2,  0.20)}, # Shaft South Wall
		{"pos": Vector3(-3.75,  -3.85, 18.30), "sz": Vector3( 0.18, 14.2,  4.15)}, # Center Spine Divider
		# Floor 2 (y = -7.20) — Landing stops cleanly at z = 16.18 flush with Flight B top!
		{"pos": Vector3( 1.85,  -7.30, 18.00), "sz": Vector3( 7.65, 0.20,  7.25)}, # F2 Corridor Floor
		{"pos": Vector3(-3.75,  -7.30, 15.29), "sz": Vector3( 3.85, 0.20,  1.78)}, # F2 Landing Floor
		{"pos": Vector3( 1.85,  -5.45, 14.40), "sz": Vector3( 7.80, 3.60,  0.20)}, # F2 North Wall
		{"pos": Vector3( 1.85,  -5.45, 21.60), "sz": Vector3( 7.80, 3.60,  0.20)}, # F2 South Wall
		{"pos": Vector3( 5.70,  -5.45, 18.00), "sz": Vector3( 0.20, 3.60,  7.40)}, # F2 East Wall
		{"pos": Vector3(-1.90,  -5.45, 18.90), "sz": Vector3( 0.20, 3.60,  5.45)}, # F2 Stair Divider
		# Floor 3 (y = -3.60) — Landing stops cleanly at z = 16.18 flush with Flight B top!
		{"pos": Vector3( 1.85,  -3.70, 18.00), "sz": Vector3( 7.65, 0.20,  7.25)}, # F3 Corridor Floor
		{"pos": Vector3(-3.75,  -3.70, 15.29), "sz": Vector3( 3.85, 0.20,  1.78)}, # F3 Landing Floor
		{"pos": Vector3( 1.85,  -1.85, 14.40), "sz": Vector3( 7.80, 3.60,  0.20)}, # F3 North Wall
		{"pos": Vector3( 1.85,  -1.85, 21.60), "sz": Vector3( 7.80, 3.60,  0.20)}, # F3 South Wall
		{"pos": Vector3( 5.70,  -1.85, 18.00), "sz": Vector3( 0.20, 3.60,  7.40)}, # F3 East Wall
		{"pos": Vector3(-1.90,  -1.85, 18.90), "sz": Vector3( 0.20, 3.60,  5.45)}, # F3 Stair Divider
		# Floor 4 Top Stairwell Landing (y = 0.00) — Stops cleanly at z = 16.18 so walking off Flight B never snags!
		{"pos": Vector3(-1.85,  -0.10, 15.29), "sz": Vector3( 7.75, 0.20,  1.78)}, # F4 Landing Floor
		{"pos": Vector3( 1.98,   1.50, 15.40), "sz": Vector3( 0.20, 3.20,  2.20)}, # F4 Landing East Wall
		{"pos": Vector3( 0.00,   1.50, 16.34), "sz": Vector3( 4.10, 3.20,  0.20)}, # F4 Landing South Wall
		{"pos": Vector3(-2.85,   0.55, 16.18), "sz": Vector3( 1.72, 1.10,  0.14)}, # F4 Top Drop-Off Balustrade
	]
	for sp in box_shapes:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = sp["sz"] as Vector3
		cs.shape = bx
		cs.position = sp["pos"] as Vector3
		col_body.add_child(cs)

	# 3 Mid-Landings + 6 Smooth Sloped Stair Ramp Colliders (24.23 deg) cresting 1.5cm above landing -> ZERO snag on any step!
	for fi in range(3):
		var y0: float = -10.80 + float(fi) * 3.60
		var y_mid: float = y0 + 1.80
		var y1: float = y0 + 3.60

		var ml_cs: CollisionShape3D = CollisionShape3D.new()
		var ml_bx: BoxShape3D = BoxShape3D.new()
		ml_bx.size = Vector3(3.76, 0.20, 2.40)
		ml_cs.shape = ml_bx
		ml_cs.position = Vector3(-3.75, y_mid - 0.10, 21.38)
		col_body.add_child(ml_cs)

		# Flight A: x = -2.85, Z = +16.18 -> +20.22 ascending South (+Z), pitch = -24.23 deg
		var fa_cs: CollisionShape3D = CollisionShape3D.new()
		var fa_bx: BoxShape3D = BoxShape3D.new()
		fa_bx.size = Vector3(1.66, 0.20, 4.44)
		fa_cs.shape = fa_bx
		fa_cs.position = Vector3(-2.85, (y0 + y_mid) * 0.5 - 0.078, 18.20)
		fa_cs.rotation_degrees = Vector3(-24.23, 0.0, 0.0)
		col_body.add_child(fa_cs)

		# Flight B: x = -4.65, Z = +20.22 -> +16.18 ascending North (-Z), pitch = +24.23 deg
		var fb_cs: CollisionShape3D = CollisionShape3D.new()
		var fb_bx: BoxShape3D = BoxShape3D.new()
		fb_bx.size = Vector3(1.66, 0.20, 4.44)
		fb_cs.shape = fb_bx
		fb_cs.position = Vector3(-4.65, (y_mid + y1) * 0.5 - 0.078, 18.20)
		fb_cs.rotation_degrees = Vector3(24.23, 0.0, 0.0)
		col_body.add_child(fb_cs)

	# 2) Reception Desk Check-In Ledger Note pointing upstairs to Floor 4!
	var desk_note: Interactable = _make_paper_note("NoteLobbyDesk", "note_lobby_desk", "INTERACT", Vector3(1.55, -9.60, 18.45), -8.0)
	for ch in desk_note.get_children():
		if ch is MeshInstance3D:
			var wmat: StandardMaterial3D = StandardMaterial3D.new()
			var wtex: Texture2D = load("res://assets/textures/note_paper_world.png") as Texture2D
			if wtex != null:
				wmat.albedo_texture = wtex
			wmat.albedo_color = Color(1.0, 0.96, 0.88)
			wmat.emission_enabled = true
			wmat.emission = Color(0.95, 0.82, 0.54)
			wmat.emission_energy_multiplier = 0.28
			(ch as MeshInstance3D).material_override = wmat
	_lower_floors_root.add_child(desk_note)

	# 3) 9 Locked Doors (3 per lower floor: 101-103, 201-203, 301-303)
	var lower_doors: Array[Dictionary] = [
		{"num": 101, "floor": 1, "y": -10.80, "wall": "E", "x": 5.58, "z": 23.6},
		{"num": 102, "floor": 1, "y": -10.80, "wall": "E", "x": 5.58, "z": 20.6},
		{"num": 103, "floor": 1, "y": -10.80, "wall": "E", "x": 5.58, "z": 17.6},
		{"num": 201, "floor": 2, "y":  -7.20, "wall": "E", "x": 5.58, "z": 17.3},
		{"num": 202, "floor": 2, "y":  -7.20, "wall": "E", "x": 5.58, "z": 19.9},
		{"num": 203, "floor": 2, "y":  -7.20, "wall": "S", "x": 3.30, "z": 21.48},
		{"num": 301, "floor": 3, "y":  -3.60, "wall": "E", "x": 5.58, "z": 17.3},
		{"num": 302, "floor": 3, "y":  -3.60, "wall": "E", "x": 5.58, "z": 19.9},
		{"num": 303, "floor": 3, "y":  -3.60, "wall": "S", "x": 3.30, "z": 21.48},
	]
	for ld in lower_doors:
		var rnum: int = int(ld["num"])
		var rfl: int = int(ld["floor"])
		var fy: float = float(ld["y"])
		var wall_dir: String = str(ld["wall"])
		var dx: float = float(ld["x"])
		var dz: float = float(ld["z"])

		var dpiv: Node3D = Node3D.new()
		dpiv.name = "LowerDoor_%d" % rnum
		if wall_dir == "E":
			dpiv.position = Vector3(dx, fy, dz + 0.55)
			dpiv.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		else:
			dpiv.position = Vector3(dx - 0.55, fy, dz)
			dpiv.rotation_degrees = Vector3(0.0, 0.0, 0.0)
		_lower_floors_root.add_child(dpiv)

		var dinst: Node3D = DOOR_SCENE.instantiate() as Node3D
		dpiv.add_child(dinst)
		# Crisp brass eye-level room plaque right on every lower-floor door (101-103, 201-203, 301-303)!
		_attach_brass_door_plaque(dpiv, rnum, Vector3(0.55, 1.66, -0.068), 180.0)

		var ltrig: Interactable = Interactable.new()
		ltrig.name = "LowerDoorTrigger_%d" % rnum
		ltrig.interaction_type = "custom"
		ltrig.prompt_text = "INTERACT"
		var lcs: CollisionShape3D = CollisionShape3D.new()
		var lbox: BoxShape3D = BoxShape3D.new()
		if wall_dir == "E":
			ltrig.position = Vector3(dx - 0.16, fy + 1.25, dz)
			lbox.size = Vector3(0.45, 2.25, 1.05)
		else:
			ltrig.position = Vector3(dx, fy + 1.25, dz - 0.16)
			lbox.size = Vector3(1.05, 2.25, 0.45)
		lcs.shape = lbox
		ltrig.add_child(lcs)
		ltrig.interacted.connect(_on_lower_floor_door_interacted.bind(rnum, rfl))
		_lower_floors_root.add_child(ltrig)

	# 4) Clean Unobstructed Brass Building Signage (Reception above the 3 clocks + framed stairwell Floor Plaques — ZERO overlaps!)
	var signs: Array[Dictionary] = [
		{"txt": "SOLAMAR APARTMENTS — RECEPTION", "pos": Vector3( 1.55, -7.58, 14.56), "rot_y": 0.0, "sz": 34, "col": Color(0.22, 0.12, 0.05), "out": Color(0.96, 0.86, 0.58)},
		{"txt": "STAIRS  ▲  FLOORS 2 – 4",        "pos": Vector3(-3.75, -8.85, 14.56), "rot_y": 0.0, "sz": 30, "col": Color(0.22, 0.12, 0.05), "out": Color(0.96, 0.86, 0.58)},
		{"txt": "FLOOR 2",                        "pos": Vector3(-3.75, -5.35, 14.56), "rot_y": 0.0, "sz": 38, "col": Color(0.98, 0.86, 0.48), "out": Color(0.08, 0.05, 0.02)},
		{"txt": "FLOOR 3",                        "pos": Vector3(-3.75, -1.75, 14.56), "rot_y": 0.0, "sz": 38, "col": Color(0.86, 0.90, 0.72), "out": Color(0.08, 0.05, 0.02)},
		{"txt": "FLOOR 4",                        "pos": Vector3(-3.75,  1.85, 14.56), "rot_y": 0.0, "sz": 38, "col": Color(0.96, 0.84, 0.48), "out": Color(0.08, 0.05, 0.02)},
	]
	for sg in signs:
		var slbl: Label3D = Label3D.new()
		slbl.text = str(sg["txt"])
		slbl.font_size = int(sg["sz"])
		slbl.pixel_size = 0.0032
		slbl.shaded = false
		slbl.modulate = sg["col"] as Color
		slbl.outline_size = 4
		slbl.outline_modulate = sg["out"] as Color
		slbl.position = sg["pos"] as Vector3
		slbl.rotation_degrees = Vector3(0.0, float(sg["rot_y"]), 0.0)
		_lower_floors_root.add_child(slbl)

	# 5) Progressive Floor-by-Floor Emotional Lighting (Bright Sunny Lobby -> Golden Afternoon -> Cold Flickering Dusk -> Dark Floor 4)
	# Floor 1: Sunlit Coastal Entrance Spotlight pouring golden daylight across the lobby (balanced, zero whiteout!)
	var f1_sun: SpotLight3D = SpotLight3D.new()
	f1_sun.position = Vector3(0.0, -8.35, 25.80)
	f1_sun.rotation_degrees = Vector3(-22.0, 0.0, 0.0)
	f1_sun.light_color = Color(1.0, 0.92, 0.74)
	f1_sun.light_energy = 1.05
	f1_sun.spot_range = 14.0
	f1_sun.spot_angle = 58.0
	_lower_floors_root.add_child(f1_sun)

	var floor_lights: Array = [
		# Floor 1 — Balanced bright warm coastal reception (rich sunlit Mediterranean warmth, never washed out!)
		[Vector3( 0.00, -7.70, 22.50), Color(1.00, 0.91, 0.72), 0.76, 12.0],
		[Vector3( 2.20, -7.70, 17.50), Color(1.00, 0.89, 0.68), 0.72, 11.5],
		[Vector3( 4.20, -7.70, 22.50), Color(1.00, 0.91, 0.72), 0.66, 11.0],
		[Vector3( 2.65, -9.20, 18.45), Color(1.00, 0.85, 0.54), 0.72,  5.5], # Reception desk lamp glow
		[Vector3(-3.75, -8.10, 21.60), Color(1.00, 0.92, 0.74), 0.78, 10.5], # F1 sunny stairwell window bounce
		# Floor 2 — Quieter fading golden-amber late afternoon
		[Vector3( 0.40, -4.15, 18.00), Color(0.95, 0.76, 0.50), 0.72,  8.8],
		[Vector3( 3.80, -4.15, 18.00), Color(0.93, 0.74, 0.48), 0.66,  8.5],
		[Vector3(-3.75, -4.55, 21.60), Color(0.95, 0.72, 0.44), 0.72,  9.0], # F2 amber afternoon stairwell light
		# Floor 3 — Cold, lonely greenish-slate twilight (plus flickering lamp below!)
		[Vector3( 0.40, -0.55, 18.00), Color(0.76, 0.84, 0.72), 0.46,  7.5],
		[Vector3(-3.75, -1.00, 21.60), Color(0.56, 0.66, 0.82), 0.50,  8.0], # F3 cold dusk stairwell light
		# Floor 4 Top Landing — Dim brooding transition into Floor 4 corridor
		[Vector3(-1.80,  2.72, 15.40), Color(0.86, 0.78, 0.56), 0.46,  7.0],
	]
	for fl in floor_lights:
		var ol: OmniLight3D = OmniLight3D.new()
		ol.position = fl[0] as Vector3
		ol.light_color = fl[1] as Color
		ol.light_energy = float(fl[2])
		ol.omni_range = float(fl[3])
		_lower_floors_root.add_child(ol)

	_f3_flicker_light = OmniLight3D.new()
	_f3_flicker_light.name = "Floor3FlickerLight"
	_f3_flicker_light.position = Vector3(3.80, -0.55, 18.00)
	_f3_flicker_light.light_color = Color(0.74, 0.82, 0.68)
	_f3_flicker_light.light_energy = 0.46
	_f3_flicker_light.omni_range = 7.2
	_lower_floors_root.add_child(_f3_flicker_light)

func _on_lower_floor_door_interacted(_actor: Node, room_num: int, floor_idx: int) -> void:
	AudioManager.play_sfx("sfx_door_locked", -4.0)
	if floor_idx == 1:
		GameState.show_status("Room %d is locked for the off-season." % room_num)
	elif floor_idx == 2:
		GameState.show_status("Room %d is deadbolted. Dust sits thick across the brass handle." % room_num)
	else:
		GameState.show_status("Room %d won't budge. Something smells faintly of damp carpet behind it." % room_num)

func _attach_brass_door_plaque(parent: Node3D, room_num: int, pos: Vector3, rot_y_deg: float) -> Node3D:
	# Authentic 1999 dark-bronze hotel room nameplate with brass border & bright legible gold numerals!
	var holder: Node3D = Node3D.new()
	holder.name = "BrassPlaque_%d" % room_num
	holder.position = pos
	holder.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	parent.add_child(holder)

	var rim_mi: MeshInstance3D = MeshInstance3D.new()
	var rim_bm: BoxMesh = BoxMesh.new()
	rim_bm.size = Vector3(0.28, 0.125, 0.012)
	var rim_mat: StandardMaterial3D = StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.84, 0.66, 0.28)
	rim_mat.metallic = 0.82
	rim_mat.roughness = 0.30
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(0.42, 0.32, 0.12)
	rim_mat.emission_energy_multiplier = 0.35
	rim_bm.material = rim_mat
	rim_mi.mesh = rim_bm
	holder.add_child(rim_mi)

	var face_mi: MeshInstance3D = MeshInstance3D.new()
	var face_bm: BoxMesh = BoxMesh.new()
	face_bm.size = Vector3(0.245, 0.095, 0.015)
	var face_mat: StandardMaterial3D = StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.11, 0.07, 0.03)
	face_mat.roughness = 0.55
	face_bm.material = face_mat
	face_mi.mesh = face_bm
	holder.add_child(face_mi)

	var lbl: Label3D = Label3D.new()
	lbl.text = str(room_num)
	lbl.font_size = 46
	lbl.pixel_size = 0.0024
	lbl.shaded = false
	lbl.modulate = Color(1.0, 0.88, 0.48)
	lbl.outline_size = 5
	lbl.outline_modulate = Color(0.08, 0.05, 0.02)
	lbl.position = Vector3(0.0, 0.0, 0.012)
	holder.add_child(lbl)
	return holder

func _build_all_eight_doors() -> void:
	_hallway_door_groups.clear()
	for spec in ROOM_SPECS:
		var room_num: int = int(spec["num"])
		var side: int = int(spec["side"])
		var dz: float = float(spec["z"])
		var is_chosen: bool = (room_num == GameState.chosen_room)
		var is_openable_room: bool = (room_num != 402 and not is_chosen)
		var grp: Array[Node] = []
		_hallway_door_groups[room_num] = grp

		var pivot: Node3D = Node3D.new()
		pivot.name = "DoorPivot_%d" % room_num
		if side == -1:
			pivot.position = Vector3(-1.90, 0.0, dz - 0.55)
			pivot.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		else:
			pivot.position = Vector3(1.90, 0.0, dz + 0.55)
			pivot.rotation_degrees = Vector3(0.0, 90.0, 0.0)
		doors_container.add_child(pivot)
		grp.append(pivot)

		var door_inst: Node3D = DOOR_SCENE.instantiate() as Node3D
		door_inst.name = "DoorMesh_%d" % room_num
		pivot.add_child(door_inst)

		# Single crisp eye-level gleaming brass room number plaque right on the hallway face of EVERY Floor 4 door (401-407)!
		_attach_brass_door_plaque(pivot, room_num, Vector3(0.55, 1.66, -0.068), 180.0)

		var trig: Interactable = Interactable.new()
		trig.name = "DoorTrigger_%d" % room_num
		trig.interaction_type = "apt_room_door"
		trig.position = Vector3(float(side) * 1.76, 1.25, dz)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(0.45, 2.25, 1.05)
		cs.shape = box
		trig.add_child(cs)
		doors_container.add_child(trig)
		grp.append(trig)

		if is_chosen:
			_chosen_door_pivot = pivot
			_chosen_door_spec = spec
			_chosen_door_interact = trig
			_chosen_door_target_rot = -188.0 if side == -1 else -8.0
			trig.prompt_text = "INTERACT"
			trig.interacted.connect(_on_chosen_door_interacted)

			_chosen_padlock_mesh = PADLOCK_SCENE.instantiate() as Node3D
			_chosen_padlock_mesh.name = "DoorPadlockMesh"
			_chosen_padlock_mesh.scale = Vector3(1.45, 1.45, 1.45)
			_chosen_padlock_mesh.position = Vector3(float(side) * 1.80, 1.06, dz + (0.36 if side == -1 else -0.36))
			_chosen_padlock_mesh.rotation_degrees = Vector3(0.0, 90.0 if side == -1 else -90.0, 0.0)
			doors_container.add_child(_chosen_padlock_mesh)

			var glow_strip: MeshInstance3D = MeshInstance3D.new()
			var qm: BoxMesh = BoxMesh.new()
			qm.size = Vector3(0.06, 0.018, 1.02)
			var gm: StandardMaterial3D = StandardMaterial3D.new()
			gm.albedo_color = Color(0.86, 0.92, 0.54)
			gm.emission_enabled = true
			gm.emission = Color(0.88, 0.94, 0.50)
			gm.emission_energy_multiplier = 2.9
			qm.material = gm
			glow_strip.mesh = qm
			glow_strip.position = Vector3(float(side) * 1.88, 0.010, dz)
			doors_container.add_child(glow_strip)

			var clue_light: OmniLight3D = OmniLight3D.new()
			clue_light.position = Vector3(float(side) * 1.54, 0.16, dz)
			clue_light.light_color = Color(0.86, 0.92, 0.50)
			clue_light.light_energy = 0.62
			clue_light.omni_range = 3.2
			doors_container.add_child(clue_light)

			var hum_path: String = "res://assets/audio/backrooms_hum.wav"
			if ResourceLoader.exists(hum_path):
				var wav: AudioStreamWAV = load(hum_path) as AudioStreamWAV
				if wav != null:
					wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
					wav.loop_begin = 0
					var ch: int = 2 if wav.stereo else 1
					wav.loop_end = int(float(wav.data.size()) / float(2 * ch))
				var clue_audio: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
				clue_audio.stream = wav
				clue_audio.position = Vector3(float(side) * 2.05, 1.1, dz)
				clue_audio.volume_db = -10.5
				clue_audio.max_distance = 5.4
				clue_audio.unit_size = 2.0
				clue_audio.autoplay = true
				doors_container.add_child(clue_audio)
		elif room_num == 402:
			# Hospital ICU 402 Echo!
			trig.prompt_text = "INTERACT"
			trig.interacted.connect(_on_room_402_interacted)

			var icu_light: OmniLight3D = OmniLight3D.new()
			icu_light.position = Vector3(float(side) * 1.56, 1.35, dz)
			icu_light.light_color = Color(0.22, 0.86, 0.62)
			icu_light.light_energy = 0.28
			icu_light.omni_range = 2.4
			doors_container.add_child(icu_light)
			grp.append(icu_light)

			var hosp_wav_path: String = "res://assets/audio/hospital_ambience.wav"
			if ResourceLoader.exists(hosp_wav_path):
				var hwav: AudioStreamWAV = load(hosp_wav_path) as AudioStreamWAV
				if hwav != null:
					hwav.loop_mode = AudioStreamWAV.LOOP_FORWARD
					hwav.loop_begin = 0
					var ch_h: int = 2 if hwav.stereo else 1
					hwav.loop_end = int(float(hwav.data.size()) / float(2 * ch_h))
				var icu_aud: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
				icu_aud.stream = hwav
				icu_aud.position = Vector3(float(side) * 2.10, 1.35, dz)
				icu_aud.volume_db = -14.5
				icu_aud.max_distance = 4.2
				icu_aud.unit_size = 1.4
				icu_aud.autoplay = true
				doors_container.add_child(icu_aud)
				grp.append(icu_aud)

			var back_body_402: StaticBody3D = StaticBody3D.new()
			back_body_402.collision_layer = 1
			back_body_402.collision_mask = 0
			back_body_402.position = Vector3(float(side) * 2.12, 1.20, dz)
			var bcs_402: CollisionShape3D = CollisionShape3D.new()
			var bbox_402: BoxShape3D = BoxShape3D.new()
			bbox_402.size = Vector3(0.24, 2.40, 1.22)
			bcs_402.shape = bbox_402
			back_body_402.add_child(bcs_402)
			doors_container.add_child(back_body_402)
			grp.append(back_body_402)
		elif is_openable_room:
			# 401 & 403 open freely; the 3 clue-digit rooms stay LOCKED until you get the 4th-Floor Master Key from 403's drawer!
			trig.prompt_text = "INTERACT"
			var target_rot: float = -188.0 if side == -1 else -8.0
			var door_rec: Dictionary = {"pivot": pivot, "target": target_rot, "opened": false, "trig": trig, "num": room_num}
			_swing_doors.append(door_rec)
			trig.interacted.connect(_on_openable_room_door_interacted.bind(door_rec))

			if room_num == 401 or room_num == 403:
				var warm_slit: OmniLight3D = OmniLight3D.new()
				warm_slit.position = Vector3(float(side) * 1.60, 0.15, dz)
				warm_slit.light_color = Color(1.0, 0.80, 0.46)
				warm_slit.light_energy = 0.24
				warm_slit.omni_range = 2.0
				doors_container.add_child(warm_slit)
				grp.append(warm_slit)

func _add_room_colliders(mount: Node3D, depth: float, width: float = 4.70) -> void:
	# Rock-solid floor & perimeter wall StaticBody3D colliders for all custom Blender hotel suites!
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "RoomSolidColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	mount.add_child(body)

	var shapes: Array[Dictionary] = [
		{"pos": Vector3(0.0, -0.10, -depth * 0.5), "sz": Vector3(width + 0.4, 0.20, depth + 0.4)}, # Floor
		{"pos": Vector3(-width * 0.5 - 0.10, 1.45, -depth * 0.5), "sz": Vector3(0.20, 2.9, depth + 0.3)}, # Left wall
		{"pos": Vector3( width * 0.5 + 0.10, 1.45, -depth * 0.5), "sz": Vector3(0.20, 2.9, depth + 0.3)}, # Right wall
		{"pos": Vector3(0.0, 1.45, -depth - 0.10), "sz": Vector3(width + 0.4, 2.9, 0.20)}, # Far window wall
		{"pos": Vector3(-1.47, 1.45, 0.0), "sz": Vector3(1.74, 2.9, 0.18)}, # Front wall left of doorway
		{"pos": Vector3( 1.47, 1.45, 0.0), "sz": Vector3(1.74, 2.9, 0.18)}, # Front wall right of doorway
	]
	for sp in shapes:
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = sp["sz"] as Vector3
		cs.shape = bx
		cs.position = sp["pos"] as Vector3
		body.add_child(cs)

func _add_window_god_rays(mount: Node3D, win_z: float, ray_col: Color, ray_alpha: float = 0.16, target_offset_z: float = 1.45) -> void:
	# Translucent slanted Venetian-blind god-ray shafts + delicate floating dust motes pouring from the room window!
	var gr_sh: Shader = load("res://shaders/god_ray.gdshader") as Shader
	if gr_sh != null:
		var gmat: ShaderMaterial = ShaderMaterial.new()
		gmat.shader = gr_sh
		gmat.set_shader_parameter("ray_color", ray_col)
		gmat.set_shader_parameter("ray_alpha", clampf(ray_alpha, 0.08, 0.22))
		gmat.set_shader_parameter("blind_stripes", 8.0)

		for layer_i in range(2):
			var ray_m: MeshInstance3D = MeshInstance3D.new()
			ray_m.name = "WindowGodRay_%d" % layer_i
			var qm: QuadMesh = QuadMesh.new()
			qm.size = Vector2(1.42, 2.65)
			ray_m.mesh = qm
			ray_m.material_override = gmat
			ray_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var z_shift: float = float(layer_i) * 0.22
			ray_m.position = Vector3(0.0, 1.28, win_z + target_offset_z * 0.52 + z_shift)
			ray_m.rotation_degrees = Vector3(-52.0, 0.0, 0.0)
			mount.add_child(ray_m)

	# Delicate 2.5cm floating dust motes drifting lazily through the window sunbeam!
	var dust: CPUParticles3D = CPUParticles3D.new()
	dust.name = "WindowDustMotes"
	dust.position = Vector3(0.0, 1.25, win_z + target_offset_z * 0.58)
	dust.amount = 28
	dust.lifetime = 4.2
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(0.72, 0.62, 0.80)
	dust.direction = Vector3(0.0, -0.35, 0.25)
	dust.spread = 45.0
	dust.gravity = Vector3(0.0, -0.02, 0.0)
	dust.initial_velocity_min = 0.04
	dust.initial_velocity_max = 0.11
	dust.scale_amount_min = 0.65
	dust.scale_amount_max = 1.25
	var dqm: QuadMesh = QuadMesh.new()
	dqm.size = Vector2(0.024, 0.024)
	var dmat: StandardMaterial3D = StandardMaterial3D.new()
	dmat.albedo_color = Color(ray_col.r, ray_col.g, ray_col.b, 0.58)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dmat.billboard_keep_scale = true
	dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dqm.material = dmat
	dust.mesh = dqm
	mount.add_child(dust)

func _mount_puzzle_room_401() -> void:
	_room401_mount = Node3D.new()
	_room401_mount.name = "Room401Mount"
	_room401_mount.position = Vector3(-1.90, 0.0, 7.5)
	_room401_mount.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(_room401_mount)

	var r401: Node3D = ROOM_401_SCENE.instantiate() as Node3D
	r401.name = "HotelRoom401"
	_room401_mount.add_child(r401)
	_add_room_colliders(_room401_mount, 5.15)

	var lamp_l: OmniLight3D = OmniLight3D.new()
	lamp_l.position = Vector3(1.88, 1.16, -1.92)
	lamp_l.light_color = Color(1.0, 0.78, 0.44)
	lamp_l.light_energy = 1.05
	lamp_l.omni_range = 5.4
	_room401_mount.add_child(lamp_l)

	var win_l: SpotLight3D = SpotLight3D.new()
	win_l.position = Vector3(0.0, 2.05, -4.92)
	win_l.rotation_degrees = Vector3(-44.0, 180.0, 0.0)
	win_l.light_color = Color(0.68, 0.78, 0.96)
	win_l.light_energy = 1.45
	win_l.spot_range = 6.5
	win_l.spot_angle = 44.0
	_room401_mount.add_child(win_l)
	_add_window_god_rays(_room401_mount, -5.05, Color(0.70, 0.82, 0.98), 0.16, 1.75)

	_drawer_key_trigger = Interactable.new()
	_drawer_key_trigger.name = "Room403DeskKeyPickup"
	_drawer_key_trigger.interaction_type = "custom"
	_drawer_key_trigger.prompt_text = "Take Room 403 Desk Key"
	_drawer_key_trigger.position = Vector3(1.94, 0.64, -1.78)
	_drawer_key_visual = ITEM_KEY_SCENE.instantiate() as Node3D
	_drawer_key_visual.scale = Vector3(1.15, 1.15, 1.15)
	_drawer_key_visual.rotation_degrees = Vector3(0.0, 28.0, 0.0)
	_drawer_key_trigger.add_child(_drawer_key_visual)
	var kcs: CollisionShape3D = CollisionShape3D.new()
	var kbox: BoxShape3D = BoxShape3D.new()
	kbox.size = Vector3(0.52, 0.45, 0.52)
	kcs.shape = kbox
	_drawer_key_trigger.add_child(kcs)
	_drawer_key_trigger.interacted.connect(_on_drawer_key_picked_up)
	_room401_mount.add_child(_drawer_key_trigger)

	if GameState.has_drawer_key:
		_drawer_key_trigger.visible = false
		_drawer_key_trigger.enabled = false
		_drawer_key_trigger.collision_layer = 0

	var note401: Interactable = _make_paper_note("Note401", "note_401", "Read Scratched Note", Vector3(2.04, 0.64, -2.06), -14.0)
	_room401_mount.add_child(note401)

func _mount_puzzle_room_403() -> void:
	_room403_mount = Node3D.new()
	_room403_mount.name = "Room403Mount"
	_room403_mount.position = Vector3(-1.90, 0.0, 2.5)
	_room403_mount.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(_room403_mount)

	var r403: Node3D = ROOM_403_SCENE.instantiate() as Node3D
	r403.name = "HotelRoom403"
	_room403_mount.add_child(r403)
	_add_room_colliders(_room403_mount, 5.15)
	var wb403: MeshInstance3D = _find_mesh_by_prefix(r403, "R403_WinBacking")
	if wb403 != null:
		var wb_mat: StandardMaterial3D = StandardMaterial3D.new()
		wb_mat.albedo_color = Color(0.68, 0.56, 0.38)
		wb_mat.emission_enabled = true
		wb_mat.emission = Color(0.88, 0.68, 0.40)
		wb_mat.emission_energy_multiplier = 0.65
		wb403.material_override = wb_mat

	# Warm golden-amber desk lamp + dramatic slanted volumetric god-ray shaft pouring through blinds straight onto the locked desk drawer!
	var desk_l: OmniLight3D = OmniLight3D.new()
	desk_l.position = Vector3(-0.48, 1.24, -4.55)
	desk_l.light_color = Color(1.0, 0.78, 0.44)
	desk_l.light_energy = 1.20
	desk_l.omni_range = 5.8
	_room403_mount.add_child(desk_l)

	var drawer_spot: SpotLight3D = SpotLight3D.new()
	drawer_spot.position = Vector3(0.0, 2.15, -4.96)
	drawer_spot.rotation_degrees = Vector3(-62.0, 180.0, 0.0)
	drawer_spot.light_color = Color(1.0, 0.84, 0.56)
	drawer_spot.light_energy = 1.65
	drawer_spot.spot_range = 6.2
	drawer_spot.spot_angle = 36.0
	_room403_mount.add_child(drawer_spot)
	_add_window_god_rays(_room403_mount, -5.05, Color(1.0, 0.82, 0.50), 0.18, 1.25)

	_desk_drawer_node = DESK_DRAWER_SCENE.instantiate() as Node3D
	_desk_drawer_node.name = "SlidingDeskDrawer"
	_desk_drawer_node.position = Vector3(0.0, 0.0, -4.72)
	_room403_mount.add_child(_desk_drawer_node)

	# Physical brass 4th-Floor Master Key resting inside the drawer right beside the faded guest slip!
	_master_key_visual = ITEM_KEY_SCENE.instantiate() as Node3D
	_master_key_visual.name = "MasterKeyInDrawer"
	_master_key_visual.position = Vector3(0.18, 0.62, 0.18)
	_master_key_visual.rotation_degrees = Vector3(0.0, 42.0, 0.0)
	_master_key_visual.scale = Vector3(0.95, 0.95, 0.95)
	_master_key_visual.visible = not GameState.has_master_key
	_desk_drawer_node.add_child(_master_key_visual)

	# Apply realistic blood-stained hotel parchment texture onto the physical drawer note!
	var drw_paper: MeshInstance3D = _find_mesh_by_prefix(_desk_drawer_node, "DeskDrawerNotePaper")
	if drw_paper != null:
		var bmat: StandardMaterial3D = StandardMaterial3D.new()
		bmat.albedo_texture = load("res://assets/textures/note_paper_bloodied.png") as Texture2D
		bmat.albedo_color = Color(1.0, 0.98, 0.96)
		bmat.emission_enabled = true
		bmat.emission = Color(0.55, 0.44, 0.34)
		bmat.emission_energy_multiplier = 0.25
		drw_paper.material_override = bmat

	_desk_drawer_trigger = Interactable.new()
	_desk_drawer_trigger.name = "LockedDeskDrawerTrigger"
	_desk_drawer_trigger.interaction_type = "custom"
	_desk_drawer_trigger.prompt_text = "Try Locked Desk Drawer"
	_desk_drawer_trigger.position = Vector3(0.0, 0.65, -4.32)
	var dcs: CollisionShape3D = CollisionShape3D.new()
	var dbox: BoxShape3D = BoxShape3D.new()
	dbox.size = Vector3(0.82, 0.48, 0.48)
	dcs.shape = dbox
	_desk_drawer_trigger.add_child(dcs)
	_desk_drawer_trigger.interacted.connect(_on_desk_drawer_interacted)
	_room403_mount.add_child(_desk_drawer_trigger)

	_note403_trigger = Interactable.new()
	_note403_trigger.name = "Note403DrawerCode"
	_note403_trigger.interaction_type = "note"
	_note403_trigger.note_id = "note_403"
	_note403_trigger.prompt_text = "Read Faded Guest Slip"
	_note403_trigger.position = Vector3(0.02, 0.62, -4.08)
	_note403_trigger.enabled = false
	var n4cs: CollisionShape3D = CollisionShape3D.new()
	var n4box: BoxShape3D = BoxShape3D.new()
	n4box.size = Vector3(0.68, 0.48, 0.56)
	n4cs.shape = n4box
	_note403_trigger.add_child(n4cs)
	_room403_mount.add_child(_note403_trigger)
	_note403_trigger.collision_layer = 0

func _mount_three_clue_rooms() -> void:
	# Mount 3 DISTINCT, HAND-CRAFTED SILENT HILL HOTEL SUITES behind the 3 non-stairs rooms among [404..407]!
	# ZERO goofy blood! ZERO floating 3D numbers!
	# Every clue digit is baked physically onto a real 1999 object texture:
	#   Slot I   -> Fogged Vanity Mirror      (hotel_room_clue_mirror.glb   -> ClueMirrorGlass)
	#   Slot II  -> August 1999 Wall Calendar (hotel_room_clue_calendar.glb -> ClueCalendarPaper)
	#   Slot III -> Slashed Coastal Painting  (hotel_room_clue_painting.glb -> CluePaintingCanvas)
	var suite_configs: Array[Dictionary] = [
		{
			"scene": ROOM_CLUE_MIRROR_SCENE,
			"mesh_name": "ClueMirrorGlass",
			"tex_prefix": "res://assets/textures/clues/mirror_",
			"label": "Fogged Mirror",
			"trig_pos": Vector3(1.85, 1.48, -2.45),
			"clue_light_pos": Vector3(1.85, 2.02, -2.45),
			"clue_light_col": Color(0.76, 0.88, 0.82),
			"clue_light_energy": 0.68,
			"lamp_pos": Vector3(-1.82, 1.15, -1.90),
			"lamp_col": Color(1.0, 0.78, 0.46),
			"ray_col": Color(0.56, 0.72, 0.86),
			"roughness": 0.76,
		},
		{
			"scene": ROOM_CLUE_CALENDAR_SCENE,
			"mesh_name": "ClueCalendarPaper",
			"tex_prefix": "res://assets/textures/clues/calendar_",
			"label": "August Calendar",
			"trig_pos": Vector3(-1.85, 1.54, -2.55),
			"clue_light_pos": Vector3(-1.72, 1.38, -2.18),
			"clue_light_col": Color(1.0, 0.84, 0.54),
			"clue_light_energy": 1.35,
			"lamp_pos": Vector3(1.82, 1.15, -1.80),
			"lamp_col": Color(0.95, 0.72, 0.42),
			"ray_col": Color(0.82, 0.68, 0.50),
			"roughness": 0.88,
		},
		{
			"scene": ROOM_CLUE_PAINTING_SCENE,
			"mesh_name": "CluePaintingCanvas",
			"tex_prefix": "res://assets/textures/clues/painting_",
			"label": "Slashed Painting",
			"trig_pos": Vector3(1.85, 1.54, -2.95),
			"clue_light_pos": Vector3(1.88, 2.02, -2.95),
			"clue_light_col": Color(0.94, 0.84, 0.60),
			"clue_light_energy": 1.25,
			"lamp_pos": Vector3(-1.82, 1.15, -0.95),
			"lamp_col": Color(0.86, 0.70, 0.48),
			"ray_col": Color(0.54, 0.66, 0.90),
			"roughness": 0.82,
		},
	]

	for slot_idx in range(mini(GameState.blood_rooms.size(), suite_configs.size())):
		var room_num: int = GameState.blood_rooms[slot_idx]
		var spec: Dictionary = _get_room_spec(room_num)
		if spec.is_empty():
			continue
		var side: int = int(spec["side"])
		var dz: float = float(spec["z"])
		var digit_char: String = GameState.padlock_code.substr(slot_idx, 1)
		var cfg: Dictionary = suite_configs[slot_idx]

		var mount: Node3D = Node3D.new()
		mount.name = "BloodRoomMount_%d" % room_num
		mount.position = Vector3(float(side) * 1.90, 0.0, dz)
		mount.rotation_degrees = Vector3(0.0, 90.0 if side == -1 else -90.0, 0.0)
		add_child(mount)
		_blood_room_mounts[room_num] = mount

		var suite_scn: PackedScene = cfg["scene"] as PackedScene
		var suite_inst: Node3D = suite_scn.instantiate() as Node3D
		suite_inst.name = "ClueSuite_%d" % room_num
		mount.add_child(suite_inst)
		_add_room_colliders(mount, 4.95)

		# Apply the real baked Silent Hill digit texture directly onto the 3D Mirror / Calendar / Painting mesh!
		var clue_mesh: MeshInstance3D = _find_mesh_by_prefix(suite_inst, str(cfg["mesh_name"]))
		if clue_mesh != null:
			var tex_path: String = str(cfg["tex_prefix"]) + digit_char + ".png"
			var ctex: Texture2D = load(tex_path) as Texture2D
			if ctex != null:
				var cmat: StandardMaterial3D = StandardMaterial3D.new()
				cmat.albedo_texture = ctex
				cmat.albedo_color = Color(0.96, 0.96, 0.96)
				cmat.roughness = float(cfg["roughness"])
				cmat.emission_enabled = true
				cmat.emission_texture = ctex
				cmat.emission_energy_multiplier = 0.22
				clue_mesh.material_override = cmat

		# Moody Silent Hill chiaroscuro lighting: subtle bedside lamp + focused sconce over clue + slanted window god-ray!
		var bed_lamp: OmniLight3D = OmniLight3D.new()
		bed_lamp.position = cfg["lamp_pos"] as Vector3
		bed_lamp.light_color = cfg["lamp_col"] as Color
		bed_lamp.light_energy = 0.58
		bed_lamp.omni_range = 4.8
		mount.add_child(bed_lamp)

		var clue_light: OmniLight3D = OmniLight3D.new()
		clue_light.position = cfg["clue_light_pos"] as Vector3
		clue_light.light_color = cfg["clue_light_col"] as Color
		clue_light.light_energy = float(cfg["clue_light_energy"])
		clue_light.omni_range = 3.6
		mount.add_child(clue_light)

		_add_window_god_rays(mount, -4.85, cfg["ray_col"] as Color, 0.16, 1.55)

		# Minimalist non-spoiler interaction trigger (player reads the digit directly off the 3D prop!)
		var btrig: Interactable = Interactable.new()
		btrig.name = "ClueTrigger_%d" % room_num
		btrig.interaction_type = "custom"
		btrig.prompt_text = "INTERACT"
		btrig.position = cfg["trig_pos"] as Vector3
		var bcs: CollisionShape3D = CollisionShape3D.new()
		var bbox: BoxShape3D = BoxShape3D.new()
		bbox.size = Vector3(1.15, 1.45, 1.15)
		bcs.shape = bbox
		btrig.add_child(bcs)
		btrig.interacted.connect(_on_blood_digit_discovered.bind(slot_idx, room_num))
		mount.add_child(btrig)

func _on_blood_digit_discovered(_actor: Node, slot_idx: int, room_num: int) -> void:
	AudioManager.play_sfx("sfx_paper_open", -8.0, 0.90, 0.96)
	_inspected_clue_rooms[room_num] = true
	if slot_idx == 0:
		GameState.show_status("Cold condensation clings to the vanity mirror. Something was traced in the steam.")
	elif slot_idx == 1:
		GameState.show_status("August 1999. Almost every single day has been crossed out.")
	else:
		GameState.show_status("Someone carved straight through the old seascape canvas.")

	# Once all 3 digit rooms have been inspected, arm the Silent Hill vanishing-doors hallway shift!
	if not _hallway_doors_vanished and _inspected_clue_rooms.size() >= GameState.blood_rooms.size():
		_hallway_vanish_armed = true

func _trigger_hallway_doors_vanish() -> void:
	if _hallway_doors_vanished:
		return
	_hallway_doors_vanished = true
	_hallway_vanish_armed = false

	var seal_mat: StandardMaterial3D = StandardMaterial3D.new()
	var wtex: Texture2D = load("res://assets/textures/hall_wallpaper.png") as Texture2D
	if wtex != null:
		seal_mat.albedo_texture = wtex
		seal_mat.uv1_triplanar = true
		seal_mat.uv1_world_triplanar = true
		seal_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	seal_mat.albedo_color = Color(1.0, 1.0, 1.0)
	seal_mat.roughness = 0.90

	var seal_body: StaticBody3D = StaticBody3D.new()
	seal_body.name = "VanishedDoorsSeals"
	seal_body.collision_layer = 1
	seal_body.collision_mask = 0
	doors_container.add_child(seal_body)

	for spec in ROOM_SPECS:
		var rnum: int = int(spec["num"])
		if rnum == GameState.chosen_room:
			continue
		var side: int = int(spec["side"])
		var dz: float = float(spec["z"])

		# Hide and disable EVERY visual, plaque, trigger, light, and audio node of this door!
		if _hallway_door_groups.has(rnum):
			var grp: Array = _hallway_door_groups[rnum] as Array
			for n in grp:
				if n is Node3D:
					(n as Node3D).visible = false
				if n is Interactable:
					(n as Interactable).enabled = false
					(n as Interactable).collision_layer = 0
				if n is AudioStreamPlayer3D:
					(n as AudioStreamPlayer3D).stop()
				if n is CollisionObject3D:
					(n as CollisionObject3D).collision_layer = 0
					(n as CollisionObject3D).collision_mask = 0

		# Seamlessly cover the empty doorway & dark wooden trim flush with continuous hallway wallpaper!
		var patch: MeshInstance3D = MeshInstance3D.new()
		patch.name = "WallpaperSeal_%d" % rnum
		var pbm: BoxMesh = BoxMesh.new()
		pbm.size = Vector3(0.18, 2.58, 1.48)
		pbm.material = seal_mat
		patch.mesh = pbm
		patch.position = Vector3(float(side) * 1.94, 1.29, dz)
		doors_container.add_child(patch)

		var scs: CollisionShape3D = CollisionShape3D.new()
		var sbx: BoxShape3D = BoxShape3D.new()
		sbx.size = Vector3(0.24, 2.50, 1.38)
		scs.shape = sbx
		scs.position = Vector3(float(side) * 1.92, 1.25, dz)
		seal_body.add_child(scs)

	GameState.set_dread_level(0.46)
	AudioManager.play_sfx("sfx_door_locked", -1.5, 0.46, 0.52)
	GameState.show_status("The other doors are gone...")

func _get_room_spec(room_num: int) -> Dictionary:
	for sp in ROOM_SPECS:
		if int(sp["num"]) == room_num:
			return sp
	return {}

func _make_paper_note(node_name: String, nid: String, prompt: String, pos: Vector3, rot_y_deg: float) -> Interactable:
	var note_i: Interactable = Interactable.new()
	note_i.name = node_name
	note_i.interaction_type = "note"
	note_i.note_id = nid
	note_i.prompt_text = prompt
	note_i.position = pos

	var nm: MeshInstance3D = MeshInstance3D.new()
	var pm: BoxMesh = BoxMesh.new()
	pm.size = Vector3(0.24, 0.012, 0.30)
	var pmat: StandardMaterial3D = StandardMaterial3D.new()
	pmat.albedo_texture = load("res://assets/textures/note_paper.png") as Texture2D
	pmat.albedo_color = Color(0.98, 0.96, 0.86)
	pmat.emission_enabled = true
	pmat.emission = Color(0.96, 0.92, 0.68)
	pmat.emission_energy_multiplier = 0.55
	pm.material = pmat
	nm.mesh = pm
	nm.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	note_i.add_child(nm)

	var ncs: CollisionShape3D = CollisionShape3D.new()
	var nbox: BoxShape3D = BoxShape3D.new()
	nbox.size = Vector3(0.56, 0.45, 0.56)
	ncs.shape = nbox
	note_i.add_child(ncs)
	return note_i

func _mount_random_stairway_and_backrooms() -> void:
	if _chosen_door_spec.is_empty():
		return
	var side: int = int(_chosen_door_spec["side"])
	var dz: float = float(_chosen_door_spec["z"])

	chosen_mount.position = Vector3(float(side) * 1.90, 0.0, dz)
	chosen_mount.rotation_degrees = Vector3(0.0, 90.0 if side == -1 else -90.0, 0.0)

	var sb: Node3D = STAIRS_BACKROOMS_SCENE.instantiate() as Node3D
	sb.name = "StairwayAndBackrooms"
	chosen_mount.add_child(sb)

	_broken_tube_mesh = _find_mesh_by_prefix(sb, "BrokenFloorTube")
	if _broken_tube_mesh != null:
		_broken_tube_mat = StandardMaterial3D.new()
		_broken_tube_mat.albedo_color = Color(0.95, 1.0, 0.80)
		_broken_tube_mat.emission_enabled = true
		_broken_tube_mat.emission = Color(0.92, 1.0, 0.72)
		_broken_tube_mat.emission_energy_multiplier = 4.5
		_broken_tube_mesh.material_override = _broken_tube_mat

	var top_l: OmniLight3D = OmniLight3D.new()
	top_l.position = Vector3(0.0, 2.35, -3.4)
	top_l.light_color = Color(0.94, 0.88, 0.66)
	top_l.light_energy = 1.25
	top_l.omni_range = 12.0
	chosen_mount.add_child(top_l)

	for bi in range(1, 6):
		var bt: float = float(bi) / 6.0
		var bz: float = lerpf(-1.80, -43.80, bt)
		var by: float = lerpf(0.0, -21.00, bt) + 2.55
		var l: OmniLight3D = OmniLight3D.new()
		l.position = Vector3(0.0, by, bz)
		l.light_color = Color(0.92, 0.86, 0.62).lerp(Color(0.76, 0.88, 0.44), bt)
		l.light_energy = lerpf(1.15, 0.65, bt)
		l.omni_range = 12.0
		chosen_mount.add_child(l)

	var bot_l: OmniLight3D = OmniLight3D.new()
	bot_l.position = Vector3(0.0, -18.85, -45.5)
	bot_l.light_color = Color(0.82, 0.86, 0.45)
	bot_l.light_energy = 0.55
	bot_l.omni_range = 8.5
	chosen_mount.add_child(bot_l)

	var eerie_corridor_lights: Array = [
		[Vector3( 0.0, -18.55, -50.2), 0.72, 8.5],
		[Vector3(-6.8, -18.55, -58.5), 1.35, 11.5],
		[Vector3( 7.2, -18.55, -61.5), 1.30, 11.5],
		[Vector3(-3.0, -18.55, -71.0), 1.15, 12.0],
		[Vector3( 3.2, -18.65, -67.0), 0.85, 10.5],
	]
	for spec_l in eerie_corridor_lights:
		var bl: OmniLight3D = OmniLight3D.new()
		bl.position = spec_l[0] as Vector3
		bl.light_color = Color(0.92, 0.92, 0.52)
		bl.light_energy = float(spec_l[1])
		bl.omni_range = float(spec_l[2])
		chosen_mount.add_child(bl)

	_broken_tube_light = OmniLight3D.new()
	_broken_tube_light.name = "BrokenTubeOmni"
	_broken_tube_light.position = Vector3(-0.78, -20.62, -58.42)
	_broken_tube_light.light_color = Color(0.92, 1.0, 0.72)
	_broken_tube_light.light_energy = 2.95
	_broken_tube_light.omni_range = 10.5
	_broken_tube_light.shadow_enabled = true
	chosen_mount.add_child(_broken_tube_light)

	var led_l: OmniLight3D = OmniLight3D.new()
	led_l.position = Vector3(-0.54, -20.14, -59.36)
	led_l.light_color = Color(0.15, 1.0, 0.28)
	led_l.light_energy = 0.25
	led_l.omni_range = 1.2
	chosen_mount.add_child(led_l)

	var buzz_path: String = "res://assets/audio/fluorescent_buzz.wav"
	if ResourceLoader.exists(buzz_path):
		var wav_b: AudioStreamWAV = load(buzz_path) as AudioStreamWAV
		if wav_b != null:
			wav_b.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav_b.loop_begin = 0
			var ch_b: int = 2 if wav_b.stereo else 1
			wav_b.loop_end = int(float(wav_b.data.size()) / float(2 * ch_b))
		var b_aud: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		b_aud.stream = wav_b
		b_aud.position = Vector3(-0.80, -20.8, -58.5)
		b_aud.volume_db = -4.5
		b_aud.max_distance = 16.0
		b_aud.unit_size = 4.0
		b_aud.autoplay = true
		chosen_mount.add_child(b_aud)

	var final_note: Interactable = _make_paper_note("FinalTwistNote", "note_final", "Read Letter on Table", Vector3(0.0, -20.20, -59.50), 7.0)
	chosen_mount.add_child(final_note)

	# Place the CRT TV inside the eerie LEFT SIDE CHAMBER (walkable doorway at z = -61.0 -> x = -6.85, z = -57.80)
	# angled directly toward the z = -61.0 doorway (rot_y = 152 deg) so ghostly blue static pours out into the main room!
	_crt_tv_node = CRT_TV_SCENE.instantiate() as Node3D
	_crt_tv_node.name = "BackroomsCRTTV"
	_crt_tv_node.position = Vector3(-6.85, -21.00, -57.80)
	_crt_tv_node.rotation_degrees = Vector3(0.0, 152.0, 0.0)
	chosen_mount.add_child(_crt_tv_node)

	_crt_screen_mesh = _find_mesh_by_prefix(_crt_tv_node, "CRTScreenMesh")

	# Subtle dim yellow Backrooms ceiling light inside the left side chamber so walls & carpet are eerily visible around the TV!
	var side_br_l: OmniLight3D = OmniLight3D.new()
	side_br_l.position = Vector3(-6.40, -18.60, -59.50)
	side_br_l.light_color = Color(0.92, 0.90, 0.52)
	side_br_l.light_energy = 0.85
	side_br_l.omni_range = 10.5
	chosen_mount.add_child(side_br_l)

	_crt_light = OmniLight3D.new()
	_crt_light.name = "CRTStaticLight"
	_crt_light.position = Vector3(-6.45, -19.65, -58.55)
	_crt_light.light_color = Color(0.68, 0.86, 1.0)
	_crt_light.light_energy = 0.0
	_crt_light.omni_range = 16.0
	_crt_light.visible = false
	chosen_mount.add_child(_crt_light)

	# Secondary eerie blue-white doorway spill light beckoning the player into the left side room!
	_crt_doorway_light = OmniLight3D.new()
	_crt_doorway_light.name = "CRTDoorwaySpillLight"
	_crt_doorway_light.position = Vector3(-4.20, -19.80, -61.00)
	_crt_doorway_light.light_color = Color(0.58, 0.80, 1.0)
	_crt_doorway_light.light_energy = 0.0
	_crt_doorway_light.omni_range = 9.5
	_crt_doorway_light.visible = false
	chosen_mount.add_child(_crt_doorway_light)

	var tv_wav_path: String = "res://assets/audio/sfx_tv_static.wav"
	if ResourceLoader.exists(tv_wav_path):
		var wav_tv: AudioStreamWAV = load(tv_wav_path) as AudioStreamWAV
		if wav_tv != null:
			wav_tv.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav_tv.loop_begin = 0
			var ch_t: int = 2 if wav_tv.stereo else 1
			wav_tv.loop_end = int(float(wav_tv.data.size()) / float(2 * ch_t))
		_crt_static_audio = AudioStreamPlayer3D.new()
		_crt_static_audio.name = "CRTStaticAudio3D"
		_crt_static_audio.stream = wav_tv
		_crt_static_audio.position = Vector3(-6.75, -19.65, -57.90)
		_crt_static_audio.volume_db = -2.0
		_crt_static_audio.max_distance = 22.0
		_crt_static_audio.unit_size = 5.5
		_crt_static_audio.autoplay = false
		chosen_mount.add_child(_crt_static_audio)

	_crt_trigger = Interactable.new()
	_crt_trigger.name = "CRTTVStaticTrigger"
	_crt_trigger.interaction_type = "custom"
	_crt_trigger.prompt_text = "INTERACT"
	_crt_trigger.position = Vector3(-6.68, -19.70, -58.05)
	_crt_trigger.enabled = false
	var tcs: CollisionShape3D = CollisionShape3D.new()
	var tbox: BoxShape3D = BoxShape3D.new()
	tbox.size = Vector3(1.15, 1.45, 1.15)
	tcs.shape = tbox
	_crt_trigger.add_child(tcs)
	_crt_trigger.interacted.connect(_on_crt_tv_interacted)
	chosen_mount.add_child(_crt_trigger)
	_crt_trigger.collision_layer = 0

func _find_mesh_by_prefix(node: Node, prefix: String) -> MeshInstance3D:
	if node is MeshInstance3D and node.name.begins_with(prefix):
		return node as MeshInstance3D
	for child in node.get_children():
		var res: MeshInstance3D = _find_mesh_by_prefix(child, prefix)
		if res != null:
			return res
	return null

func _on_room_402_interacted(_actor: Node) -> void:
	AudioManager.play_sfx("sfx_door_locked", -4.0)
	GameState.show_status("Room 402 is locked from the inside. You swear you hear a faint rhythmic beeping behind the wood...")

func _on_openable_room_door_interacted(_actor: Node, door_rec: Dictionary) -> void:
	if bool(door_rec["opened"]):
		return
	var rnum: int = int(door_rec["num"])
	if GameState.blood_rooms.has(rnum) and not GameState.has_master_key:
		AudioManager.play_sfx("sfx_door_locked", -3.5)
		GameState.show_status("Room %d is locked. Needs the 4th-Floor Master Key." % rnum)
		return
	door_rec["opened"] = true
	var trig: Interactable = door_rec["trig"] as Interactable
	var piv: Node3D = door_rec["pivot"] as Node3D
	if trig != null:
		trig.enabled = false
		trig.collision_layer = 0
	if piv != null:
		_disable_collisions_recursive(piv)
	AudioManager.play_sfx("sfx_door_creak", -3.0)
	if GameState.blood_rooms.has(rnum):
		GameState.show_status("Unlocked Room %d with the Master Key..." % rnum)
	else:
		GameState.show_status("Opened Room %d..." % rnum)

func _on_drawer_key_picked_up(_actor: Node) -> void:
	if GameState.has_drawer_key:
		return
	GameState.pickup_drawer_key()
	AudioManager.play_sfx("sfx_key_pickup", -2.5, 0.98, 1.02)
	if _drawer_key_trigger != null:
		_drawer_key_trigger.visible = false
		_drawer_key_trigger.enabled = false
		_drawer_key_trigger.collision_layer = 0
	GameState.show_status("Picked up: Room 403 Desk Key")
	AudioManager.play_voice_once("vo_06_found_drawer_key")

func _on_desk_drawer_interacted(_actor: Node) -> void:
	if _desk_drawer_opened:
		return
	if not GameState.has_drawer_key:
		AudioManager.play_sfx("sfx_door_locked", -3.5)
		GameState.show_status("Locked desk drawer. Needs a small key from another room.")
		return
	_desk_drawer_opened = true
	AudioManager.play_sfx("sfx_drawer_open", -2.5, 0.98, 1.02)
	if _desk_drawer_trigger != null:
		_desk_drawer_trigger.enabled = false
		_desk_drawer_trigger.collision_layer = 0
	if _note403_trigger != null:
		_note403_trigger.enabled = true
		_note403_trigger.collision_layer = 4
	GameState.show_status("Unlocked desk drawer. There's a blood-stained letter inside...")

func _on_chosen_door_interacted(_actor: Node) -> void:
	if _chosen_door_opened:
		return
	if not GameState.padlock_unlocked:
		AudioManager.play_sfx("sfx_padlock_click", -3.5)
		GameState.open_padlock_ui(GameState.chosen_room)
		AudioManager.play_voice_once("vo_06_padlocked_door")
		return
	_open_chosen_door()

func _on_padlock_solved() -> void:
	AudioManager.play_sfx("sfx_padlock_unlock", -2.0, 0.98, 1.02)
	if _chosen_padlock_mesh != null:
		_chosen_padlock_mesh.visible = false
	_open_chosen_door()

func _open_chosen_door() -> void:
	if _chosen_door_opened:
		return
	_chosen_door_opened = true
	if _chosen_door_interact != null:
		_chosen_door_interact.enabled = false
		_chosen_door_interact.collision_layer = 0
	if _chosen_door_pivot != null:
		_disable_collisions_recursive(_chosen_door_pivot)
	AudioManager.play_sfx("sfx_door_creak", -2.0)
	GameState.show_status("Room %d unlocked... there shouldn't be stairs here." % GameState.chosen_room)
	AudioManager.play_voice_once("vo_07_stairs_open")

func _on_tv_turned_on() -> void:
	if _tv_is_on:
		return
	_tv_is_on = true
	AudioManager.play_sfx("sfx_tv_on", -1.5, 0.98, 1.02)
	var static_sh: Shader = load("res://shaders/crt_static.gdshader") as Shader
	if static_sh != null and _crt_screen_mesh != null:
		_crt_static_mat = ShaderMaterial.new()
		_crt_static_mat.shader = static_sh
		_crt_screen_mesh.material_override = _crt_static_mat
	if _crt_light != null:
		_crt_light.visible = true
		_crt_light.light_energy = 2.85
	if _crt_doorway_light != null:
		_crt_doorway_light.visible = true
		_crt_doorway_light.light_energy = 1.35
	if _crt_static_audio != null:
		_crt_static_audio.play()
	if _crt_trigger != null:
		_crt_trigger.enabled = true
		_crt_trigger.collision_layer = 4
	GameState.show_status("Static just snapped on inside the side room to your left...")

func _on_crt_tv_interacted(_actor: Node) -> void:
	if _warp_active or not _tv_is_on:
		return
	_warp_active = true
	_warp_time = 0.0
	GameState.ending_reached = true
	player.set_controls_locked(true)
	var hud_node: CanvasLayer = get_node_or_null("HUD") as CanvasLayer
	if hud_node != null:
		hud_node.visible = false
	if _crt_trigger != null:
		_crt_trigger.enabled = false
		_crt_trigger.collision_layer = 0
	AudioManager.silence_all_music()
	AudioManager.play_sfx("sfx_vhs_warp", -1.5, 1.0, 1.0)
	_warp_start_cam_pos = player.camera.global_position
	_warp_look_target = chosen_mount.to_global(Vector3(-6.85, -19.67, -57.80))
	var screen_front: Vector3 = chosen_mount.to_global(Vector3(-6.45, -19.67, -58.58))
	_warp_target_cam_pos = screen_front

func _disable_collisions_recursive(node: Node) -> void:
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	for child in node.get_children():
		_disable_collisions_recursive(child)

func _on_note_opened(note_id: String) -> void:
	if note_id == "note_final":
		_reading_final = true
		AudioManager.set_apartment_depth_mix(1.0, true, true)

func _on_note_closed(note_id: String) -> void:
	if note_id == "note_final":
		_reading_final = false
		AudioManager.set_apartment_depth_mix(1.0, true, false)
	elif note_id == "note_403":
		if not GameState.has_master_key:
			GameState.pickup_master_key()
			if _master_key_visual != null:
				_master_key_visual.visible = false
			AudioManager.play_sfx("sfx_key_pickup", -2.5, 0.96, 1.02)
			GameState.show_status("Picked up: 4th-Floor Master Key — you can now unlock the other rooms down the hall.")
		else:
			GameState.show_status("Three digits hidden across the other rooms: Mirror, Calendar, Painting...")

func _process(delta: float) -> void:
	_flicker_time += delta

	if _warp_active:
		_warp_time += delta
		var wt: float = clampf(_warp_time / 3.2, 0.0, 1.0)
		var ease_t: float = wt * wt * (3.0 - 2.0 * wt)
		player.camera.global_position = _warp_start_cam_pos.lerp(_warp_target_cam_pos, ease_t)
		player.camera.look_at(_warp_look_target, Vector3.UP)
		player.camera.fov = lerpf(68.0, 108.0, wt * wt)
		if retro_overlay != null and retro_overlay.has_method("set_warp_level"):
			retro_overlay.call("set_warp_level", wt)
		if wt >= 1.0:
			_warp_active = false
			get_tree().change_scene_to_file("res://scenes/hospital_ending.tscn")
		return

	if flicker_dome != null:
		var hw: float = sin(_flicker_time * 23.0) * sin(_flicker_time * 7.3)
		flicker_dome.light_energy = 0.18 if hw > 0.76 else 0.78

	for rec in _swing_doors:
		if bool(rec["opened"]):
			var piv: Node3D = rec["pivot"] as Node3D
			if piv != null:
				piv.rotation_degrees.y = lerpf(piv.rotation_degrees.y, float(rec["target"]), clampf(delta * 3.0, 0.0, 1.0))

	if _chosen_door_opened and _chosen_door_pivot != null:
		_chosen_door_pivot.rotation_degrees.y = lerpf(
			_chosen_door_pivot.rotation_degrees.y,
			_chosen_door_target_rot,
			clampf(delta * 2.4, 0.0, 1.0)
		)

	if _desk_drawer_opened and _desk_drawer_node != null:
		_desk_drawer_node.position.z = lerpf(_desk_drawer_node.position.z, -4.22, clampf(delta * 4.5, 0.0, 1.0))

	if _drawer_key_visual != null and _drawer_key_trigger != null and _drawer_key_trigger.visible:
		_drawer_key_visual.rotation.y += delta * 0.45

	if _f3_flicker_light != null:
		var fw: float = sin(_flicker_time * 19.0) * sin(_flicker_time * 5.7 + 0.6)
		_f3_flicker_light.light_energy = 0.08 if fw > 0.66 else 0.46

	if _tv_is_on and _crt_light != null:
		var flk: float = 0.85 + 0.28 * sin(_flicker_time * 37.0) * cos(_flicker_time * 19.0)
		_crt_light.light_energy = 2.85 * flk
		if _crt_doorway_light != null:
			_crt_doorway_light.light_energy = 1.35 * flk

	var py: float = player.global_position.y
	var pz: float = player.global_position.z

	if _hallway_vanish_armed and not _hallway_doors_vanished:
		if absf(player.global_position.x) < 1.55 and py > -0.8 and pz < 13.8:
			_trigger_hallway_doors_vanish()

	if not _vo05_played_on_f4 and py > -0.8 and pz < 13.8:
		_vo05_played_on_f4 = true
		AudioManager.play_voice_once("vo_05_hallway_enter", 0.5)

	# Distinguish climbing Floors 1 -> 2 -> 3 -> 4 (Gradual Depression) vs descending Floor 4 -> Backrooms!
	var in_lower_building: bool = (pz > 13.8) or (not GameState.padlock_unlocked and py < -0.5)

	if in_lower_building:
		var climb_t: float = clampf((py + 10.8) / 10.8, 0.0, 1.0)
		if absf(py - _last_depth_mix_y) > 0.08:
			_last_depth_mix_y = py
			GameState.set_dread_level(lerpf(0.02, 0.24, climb_t))
			AudioManager.set_apartment_depth_mix(0.0, false, false)

		if world_env != null and world_env.environment != null:
			var env: Environment = world_env.environment
			var f1_amb: Color = Color(0.96, 0.88, 0.74)
			var f2_amb: Color = Color(0.84, 0.72, 0.54)
			var f3_amb: Color = Color(0.48, 0.54, 0.50)
			var f4_amb: Color = Color(0.70, 0.65, 0.56)
			var f1_fog: Color = Color(0.76, 0.68, 0.56)
			var f2_fog: Color = Color(0.40, 0.32, 0.22)
			var f3_fog: Color = Color(0.14, 0.17, 0.16)
			var f4_fog: Color = Color(0.09, 0.08, 0.06)

			if climb_t < 0.35:
				var t12: float = climb_t / 0.35
				env.ambient_light_color = f1_amb.lerp(f2_amb, t12)
				env.ambient_light_energy = lerpf(0.46, 0.34, t12)
				env.fog_light_color = f1_fog.lerp(f2_fog, t12)
				env.fog_density = lerpf(0.005, 0.012, t12)
				env.tonemap_exposure = lerpf(0.88, 0.86, t12)
				env.adjustment_saturation = lerpf(1.12, 0.98, t12)
			elif climb_t < 0.72:
				var t23: float = (climb_t - 0.35) / 0.37
				env.ambient_light_color = f2_amb.lerp(f3_amb, t23)
				env.ambient_light_energy = lerpf(0.34, 0.25, t23)
				env.fog_light_color = f2_fog.lerp(f3_fog, t23)
				env.fog_density = lerpf(0.012, 0.021, t23)
				env.tonemap_exposure = lerpf(0.86, 0.85, t23)
				env.adjustment_saturation = lerpf(0.98, 0.80, t23)
			else:
				var t34: float = (climb_t - 0.72) / 0.28
				env.ambient_light_color = f3_amb.lerp(f4_amb, t34)
				env.ambient_light_energy = lerpf(0.25, 0.22, t34)
				env.fog_light_color = f3_fog.lerp(f4_fog, t34)
				env.fog_density = lerpf(0.021, 0.026, t34)
				env.tonemap_exposure = lerpf(0.85, 0.86, t34)
				env.adjustment_saturation = lerpf(0.80, 0.92, t34)
	else:
		var depth_t: float = clampf(-py / 21.0, 0.0, 1.0)
		var in_backrooms: bool = py <= -20.2

		if absf(py - _last_depth_mix_y) > 0.10:
			_last_depth_mix_y = py
			var target_dread: float = 0.24 + depth_t * 0.72
			if in_backrooms:
				target_dread = 0.98
			GameState.set_dread_level(target_dread)
			AudioManager.set_apartment_depth_mix(depth_t, in_backrooms, _reading_final)

		if world_env != null and world_env.environment != null:
			var env: Environment = world_env.environment
			env.tonemap_exposure = 0.86
			env.adjustment_saturation = 0.94
			var hall_fog: Color = Color(0.09, 0.08, 0.06)
			var stair_fog: Color = Color(0.025, 0.030, 0.024)
			var br_fog: Color = Color(0.11, 0.11, 0.045)
			if depth_t < 0.78:
				var st: float = clampf(depth_t / 0.78, 0.0, 1.0)
				env.fog_light_color = hall_fog.lerp(stair_fog, st)
				env.fog_density = lerpf(0.026, 0.068, st)
				env.ambient_light_color = Color(0.70, 0.65, 0.56).lerp(Color(0.18, 0.22, 0.16), st)
				env.ambient_light_energy = lerpf(0.22, 0.08, st)
			else:
				var bt: float = clampf((depth_t - 0.78) / 0.22, 0.0, 1.0)
				env.fog_light_color = stair_fog.lerp(br_fog, bt)
				env.fog_density = lerpf(0.068, 0.062, bt)
				env.ambient_light_color = Color(0.18, 0.22, 0.16).lerp(Color(0.62, 0.58, 0.28), bt)
				env.ambient_light_energy = lerpf(0.08, 0.17, bt)

	if _broken_tube_light != null and _broken_tube_mat != null:
		var wave: float = sin(_flicker_time * 41.0) * sin(_flicker_time * 15.3 + 1.1) * cos(_flicker_time * 67.0)
		var stutter: float = 1.0
		if wave > 0.58:
			stutter = 0.08
		elif wave > 0.30:
			stutter = 0.45
		else:
			stutter = 0.90 + 0.14 * sin(_flicker_time * 118.0)
		_broken_tube_light.light_energy = 3.05 * stutter
		_broken_tube_mat.emission_energy_multiplier = 4.6 * stutter

func get_chosen_room_door_world_pos() -> Vector3:
	if _chosen_door_spec.is_empty():
		return Vector3.ZERO
	return Vector3(float(_chosen_door_spec["side"]) * 1.45, 0.05, float(_chosen_door_spec["z"]))

func get_backrooms_table_world_pos() -> Vector3:
	return chosen_mount.to_global(Vector3(0.0, -20.95, -59.50))

func get_chosen_mount() -> Node3D:
	return chosen_mount

func get_room401_mount() -> Node3D:
	return _room401_mount

func get_room403_mount() -> Node3D:
	return _room403_mount

func get_blood_room_mount(room_num: int) -> Node3D:
	return _blood_room_mounts.get(room_num) as Node3D

func get_crt_tv_world_pos() -> Vector3:
	return chosen_mount.to_global(Vector3(-6.85, -19.67, -57.80))
