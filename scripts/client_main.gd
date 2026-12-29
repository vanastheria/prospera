extends Node2D
@rpc("any_peer", "reliable") func rpc_register(_n: String, _p: String) -> void: pass
@rpc("any_peer", "reliable") func rpc_login(_n: String, _p: String) -> void: pass
@rpc("any_peer", "reliable") func rpc_action(_a: String, _args: Dictionary) -> void: pass
@rpc("any_peer", "unreliable") func rpc_move(_x: float, _y: float) -> void: pass
# Prospera multiplayer client, stage 1 fixed: accounts, single-player assets,
# proximity buttons, tap-a-plot info. Port Prospera only.
var state := {}
var positions := {}
var player := Vector2(32, 54)
var target := Vector2(-1, -1)
var spot := Vector2(24, 40)
var tex := {}
var name_edit: LineEdit
var pass_edit: LineEdit
var login_box: Control
var loading_box: Control
var load_fill: ColorRect
var load_pct: Label
var load_tip: Label
var status_layer: CanvasLayer
var logged_in := false
var cfg := {}
var status: Label
var hud: Label
var plot_info: Label
var hint: Label
var cam := Vector2.ZERO
var buttons := [] # [button, group]
var connected := false
var connecting := false
var page_protocol := ""
var query_server := ""
var reg_btn: Button
var join_btn: Button
var label_queue := [] # [center, text, priority]
var avoid_rects := [] # building/character screen rects labels should not cover
const TW := 64.0
const TH := 32.0
const BUILDINGS := [
	["bld_tool_shop", Vector2(29, 53), "Tool Shop", "tool"],
	["bld_land_office", Vector2(35, 53), "Land Office", "land"],
	["bld_gold_buyer", Vector2(29, 49), "Gold Buyer", "gold"],
	["bld_inn", Vector2(35, 49), "Inn", "inn"]]

func iso(p: Vector2) -> Vector2: return Vector2((p.x - p.y) * TW * 0.5, (p.x + p.y) * TH * 0.5) + cam

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.1, 0.35, 0.6))
	if OS.has_feature("web"):
		var win = JavaScriptBridge.get_interface("window")
		if win != null and win.location != null:
			page_protocol = str(win.location.protocol)
			for pair in str(win.location.search).trim_prefix("?").split("&"):
				if pair.begins_with("server="):
					query_server = pair.trim_prefix("server=").uri_decode()
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://config/prospera_config.json"))
	if parsed is Dictionary: cfg = parsed
	for k in ["bld_tool_shop", "bld_land_office", "bld_gold_buyer", "bld_inn", "cole_se_1", "june_se_1",
			"icon_pickaxe", "obj_dock_ship", "obj_plot", "obj_tree", "obj_gold_rock", "obj_crate", "obj_barrel",
			"tile_grass", "tile_sand", "tile_water", "tile_path", "tile_forest", "tile_jungle", "tile_hill", "tile_rock"]:
		var path := "res://assets/%s.png" % k
		if ResourceLoader.exists(path): tex[k] = load(path)
	var ui := CanvasLayer.new(); add_child(ui)
	var login_layer := CanvasLayer.new(); login_layer.layer = 5; add_child(login_layer)
	var loading_layer := CanvasLayer.new(); loading_layer.layer = 10; add_child(loading_layer)
	_build_login(login_layer)
	_build_loading(loading_layer)
	status_layer = login_layer
	hud = Label.new(); hud.position = Vector2(20, 16); ui.add_child(hud)
	status = Label.new(); status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_color", Color(1, 0.95, 0.85))
	status.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	status.add_theme_constant_override("shadow_offset_x", 1); status.add_theme_constant_override("shadow_offset_y", 1)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; status.size = Vector2(560, 54)
	status_layer.add_child(status); _place_status()
	hint = Label.new(); hint.position = Vector2(20, 66); ui.add_child(hint)
	plot_info = Label.new(); plot_info.position = Vector2(20, 640); plot_info.add_theme_font_size_override("font_size", 18); ui.add_child(plot_info)
	# group: tool=near Tool Shop, land=near Land Office, gold=near Gold Buyer,
	# river=near river, mine=near own plot
	var actions := [
		["Buy Wooden Pick (80)", "buy_tool", {"index": 0}, "tool"],
		["Survey tapped plot (10)", "survey", {}, "land"],
		["Rent tapped plot 30d (100)", "rent", {"days": 30}, "land"],
		["Rent tapped plot 60d (180)", "rent", {"days": 60}, "land"],
		["Rent tapped plot 180d (450)", "rent", {"days": 180}, "land"],
		["Renew my plot 30d", "renew", {"days": 30}, "land"],
		["Sell all gold", "sell", {}, "gold"],
		["Collect warehouse", "collect", {}, "gold"],
		["Mine my plot", "mine", {}, "mine"],
		["Pan river (free)", "pan", {}, "river"]]
	var y := 96
	for a in actions:
		var b := Button.new(); b.text = a[0]; b.position = Vector2(20, y); b.size = Vector2(240, 32); b.visible = false; ui.add_child(b)
		var act: String = a[1]; var args: Dictionary = a[2].duplicate()
		b.pressed.connect(func(): _act(act, args))
		buttons.append([b, a[3]])
		y += 38
	status.text = _offline_notice() if _mixed_content_blocked() else "Register, then login. Tap a plot to see its status. WASD/right-click to walk."
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--screenshot-loading="):
			await get_tree().create_timer(1.1).timeout
			get_viewport().get_texture().get_image().save_png(a.trim_prefix("--screenshot-loading="))
			get_tree().quit(); return
		if a.begins_with("--screenshot-login="):
			await get_tree().create_timer(3.0).timeout
			get_viewport().get_texture().get_image().save_png(a.trim_prefix("--screenshot-login="))
			get_tree().quit(); return
		if a.begins_with("--screenshot="):
			name_edit.text = "Cole"; pass_edit.text = "prospera-test"
			_auth(true)
			await get_tree().create_timer(1.2).timeout
			_auth(false)
			await get_tree().create_timer(1.5).timeout
			player = Vector2(30.5, 52.0) # beside Tool Shop: its button shows
			spot = Vector2(24, 40); _update_plot_info()
			await get_tree().create_timer(0.6).timeout
			get_viewport().get_texture().get_image().save_png(a.trim_prefix("--screenshot="))
			get_tree().quit()

