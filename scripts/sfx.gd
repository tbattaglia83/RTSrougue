extends Node
## Sound effects with simple limits, so a hundred guns don't play at once.

const GAP := {shot = 0.05, bite = 0.07, turret = 0.07, spit = 0.08, boom = 0.09, die = 0.06, cannon = 0.08, ready = 0.2, ability = 0.1}

var listener := Vector2(64, 64)
var muted := false
var tap := Callable()         # online host: also told about every sound the rules make, see events.gd
var _streams := {}
var _players: Array = []
var _last := {}
var _music: AudioStreamPlayer
var _two: AudioStreamSynchronized     # the calm music, and drums over it that only play during fights
var _heat := 0.0
var _want_heat := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus in ["Effects", "Music"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	var s: AudioStreamOggVorbis = load("res://assets/sfx/music.ogg")
	s.loop = true
	var drums: AudioStreamWAV = load("res://assets/sfx/music_fight.wav")
	drums.loop_mode = AudioStreamWAV.LOOP_FORWARD
	drums.loop_end = int(32.0 * drums.mix_rate)
	_two = AudioStreamSynchronized.new()
	_two.stream_count = 2
	_two.set_sync_stream(0, s)
	_two.set_sync_stream(1, drums)
	_two.set_sync_stream_volume(1, -60.0)
	_music.stream = _two
	_music.bus = "Music"
	_music.volume_db = -11.0
	add_child(_music)


## Sounds still playing when the game quits would be reported as leaks.
func _exit_tree() -> void:
	for p: AudioStreamPlayer in _players + [_music]:
		p.stop()
		p.stream = null
	_streams.clear()
	OS.delay_msec(80)   # the mixer lets go of them on its next turns


## 0 = calm, 1 = a battle. The drums come in quickly and leave slowly.
func heat(k: float) -> void:
	_want_heat = k


func _process(delta: float) -> void:
	if _heat != _want_heat:
		_heat = move_toward(_heat, _want_heat, delta * (0.8 if _want_heat > _heat else 0.18))
		_two.set_sync_stream_volume(1, linear_to_db(maxf(0.001, _heat)))


func music(on: bool) -> void:
	if on and not _music.playing:
		_music.play()
	elif not on:
		_music.stop()


func toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)


func play(sound: String, db := -4.0) -> void:
	if tap.is_valid():
		tap.call(sound, null)
	_play(sound, db)


func _play(sound: String, db: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last.get(sound, -9.0) < GAP.get(sound, 0.03):
		return
	_last[sound] = now
	if not _streams.has(sound):
		_streams[sound] = load("res://assets/sfx/%s.wav" % sound)
	for p: AudioStreamPlayer in _players:
		if not p.playing:
			p.stream = _streams[sound]
			p.volume_db = db
			p.pitch_scale = randf_range(0.94, 1.06) if GAP.has(sound) else 1.0
			p.play()
			return


## Quieter with distance from the camera; silent when far away.
func at(sound: String, p: Vector2) -> void:
	if tap.is_valid():
		tap.call(sound, p)
	var dist := p.distance_to(listener)
	if dist < 42.0:
		_play(sound, -6.0 - dist * 0.45)
