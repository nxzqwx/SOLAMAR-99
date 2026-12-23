extends Node3D

@onready var player: PlayerController = $Player
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var water_bounds_root: Node3D = $IslandWaterBounds
@onready var waterfall_grotto: Node3D = $WaterfallGrotto
@onready var lagoon_water: MeshInstance3D = $LagoonWater
@onready var ocean_water: MeshInstance3D = $OuterOceanWater
@onready var lifebuoy: Node3D = $Props/Lifebuoy
@onready var sprinkler: Node3D = $Props/Sprinkler
@onready var sprinkler_cone: MeshInstance3D = $Effects/SprinklerCone
@onready var palms_root: Node3D = $Palms
@onready var distant_horizon: Node3D = $DistantHorizon
@onready var enter_apt_trigger: Interactable = $Interactables/EnterApartmentTrigger
@onready var retro_overlay: CanvasLayer = $RetroOverlay
@onready var hud: CanvasLayer = $HUD

const SAILBOAT_SCENE: PackedScene = preload("res://assets/models/sailboat.glb")
const HANGING_BAG_SCENE: PackedScene = preload("res://assets/models/hanging_key_bag.glb")
const ITEM_KEY_SCENE: PackedScene = preload("res://assets/models/item_key.glb")
const THROW_COCONUT_SCENE: PackedScene = preload("res://assets/models/throw_coconut.glb")
const THROW_MUG_SCENE: PackedScene = preload("res://assets/models/throw_mug.glb")
const THROW_BOTTLE_SCENE: PackedScene = preload("res://assets/models/throw_bottle.glb")

# 4-Minute Sunset -> 1-Minute Countdown (sun rim vanishes at EXACT 00:00!) -> 3s Horizon Flash -> 36s Enveloping Dark Flame Wall!
const SUNSET_BEGIN_SEC: float = 165.0     # 2:45 — golden-crimson sunset begins
const SUNSET_COMPLETE_SEC: float = 240.0  # 4:00 — sun touches ocean horizon -> "THE SUN IS SETTING — GET INSIDE"
const DUSK_COUNTDOWN_SEC: float = 60.0    # 1:00 — sun sinks smoothly; top sliver vanishes at EXACT 00:00!
const IMPLOSION_DUR_SEC: float = 3.0      # 3s — blinding flash erupts the instant sun vanishes!
const TSUNAMI_DURATION_SEC: float = 36.0  # 36s — enveloping wall of dark fire wraps around the island!

const SUN_ORIGIN: Vector3 = Vector3(48.0, -2.0, 255.0)
const LIGHTHOUSE_POS: Vector3 = Vector3(54.0, 6.2, 128.0)

const BAG_ANCHOR_POS: Vector3 = Vector3(0.95, 4.32, -10.85)
const BAG_GROUND_POS: Vector3 = Vector3(0.95, 0.06, -10.85)

var _time: float = 0.0
var _island_elapsed: float = 0.0
var _dusk_triggered: bool = false
var _dusk_time_left: float = DUSK_COUNTDOWN_SEC
var _dusk_last_tick_sec: int = 60
var _current_sun_dir: Vector3 = Vector3(0.16, 0.44, 0.88).normalized()

var _implosion_active: bool = false
var _implosion_elapsed: float = 0.0
var _implosion_snapped: bool = false
var _sun_flare_mesh: MeshInstance3D = null
var _sun_flare_mat: ShaderMaterial = null

var _tsunami_active: bool = false
var _tsunami_elapsed: float = 0.0
var _tsunami_radius: float = 4.0
var _flame_wall_outer: MeshInstance3D = null
var _flame_wall_inner: MeshInstance3D = null
var _tsunami_mat: ShaderMaterial = null
var _lighthouse_snuffed: bool = false
var _timeout_resetting: bool = false

var _sky_shader_mat: ShaderMaterial = null
var _lagoon_water_mat: ShaderMaterial = null
var _ocean_water_mat: ShaderMaterial = null
var _waterfall_mat: ShaderMaterial = null
var _sun_reflection_mesh: MeshInstance3D = null
var _sun_reflection_mat: StandardMaterial3D = null
var _lighthouse_beam_pivot: Node3D = null
var _lighthouse_beam_mat: ShaderMaterial = null
var _sailboats: Array[Dictionary] = []
var _seabirds: Array[Dictionary] = []
var _particle_emitters: Array[CPUParticles3D] = []

var _palm_nodes: Array[Node3D] = []
var _palm_base_rot: Array[Vector3] = []
var _lifebuoy_base_y: float = -0.20
var _pier_voice_fired: bool = false

var _hanging_bag_pivot: Node3D = null
var _bag_falling: bool = false
var _bag_fall_vel: float = 0.0
var _bag_on_ground: bool = false
var _fallen_key_pickup: Interactable = null
var _fallen_key_model: Node3D = null
var _active_projectiles: Array[Dictionary] = []
var _intro_fade_layer: CanvasLayer = null

var _island_note_nodes: Array[Interactable] = []

func _ready() -> void:
	GameState.set_dread_level(0.0)
	GameState.dusk_countdown_updated.emit(false, 0.0)
	AudioManager.set_island_mix(false)
	GameState.note_opened.connect(_on_note_opened)
	GameState.note_closed.connect(_on_note_closed)
	GameState.key_inventory_changed.connect(_sync_key_state)
	GameState.phone_scan_requested.connect(_on_phone_scan_requested)
	GameState.time_freeze_changed.connect(_on_time_freeze_changed)
	player.allow_flashlight = true
	player.projectile_thrown.connect(_on_projectile_thrown)

	if GameState.return_from_apartment:
		GameState.return_from_apartment = false
		player.global_position = Vector3(-1.13, 0.05, -15.2)
		player.set_look_angles(180.0, -4.0)
	else:
		player.global_position = Vector3(-6.8, 0.05, 14.8)
		player.set_look_angles(-28.0, -5.0)
		_start_3sec_black_fade_in()
		AudioManager.play_voice_once("vo_01_island_intro", 2.4)

	_cache_and_dress_island_notes()
	_setup_water_bounds_layer()
	_setup_shaders()
	_setup_real_sunset_sky()
	_setup_particles_and_audio()
	_setup_endless_horizon_life()
	_setup_sun_implosion_and_flame_wall()
	_setup_hanging_key_bag_and_throwables()
	_cache_palms()
	_sync_key_state()

	if lifebuoy != null:
		_lifebuoy_base_y = lifebuoy.position.y

	_update_real_sunset(0.0)

func _cache_and_dress_island_notes() -> void:
	_island_note_nodes.clear()
	var inter_root: Node = get_node_or_null("Interactables")
	if inter_root == null:
		return

	# Dark weathered walnut backing board under every island letter so they pop crisply even on white tablecloths!
	var tray_mat: StandardMaterial3D = StandardMaterial3D.new()
	tray_mat.albedo_color = Color(0.24, 0.14, 0.09)
	tray_mat.roughness = 0.85

	var stone_mat: StandardMaterial3D = StandardMaterial3D.new()
	stone_mat.albedo_texture = load("res://assets/textures/sandstone_cliff.png") as Texture2D
	stone_mat.albedo_color = Color(0.72, 0.65, 0.56)
	stone_mat.roughness = 0.92

	for child in inter_root.get_children():
		if child is Interactable:
			var it: Interactable = child as Interactable
			if it.interaction_type == "note" and it.note_id.begins_with("note_") and it.note_id.length() == 6:
				_island_note_nodes.append(it)
				var backing: MeshInstance3D = MeshInstance3D.new()
				backing.name = "NoteBackingPlate"
				var bm: BoxMesh = BoxMesh.new()
				bm.size = Vector3(0.38, 0.012, 0.48)
				bm.material = tray_mat
				backing.mesh = bm
				backing.position = Vector3(0.0, -0.010, 0.0)
				it.add_child(backing)

				# Clean dry sandstone pedestal under Note2_Waterfall so it NEVER clips into the cliff rock!
				if it.note_id == "note_2":
					var plinth: MeshInstance3D = MeshInstance3D.new()
					plinth.name = "WaterfallNoteStonePlinth"
					var pm: CylinderMesh = CylinderMesh.new()
					pm.top_radius = 0.42
					pm.bottom_radius = 0.52
					pm.height = 0.58
					pm.radial_segments = 10
					pm.material = stone_mat
					plinth.mesh = pm
					plinth.position = Vector3(0.0, -0.30, 0.0)
					it.add_child(plinth)