func _style(bg: Color, border: Color, radius: int = 14, bw: int = 2) -> StyleBoxFlat:
	var st := StyleBoxFlat.new(); st.bg_color = bg; st.border_color = border
	st.set_border_width_all(bw); st.set_corner_radius_all(radius)
	st.content_margin_left = 14; st.content_margin_right = 14
	st.content_margin_top = 8; st.content_margin_bottom = 8
	return st

func _label(parent: Control, text: String, pos: Vector2, size: int, color: Color, width: float = 0) -> Label:
	var l := Label.new(); l.text = text; l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2); l.add_theme_constant_override("shadow_offset_y", 2)
	if width > 0: l.size = Vector2(width, size + 14); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l); return l

func _bg(parent: Control, path: String) -> void:
	var tr := TextureRect.new()
	if ResourceLoader.exists(path): tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.set_anchors_preset(Control.PRESET_FULL_RECT); parent.add_child(tr)
	var dim := ColorRect.new(); dim.color = Color(0.05, 0.03, 0.08, 0.28)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT); parent.add_child(dim)

func _place_status() -> void:
	if status == null: return
	if logged_in:
		status.position = Vector2(20, 42); status.size = Vector2(900, 30)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		var vp := get_viewport_rect().size
		status.position = Vector2(vp.x * 0.5 - 280, vp.y * 0.5 + 196); status.size = Vector2(560, 54)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _build_loading(ui: CanvasLayer) -> void:
	loading_box = Control.new(); loading_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_box.mouse_filter = Control.MOUSE_FILTER_STOP; ui.add_child(loading_box)
	_bg(loading_box, "res://assets/ui_loading_bg.jpg")
	var vp := get_viewport_rect().size
	var cx := vp.x * 0.5
	if tex.has("icon_pickaxe"):
		var icon := TextureRect.new(); icon.texture = tex["icon_pickaxe"]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(cx - 44, 52); icon.size = Vector2(88, 88); loading_box.add_child(icon)
	var title := _label(loading_box, "P R O S P E R A", Vector2(cx - 400, 138), 84, Color(1, 0.85, 0.35), 800)
	title.add_theme_color_override("font_outline_color", Color(0.35, 0.18, 0.02))
	title.add_theme_constant_override("outline_size", 14)
	_label(loading_box, "~ The Island of Gold ~", Vector2(cx - 300, 238), 30, Color(1, 0.96, 0.85), 600)
	# progress bar: dark trough, golden fill, percent + rotating tips
	var bar := Panel.new(); bar.position = Vector2(cx - 320, vp.y - 118); bar.size = Vector2(640, 30)
	bar.add_theme_stylebox_override("panel", _style(Color(0.08, 0.05, 0.03, 0.85), Color(1, 0.8, 0.4), 15, 2))
	loading_box.add_child(bar)
	load_fill = ColorRect.new(); load_fill.color = Color(1, 0.72, 0.2)
	load_fill.position = Vector2(cx - 314, vp.y - 112); load_fill.size = Vector2(0, 18); loading_box.add_child(load_fill)
	load_pct = _label(loading_box, "0%", Vector2(cx - 100, vp.y - 150), 24, Color(1, 0.92, 0.7), 200)
	load_tip = _label(loading_box, "Sailing to Port Prospera...", Vector2(cx - 400, vp.y - 78), 20, Color(1, 0.97, 0.9), 800)
	_run_loading()

