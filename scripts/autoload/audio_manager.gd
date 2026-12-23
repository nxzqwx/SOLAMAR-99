extends Node

const AUDIO_DIR: String = "res://assets/audio/"
const VOICE_DIR: String = "res://assets/audio/voice/"

var _music_players: Dictionary = {}
var _target_db: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0
var _streams: Dictionary = {}
var _voice_player: AudioStreamPlayer = null
var _voice_duck_db: float = 0.0

const LOOP_TRACKS: Array[String] = [
	"island_theme",
	"note_piano",
	"ocean_breeze",
	"hallway_ambience",
	"stairs_dread",
	"stairs_sub_peak",
	"backrooms_hum",
	"fluorescent_buzz",
	"hospital_ambience",
]

const SFX_LIST: Array[String] = [
	"sfx_step_stone",
	"sfx_step_wood",
	"sfx_step_grass",
	"sfx_step_sand",
	"sfx_step_carpet",
	"sfx_paper",
	"sfx_door_locked",
	"sfx_door_creak",
	"sfx_transition",
	"sfx_ending_tone",
	"sfx_key_pickup",
	"sfx_padlock_click",
	"sfx_padlock_unlock",
	"sfx_drawer_open",
	"sfx_tv_on",
	"sfx_vhs_warp",
	"sfx_camera_shutter",
]

func _ready() -> void:
	for track_name in LOOP_TRACKS:
		var stream: AudioStream = _load_wav(track_name, true)
		if stream == null:
			continue
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "Track_" + track_name
		p.stream = stream
		p.volume_db = -80.0
		p.bus = "Master"
		add_child(p)
		_music_players[track_name] = p
		_target_db[track_name] = -80.0

	for sfx_name in SFX_LIST:
		var stream: AudioStream = _load_wav(sfx_name, false)
		if stream != null:
			_streams[sfx_name] = stream

	for i in range(12):
		var sp: AudioStreamPlayer = AudioStreamPlayer.new()
		sp.name = "SFX_" + str(i)
		sp.bus = "Master"
		add_child(sp)
		_sfx_pool.append(sp)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "VoiceNarrationPlayer"
	_voice_player.bus = "Master"
	_voice_player.volume_db = 1.5
	add_child(_voice_player)

func _load_wav(base_name: String, loop_enabled: bool) -> AudioStream:
	var path: String = AUDIO_DIR + base_name + ".wav"
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if res is AudioStreamWAV:
		var wav: AudioStreamWAV = res as AudioStreamWAV
		if loop_enabled:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var bytes_per_sample: int = 2
			if wav.format == AudioStreamWAV.FORMAT_8_BITS:
				bytes_per_sample = 1
			var channels: int = 2 if wav.stereo else 1
			wav.loop_end = int(float(wav.data.size()) / float(bytes_per_sample * channels))
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
		return wav
	return res as AudioStream

func _process(delta: float) -> void:
	var want_duck: float = -7.5 if (_voice_player != null and _voice_player.playing) else 0.0
	_voice_duck_db = move_toward(_voice_duck_db, want_duck, delta * 16.0)

	var rate: float = delta * 24.0
	for track_name in _music_players.keys():
		var p: AudioStreamPlayer = _music_players[track_name] as AudioStreamPlayer
		var raw_tgt: float = float(_target_db.get(track_name, -80.0))
		var tgt: float = raw_tgt + (_voice_duck_db if raw_tgt > -75.0 else 0.0)
		if raw_tgt > -75.0 and not p.playing:
			p.volume_db = -80.0
			p.play()
		p.volume_db = move_toward(p.volume_db, tgt, rate)
		if raw_tgt <= -78.0 and p.volume_db <= -77.5 and p.playing:
			p.stop()

func set_track_db(track_name: String, db: float) -> void:
	if _target_db.has(track_name):
		_target_db[track_name] = db

func silence_all_music() -> void:
	for k in _target_db.keys():
		_target_db[k] = -80.0

func set_island_mix(reading_note: bool = false) -> void:
	silence_all_music()
	set_track_db("ocean_breeze", -13.5)
	if reading_note:
		set_track_db("island_theme", -17.0)
		set_track_db("note_piano", -6.5)
	else:
		set_track_db("island_theme", -6.5)
		set_track_db("note_piano", -80.0)

func set_island_dusk_mix() -> void:
	silence_all_music()
	set_track_db("ocean_breeze", -10.5)
	set_track_db("stairs_dread", -13.0)
	set_track_db("hallway_ambience", -16.5)