func _find_targeted_island_note() -> Interactable:
	if player == null or player.camera == null:
		return null
	var cam_pos: Vector3 = player.camera.global_position
	var cam_fwd: Vector3 = -player.camera.global_transform.basis.z.normalized()
	var best_note: Interactable = null
	var best_dot: float = 0.78
	for it in _island_note_nodes:
		if not is_instance_valid(it) or not it.visible:
			continue
		var npos: Vector3 = it.global_position
		var dist: float = cam_pos.distance_to(npos)
		if dist > 6.8:
			continue
		var d: float = cam_fwd.dot((npos - cam_pos).normalized())
		if d > best_dot:
			best_dot = d
			best_note = it
	return best_note

func _is_aiming_at_sun() -> bool:
	if player == null or player.camera == null:
		return false
	if _tsunami_active or _implosion_snapped:
		return false
	if _current_sun_dir.y < -0.055:
		return false
	var cam_fwd: Vector3 = -player.camera.global_transform.basis.z.normalized()
	return cam_fwd.dot(_current_sun_dir) > 0.88

func _on_time_freeze_changed(frozen: bool) -> void:
	var shader_t: float = float(Time.get_ticks_msec()) * 0.001 if frozen else -1.0
	if _lagoon_water_mat != null:
		_lagoon_water_mat.set_shader_parameter("freeze_time", shader_t)
	if _ocean_water_mat != null:
		_ocean_water_mat.set_shader_parameter("freeze_time", shader_t)
	if _waterfall_mat != null:
		_waterfall_mat.set_shader_parameter("freeze_time", shader_t)
	if _tsunami_mat != null:
		_tsunami_mat.set_shader_parameter("freeze_time", shader_t)
	for em in _particle_emitters:
		if is_instance_valid(em):
			em.speed_scale = 0.0 if frozen else 1.0
	if frozen:
		AudioManager.play_sfx("sfx_vhs_warp", -8.0, 0.72, 0.78)
		AudioManager.play_sfx("sfx_ending_tone", -11.0, 0.62, 0.66)
		AudioManager.set_island_mix(true)
	else:
		AudioManager.play_sfx("sfx_padlock_click", -4.0, 1.38, 1.44)
		if not _dusk_triggered and not _tsunami_active:
			AudioManager.set_island_mix(false)

func _on_phone_scan_requested() -> void:
	if GameState.phone_screen != "translate":
		return

	# If Time-Freeze Mode is active, taking a picture again exits Time-Freeze Mode!
	if GameState.is_time_frozen:
		AudioManager.play_sfx("sfx_camera_shutter", -1.2, 0.98, 1.03)
		GameState.set_time_frozen(false)
		if hud != null and hud.has_method("trigger_phone_scan_flash"):
			hud.call("trigger_phone_scan_flash", "► TIME RESUMED")
		GameState.show_status("Time snapped back into motion.")
		return

	# 1. Check physical Chinese letters first
	var target_note: Interactable = _find_targeted_island_note()
	if target_note != null:
		var nid: String = target_note.note_id
		if not GameState.notes_read.has(nid):
			GameState.notes_read[nid] = true
			GameState.notes_count_changed.emit(GameState.get_island_notes_count(), GameState.ISLAND_NOTES_TOTAL)
		GameState.register_scanned_note(nid)
		AudioManager.play_sfx("sfx_camera_shutter", -1.0, 0.97, 1.03)
		AudioManager.play_sfx("sfx_key_pickup", -5.5, 1.04, 1.12)
		if hud != null and hud.has_method("trigger_phone_scan_flash"):
			hud.call("trigger_phone_scan_flash", "✓ UPLOADED TO SMS!")
		GameState.show_status("Scanned! Open UPLOADS (2 / G) on your phone.")
		return

	# 2. Secret SUN-SCAN TIME-FREEZE MODE!
	if _is_aiming_at_sun():
		AudioManager.play_sfx("sfx_camera_shutter", -0.8, 0.94, 0.99)
		GameState.set_time_frozen(true)
		if hud != null and hud.has_method("trigger_phone_scan_flash"):
			hud.call("trigger_phone_scan_flash", "❚❚ TIME FROZEN")
		GameState.show_status("TIME FROZEN — scan again in LIVE TRANSLATE to resume.")
		return

	AudioManager.play_sfx("sfx_camera_shutter", -4.5, 0.96, 1.04)
	GameState.show_status("Aim the Nokia phone camera at a Chinese letter—or up at the sun.")

func _start_3sec_black_fade_in() -> void:
	_intro_fade_layer = CanvasLayer.new()
	_intro_fade_layer.name = "IntroBlackFadeLayer"
	_intro_fade_layer.layer = 35
	var rect: ColorRect = ColorRect.new()
	rect.name = "IntroBlackRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_intro_fade_layer.add_child(rect)
	add_child(_intro_fade_layer)

	var tw: Tween = create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(rect, "color:a", 0.0, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_intro_fade_layer):
			_intro_fade_layer.queue_free()
			_intro_fade_layer = null
	)

func skip_intro_fade_for_preview() -> void:
	if is_instance_valid(_intro_fade_layer):
		_intro_fade_layer.queue_free()
		_intro_fade_layer = null

func _sync_key_state() -> void:
	if _fallen_key_pickup != null:
		var show_key: bool = GameState.key_bag_knocked_down and not GameState.has_lobby_key
		_fallen_key_pickup.visible = show_key
		_fallen_key_pickup.enabled = show_key
		_fallen_key_pickup.collision_layer = 4 if show_key else 0
	if enter_apt_trigger != null:
		if GameState.has_lobby_key:
			enter_apt_trigger.prompt_text = "Unlock & Enter Solamar Apartments"
		else:
			enter_apt_trigger.prompt_text = "Try Solamar Apartments (Locked)"

func _setup_water_bounds_layer() -> void:
	if water_bounds_root == null:
		return
	_set_layer_recursive(water_bounds_root, 2, 0)

func _set_layer_recursive(node: Node, layer_val: int, mask_val: int) -> void:
	if node is CollisionObject3D:
		var co: CollisionObject3D = node as CollisionObject3D
		co.collision_layer = layer_val
		co.collision_mask = mask_val
	for child in node.get_children():
		_set_layer_recursive(child, layer_val, mask_val)

