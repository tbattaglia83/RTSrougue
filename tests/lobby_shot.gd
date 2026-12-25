extends Node
## Pictures of the lobby. Needs a relay on this PC and a display:
## godot --path . --position 9000,9000 --audio-driver Dummy res://tests/lobby_shot.tscn -- --relay=ws://127.0.0.1:8787 --port=0 --out=C:/some/folder

var out := "shots"
var main: Node


func snap(what: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, what])
	print("saved ", what)


func press(text: String) -> void:
	for b in main.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			b.pressed.emit()
			return
	print("FAIL: no button ", text)


## A guest with a connection of its own, inside this program.
func friend(who: String) -> Node:
	var holder := Node.new()
	add_child(holder)
	get_tree().set_multiplayer(SceneMultiplayer.new(), holder.get_path())
	var n: Node = load("res://scripts/net/net.gd").new()
	n.name = "Net"
	n.keep_clock = true
	holder.add_child(n)
	n.my_name = who
	n.game_version = Net.game_version
	return n


func wait(secs: float) -> void:
	await get_tree().create_timer(secs, true, false, true).timeout


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	Net.my_name = "Tim"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait(1.5)
	await snap("menu")
	press("Play with friends")
	await wait(0.2)
	var typed: LineEdit = main.find_children("*", "LineEdit", true, false)[1]
	typed.text = "BCDFG"
	press("Join")
	while Net.online():
		await wait(0.1)
	await wait(0.2)
	await snap("lobby_join_error")
	press("Host a game")
	while Net.code() == "":
		await wait(0.1)
	var ana := friend("Ana")
	ana.host()
	while ana.code() == "":
		await wait(0.1)
	Net.join(ana.code())
	while Net.state != Net.State.LOBBY:
		await wait(0.1)
	ana.choose({diff = 2})
	await wait(0.5)
	await snap("lobby_guest")
	press("Leave")
	press("Host a game")
	while Net.code() == "":
		await wait(0.1)
	ana.join(Net.code())
	while Net.players.size() < 2:
		await wait(0.1)
	await wait(0.3)
	await snap("lobby_host")
	press("Start")
	await wait(9.0)
	await snap("lobby_playing")
	# as a bad line would
	ana._peer._link.cut()
	ana._peer._link = null
	ana._peer.lost = true
	ana._peer._retry_in = 999.0
	await wait(3.0)
	await snap("lobby_waiting")
	Net.leave()
	ana.leave()
	await wait(0.3)
	get_tree().quit()
