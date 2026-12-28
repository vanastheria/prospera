extends "res://scripts/mp_common.gd"
# Automated multiplayer test bot: --name=Alice --x=24 --y=40 [--relogin]
var state := {}
var bot_name := "Alice"
var spot := Vector2(24, 40)
var relogin := false
var password := "prospera-test"
var mode := "" # "", relogin, wrongpass, doublelogin
var step := 0
var wait := 0.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="): bot_name = a.trim_prefix("--name=")
		if a.begins_with("--x="): spot.x = float(a.trim_prefix("--x="))
		if a.begins_with("--y="): spot.y = float(a.trim_prefix("--y="))
		if a == "--relogin": relogin = true
		if a.begins_with("--password="): password = a.trim_prefix("--password=")
		if a.begins_with("--mode="): mode = a.trim_prefix("--mode=")
	var cfg = JSON.parse_string(FileAccess.get_file_as_string("res://config/prospera_config.json"))
	var url := str(cfg.get("server_url", "ws://127.0.0.1:7777")) if cfg is Dictionary else "ws://127.0.0.1:7777"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--url="): url = a.trim_prefix("--url=")
		if a.begins_with("--host="): url = "ws://" + a.trim_prefix("--host=") + ":7777"
	var peer := WebSocketMultiplayerPeer.new()
	if peer.create_client(url) != OK: print("BOT_FAIL connect"); get_tree().quit(1); return
	multiplayer.multiplayer_peer = peer
	print("BOT connecting ", bot_name)
	await multiplayer.connected_to_server
	print("BOT connected ", bot_name)
	if mode in ["relogin", "wrongpass", "doublelogin", "hold", "check"]:
		rpc_login.rpc_id(1, bot_name, "wrong-password" if mode == "wrongpass" else password)
	else:
		rpc_register.rpc_id(1, bot_name, password)

func rpc_state(s: Dictionary) -> void: state = s
func rpc_result(ok: bool, msg: String, data: Dictionary) -> void:
	print("BOT ", bot_name, " result ok=", ok, " msg=", msg, " data=", data)
	if data.get("registered", false):
		rpc_login.rpc_id(1, bot_name, password)
	if mode in ["wrongpass", "doublelogin"] and not ok:
		print("BOT_EXPECTED_FAIL ", bot_name, " mode=", mode, " msg=", msg)
		get_tree().quit(0)

func _my_plot() -> Dictionary:
	for p in state.get("plots", []):
		if p.owner == bot_name: return p
	return {}

func _process(delta: float) -> void:
	if state.is_empty(): return
	wait -= delta
	if wait > 0: return
	wait = 0.4
	step += 1
	if mode == "hold":
		if step == 20: get_tree().quit(0)
		return
	if mode in ["wrongpass", "doublelogin"]:
		return # rpc_result quits on expected failure
	if mode == "check":
		if step == 2:
			var p := _my_plot()
			print("BOT_CHECK ", bot_name, " coins=", state.coins, " day=", state.day,
				" plot=", p.get("id", -1), " owner=", p.get("owner", ""))
			get_tree().quit(0)
		return
	if relogin or mode == "relogin":
		if step == 2:
			var p := _my_plot()
			print("BOT_RELOGIN ", bot_name, " coins=", state.coins, " gold=", state.gold,
				" tool=", state.tool, " plot=", p.get("id", -1), " warehouse=", state.warehouse)
			get_tree().quit(0 if int(state.tool) >= 0 and not p.is_empty() else 1)
		return
	match step:
		1: rpc_action.rpc_id(1, "buy_tool", {"index": 0})
		2: rpc_action.rpc_id(1, "survey", {"x": spot.x, "y": spot.y})
		3: rpc_action.rpc_id(1, "rent", {"x": spot.x, "y": spot.y, "days": 30})
		4: rpc_action.rpc_id(1, "pan", {})
		5:
			# wait until building finished (test server runs fast days)
			var p := _my_plot()
			if p.is_empty() or float(state.day) < float(p.build_done_day): step = 4; wait = 0.5
			else: rpc_action.rpc_id(1, "mine", {"plot_id": p.id})
		6: rpc_action.rpc_id(1, "collect", {})
		7: rpc_action.rpc_id(1, "sell", {})
		8:
			var p := _my_plot()
			print("BOT_DONE ", bot_name, " coins=", state.coins, " gold=", state.gold,
				" tool=", state.tool, " plot=", p.get("id", -1), " price=", state.price)
			get_tree().quit(0 if int(state.tool) >= 0 and not p.is_empty() else 1)