func _setup_shaders() -> void:
	var caustics: Texture2D = load("res://assets/textures/water_caustics.png") as Texture2D

	var water_shader: Shader = load("res://shaders/ps1_water.gdshader") as Shader
	if water_shader != null and lagoon_water != null:
		_lagoon_water_mat = ShaderMaterial.new()
		_lagoon_water_mat.shader = water_shader
		_lagoon_water_mat.set_shader_parameter("caustics_tex", caustics)
		_lagoon_water_mat.set_shader_parameter("shallow_color", Color(0.02, 0.52, 0.76))
		_lagoon_water_mat.set_shader_parameter("deep_color", Color(0.01, 0.22, 0.60))
		_lagoon_water_mat.set_shader_parameter("alpha_base", 0.72)
		_lagoon_water_mat.set_shader_parameter("sparkle_density", 4.4)
		_lagoon_water_mat.set_shader_parameter("sparkle_intensity", 2.70)
		_lagoon_water_mat.set_shader_parameter("wave_amp", 0.024)
		_lagoon_water_mat.set_shader_parameter("freeze_time", -1.0)
		lagoon_water.material_override = _lagoon_water_mat

	if water_shader != null and ocean_water != null:
		_ocean_water_mat = ShaderMaterial.new()
		_ocean_water_mat.shader = water_shader
		_ocean_water_mat.set_shader_parameter("caustics_tex", caustics)
		_ocean_water_mat.set_shader_parameter("shallow_color", Color(0.02, 0.48, 0.76))
		_ocean_water_mat.set_shader_parameter("deep_color", Color(0.01, 0.18, 0.58))
		_ocean_water_mat.set_shader_parameter("uv_scale", 0.14)
		_ocean_water_mat.set_shader_parameter("alpha_base", 0.80)
		_ocean_water_mat.set_shader_parameter("sparkle_density", 3.2)
		_ocean_water_mat.set_shader_parameter("sparkle_intensity", 2.40)
		_ocean_water_mat.set_shader_parameter("wave_amp", 0.045)
		_ocean_water_mat.set_shader_parameter("freeze_time", -1.0)
		ocean_water.material_override = _ocean_water_mat

	var wf_shader: Shader = load("res://shaders/ps1_waterfall.gdshader") as Shader
	if wf_shader != null and waterfall_grotto != null:
		_waterfall_mat = ShaderMaterial.new()
		_waterfall_mat.shader = wf_shader
		_waterfall_mat.set_shader_parameter("caustics_tex", caustics)
		_waterfall_mat.set_shader_parameter("freeze_time", -1.0)
		_apply_waterfall_mat_recursive(waterfall_grotto, _waterfall_mat)

	var sp_shader: Shader = load("res://shaders/ps1_sprinkler_cone.gdshader") as Shader
	if sp_shader != null and sprinkler_cone != null:
		var sp_mat: ShaderMaterial = ShaderMaterial.new()
		sp_mat.shader = sp_shader
		sprinkler_cone.material_override = sp_mat

func _setup_real_sunset_sky() -> void:
	if world_env == null or world_env.environment == null:
		return
	var sky_sh: Shader = load("res://shaders/ps1_sunset_sky.gdshader") as Shader
	var day_tex: Texture2D = load("res://assets/textures/sky_cobalt.png") as Texture2D
	if sky_sh == null or day_tex == null:
		return
	_sky_shader_mat = ShaderMaterial.new()
	_sky_shader_mat.shader = sky_sh
	_sky_shader_mat.set_shader_parameter("day_sky_tex", day_tex)
	_sky_shader_mat.set_shader_parameter("sunset_t", 0.0)
	_sky_shader_mat.set_shader_parameter("sun_alive", 1.0)
	_sky_shader_mat.set_shader_parameter("sun_flash", 0.0)
	_sky_shader_mat.set_shader_parameter("sun_dir", _current_sun_dir)

	var new_sky: Sky = Sky.new()
	new_sky.sky_material = _sky_shader_mat
	world_env.environment.sky = new_sky

func _apply_waterfall_mat_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D and node.name.begins_with("WaterfallRibbon"):
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_waterfall_mat_recursive(child, mat)

func _setup_endless_horizon_life() -> void:
	var effects: Node3D = $Effects
	if effects == null:
		return

	_sun_reflection_mesh = MeshInstance3D.new()
	_sun_reflection_mesh.name = "HorizonSunReflection"
	var ref_plane: PlaneMesh = PlaneMesh.new()
	ref_plane.size = Vector2(28.0, 220.0)
	_sun_reflection_mat = StandardMaterial3D.new()
	_sun_reflection_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sun_reflection_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_sun_reflection_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sun_reflection_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_sun_reflection_mat.albedo_color = Color(1.0, 0.72, 0.36, 0.14)
	_sun_reflection_mesh.mesh = ref_plane
	_sun_reflection_mesh.material_override = _sun_reflection_mat
	_sun_reflection_mesh.position = Vector3(26.0, -0.34, 152.0)
	effects.add_child(_sun_reflection_mesh)

	_lighthouse_beam_pivot = Node3D.new()
	_lighthouse_beam_pivot.name = "LighthouseBeaconPivot"
	_lighthouse_beam_pivot.position = Vector3(54.0, 26.2, 128.0)
	effects.add_child(_lighthouse_beam_pivot)

	var beam_sh: Shader = load("res://shaders/lighthouse_beam.gdshader") as Shader
	if beam_sh != null:
		_lighthouse_beam_mat = ShaderMaterial.new()
		_lighthouse_beam_mat.shader = beam_sh
		_lighthouse_beam_mat.set_shader_parameter("beam_color", Color(1.0, 0.88, 0.48))
		_lighthouse_beam_mat.set_shader_parameter("beam_alpha", 0.24)

	for dir_sign in [-1.0, 1.0]:
		var beam_m: MeshInstance3D = MeshInstance3D.new()
		var cone: CylinderMesh = CylinderMesh.new()
		cone.top_radius = 0.85
		cone.bottom_radius = 10.5
		cone.height = 82.0
		cone.radial_segments = 16
		cone.cap_top = false
		cone.cap_bottom = false
		beam_m.mesh = cone
		beam_m.material_override = _lighthouse_beam_mat
		beam_m.rotation_degrees = Vector3(0.0, 0.0, 90.0 * dir_sign)
		beam_m.position = Vector3(41.0 * dir_sign, -0.8, 0.0)
		_lighthouse_beam_pivot.add_child(beam_m)

	var boat_configs: Array[Dictionary] = [
		{"cx": 14.0, "cz": 88.0, "amp": 38.0, "speed": 0.042, "phase": 0.4, "scale": 1.15},
		{"cx": -16.0, "cz": 152.0, "amp": 54.0, "speed": 0.030, "phase": 2.9, "scale": 1.45},
	]
	for bi in range(boat_configs.size()):
		var cfg: Dictionary = boat_configs[bi]
		var boat: Node3D = SAILBOAT_SCENE.instantiate() as Node3D
		boat.name = "HorizonSailboat_%d" % bi
		var sc: float = float(cfg["scale"])
		boat.scale = Vector3(sc, sc, sc)
		effects.add_child(boat)
		cfg["node"] = boat
		_sailboats.append(cfg)

	var bird_mat: StandardMaterial3D = StandardMaterial3D.new()
	bird_mat.albedo_color = Color(0.95, 0.94, 0.90)
	bird_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for gi in range(5):
		var bird_root: Node3D = Node3D.new()
		bird_root.name = "Seabird_%d" % gi
		var lw: MeshInstance3D = MeshInstance3D.new()
		var rw: MeshInstance3D = MeshInstance3D.new()
		var wm: BoxMesh = BoxMesh.new()
		wm.size = Vector3(0.58, 0.03, 0.16)
		lw.mesh = wm
		rw.mesh = wm
		lw.material_override = bird_mat
		rw.material_override = bird_mat
		lw.position = Vector3(-0.28, 0.0, 0.0)
		rw.position = Vector3( 0.28, 0.0, 0.0)
		var l_piv: Node3D = Node3D.new()
		var r_piv: Node3D = Node3D.new()
		l_piv.add_child(lw)
		r_piv.add_child(rw)
		bird_root.add_child(l_piv)
		bird_root.add_child(r_piv)
		effects.add_child(bird_root)
		_seabirds.append({
			"node": bird_root,
			"l_piv": l_piv,
			"r_piv": r_piv,
			"center": Vector3(18.0 + float(gi) * 6.5, 16.0 + float(gi) * 2.2, 54.0 + float(gi) * 11.0),
			"radius": 18.0 + float(gi) * 5.0,
			"speed": 0.16 + float(gi % 3) * 0.04,
			"phase": float(gi) * 1.35,
		})