func _run_loading() -> void:
	var tips := ["Sailing to Port Prospera...", "Survey before you rent: rich land hides anywhere.",
		"Gold prices fall when everyone sells. Time your sale!", "Broke? Pan the river for free gold."]
	var start := Time.get_ticks_msec()
	while true:
		await get_tree().create_timer(0.05).timeout
		var f := clampf((Time.get_ticks_msec() - start) / 2400.0, 0.0, 1.0)
		if load_fill != null: load_fill.size.x = 628.0 * f
		if load_pct != null: load_pct.text = "%d%%" % int(f * 100.0)
		if load_tip != null: load_tip.text = tips[mini(int(f * tips.size()), tips.size() - 1)]
		if f >= 1.0: break
	var tw := create_tween()
	tw.tween_property(loading_box, "modulate:a", 0.0, 0.45)
	tw.tween_callback(func(): loading_box.visible = false)

func _build_login(ui: CanvasLayer) -> void:
	login_box = Control.new(); login_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	login_box.mouse_filter = Control.MOUSE_FILTER_STOP; ui.add_child(login_box)
	_bg(login_box, "res://assets/ui_login_bg.jpg")
	var vp := get_viewport_rect().size
	var cx := vp.x * 0.5; var cy := vp.y * 0.5
	# Cole & June flank the panel
	for entry in [["cole_se_1", cx - 330], ["june_se_1", cx + 216]]:
		if tex.has(entry[0]):
			var spr := TextureRect.new(); spr.texture = tex[entry[0]]
			spr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; spr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			spr.position = Vector2(entry[1], cy + 66); spr.size = Vector2(114, 140); login_box.add_child(spr)
	var panel := Panel.new(); panel.position = Vector2(cx - 240, cy - 238); panel.size = Vector2(480, 428)
	panel.add_theme_stylebox_override("panel", _style(Color(0.13, 0.09, 0.06, 0.92), Color(1, 0.8, 0.4), 20, 3))
	login_box.add_child(panel)
	var title := _label(login_box, "PROSPERA", Vector2(cx - 240, cy - 224), 56, Color(1, 0.85, 0.35), 480)
	title.add_theme_color_override("font_outline_color", Color(0.35, 0.18, 0.02))
	title.add_theme_constant_override("outline_size", 10)
	_label(login_box, "Rent land. Mine gold. Get rich.", Vector2(cx - 240, cy - 158), 20, Color(1, 0.94, 0.82), 480)
	_label(login_box, "Account name", Vector2(cx - 196, cy - 112), 17, Color(1, 0.9, 0.7))
	name_edit = LineEdit.new(); name_edit.placeholder_text = "e.g. ColeTheMiner"
	name_edit.position = Vector2(cx - 196, cy - 86); name_edit.size = Vector2(392, 46)
	name_edit.add_theme_font_size_override("font_size", 20)
	name_edit.add_theme_stylebox_override("normal", _style(Color(0.98, 0.94, 0.85), Color(0.75, 0.55, 0.25), 10, 2))
	name_edit.add_theme_stylebox_override("focus", _style(Color(1, 0.98, 0.92), Color(1, 0.75, 0.25), 10, 3))
	name_edit.add_theme_color_override("font_color", Color(0.2, 0.13, 0.06))
	name_edit.add_theme_color_override("font_placeholder_color", Color(0.55, 0.45, 0.32))
	login_box.add_child(name_edit)
	_label(login_box, "Password", Vector2(cx - 196, cy - 28), 17, Color(1, 0.9, 0.7))
	pass_edit = LineEdit.new(); pass_edit.placeholder_text = "Your password"; pass_edit.secret = true
	pass_edit.position = Vector2(cx - 196, cy - 2); pass_edit.size = Vector2(392, 46)
	pass_edit.add_theme_font_size_override("font_size", 20)
	pass_edit.add_theme_stylebox_override("normal", _style(Color(0.98, 0.94, 0.85), Color(0.75, 0.55, 0.25), 10, 2))
	pass_edit.add_theme_stylebox_override("focus", _style(Color(1, 0.98, 0.92), Color(1, 0.75, 0.25), 10, 3))
	pass_edit.add_theme_color_override("font_color", Color(0.2, 0.13, 0.06))
	pass_edit.add_theme_color_override("font_placeholder_color", Color(0.55, 0.45, 0.32))
	login_box.add_child(pass_edit)
	pass_edit.text_submitted.connect(func(_t): _auth(false))
	join_btn = Button.new(); join_btn.text = "LOGIN"
	join_btn.position = Vector2(cx - 196, cy + 60); join_btn.size = Vector2(392, 56)
	join_btn.add_theme_font_size_override("font_size", 26)
	join_btn.add_theme_stylebox_override("normal", _style(Color(0.95, 0.62, 0.12), Color(1, 0.88, 0.45), 14, 3))
	join_btn.add_theme_stylebox_override("hover", _style(Color(1, 0.72, 0.2), Color(1, 0.92, 0.55), 14, 3))
	join_btn.add_theme_stylebox_override("pressed", _style(Color(0.82, 0.5, 0.08), Color(1, 0.88, 0.45), 14, 3))
	join_btn.add_theme_stylebox_override("disabled", _style(Color(0.5, 0.42, 0.3), Color(0.7, 0.6, 0.4), 14, 2))
	join_btn.add_theme_color_override("font_color", Color(0.25, 0.13, 0.02))
	login_box.add_child(join_btn); join_btn.pressed.connect(func(): _auth(false))
	reg_btn = Button.new(); reg_btn.text = "New miner?  Register"
	reg_btn.position = Vector2(cx - 196, cy + 126); reg_btn.size = Vector2(392, 44)
	reg_btn.add_theme_font_size_override("font_size", 20)
	reg_btn.add_theme_stylebox_override("normal", _style(Color(0.2, 0.35, 0.38, 0.95), Color(0.55, 0.85, 0.85), 12, 2))
	reg_btn.add_theme_stylebox_override("hover", _style(Color(0.26, 0.45, 0.48, 0.95), Color(0.7, 0.95, 0.95), 12, 2))
	reg_btn.add_theme_stylebox_override("pressed", _style(Color(0.14, 0.26, 0.28, 0.95), Color(0.55, 0.85, 0.85), 12, 2))
	reg_btn.add_theme_stylebox_override("disabled", _style(Color(0.3, 0.32, 0.32), Color(0.5, 0.55, 0.55), 12, 2))
	reg_btn.add_theme_color_override("font_color", Color(0.92, 1, 1))
	login_box.add_child(reg_btn); reg_btn.pressed.connect(func(): _auth(true))
	_label(login_box, "Server: " + _server_url(), Vector2(18, vp.y - 36), 15, Color(1, 0.95, 0.85, 0.9))

