extends "res://scripts/mp_common.gd"
# Prospera authoritative server (stage 1). Run headless:
# godot --headless --path . res://scenes/server.tscn -- --data=/path/db.json --day-seconds=2
var cfg := {}
var db := {"players": {}, "plots": [], "deposits": [], "price": 10.0, "day": 1.0, "seq": 0, "last_unix": 0}
var data_path := "user://prospera_server.json"
var day_seconds := 3600.0
var peers := {} # peer_id -> player name
var positions := {}
var rng := RandomNumberGenerator.new()
var save_t := 0.0

func _ready() -> void:
	rng.randomize()
	cfg = JSON.parse_string(FileAccess.get_file_as_string("res://config/prospera_config.json"))
	day_seconds = float(cfg.day_seconds_real)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="): data_path = a.trim_prefix("--data=")
		if a == "--test": # test mode: 30-day rent in ~2 minutes (config test_day_seconds)
			day_seconds = float(cfg.get("test_day_seconds", 4))
		if a.begins_with("--day-seconds="): day_seconds = float(a.trim_prefix("--day-seconds="))
	_load()
	# Offline time while server was down still advances the world.
	var now := int(Time.get_unix_time_from_system())
	if db.last_unix > 0:
		_advance(float(now - int(db.last_unix)) / day_seconds)
	db.last_unix = now
	var peer := WebSocketMultiplayerPeer.new()
	var tls: TLSOptions = null
	var cert_path := str(cfg.get("tls_cert_path", ""))
	var key_path := str(cfg.get("tls_key_path", ""))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tls-cert="): cert_path = a.trim_prefix("--tls-cert=")
		if a.begins_with("--tls-key="): key_path = a.trim_prefix("--tls-key=")
	if cert_path != "" and key_path != "":
		var cert := X509Certificate.new(); var key := CryptoKey.new()
		if cert.load(cert_path) != OK or key.load(key_path) != OK:
			push_error("TLS cert/key load failed"); get_tree().quit(1); return
		tls = TLSOptions.server(key, cert)
		print("PROSPERA_TLS wss enabled")
	var err := peer.create_server(int(cfg.server_port), "*", tls)
	if err != OK: push_error("server create failed %s" % err); get_tree().quit(1); return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(func(id): print("PEER_CONNECTED ", id))
	multiplayer.peer_disconnected.connect(func(id): peers.erase(id); positions.erase(id); _broadcast_positions())
	print("PROSPERA_SERVER_READY port=", int(cfg.server_port), " day_seconds=", day_seconds,
		" (1 game day = ", day_seconds, "s real; 30-day rent = ", day_seconds * 30.0, "s)")
	print("LAN: friends on the same WiFi connect to ws://<this-PC-LAN-IP>:", int(cfg.server_port))

func _process(delta: float) -> void:
	_advance(delta / day_seconds)
	save_t += delta
	if save_t > 1.0:
		save_t = 0.0; _save()
		for pid in peers: _send(pid)

func _advance(days: float) -> void:
	if days <= 0.0: return
	db.day = float(db.day) + days
	# price recovery
	db.price = minf(float(cfg.gold_price_base), float(db.price) + float(cfg.gold_price_recovery_per_day) * days)
	# offline production + expiry
	for plot in db.plots:
		if plot.owner != "" and float(db.day) >= float(plot.build_done_day) and float(db.day) < float(plot.expiry_day):
			var p = db.players.get(plot.owner)
			if p:
				var room := float(cfg.warehouse_capacity_grams) - float(p.warehouse)
				p.warehouse = float(p.warehouse) + clampf(float(cfg.offline_grams_per_day) * days * float(plot.richness), 0.0, maxf(room, 0.0))
		if plot.owner != "" and float(db.day) >= float(plot.expiry_day):
			plot.owner = ""; plot.built = true # building stays for next tenant
			plot.build_done_day = float(db.day)
	# periodic new deposits
	if rng.randf() < days / float(cfg.deposit_respawn_days):
		_spawn_deposit()
	db.last_unix = int(Time.get_unix_time_from_system())