func _setup_sun_implosion_and_flame_wall() -> void:
	var effects: Node3D = $Effects
	if effects == null:
		return

	# 1. Blazing Horizon Flash Core right at the exact point where the sun slips under the sea!
	var halo_sh: Shader = load("res://shaders/sunset_halo.gdshader") as Shader
	if halo_sh != null:
		_sun_flare_mat = ShaderMaterial.new()
		_sun_flare_mat.shader = halo_sh
		_sun_flare_mat.set_shader_parameter("core_color", Color(1.0, 0.98, 0.90))
		_sun_flare_mat.set_shader_parameter("halo_color", Color(1.0, 0.45, 0.18))
		_sun_flare_mat.set_shader_parameter("intensity", 2.4)
		_sun_flare_mesh = MeshInstance3D.new()
		_sun_flare_mesh.name = "SunImplosionFlare"
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(95.0, 95.0)
		_sun_flare_mesh.mesh = qm
		_sun_flare_mesh.material_override = _sun_flare_mat
		_sun_flare_mesh.position = SUN_ORIGIN + Vector3(0.0, 4.5, 0.0)
		_sun_flare_mesh.visible = false
		effects.add_child(_sun_flare_mesh)

	# 2. Towering ENVELOPING DARK FLAME CURTAIN WALL (open-topped licking fire cylinder — NO mushroom dome!)
	var ts_sh: Shader = load("res://shaders/darkness_tsunami.gdshader") as Shader
	if ts_sh != null:
		_tsunami_mat = ShaderMaterial.new()
		_tsunami_mat.shader = ts_sh
		_tsunami_mat.set_shader_parameter("storm_intensity", 0.45)
		_tsunami_mat.set_shader_parameter("freeze_time", -1.0)

		var cyl_outer: CylinderMesh = CylinderMesh.new()
		cyl_outer.top_radius = 1.18
		cyl_outer.bottom_radius = 1.0
		cyl_outer.height = 1.0
		cyl_outer.radial_segments = 56
		cyl_outer.rings = 14
		cyl_outer.cap_top = false
		cyl_outer.cap_bottom = false

		_flame_wall_outer = MeshInstance3D.new()
		_flame_wall_outer.name = "EnvelopingDarkFlameWall"
		_flame_wall_outer.mesh = cyl_outer
		_flame_wall_outer.material_override = _tsunami_mat
		_flame_wall_outer.position = SUN_ORIGIN
		_flame_wall_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame_wall_outer.visible = false
		effects.add_child(_flame_wall_outer)

		var cyl_inner: CylinderMesh = CylinderMesh.new()
		cyl_inner.top_radius = 0.88
		cyl_inner.bottom_radius = 0.94
		cyl_inner.height = 1.0
		cyl_inner.radial_segments = 42
		cyl_inner.rings = 12
		cyl_inner.cap_top = false
		cyl_inner.cap_bottom = false

		_flame_wall_inner = MeshInstance3D.new()
		_flame_wall_inner.name = "EnvelopingDarkFlameInner"
		_flame_wall_inner.mesh = cyl_inner
		_flame_wall_inner.material_override = _tsunami_mat
		_flame_wall_inner.position = SUN_ORIGIN
		_flame_wall_inner.rotation_degrees = Vector3(0.0, 27.0, 0.0)
		_flame_wall_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame_wall_inner.visible = false
		effects.add_child(_flame_wall_inner)

func _setup_hanging_key_bag_and_throwables() -> void:
	var inter_root: Node3D = $Interactables
	if inter_root == null:
		return

	_hanging_bag_pivot = Node3D.new()
	_hanging_bag_pivot.name = "HangingKeyBagPivot"
	_hanging_bag_pivot.position = BAG_ANCHOR_POS
	inter_root.add_child(_hanging_bag_pivot)

	var bag_vis: Node3D = HANGING_BAG_SCENE.instantiate() as Node3D
	bag_vis.name = "HangingKeyBagMesh"
	bag_vis.scale = Vector3(1.22, 1.22, 1.22)
	_hanging_bag_pivot.add_child(bag_vis)

	var bag_glint: OmniLight3D = OmniLight3D.new()
	bag_glint.position = Vector3(0.0, -0.78, 0.0)
	bag_glint.light_color = Color(1.0, 0.86, 0.42)
	bag_glint.light_energy = 1.15
	bag_glint.omni_range = 3.8
	_hanging_bag_pivot.add_child(bag_glint)

	if GameState.key_bag_knocked_down:
		_hanging_bag_pivot.visible = false
		_bag_on_ground = true

	_fallen_key_pickup = Interactable.new()
	_fallen_key_pickup.name = "FallenLobbyKeyPickup"
	_fallen_key_pickup.interaction_type = "pickup_lobby_key"
	_fallen_key_pickup.prompt_text = "Take Solamar Lobby Key"
	_fallen_key_pickup.position = BAG_GROUND_POS + Vector3(0.0, 0.06, 0.0)
	_fallen_key_model = ITEM_KEY_SCENE.instantiate() as Node3D
	_fallen_key_model.scale = Vector3(1.55, 1.55, 1.55)
	_fallen_key_pickup.add_child(_fallen_key_model)

	var klight: OmniLight3D = OmniLight3D.new()
	klight.position = Vector3(0.0, 0.28, 0.0)
	klight.light_color = Color(1.0, 0.88, 0.44)
	klight.light_energy = 1.15
	klight.omni_range = 3.4
	_fallen_key_pickup.add_child(klight)

	var kcs: CollisionShape3D = CollisionShape3D.new()
	var kbox: BoxShape3D = BoxShape3D.new()
	kbox.size = Vector3(0.92, 0.72, 0.92)
	kcs.shape = kbox
	_fallen_key_pickup.add_child(kcs)
	inter_root.add_child(_fallen_key_pickup)

	var table_items: Array[Dictionary] = [
		{"name": "Coconut",      "scene": THROW_COCONUT_SCENE, "pos": Vector3(-5.05, 0.88, -12.18)},
		{"name": "Ceramic Mug",  "scene": THROW_MUG_SCENE,     "pos": Vector3(-4.52, 0.88, -12.56)},
		{"name": "Juice Bottle", "scene": THROW_BOTTLE_SCENE,  "pos": Vector3(-3.38, 0.88, -12.12)},
		{"name": "Coconut",      "scene": THROW_COCONUT_SCENE, "pos": Vector3(-2.72, 0.88, -12.54)},
		{"name": "Ceramic Mug",  "scene": THROW_MUG_SCENE,     "pos": Vector3(-2.12, 0.88, -12.15)},
		{"name": "Juice Bottle", "scene": THROW_BOTTLE_SCENE,  "pos": Vector3(-1.55, 0.88, -12.48)},
	]
	for idx in range(table_items.size()):
		var spec: Dictionary = table_items[idx]
		var it: Interactable = Interactable.new()
		it.name = "BuffetThrowable_%d" % idx
		it.interaction_type = "custom"
		var item_lbl: String = str(spec["name"])
		it.prompt_text = "Pick up %s" % item_lbl
		it.position = spec["pos"] as Vector3

		var prop_scn: PackedScene = spec["scene"] as PackedScene
		var mesh_n: Node3D = prop_scn.instantiate() as Node3D
		mesh_n.scale = Vector3(1.12, 1.12, 1.12)
		it.add_child(mesh_n)

		var tcs: CollisionShape3D = CollisionShape3D.new()
		var tbox: BoxShape3D = BoxShape3D.new()
		tbox.size = Vector3(0.42, 0.44, 0.42)
		tcs.shape = tbox
		it.add_child(tcs)

		it.interacted.connect(_on_buffet_item_picked.bind(it, item_lbl, prop_scn))
		inter_root.add_child(it)