func _server_url() -> String:
	# Address lives in config/prospera_config.json ("server_url").
	# LAN friend: set it to ws://<host-LAN-IP>:7777, or override --host=/--url=
	# Web: ?server=wss://host:port in the page URL overrides the config.
	if query_server != "": return query_server
	var url := str(cfg.get("server_url", "ws://127.0.0.1:7777"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--url="): url = a.trim_prefix("--url=")
		if a.begins_with("--host="): url = "ws://" + a.trim_prefix("--host=") + ":" + str(int(cfg.get("server_port", 7777)))
	return url

func _mixed_content_blocked() -> bool:
	# An https:// page may not open an insecure ws:// socket; browsers block
	# it and Godot's web socket layer can crash ("null function") on the
	# blocked attempt. Never try: explain instead.
	return page_protocol == "https:" and _server_url().begins_with("ws://")

func _offline_notice() -> String:
	return "Server belum online: halaman https tidak bisa terhubung ke " + _server_url() + " (ws:// tidak aman). Server multiplayer masih lokal/LAN; nanti pakai wss:// setelah hosting disetujui. Kamu tetap bisa melihat peta Port Prospera."

func _set_auth_enabled(on: bool) -> void:
	if reg_btn != null: reg_btn.disabled = not on
	if join_btn != null: join_btn.disabled = not on

func _reset_connection(msg: String) -> void:
	connected = false; connecting = false; logged_in = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	login_box.visible = true; _place_status()
	_set_auth_enabled(true)
	status.text = msg

func _on_connection_failed() -> void:
	if connecting or connected:
		_reset_connection("Gagal terhubung ke server " + _server_url() + ". Pastikan server jalan, lalu coba lagi.")

func _on_server_disconnected() -> void:
	if connected:
		_reset_connection("Terputus dari server. Login lagi untuk melanjutkan.")

func _auth(register: bool) -> void:
	if name_edit.text.strip_edges() == "" or pass_edit.text == "":
		status.text = "Isi nama akun dan password dulu."; return
	if _mixed_content_blocked():
		status.text = _offline_notice(); return
	if connecting: return
	if not connected:
		connecting = true; _set_auth_enabled(false)
		status.text = "Menghubungkan ke " + _server_url() + " ..."
		var peer := WebSocketMultiplayerPeer.new()
		# wss:// URLs get TLS automatically from the scheme in Godot 4.
		if peer.create_client(_server_url()) != OK:
			_reset_connection("Alamat server tidak valid: " + _server_url()); return
		multiplayer.multiplayer_peer = peer
		var waited := 0.0
		while connecting and multiplayer.multiplayer_peer != null \
				and multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED \
				and waited < 8.0:
			await get_tree().create_timer(0.1).timeout
			waited += 0.1
		if not connecting: return # connection_failed handler already explained
		connecting = false; _set_auth_enabled(true)
		if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			_reset_connection("Server tidak menjawab di " + _server_url() + ". Pastikan server jalan, lalu coba lagi."); return
		connected = true
	if register: rpc_register.rpc_id(1, name_edit.text, pass_edit.text)
	else: rpc_login.rpc_id(1, name_edit.text, pass_edit.text)

func _my_plot() -> Dictionary:
	for p in state.get("plots", []):
		if p.owner == state.get("name", ""): return p
	return {}

func _act(act: String, args: Dictionary) -> void:
	if not connected:
		status.text = _offline_notice() if _mixed_content_blocked() else "Login dulu untuk bermain."; return
	if act in ["survey", "rent"]: args["x"] = spot.x; args["y"] = spot.y
	if act in ["mine", "renew"]:
		var p := _my_plot()
		if p.is_empty(): status.text = "You have no plot yet"; return
		args["plot_id"] = p.id
	rpc_action.rpc_id(1, act, args)

@rpc("authority", "reliable") func rpc_state(s: Dictionary) -> void:
	state = s
	if not logged_in:
		logged_in = true
		login_box.visible = false # login screen disappears once inside
		_place_status()
	hud.text = "%s  Coins %d  Gold %.1fg  Warehouse %.1fg  Day %.1f  Price %.1f/g  Tool %s" % [
		s.name, s.coins, s.gold, s.warehouse, s.day, s.price,
		"none" if int(s.tool) < 0 else s.tools[int(s.tool)].name]
	_update_plot_info()
	queue_redraw()

@rpc("authority", "reliable") func rpc_result(ok: bool, msg: String, _data: Dictionary) -> void:
	status.text = ("OK: " if ok else "No: ") + msg

@rpc("authority", "unreliable") func rpc_positions(p: Dictionary) -> void:
	positions = p; queue_redraw()

func _near_group() -> String:
	for b in BUILDINGS:
		if player.distance_to(b[1]) <= 3.5: return b[3]
	var p := _my_plot()
	if not p.is_empty() and player.distance_to(Vector2(p.x, p.y)) <= 3.5: return "mine"
	if absf(player.x - (20.0 + sin(player.y * 0.4) * 2.0)) <= 2.5 and player.y > 13.0 and player.y < 58.0:
		return "river"
	return ""

func _process(delta: float) -> void:
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if v != Vector2.ZERO: target = Vector2(-1, -1); player += v * delta * 6.0
	elif target.x >= 0 and player.distance_to(target) > 0.2:
		player += (target - player).normalized() * delta * 6.0
	player = player.clamp(Vector2(5, 5), Vector2(59, 59))
	if connected and multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		rpc_move.rpc_id(1, player.x, player.y)
	cam = get_viewport_rect().size * 0.5 - Vector2((player.x - player.y) * TW * 0.5, (player.x + player.y) * TH * 0.5)
	var group := _near_group()
	for entry in buttons: entry[0].visible = entry[1] == group
	hint.text = "" if group == "" else "Near: " + group
	queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		var s: Vector2 = e.position - cam
		var gx := (s.x / (TW * 0.5) + s.y / (TH * 0.5)) * 0.5
		var gy := (s.y / (TH * 0.5) - s.x / (TW * 0.5)) * 0.5
		if e.button_index == MOUSE_BUTTON_LEFT:
			spot = Vector2(roundf(gx), roundf(gy)) # tap a plot: select + info
			_update_plot_info()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			target = Vector2(gx, gy) # right-click walks

func _plot_at(p: Vector2) -> Dictionary:
	for plot in state.get("plots", []):
		if Vector2(plot.x, plot.y).distance_to(p) <= 1.6: return plot
	return {}

func _update_plot_info() -> void:
	var plot := _plot_at(spot)
	if plot.is_empty():
		plot_info.text = "Plot (%d,%d): EMPTY — survey/rent at the Land Office" % [int(spot.x), int(spot.y)]
	elif str(plot.owner) == "":
		plot_info.text = "Plot (%d,%d): EMPTY (old mine building stands here)" % [int(plot.x), int(plot.y)]
	else:
		var left := float(plot.expiry_day) - float(state.get("day", 0))
		var building := "building, ready day %.1f" % float(plot.build_done_day) \
			if float(state.get("day", 0)) < float(plot.build_done_day) else "mine ready"
		plot_info.text = "Plot (%d,%d): RENTED by %s — %.1f days left, %s" % [
			int(plot.x), int(plot.y), plot.owner, maxf(left, 0.0), building]

func _tile_key(x: int, y: int) -> String:
	var e := Vector2(x - 32, y - 32).length()
	if e > 27.4: return "tile_water"
	if e > 25.6: return "tile_sand"
	if x == 32 and y >= 30: return "tile_path"
	if y < 14: return "tile_hill"
	if x < 18: return "tile_forest"
	if x > 45 and y > 34: return "tile_jungle"
	return "tile_grass"

func _draw() -> void:
	label_queue.clear(); avoid_rects.clear()
	for y in range(maxi(0, int(player.y) - 18), mini(64, int(player.y) + 19)):
		for x in range(maxi(0, int(player.x) - 18), mini(64, int(player.x) + 19)):
			var p := iso(Vector2(x, y))
			var key := _tile_key(x, y)
			if tex.has(key):
				draw_texture_rect(tex[key], Rect2(p - Vector2(TW / 2 + 2, TH / 2 + 1), Vector2(TW + 4, TH + 2)), false)
			else:
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -TH/2), p + Vector2(TW/2, 0), p + Vector2(0, TH/2), p + Vector2(-TW/2, 0)]), Color(0.45, 0.75, 0.4))
	_draw_river()
	# deterministic trees away from town/road
	for i in range(90):
		var tx := 8.0 + fmod(i * 37.7, 48.0); var ty := 8.0 + fmod(i * 23.3, 44.0)
		if Vector2(tx, ty).distance_to(Vector2(32, 51)) < 9.0 or absf(tx - 32.0) < 2.0: continue
		if Vector2(tx - 32, ty - 32).length() > 25.0: continue
		if absf(tx - (20.0 + sin(ty * 0.4) * 2.0)) < 2.2: continue # keep the river clear
		var p := iso(Vector2(tx, ty))
		draw_ellipse_shadow(p, 26)
		if tex.has("obj_tree"): draw_texture_rect(tex["obj_tree"], Rect2(p - Vector2(38, 78), Vector2(76, 80)), false)
	_draw_dock()
	# buildings on land along the road (single-player assets)
	for b in BUILDINGS:
		var p := iso(b[1])
		draw_ellipse_shadow(p, 62)
		if tex.has(b[0]): draw_texture_rect(tex[b[0]], Rect2(p - Vector2(75, 138), Vector2(150, 150)), false)
		avoid_rects.append(Rect2(p - Vector2(75, 138), Vector2(150, 150)))
		_queue_label(p + Vector2(0, 30), b[2], 50)
	# tapped plot highlight
	var sp := iso(spot)
	draw_polyline(PackedVector2Array([sp + Vector2(0, -TH/2), sp + Vector2(TW/2, 0), sp + Vector2(0, TH/2), sp + Vector2(-TW/2, 0), sp + Vector2(0, -TH/2)]), Color(1, 0.9, 0.2), 3.0)
	for plot in state.get("plots", []):
		var p := iso(Vector2(plot.x, plot.y))
		draw_ellipse_shadow(p, 48)
		if tex.has("obj_plot"):
			var mod := Color(1, 1, 1) if str(plot.owner) != "" else Color(0.8, 0.8, 0.8, 0.85)
			draw_texture_rect(tex["obj_plot"], Rect2(p - Vector2(62, 78), Vector2(124, 92)), false, mod)
		if str(plot.owner) != "":
			var label := "%s%s" % [plot.owner, " (building)" if float(state.get("day", 0)) < float(plot.build_done_day) else ""]
			if plot.get("warning", false): label += " !expires soon"
			_queue_label(p + Vector2(0, 24), label, 40)
	for pname in positions:
		if pname == state.get("name", ""): continue
		var pp: Array = positions[pname]
		_draw_char(iso(Vector2(pp[0], pp[1])), pname, 80)
	_draw_char(iso(player), state.get("name", "You"), 100)
	_flush_labels()