func set_island_tsunami_mix(progress_01: float) -> void:
	# Outer-Wilds-style escalating existential dread crescendo as the PS1 Darkness Tsunami engulfs the island!
	var t: float = clampf(progress_01, 0.0, 1.0)
	silence_all_music()
	set_track_db("ocean_breeze", lerpf(-10.0, -5.0, t))
	set_track_db("stairs_dread", lerpf(-12.5, -2.5, t))
	set_track_db("stairs_sub_peak", lerpf(-34.0, -3.5, t * t))
	set_track_db("backrooms_hum", lerpf(-38.0, -8.0, t))

func set_apartment_depth_mix(depth_t: float, in_backrooms: bool, reading_final: bool) -> void:
	silence_all_music()
	if reading_final:
		set_track_db("backrooms_hum", -18.0)
		set_track_db("note_piano", -6.0)
		return
	if in_backrooms:
		set_track_db("backrooms_hum", -7.5)
		set_track_db("fluorescent_buzz", -14.0)
		set_track_db("stairs_sub_peak", -19.0)
		return
	if depth_t <= 0.04:
		set_track_db("hallway_ambience", -8.0)
	else:
		set_track_db("hallway_ambience", lerpf(-8.0, -52.0, clampf(depth_t * 2.2, 0.0, 1.0)))
		set_track_db("stairs_dread", lerpf(-22.0, -7.5, clampf(depth_t * 1.4, 0.0, 1.0)))
		if depth_t > 0.45:
			var sub_t: float = clampf((depth_t - 0.45) / 0.55, 0.0, 1.0)
			set_track_db("stairs_sub_peak", lerpf(-40.0, -10.5, sub_t))
			set_track_db("backrooms_hum", lerpf(-44.0, -14.0, sub_t))

func set_hospital_mix() -> void:
	silence_all_music()
	if _music_players.has("hospital_ambience"):
		var hp: AudioStreamPlayer = _music_players["hospital_ambience"] as AudioStreamPlayer
		hp.stop()
		hp.volume_db = -4.5
		hp.play()
		_target_db["hospital_ambience"] = -4.5

func play_sfx(sfx_name: String, volume_db: float = -4.0, pitch_min: float = 0.96, pitch_max: float = 1.04) -> void:
	if not _streams.has(sfx_name):
		return
	var sp: AudioStreamPlayer = _sfx_pool[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_pool.size()
	sp.stream = _streams[sfx_name] as AudioStream
	sp.volume_db = volume_db
	sp.pitch_scale = randf_range(pitch_min, pitch_max)
	sp.play()

func play_footstep(surface: String) -> void:
	var key: String = "sfx_step_" + surface
	if not _streams.has(key):
		key = "sfx_step_stone"
	play_sfx(key, -11.5, 0.90, 1.12)

func play_voice_once(line_id: String, delay_sec: float = 0.0) -> void:
	if GameState.voice_played.has(line_id):
		return
	GameState.voice_played[line_id] = true
	if delay_sec > 0.01:
		get_tree().create_timer(delay_sec).timeout.connect(func() -> void: play_voice(line_id))
	else:
		play_voice(line_id)

func play_voice(line_id: String) -> void:
	# Searches BOTH assets/audio/voice/ and assets/audio/, and falls back to raw FileAccess MP3/WAV loading
	# so newly dropped ElevenLabs files ALWAYS play even without a manual Godot editor re-import!
	if _voice_player == null:
		return
	var candidates: Array[String] = [
		VOICE_DIR + line_id + ".mp3",
		AUDIO_DIR + line_id + ".mp3",
		VOICE_DIR + line_id + ".wav",
		AUDIO_DIR + line_id + ".wav",
		VOICE_DIR + line_id + ".ogg",
		AUDIO_DIR + line_id + ".ogg",
	]
	for p in candidates:
		var stream: AudioStream = null
		if ResourceLoader.exists(p):
			stream = load(p) as AudioStream
		elif FileAccess.file_exists(p):
			if p.ends_with(".mp3"):
				var mp3: AudioStreamMP3 = AudioStreamMP3.new()
				mp3.data = FileAccess.get_file_as_bytes(p)
				mp3.loop = false
				stream = mp3
		if stream == null:
			continue
		if stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = false
		elif stream is AudioStreamWAV:
			(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
		_voice_player.stop()
		_voice_player.stream = stream
		_voice_player.play()
		return