func _on_buffet_item_picked(_actor: Node, item_node: Interactable, item_name: String, prop_scn: PackedScene) -> void:
	if player == null:
		return
	player.hold_throwable(item_name, prop_scn)
	item_node.visible = false
	item_node.enabled = false
	item_node.collision_layer = 0
	GameState.show_status("Holding %s — aim at the hanging palm pouch and throw!" % item_name)
	# Node-bound Tween cancels cleanly on scene transition (zero freed-lambda errors!)
	var rtw: Tween = create_tween()
	rtw.tween_interval(5.5)
	rtw.tween_callback(_respawn_buffet_item.bind(item_node))

func _respawn_buffet_item(item_node: Interactable) -> void:
	if is_instance_valid(item_node):
		item_node.visible = true
		item_node.enabled = true
		item_node.collision_layer = 4

func _on_projectile_thrown(rb: RigidBody3D) -> void:
	_active_projectiles.append({"body": rb, "age": 0.0})

func knock_down_key_bag() -> void:
	if GameState.key_bag_knocked_down or _bag_falling:
		return
	GameState.key_bag_knocked_down = true
	_bag_falling = true
	_bag_fall_vel = 0.0
	AudioManager.play_sfx("sfx_padlock_click", -2.0, 0.90, 1.05)
	AudioManager.play_sfx("sfx_key_pickup", -3.0, 1.05, 1.12)
	if _hanging_bag_pivot != null:
		var rope: Node = _find_node_by_prefix(_hanging_bag_pivot, "HangingRope")
		if rope is Node3D:
			(rope as Node3D).visible = false
	GameState.show_status("Direct hit! The key pouch fell beneath the palm tree!")

func _find_node_by_prefix(node: Node, prefix: String) -> Node:
	if node.name.begins_with(prefix):
		return node
	for child in node.get_children():
		var res: Node = _find_node_by_prefix(child, prefix)
		if res != null:
			return res
	return null

func _setup_particles_and_audio() -> void:
	var effects: Node3D = $Effects
	if effects == null:
		return

	var foam_tex: Texture2D = load("res://assets/textures/foam_puff.png") as Texture2D
	for pos in [Vector3(-14.3, -0.18, 0.75), Vector3(-14.3, -0.18, -2.50)]:
		var p: CPUParticles3D = CPUParticles3D.new()
		p.position = pos
		p.amount = 34
		p.lifetime = 1.35
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.45, 0.12, 1.10)
		p.direction = Vector3(0.65, 1.0, 0.0)
		p.spread = 48.0
		p.gravity = Vector3(0.0, -1.8, 0.0)
		p.initial_velocity_min = 0.85
		p.initial_velocity_max = 1.95
		p.scale_amount_min = 0.75
		p.scale_amount_max = 1.65
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		var qmat: StandardMaterial3D = StandardMaterial3D.new()
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qmat.albedo_texture = foam_tex
		qmat.albedo_color = Color(0.95, 0.99, 1.0, 0.88)
		qmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		qm.material = qmat
		p.mesh = qm
		effects.add_child(p)
		_particle_emitters.append(p)

	var drop_tex: Texture2D = load("res://assets/textures/sprinkler_drop.png") as Texture2D
	if sprinkler != null:
		var sp_p: CPUParticles3D = CPUParticles3D.new()
		sp_p.position = sprinkler.position + Vector3(0.0, 0.24, 0.0)
		sp_p.amount = 64
		sp_p.lifetime = 0.92
		sp_p.direction = Vector3(0.0, 1.0, 0.0)
		sp_p.spread = 56.0
		sp_p.gravity = Vector3(0.0, -6.5, 0.0)
		sp_p.initial_velocity_min = 2.6
		sp_p.initial_velocity_max = 4.2
		sp_p.scale_amount_min = 0.16
		sp_p.scale_amount_max = 0.34
		var dqm: QuadMesh = QuadMesh.new()
		dqm.size = Vector2(0.5, 0.5)
		var dmat: StandardMaterial3D = StandardMaterial3D.new()
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		dmat.albedo_texture = drop_tex
		dmat.albedo_color = Color(0.68, 0.96, 1.0, 0.86)
		dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		dqm.material = dmat
		sp_p.mesh = dqm
		effects.add_child(sp_p)
		_particle_emitters.append(sp_p)

	_add_spatial_loop(effects, "waterfall_loop", Vector3(-14.5, 1.5, -0.9), -3.0, 26.0)
	if sprinkler != null:
		_add_spatial_loop(effects, "sprinkler_loop", sprinkler.position + Vector3(0.0, 0.3, 0.0), -10.0, 14.0)

func _add_spatial_loop(parent: Node3D, audio_name: String, pos: Vector3, vol_db: float, max_dist: float) -> void:
	var path: String = "res://assets/audio/" + audio_name + ".wav"
	if not ResourceLoader.exists(path):
		return
	var res: Resource = load(path)
	if res is AudioStreamWAV:
		var wav: AudioStreamWAV = res as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var ch: int = 2 if wav.stereo else 1
		wav.loop_end = int(float(wav.data.size()) / float(2 * ch))
	var ap: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	ap.stream = res as AudioStream
	ap.position = pos
	ap.volume_db = vol_db
	ap.max_distance = max_dist
	ap.unit_size = 5.0
	ap.autoplay = true
	parent.add_child(ap)

func _cache_palms() -> void:
	if palms_root == null:
		return
	for child in palms_root.get_children():
		if child is Node3D:
			var n: Node3D = child as Node3D
			_palm_nodes.append(n)
			_palm_base_rot.append(n.rotation)