func _queue_label(center: Vector2, text: String, prio: int) -> void:
	label_queue.append([center, text, prio])

func _flush_labels() -> void:
	# Highest priority first (player > other characters > buildings > plots >
	# place names). A label shifts up/down/sideways to avoid other labels and
	# building/character sprites; low-priority labels hide if still colliding.
	label_queue.sort_custom(func(a, b): return a[2] > b[2])
	var placed := []
	var font := ThemeDB.fallback_font
	for entry in label_queue:
		var center: Vector2 = entry[0]; var text: String = entry[1]; var prio: int = entry[2]
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16.0
		var best := center; var best_penalty := 1e9
		for off in [Vector2.ZERO, Vector2(0, -26), Vector2(0, 26), Vector2(-w * 0.6, -14),
				Vector2(w * 0.6, -14), Vector2(0, -52), Vector2(0, 52), Vector2(-w * 0.6, 14), Vector2(w * 0.6, 14)]:
			var rect := Rect2(center + off - Vector2(w * 0.5, 11), Vector2(w, 22))
			var penalty := 0.0
			for r in placed:
				if rect.intersects(r): penalty += 10.0
			for r in avoid_rects:
				if rect.intersects(r): penalty += 3.0
			penalty += off.length() * 0.01 # prefer staying at the anchor
			if penalty < best_penalty: best_penalty = penalty; best = center + off
			if penalty < 0.5: break
		if best_penalty >= 10.0 and prio < 60: continue # hide colliding place/plot labels
		placed.append(Rect2(best - Vector2(w * 0.5, 11), Vector2(w, 22)))
		_draw_label(best, text)