func _spawn_deposit() -> void:
	var rich := rng.randf() < float(cfg.rich_deposit_chance)
	db.deposits.append({"x": rng.randf_range(8, 56), "y": rng.randf_range(8, 52),
		"amount": rng.randf_range(600, 1500) if rich else rng.randf_range(60, 450),
		"richness": rng.randf_range(2.2, 3.5) if rich else rng.randf_range(0.4, 1.6)})

func _load() -> void:
	if FileAccess.file_exists(data_path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(data_path))
		if d is Dictionary and d.has("players"): db = d
	if db.deposits.is_empty():
		for i in int(cfg.deposit_count): _spawn_deposit()

func _save() -> void:
	var f := FileAccess.open(data_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(db))

func _public_state(name: String) -> Dictionary:
	var p = db.players[name]
	var plots := []
	for plot in db.plots:
		var q = plot.duplicate(); q.erase("richness") # hidden
		q["warning"] = plot.owner == name and float(plot.expiry_day) - float(db.day) <= float(cfg.expiry_warning_days)
		plots.append(q)
	return {"name": name, "coins": p.coins, "gold": p.gold, "warehouse": p.warehouse,
		"tool": p.tool, "day": db.day, "price": db.price, "plots": plots,
		"contracts": cfg.contracts, "tools": cfg.tools, "pos": p.pos}

func _send(id: int) -> void:
	if peers.has(id): rpc_state.rpc_id(id, _public_state(peers[id]))

func _hash_password(password: String, salt: String, iterations: int = -1) -> String:
	var data := (salt + ":" + password).to_utf8_buffer()
	for i in (iterations if iterations > 0 else int(cfg.get("password_hash_iterations", 10000))):
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(data)
		data = ctx.finish()
	return data.hex_encode()

func _new_account(name: String, password: String) -> void:
	var crypto := Crypto.new()
	var salt := crypto.generate_random_bytes(16).hex_encode()
	db.players[name] = {"coins": int(cfg.starting_coins), "gold": 0.0, "warehouse": 0.0,
		"tool": -1, "pos": [32.0, 54.0], "surveys": {},
		"auth": {"salt": salt, "hash": _hash_password(password, salt),
			"iterations": int(cfg.get("password_hash_iterations", 10000))}}