func set_island_time_for_preview(sec: float) -> void:
	skip_intro_fade_for_preview()
	_island_elapsed = maxf(0.0, sec)
	if _island_elapsed < SUNSET_COMPLETE_SEC:
		_dusk_triggered = false
		_implosion_active = false
		_implosion_snapped = false
		_tsunami_active = false
		_tsunami_elapsed = 0.0
		_tsunami_radius = 4.0
		_lighthouse_snuffed = false
		if _flame_wall_outer != null:
			_flame_wall_outer.visible = false
		if _flame_wall_inner != null:
			_flame_wall_inner.visible = false
		if _sun_flare_mesh != null:
			_sun_flare_mesh.visible = false
		if _lighthouse_beam_pivot != null:
			_lighthouse_beam_pivot.visible = true
		if _sky_shader_mat != null:
			_sky_shader_mat.set_shader_parameter("sun_alive", 1.0)
			_sky_shader_mat.set_shader_parameter("sun_flash", 0.0)
		GameState.dusk_countdown_updated.emit(false, 0.0)
	elif _island_elapsed < SUNSET_COMPLETE_SEC + DUSK_COUNTDOWN_SEC:
		_implosion_active = false
		_tsunami_active = false
		if _flame_wall_outer != null:
			_flame_wall_outer.visible = false
		if _flame_wall_inner != null:
			_flame_wall_inner.visible = false
		if _sun_flare_mesh != null:
			_sun_flare_mesh.visible = false
		if _sky_shader_mat != null:
			_sky_shader_mat.set_shader_parameter("sun_alive", 1.0)
			_sky_shader_mat.set_shader_parameter("sun_flash", 0.0)
		_trigger_creepy_dusk_countdown()
		_dusk_time_left = maxf(0.0, DUSK_COUNTDOWN_SEC - (_island_elapsed - SUNSET_COMPLETE_SEC))
		GameState.dusk_countdown_updated.emit(true, _dusk_time_left)
	elif _island_elapsed < SUNSET_COMPLETE_SEC + DUSK_COUNTDOWN_SEC + IMPLOSION_DUR_SEC:
		_trigger_creepy_dusk_countdown()
		_dusk_time_left = 0.0
		_start_sun_implosion()
		_implosion_elapsed = _island_elapsed - (SUNSET_COMPLETE_SEC + DUSK_COUNTDOWN_SEC)
		_update_sun_implosion(0.0)
	else:
		_trigger_creepy_dusk_countdown()
		_dusk_time_left = 0.0
		_implosion_active = false
		_implosion_snapped = true
		if _sun_flare_mesh != null:
			_sun_flare_mesh.visible = false
		if _sky_shader_mat != null:
			_sky_shader_mat.set_shader_parameter("sun_alive", 0.0)
			_sky_shader_mat.set_shader_parameter("sun_flash", 0.0)
		_start_void_expansion_from_sun()
		_tsunami_elapsed = clampf(_island_elapsed - (SUNSET_COMPLETE_SEC + DUSK_COUNTDOWN_SEC + IMPLOSION_DUR_SEC), 0.0, TSUNAMI_DURATION_SEC - 0.5)
		_update_void_expansion(0.0)
	_update_real_sunset(0.0)

func _trigger_creepy_dusk_countdown() -> void:
	if _dusk_triggered:
		return
	_dusk_triggered = true
	_dusk_time_left = DUSK_COUNTDOWN_SEC
	_dusk_last_tick_sec = int(DUSK_COUNTDOWN_SEC)
	AudioManager.set_island_dusk_mix()
	AudioManager.play_sfx("sfx_ending_tone", -8.0, 0.78, 0.82)
	GameState.set_dread_level(0.45)
	GameState.show_status("The sun is sinking beneath the sea... get inside Solamar Apartments!")
	GameState.dusk_countdown_updated.emit(true, _dusk_time_left)

func _start_sun_implosion() -> void:
	if _implosion_active or _tsunami_active:
		return
	_implosion_active = true
	_implosion_elapsed = 0.0
	_implosion_snapped = false
	GameState.dusk_countdown_updated.emit(false, 0.0)
	if _sun_flare_mesh != null:
		_sun_flare_mesh.visible = true
		_sun_flare_mesh.scale = Vector3(0.4, 0.4, 0.4)
	AudioManager.play_sfx("sfx_ending_tone", -2.5, 0.88, 0.92)
	GameState.show_status("THE HORIZON JUST COLLAPSED...")

func _update_sun_implosion(delta: float) -> void:
	if not _implosion_active:
		return
	_implosion_elapsed += delta
	var it: float = clampf(_implosion_elapsed / IMPLOSION_DUR_SEC, 0.0, 1.0)
	if _sun_flare_mesh != null and player != null:
		_sun_flare_mesh.look_at(player.global_position + Vector3(0.0, 1.6, 0.0), Vector3.UP)

	if it < 0.52:
		var f: float = it / 0.52
		var flash_v: float = sin(f * PI * 0.5) * 1.95
		if _sky_shader_mat != null:
			_sky_shader_mat.set_shader_parameter("sun_flash", flash_v)
		if _sun_flare_mesh != null:
			var sc: float = lerpf(0.5, 2.3, f)
			_sun_flare_mesh.scale = Vector3(sc, sc, sc)
	else:
		var c: float = (it - 0.52) / 0.48
		if _sky_shader_mat != null:
			_sky_shader_mat.set_shader_parameter("sun_flash", lerpf(1.95, 0.0, c * c))
			_sky_shader_mat.set_shader_parameter("sun_alive", clampf(1.0 - c * 1.4, 0.0, 1.0))
		if _sun_flare_mesh != null:
			var sc2: float = lerpf(2.3, 0.02, c * c)
			_sun_flare_mesh.scale = Vector3(sc2, sc2, sc2)
		if not _implosion_snapped and c > 0.65:
			_implosion_snapped = true
			AudioManager.play_sfx("sfx_tv_on", -1.5, 0.65, 0.72)

	if it >= 1.0:
		_implosion_active = false
		if _sun_flare_mesh != null:
			_sun_flare_mesh.visible = false
		if _sky_shader_mat != null:
			_sky_shader_mat.set_shader_parameter("sun_alive", 0.0)
			_sky_shader_mat.set_shader_parameter("sun_flash", 0.0)
		_start_void_expansion_from_sun()

func _start_void_expansion_from_sun() -> void:
	if _tsunami_active:
		return
	_tsunami_active = true
	_tsunami_elapsed = 0.0
	_tsunami_radius = 4.0
	_lighthouse_snuffed = false
	if _flame_wall_outer != null:
		_flame_wall_outer.visible = true
	if _flame_wall_inner != null:
		_flame_wall_inner.visible = true
	AudioManager.set_island_tsunami_mix(0.05)
	GameState.show_status("DARK FLAMES ARE SWEEPING ACROSS THE SEA — GET INSIDE!")

func _update_void_expansion(delta: float) -> void:
	if not _tsunami_active or _timeout_resetting:
		return
	_tsunami_elapsed += delta
	var t: float = clampf(_tsunami_elapsed / TSUNAMI_DURATION_SEC, 0.0, 1.0)
	_tsunami_radius = lerpf(4.0, 315.0, pow(t, 1.12))
	var wall_h: float = lerpf(15.0, 62.0, pow(t, 0.85))

	if _flame_wall_outer != null:
		_flame_wall_outer.visible = true
		_flame_wall_outer.position = Vector3(SUN_ORIGIN.x, wall_h * 0.44 - 3.5, SUN_ORIGIN.z)
		_flame_wall_outer.scale = Vector3(_tsunami_radius * 1.18, wall_h, _tsunami_radius)
	if _flame_wall_inner != null:
		_flame_wall_inner.visible = true
		_flame_wall_inner.position = Vector3(SUN_ORIGIN.x, wall_h * 0.50 - 3.5, SUN_ORIGIN.z)
		_flame_wall_inner.scale = Vector3(_tsunami_radius * 1.04, wall_h * 1.18, _tsunami_radius * 0.94)
	if _tsunami_mat != null:
		_tsunami_mat.set_shader_parameter("storm_intensity", clampf(0.32 + t * 0.68, 0.0, 1.0))

	var lh_dist: float = SUN_ORIGIN.distance_to(LIGHTHOUSE_POS)
	if not _lighthouse_snuffed and _tsunami_radius >= lh_dist:
		_lighthouse_snuffed = true
		if _lighthouse_beam_pivot != null:
			_lighthouse_beam_pivot.visible = false
		AudioManager.play_sfx("sfx_tv_on", -6.0, 0.65, 0.72)
		GameState.show_status("The dark flames just swallowed the lighthouse...")

	AudioManager.set_island_tsunami_mix(t)
	GameState.set_dread_level(lerpf(0.45, 0.98, t))
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.fog_light_color = Color(0.26, 0.08, 0.12).lerp(Color(0.01, 0.006, 0.014), t)
		env.fog_density = lerpf(0.0024, 0.036, t * t)

	var dist_to_player: float = Vector2(player.global_position.x - SUN_ORIGIN.x, player.global_position.z - SUN_ORIGIN.z).length()
	if _tsunami_radius >= dist_to_player - 1.8 or t >= 1.0:
		_on_tsunami_engulfed_player()