func _draw_label(center: Vector2, text: String) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16.0
	var rect := Rect2(center - Vector2(w * 0.5, 11), Vector2(w, 22))
	draw_rect(rect, Color(0.12, 0.09, 0.05, 0.72))
	draw_rect(rect, Color(1, 0.85, 0.45, 0.9), false, 1.5)
	draw_string(font, center + Vector2(-w * 0.5 + 8, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.96, 0.85))

func _river_point(y: float) -> Vector2:
	return Vector2(20.0 + sin(y * 0.4) * 2.0, y)

func _draw_river() -> void:
	# One continuous river: sandy banks, water ribbon, light centre line,
	# from the northern hills down to a foamy mouth in the sea.
	var pts := PackedVector2Array()
	var bank_pts := PackedVector2Array()
	var y := 11.0
	while y <= 59.0:
		pts.append(iso(_river_point(y)))
		if y <= 55.5: bank_pts.append(iso(_river_point(y))) # banks stop at the shore
		y += 0.75
	draw_polyline(bank_pts, Color(0.85, 0.74, 0.5), 30.0) # banks
	draw_polyline(pts, Color(0.25, 0.6, 0.88), 20.0) # water
	draw_polyline(pts, Color(0.55, 0.82, 0.97, 0.8), 7.0) # sparkle line
	for i in range(6): # foam at the mouth
		var fp := iso(_river_point(57.5 + i * 0.35)) + Vector2(sin(i * 2.4) * 16.0, i * 3.0)
		draw_arc(fp, 9.0 + i * 2.0, 0, TAU, 20, Color(1, 1, 1, 0.55), 2.0)
	_queue_label(iso(_river_point(47.0)) + Vector2(-66, 14), "River — pan gold", 20)

