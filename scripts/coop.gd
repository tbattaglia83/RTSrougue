class_name Coop
extends Node
## Joins the game to the connection (Net) when friends play together. The host's PC runs the real game and sends
## what happened; a guest's PC shows it and sends orders. Main owns one of these.

## A guest shows every snapshot a little late, so that one the internet delayed still comes in time and units
## glide instead of stopping and jumping. The wait follows the connection, up to this many seconds.
const MOST_WAIT := 0.25
const REMEMBER := 30           # snapshots, to judge the connection by

var main: Node
var playing := false
var loading := true            # guest: the stage isn't there yet, so keep the snapshots
var wait := 0.0
var _queue: Array = []         # guest: [host's world time, bytes]
var _offsets: Array = []       # when snapshots came in, minus the host's time in them
var _names := {}               # who was here last time


func _init(owner_: Node) -> void:
	main = owner_
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	Net.game_version = "%d.%x" % [Snapshot.VERSION, Snapshot.fingerprint()]
	Net.roster_changed.connect(_on_roster)
	Net.started.connect(_on_started)
	Net.ended.connect(_on_ended)
	Net.player_joined.connect(_on_joined)
	Net.snapshot_due.connect(func():
		if _has_world():
			Net.send_snapshot(Snapshot.update(main.world)))
	Net.command_received.connect(func(from, data):
		# who it is comes from the connection, never from the message
		if _has_world() and Net.seats.has(from):
			main.world.command(Net.seats[from], Snapshot.unpack_command(data)))
	Net.full_state_received.connect(_on_full)
	Net.snapshot_received.connect(_on_snapshot)
	main.stage_ready.connect(_on_stage_ready)


func _has_world() -> bool:
	return is_instance_valid(main.world) and main.world.is_node_ready()


func _on_roster() -> void:
	if not Net.online():
		playing = false
		_names = {}
		Run.players = {0: "Host"}
		Run.me = 0
		Run.hosting = false
		return
	var now := {}
	for id in Net.players:
		now[Net.seats[id]] = Net.players[id]
	Run.players = now
	Run.me = Net.seats.get(Net.my_id(), 0)
	Run.hosting = Net.in_charge()
	if playing and Net.in_charge() and _has_world():
		for seat in _names:
			if not now.has(seat):
				_tell("%s left the game" % _names[seat], seat)
		for seat in now:
			if not _names.has(seat):
				_tell("%s is here" % now[seat], seat)
	_names = now


## Host: a line of text for everyone.
func _tell(text: String, seat: int) -> void:
	var w: World = main.world
	if w.events:
		w.events.open()
	w.message.emit(text, UI.PLAYERS[seat])
	if w.events:
		w.events.close()


func _on_started(settings: Dictionary) -> void:
	playing = true
	loading = true
	_queue = []
	if Net.in_charge():
		main.start_run(clampi(int(settings.get("diff", 1)), 0, DB.DIFFICULTY.size() - 1), settings.get("cont") == true)


func _on_ended(message: String) -> void:
	# before the start, the lobby is open and says it
	if playing or is_instance_valid(main.world):
		playing = false
		get_tree().paused = false
		main.show_menu()
		main.open_lobby(message)


# ------------------------------------------------------------------------ host
func _on_stage_ready(w: World) -> void:
	if w.puppet:
		loading = false
		w.ordered.connect(func(cmd): Net.send_command(Snapshot.pack_command(cmd)))
	elif Net.online():
		Net.send_full_state(Snapshot.full(w))


func _on_joined(id: int) -> void:
	# without a world, the next stage_ready is for them too
	if _has_world():
		if main.world.events and Net.players.size() == 2:
			main.world.events.take()   # what happened while nobody was watching
		Net.send_full_state(Snapshot.full(main.world), id)


# ----------------------------------------------------------------------- guest
func _on_full(data: PackedByteArray) -> void:
	loading = true
	_queue = []
	_offsets = []
	if not await main.join_stage(data):
		Net.end(Net.OLD_VERSION)


func _on_snapshot(data: PackedByteArray) -> void:
	if data.size() < 8:
		return
	var t := data.decode_float(4)
	var off := Time.get_ticks_msec() / 1000.0 - t
	if _queue.is_empty() or _queue[-1][0] != t:   # the same time again: the host's game is paused
		# after a pause or a long cut, what was known about the connection is no use
		if not _offsets.is_empty() and (off > _offsets.max() + 0.5 or off < _offsets.min() - 0.5):
			_offsets = []
		_offsets.append(off)
		if _offsets.size() > REMEMBER:
			_offsets.pop_front()
		var want := clampf(_offsets.max() - _offsets.min(), 0.0, MOST_WAIT)
		wait = want if want > wait else move_toward(wait, want, 0.01)
	_queue.append([t, data])


func _process(_delta: float) -> void:
	if _queue.is_empty() or loading or not _has_world() or not main.world.puppet:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var base: float = _offsets.min() if not _offsets.is_empty() else 0.0
	# far behind, after a cut or a slow moment here: catch up at once
	while not _queue.is_empty() and (_queue.size() > 6 or now >= _queue[0][0] + base + wait):
		Snapshot.apply(main.world, _queue.pop_front()[1])