func _on_tsunami_engulfed_player() -> void:
	if _timeout_resetting:
		return
	_timeout_resetting = true
	player.set_controls_locked(true)
	AudioManager.play_sfx("sfx_tv_on", -1.0, 0.75, 0.82)
	GameState.set_dread_level(1.0)
	GameState.show_status("THE DARKNESS SWALLOWED THE ISLAND.")
	if retro_overlay != null and retro_overlay.has_method("set_warp_level"):
		retro_overlay.call("set_warp_level", 0.78)
	var reset_tw: Tween = create_tween()
	reset_tw.tween_interval(2.8)
	reset_tw.tween_callback(_finish_tsunami_reset)

func _finish_tsunami_reset() -> void:
	_timeout_resetting = false
	_dusk_triggered = false
	_implosion_active = false
	_tsunami_active = false
	_tsunami_elapsed = 0.0
	_tsunami_radius = 4.0
	_lighthouse_snuffed = false
	_island_elapsed = 0.0
	_dusk_time_left = DUSK_COUNTDOWN_SEC
	if _flame_wall_outer != null:
		_flame_wall_outer.visible = false
	if _flame_wall_inner != null:
		_flame_wall_inner.visible = false
	if _sun_flare_mesh != null:
		_sun_flare_mesh.visible = false
	if _lighthouse_beam_pivot != null:
		_lighthouse_beam_pivot.visible = true
	if _sky_shader_mat != null:
		_sky_shader_mat.set_shader_parameter("sun_alive", 1.0)
		_sky_shader_mat.set_shader_parameter("sun_flash", 0.0)
	GameState.dusk_countdown_updated.emit(false, 0.0)
	GameState.set_dread_level(0.0)
	if retro_overlay != null and retro_overlay.has_method("set_warp_level"):
		retro_overlay.call("set_warp_level", 0.0)
	AudioManager.set_island_mix(false)
	player.global_position = Vector3(-6.8, 0.05, 14.8)
	player.set_look_angles(-28.0, -5.0)
	player.set_controls_locked(false)
	GameState.show_status("August 14, 1999 — 3:42 PM again...")

func _update_real_sunset(delta: float) -> void:
	_island_elapsed += delta
	var sunset_t: float = 0.0
	var high_dir: Vector3 = Vector3(0.16, 0.44, 0.88).normalized()
	# Exact calibration against sun disc visible radius (~0.058):
	# At t=240s (01:00): sun sits full & golden right on top of the ocean (y = +0.071)
	# At t=270s (00:30): sun sits exact half-disc sliced by sea (y = +0.008)
	# At t=295s (00:05): glowing final sliver still visibly sinking!
	# At t=300s (00:00): final top sliver vanishes BENEATH the ocean at EXACT 00:00 -> IMMEDIATE FLASH!
	var horizon_kiss_dir: Vector3 = Vector3(48.0, 18.6, 255.0).normalized()
	var exact_submerge_dir: Vector3 = Vector3(48.0, -14.8, 255.0).normalized()
	var sun_dir: Vector3 = high_dir

	if _island_elapsed < SUNSET_BEGIN_SEC:
		var p0: float = clampf(_island_elapsed / SUNSET_BEGIN_SEC, 0.0, 1.0)
		sunset_t = p0 * 0.10
		sun_dir = high_dir.slerp(horizon_kiss_dir, p0 * 0.14).normalized()
	elif _island_elapsed < SUNSET_COMPLETE_SEC:
		var st: float = clampf((_island_elapsed - SUNSET_BEGIN_SEC) / (SUNSET_COMPLETE_SEC - SUNSET_BEGIN_SEC), 0.0, 1.0)
		sunset_t = lerpf(0.10, 0.62, st)
		sun_dir = high_dir.slerp(horizon_kiss_dir, lerpf(0.14, 1.0, st)).normalized()
	else:
		var cd_t: float = clampf((_island_elapsed - SUNSET_COMPLETE_SEC) / DUSK_COUNTDOWN_SEC, 0.0, 1.0)
		sunset_t = lerpf(0.62, 0.86, cd_t)
		sun_dir = horizon_kiss_dir.slerp(exact_submerge_dir, cd_t).normalized()
		if not _dusk_triggered:
			_trigger_creepy_dusk_countdown()

	_current_sun_dir = sun_dir

	if _sky_shader_mat != null:
		_sky_shader_mat.set_shader_parameter("sunset_t", sunset_t)
		_sky_shader_mat.set_shader_parameter("sun_dir", sun_dir)

	if sun_light != null:
		var light_pitch: float = lerpf(-38.0, -14.0, clampf(sunset_t / 0.72, 0.0, 1.0))
		sun_light.rotation_degrees = Vector3(light_pitch, lerpf(16.0, 22.0, sunset_t), 0.0)
		var to_sun: float = clampf(sunset_t / 0.60, 0.0, 1.0)
		var to_dusk: float = clampf((sunset_t - 0.56) / 0.44, 0.0, 1.0)
		var dead_mult: float = 0.25 if (_tsunami_active or _implosion_snapped) else 1.0
		sun_light.light_color = Color(1.0, 0.94, 0.82).lerp(Color(1.0, 0.48, 0.22), to_sun).lerp(Color(0.36, 0.18, 0.34), to_dusk)
		sun_light.light_energy = lerpf(0.92, 0.68, to_sun) * lerpf(1.0, 0.30, to_dusk) * dead_mult
		sun_light.shadow_opacity = (1.0 - smoothstep(0.50, 0.68, sunset_t)) * dead_mult

	if world_env != null and world_env.environment != null and not _tsunami_active:
		var env: Environment = world_env.environment
		var to_sun2: float = clampf(sunset_t / 0.60, 0.0, 1.0)
		var to_dusk2: float = clampf((sunset_t - 0.56) / 0.44, 0.0, 1.0)
		env.ambient_light_color = Color(0.24, 0.44, 0.82).lerp(Color(0.56, 0.24, 0.32), to_sun2).lerp(Color(0.14, 0.08, 0.20), to_dusk2)
		env.ambient_light_energy = lerpf(0.32, 0.24, to_sun2) * lerpf(1.0, 0.58, to_dusk2)
		env.fog_light_color = Color(0.12, 0.48, 0.84).lerp(Color(0.84, 0.34, 0.22), to_sun2).lerp(Color(0.20, 0.06, 0.11), to_dusk2)
		env.fog_density = lerpf(0.0010, 0.0020, to_sun2) + to_dusk2 * 0.0024

	var water_dark: float = clampf((sunset_t - 0.35) / 0.52, 0.0, 1.0)
	if _ocean_water_mat != null:
		_ocean_water_mat.set_shader_parameter("shallow_color", Color(0.02, 0.48, 0.76).lerp(Color(0.20, 0.08, 0.16), water_dark))
		_ocean_water_mat.set_shader_parameter("deep_color", Color(0.01, 0.18, 0.58).lerp(Color(0.03, 0.02, 0.08), water_dark))
		_ocean_water_mat.set_shader_parameter("sparkle_intensity", lerpf(2.40, 0.42, water_dark))
	if _lagoon_water_mat != null:
		_lagoon_water_mat.set_shader_parameter("shallow_color", Color(0.02, 0.52, 0.76).lerp(Color(0.14, 0.08, 0.18), water_dark))
		_lagoon_water_mat.set_shader_parameter("deep_color", Color(0.01, 0.22, 0.60).lerp(Color(0.03, 0.03, 0.10), water_dark))

	if _sun_reflection_mesh != null and _sun_reflection_mat != null:
		var ref_a: float = lerpf(0.10, 0.34, clampf(sunset_t / 0.55, 0.0, 1.0)) * (1.0 - smoothstep(0.66, 0.85, sunset_t))
		if _tsunami_active or _implosion_snapped:
			ref_a = 0.0
		_sun_reflection_mesh.visible = ref_a > 0.015
		_sun_reflection_mat.albedo_color = Color(1.0, 0.52, 0.20, maxf(0.0, ref_a))

	if _lighthouse_beam_mat != null and not _lighthouse_snuffed:
		_lighthouse_beam_mat.set_shader_parameter("beam_alpha", lerpf(0.16, 0.56, sunset_t))

	if _dusk_triggered and not _implosion_active and not _tsunami_active and not _timeout_resetting:
		_dusk_time_left = maxf(0.0, _dusk_time_left - delta)
		GameState.dusk_countdown_updated.emit(true, _dusk_time_left)
		var cur_sec: int = int(ceil(_dusk_time_left))
		if cur_sec < _dusk_last_tick_sec:
			_dusk_last_tick_sec = cur_sec
			if cur_sec <= 15 and cur_sec > 0:
				AudioManager.play_sfx("sfx_padlock_click", -7.0, 0.72, 0.76)
		if _dusk_time_left <= 0.0:
			_start_sun_implosion()