func _draw_dock() -> void:
	# Plank pier from the end of the town road out into the sea, ship moored
	# alongside (east side), crates/barrels and a port sign on the quay.
	var corners := [iso(Vector2(31.45, 55.6)), iso(Vector2(32.55, 55.6)),
		iso(Vector2(32.55, 59.9)), iso(Vector2(31.45, 59.9))]
	draw_colored_polygon(PackedVector2Array(corners), Color(0.55, 0.4, 0.25))
	for i in range(11): # plank seams across the deck
		var t := i / 10.0
		draw_line(corners[0].lerp(corners[3], t), corners[1].lerp(corners[2], t), Color(0.4, 0.28, 0.16), 2.0)
	draw_polyline(PackedVector2Array([corners[0], corners[3]]), Color(0.35, 0.24, 0.14), 4.0)
	draw_polyline(PackedVector2Array([corners[1], corners[2]]), Color(0.35, 0.24, 0.14), 4.0)
	for i in range(5): # mooring posts
		var t := i / 4.0
		draw_circle(corners[0].lerp(corners[3], t) + Vector2(0, 5), 4.5, Color(0.3, 0.2, 0.12))
		draw_circle(corners[1].lerp(corners[2], t) + Vector2(0, 5), 4.5, Color(0.3, 0.2, 0.12))
	# cargo on the quay: generated crate/barrel sprites with contact shadows
	for item in [["obj_crate", Vector2(30.35, 56.5), 44.0], ["obj_barrel", Vector2(30.95, 57.1), 36.0],
			["obj_barrel", Vector2(30.15, 57.3), 32.0], ["obj_crate", Vector2(33.35, 56.2), 38.0]]:
		var ip := iso(item[1]); var ih: float = item[2]
		draw_ellipse_shadow(ip, ih * 0.55)
		if tex.has(item[0]):
			var t: Texture2D = tex[item[0]]
			var iw := ih * t.get_width() / t.get_height()
			draw_texture_rect(t, Rect2(ip - Vector2(iw * 0.5, ih - 4), Vector2(iw, ih)), false)
	var ship := iso(Vector2(36.4, 60.4))
	draw_ellipse_shadow(ship, 66)
	if tex.has("obj_dock_ship"):
		draw_texture_rect(tex["obj_dock_ship"], Rect2(ship - Vector2(88, 104), Vector2(176, 126)), false)
	_queue_label(iso(Vector2(30.2, 58.6)) + Vector2(-34, 20), "Port Prospera", 20)

func draw_ellipse_shadow(p: Vector2, r: float = 34.0) -> void:
	draw_set_transform(p + Vector2(6, 4), 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.22))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _draw_char(p: Vector2, label: String, prio: int = 80) -> void:
	draw_ellipse_shadow(p, 26)
	if tex.has("cole_se_1"): draw_texture_rect(tex["cole_se_1"], Rect2(p - Vector2(24, 58), Vector2(48, 60)), false)
	avoid_rects.append(Rect2(p - Vector2(24, 58), Vector2(48, 60)))
	_queue_label(p + Vector2(0, 18), label, prio)