func rpc_register(player_name: String, password: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	var name := player_name.strip_edges().substr(0, 24)
	if peers.has(id): rpc_result.rpc_id(id, false, "Already logged in", {}); return
	if name == "": rpc_result.rpc_id(id, false, "Name required", {}); return
	if password.length() < int(cfg.get("password_min_length", 6)):
		rpc_result.rpc_id(id, false, "Password must be at least %d characters" % int(cfg.get("password_min_length", 6)), {}); return
	if db.players.has(name) and db.players[name].has("auth"):
		rpc_result.rpc_id(id, false, "Account already exists, please login", {}); return
	if db.players.has(name):
		# migrate a pre-account (stage-1 name-only) save by setting its password
		var crypto := Crypto.new()
		var salt := crypto.generate_random_bytes(16).hex_encode()
		db.players[name]["auth"] = {"salt": salt, "hash": _hash_password(password, salt),
			"iterations": int(cfg.get("password_hash_iterations", 10000))}
	else:
		_new_account(name, password)
	_save()
	rpc_result.rpc_id(id, true, "Account registered, now login", {"registered": true})

func rpc_login(player_name: String, password: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	var name := player_name.strip_edges().substr(0, 24)
	if peers.has(id): rpc_result.rpc_id(id, false, "Already logged in", {}); return
	if not db.players.has(name) or not db.players[name].has("auth"):
		rpc_result.rpc_id(id, false, "Account not found, please register", {}); return
	var auth: Dictionary = db.players[name].auth
	if _hash_password(password, str(auth.salt), int(auth.get("iterations", 10000))) != str(auth.hash):
		rpc_result.rpc_id(id, false, "Wrong password", {}); return
	if name in peers.values():
		rpc_result.rpc_id(id, false, "Account already logged in elsewhere", {}); return
	peers[id] = name
	positions[name] = db.players[name].pos
	_save(); _send(id); _broadcast_positions()
	rpc_result.rpc_id(id, true, "Welcome to Port Prospera", {})

func rpc_move(x: float, y: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not peers.has(id): return
	var p = db.players[peers[id]]
	# server clamps movement to island bounds (anti-teleport coarse check)
	var old: Array = p.pos
	if Vector2(x, y).distance_to(Vector2(old[0], old[1])) > 3.0: return
	p.pos = [clampf(x, 4, 60), clampf(y, 4, 60)]
	positions[peers[id]] = p.pos
	_broadcast_positions()

func _broadcast_positions() -> void:
	rpc_positions.rpc(positions)

func _nearest_deposit(x: float, y: float) -> Dictionary:
	var best := {}; var bd := 1e9
	for d in db.deposits:
		var dist := Vector2(x, y).distance_to(Vector2(d.x, d.y))
		if dist < bd: bd = dist; best = d
	best["dist"] = bd
	return best

func _land_ok(x: float, y: float) -> String:
	var c := Vector2(x - 32, y - 32)
	if c.length() > 25.0: return "That is sea or beach"
	if Vector2(x, y).distance_to(Vector2(32, 51)) < 8.0: return "Too close to Port Prospera"
	if absf(x - 32.0) < 1.2 and y > 30.0: return "That is the road"
	for plot in db.plots:
		if plot.owner != "" and Vector2(x, y).distance_to(Vector2(plot.x, plot.y)) < 3.2:
			return "Plot already rented"
	return ""

func rpc_action(action: String, args: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not peers.has(id): return
	var name: String = peers[id]
	var p = db.players[name]
	var ok := true; var msg := "Done"; var data := {}
	match action:
		"buy_tool":
			var i := int(args.get("index", 0))
			if i < 0 or i >= cfg.tools.size(): ok = false; msg = "No such tool"
			elif int(p.coins) < int(cfg.tools[i].price): ok = false; msg = "Not enough coins"
			else: p.coins = int(p.coins) - int(cfg.tools[i].price); p.tool = i; msg = "Bought " + cfg.tools[i].name
		"survey":
			var x := float(args.x); var y := float(args.y)
			if int(p.coins) < int(cfg.survey_cost): ok = false; msg = "Survey costs %d coins" % int(cfg.survey_cost)
			else:
				p.coins = int(p.coins) - int(cfg.survey_cost)
				var d := _nearest_deposit(x, y)
				var score := float(d.richness) * clampf(1.2 - float(d.dist) / 12.0, 0.1, 1.2)
				var hint := "poor" if score < 0.7 else ("medium" if score < 1.6 else "rich")
				p.surveys["%d,%d" % [int(x), int(y)]] = hint
				data = {"hint": hint}; msg = "Survey: " + hint
		"rent":
			var x := float(args.x); var y := float(args.y); var days := int(args.days)
			var mine := 0
			for plot in db.plots: if plot.owner == name: mine += 1
			var err := _land_ok(x, y)
			if not cfg.contracts.has(str(days)): ok = false; msg = "Contract must be 30/60/180 days"
			elif mine >= int(cfg.max_contracts_per_player): ok = false; msg = "Max 3 contracts"
			elif err != "": ok = false; msg = err
			elif int(p.coins) < int(cfg.contracts[str(days)]): ok = false; msg = "Not enough coins"
			else:
				p.coins = int(p.coins) - int(cfg.contracts[str(days)])
				var d := _nearest_deposit(x, y)
				var richness := clampf(float(d.richness) * clampf(1.2 - float(d.dist) / 12.0, 0.1, 1.2), 0.2, 3.5)
				# reuse a leftover building on this spot if one stands there
				var built := false
				for plot in db.plots:
					if plot.owner == "" and Vector2(x, y).distance_to(Vector2(plot.x, plot.y)) < 3.2 and plot.built:
						built = true; db.plots.erase(plot); break
				db.seq = int(db.seq) + 1
				var build_days := 0.0 if built else rng.randf_range(float(cfg.build_days_min), float(cfg.build_days_max))
				db.plots.append({"id": int(db.seq), "x": x, "y": y, "owner": name,
					"expiry_day": float(db.day) + days, "build_done_day": float(db.day) + build_days,
					"built": built, "richness": richness})
				data = {"plot_id": int(db.seq), "build_days": build_days}
				msg = "Rented. Mine ready in %.1f days" % build_days if not built else "Rented existing mine building"
		"renew":
			var found := false
			for plot in db.plots:
				if int(plot.id) == int(args.plot_id):
					found = true
					var days := int(args.days)
					# priority: only owner may renew, in warning window or anytime before expiry
					if plot.owner != name: ok = false; msg = "Only the tenant can renew first"
					elif not cfg.contracts.has(str(days)): ok = false; msg = "Bad contract"
					elif int(p.coins) < int(cfg.contracts[str(days)]): ok = false; msg = "Not enough coins"
					else:
						p.coins = int(p.coins) - int(cfg.contracts[str(days)])
						plot.expiry_day = maxf(float(plot.expiry_day), float(db.day)) + days
						msg = "Contract extended"
			if not found: ok = false; msg = "Plot not found"
		"mine":
			var found := false
			for plot in db.plots:
				if int(plot.id) == int(args.plot_id):
					found = true
					if plot.owner != name: ok = false; msg = "Not your plot"
					elif int(p.tool) < 0: ok = false; msg = "Buy a tool first"
					elif float(db.day) < float(plot.build_done_day): ok = false; msg = "Still building"
					else:
						var d := _nearest_deposit(float(plot.x), float(plot.y))
						var yield_g: float = float(cfg.mine_yield_base_grams) * float(cfg.tools[int(p.tool)].power) * float(plot.richness) * rng.randf_range(0.7, 1.3)
						yield_g = minf(yield_g, float(d.amount))
						d.amount = float(d.amount) - yield_g
						if float(d.amount) <= 0.0: db.deposits.erase(d); _spawn_deposit()
						p.gold = float(p.gold) + yield_g
						data = {"grams": yield_g}; msg = "Mined %.1f g" % yield_g
			if not found: ok = false; msg = "Plot not found"
		"collect":
			p.gold = float(p.gold) + float(p.warehouse); p.warehouse = 0.0; msg = "Collected warehouse gold"
		"sell":
			var grams := minf(float(args.get("grams", p.gold)), float(p.gold))
			if grams <= 0.0: ok = false; msg = "No gold to sell"
			else:
				var earned := int(grams * float(db.price))
				p.gold = float(p.gold) - grams; p.coins = int(p.coins) + earned
				db.price = maxf(float(cfg.gold_price_min), float(db.price) - grams * float(cfg.gold_price_drop_per_gram_sold))
				data = {"earned": earned, "price": db.price}; msg = "Sold for %d coins" % earned
		"pan":
			# free river panning so a broke player can restart
			var grams := rng.randf_range(float(cfg.pan_grams_min), float(cfg.pan_grams_max))
			p.gold = float(p.gold) + grams; data = {"grams": grams}; msg = "Panned %.1f g" % grams
		_:
			ok = false; msg = "Unknown action"
	_save()
	rpc_result.rpc_id(id, ok, msg, data)
	_send(id)
	for pid in peers: if pid != id: _send(pid) # plots/price are public