func _physics_process(delta: float) -> void:
	var bag_hit_center: Vector3 = BAG_ANCHOR_POS + Vector3(0.0, -0.82, 0.0)
	var i: int = _active_projectiles.size() - 1
	while i >= 0:
		var rec: Dictionary = _active_projectiles[i]
		var rb: RigidBody3D = rec["body"] as RigidBody3D
		rec["age"] = float(rec["age"]) + delta
		if not is_instance_valid(rb) or float(rec["age"]) > 8.0:
			if is_instance_valid(rb):
				rb.queue_free()
			_active_projectiles.remove_at(i)
		else:
			if not GameState.key_bag_knocked_down and not _bag_falling:
				if rb.global_position.distance_to(bag_hit_center) <= 1.15:
					knock_down_key_bag()
		i -= 1

	if _bag_falling and _hanging_bag_pivot != null:
		_bag_fall_vel += 14.5 * delta
		_hanging_bag_pivot.position.y -= _bag_fall_vel * delta
		_hanging_bag_pivot.rotation.z += delta * 2.8
		if _hanging_bag_pivot.position.y <= BAG_GROUND_POS.y + 0.72:
			_bag_falling = false
			_bag_on_ground = true
			_hanging_bag_pivot.visible = false
			AudioManager.play_sfx("sfx_step_stone", -4.0, 0.82, 0.92)
			_sync_key_state()

func _process(delta: float) -> void:
	# Update Nokia phone LIVE TRANSLATE lock reticle (even while time is frozen!)
	if GameState.phone_screen == "translate" and hud != null and hud.has_method("set_phone_scan_target"):
		if GameState.is_time_frozen:
			hud.call("set_phone_scan_target", "frozen", "")
		else:
			var tgt: Interactable = _find_targeted_island_note()
			if tgt != null:
				hud.call("set_phone_scan_target", "letter", tgt.note_id)
			elif _is_aiming_at_sun():
				hud.call("set_phone_scan_target", "sun", "")
			else:
				hud.call("set_phone_scan_target", "none", "")

	# When Secret SUN-SCAN Time-Freeze is active, FREEZE the entire world while player moves freely!
	if GameState.is_time_frozen:
		return

	_time += delta
	_update_real_sunset(delta)
	if _implosion_active:
		_update_sun_implosion(delta)
	if _tsunami_active:
		_update_void_expansion(delta)

	for i in range(_palm_nodes.size()):
		var n: Node3D = _palm_nodes[i]
		var br: Vector3 = _palm_base_rot[i]
		var ph: float = float(i) * 1.17
		n.rotation.x = br.x + sin(_time * 1.05 + ph) * 0.018
		n.rotation.z = br.z + cos(_time * 0.88 + ph * 0.7) * 0.022

	if _hanging_bag_pivot != null and _hanging_bag_pivot.visible and not _bag_falling:
		_hanging_bag_pivot.rotation.z = sin(_time * 1.9) * 0.10
		_hanging_bag_pivot.rotation.x = cos(_time * 1.4) * 0.06

	if _fallen_key_model != null and _fallen_key_pickup != null and _fallen_key_pickup.visible:
		_fallen_key_model.position.y = 0.04 + sin(_time * 2.5) * 0.014
		_fallen_key_model.rotation.y += delta * 0.55

	if lifebuoy != null:
		lifebuoy.position.y = _lifebuoy_base_y + sin(_time * 1.7) * 0.045
		lifebuoy.rotation.x = sin(_time * 1.3) * 0.06
		lifebuoy.rotation.z = cos(_time * 1.1) * 0.06
		lifebuoy.rotation.y += delta * 0.14

	if sprinkler_cone != null:
		sprinkler_cone.rotation.y += delta * 2.4

	if _lighthouse_beam_pivot != null:
		_lighthouse_beam_pivot.rotation.y += delta * 0.46

	for b_cfg in _sailboats:
		var bn: Node3D = b_cfg["node"] as Node3D
		if bn == null:
			continue
		var ph: float = _time * float(b_cfg["speed"]) + float(b_cfg["phase"])
		var bx: float = float(b_cfg["cx"]) + sin(ph) * float(b_cfg["amp"])
		var bz: float = float(b_cfg["cz"]) + cos(ph * 0.7) * 4.5
		var dir_x: float = cos(ph)
		bn.position = Vector3(bx, -0.35 + sin(_time * 1.4 + ph) * 0.14, bz)
		bn.rotation.y = 0.0 if dir_x >= 0.0 else PI
		bn.rotation.z = sin(_time * 1.1 + ph) * 0.055
		bn.rotation.x = cos(_time * 0.9 + ph) * 0.035

	for g_cfg in _seabirds:
		var g_node: Node3D = g_cfg["node"] as Node3D
		var lp: Node3D = g_cfg["l_piv"] as Node3D
		var rp: Node3D = g_cfg["r_piv"] as Node3D
		var ctr: Vector3 = g_cfg["center"] as Vector3
		var rad: float = float(g_cfg["radius"])
		var ang: float = _time * float(g_cfg["speed"]) + float(g_cfg["phase"])
		var gx: float = ctr.x + cos(ang) * rad
		var gz: float = ctr.z + sin(ang) * rad * 0.75
		var gy: float = ctr.y + sin(ang * 2.0) * 1.6
		g_node.position = Vector3(gx, gy, gz)
		g_node.rotation.y = -ang
		var flap: float = sin(_time * 5.2 + float(g_cfg["phase"]) * 3.0) * 0.42
		lp.rotation.z = flap
		rp.rotation.z = -flap

	if not _pier_voice_fired and player != null and player.global_position.z > 22.0 and player.global_position.x > 12.0:
		_pier_voice_fired = true
		AudioManager.play_voice_once("vo_03_pier_sunset")

func _on_note_opened(_note_id: String) -> void:
	if not _dusk_triggered and not _tsunami_active and not GameState.is_time_frozen:
		AudioManager.set_island_mix(true)

func _on_note_closed(_note_id: String) -> void:
	if not _dusk_triggered and not _tsunami_active and not GameState.is_time_frozen:
		AudioManager.set_island_mix(false)
