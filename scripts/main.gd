extends Node2D
# Prospera — isometric gold-mining RPG prototype.
# The player chooses any free spot on the island, rents it (30/60/180-day
# contracts, land is never sold) and builds a mine there — construction takes
# time before mining can start. Buy tools, timing mining mini-game, sell gold
# at a fluctuating daily price. All English. Autosave to user://.
const TW := 128.0
const TH := 64.0
const MW := 64
const MH := 64
const DAY_SECONDS := 35.0
const BUILD_DAYS := 0.5  # half a game day (12 game hours) to build a mine
const BUILD_COST := 60   # timber, scaffolding and workers, on top of rent
const CLAIM_RADIUS := 1.6  # mine footprint, in tiles
const SAVE_PATH := "user://prospera_save.json"
const DIRS := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
const TOOLS := [
	{"name": "Wooden Pick", "price": 80, "power": 1.0, "durability": 60},
	{"name": "Iron Pick", "price": 300, "power": 1.8, "durability": 120},
	{"name": "Steel Pick", "price": 900, "power": 3.0, "durability": 220},
	{"name": "Golden Pick", "price": 3000, "power": 5.0, "durability": 400},
]
const TIERS := [
	{"name": "Poor", "reserve": [80, 160], "rent30": 60},
	{"name": "Fair", "reserve": [180, 340], "rent30": 140},
	{"name": "Rich", "reserve": [380, 700], "rent30": 320},
	{"name": "Legendary", "reserve": [800, 1500], "rent30": 800},
]
const CITY_NAMES := ["Port Prospera", "Gullhaven", "Coralport"]
# Buildings stand in two neat rows facing the main street (which runs along
# the grid-x axis through the plaza): north row and south row.
const BUILDINGS := [
	{"key": "bld_tool_shop", "name": "Tool Shop", "off": Vector2(-4.2, -4.2)},
	{"key": "bld_land_office", "name": "Land Office", "off": Vector2(4.2, -4.2)},
	{"key": "bld_gold_buyer", "name": "Gold Buyer", "off": Vector2(-4.2, 4.2)},
	{"key": "bld_inn", "name": "Inn", "off": Vector2(4.2, 4.2)},
]
# Dock/ship anchor per city, out on the shallow water at the coast.
const DOCKS := [Vector2(32, 59.5), Vector2(7.0, 15.0), Vector2(57.0, 15.0)]
# Intercity roads (grid-space polylines): Port -> island hub -> both ports,
# a northern road joining Gullhaven and Coralport, and a dock road per city.
const ROADS := [
	[Vector2(32, 51), Vector2(31, 44), Vector2(33, 37), Vector2(32, 32)],
	[Vector2(32, 32), Vector2(25, 27), Vector2(18, 23), Vector2(13, 20)],
	[Vector2(32, 32), Vector2(39, 27), Vector2(46, 23), Vector2(51, 20)],
	[Vector2(13, 20), Vector2(18, 16), Vector2(26, 13.5), Vector2(38, 13.5), Vector2(46, 16), Vector2(51, 20)],
	[Vector2(32, 51), Vector2(32, 59.5)],
	[Vector2(13, 20), Vector2(7.0, 15.0)],
	[Vector2(51, 20), Vector2(57.0, 15.0)],
]

var tex := {}
var cities := [Vector2(32, 51), Vector2(13, 20), Vector2(51, 20)]  # plaza centres, on the coast
var plots: Array = []  # claims: {pos, tier, reserve, owner, expiry, name, state:"building"/"ready", build_progress, rent_base}
var exhausted: Array = []  # worked-out spots {pos} — re-claiming nearby yields less gold
var claim_seq := 0
var placing := false     # choosing a spot for a new mine
var place_pos := Vector2(32, 44)
var pending_pos := Vector2(-1, -1)
var last_mouse := Vector2(-999, -999)
var player_pos := Vector2(32, 51)
var move_target := Vector2(-1, -1)
var dir_name := "se"
var frame := 0
var anim_t := 0.0
var character := ""  # "cole" or "june"; empty = select screen
var coins := 650
var gold_g := 0.0
var day := 1
var day_t := 0.0
var gold_price := 10.0
var price_history: Array = [10.0]
var tool_idx := -1
var tool_durability := 0
var stamina := 100.0
var panel := ""  # "", "shop", "land", "buyer", "inn", "plot", "mine"
var panel_plot := -1
var toast := ""
var toast_t := 0.0
var mine_needle := 0.0
var mine_dir := 1.0
var mine_combo := 0
var mine_msg := ""
var rng := RandomNumberGenerator.new()
var ui: CanvasLayer
var hud_label: Label
var prompt_label: Label
var panel_box: PanelContainer
var panel_vbox: VBoxContainer
var interact_btn: Button
var claim_btn: Button
var confirm_btn: Button
var cancel_btn: Button
var inside := ""  # building name when indoors
var inside_city := 0
var outside_pos := Vector2(32, 51)
var room_pos := Vector2(6, 7)
const KEEPERS := {"Tool Shop": "Marta the smith", "Land Office": "Clerk Bram", "Gold Buyer": "Silas the buyer", "Inn": "Innkeeper Rosa"}
const HAIR_STYLES := ["Bald", "Spiky", "Long", "Bun", "Mohawk", "Curly", "Ponytail"]
const HAIR_FILES := ["", "hair_spiky", "hair_long", "hair_bun", "hair_mohawk", "hair_curly", "hair_ponytail"]
const HAIR_TINTS := [Color.WHITE, Color(0.35,0.32,0.35), Color(1.45,1.15,0.55), Color(1.35,0.55,0.4), Color(1.55,1.55,1.6), Color(0.55,0.85,1.55)]
const HATS := ["None", "Cap", "Cowboy Hat", "Miner Helmet", "Straw Hat", "Top Hat", "Bandana"]
const HAT_FILES := ["", "hat_cap", "hat_cowboy", "hat_miner", "hat_straw", "hat_top", "hat_bandana"]
const OUTFIT_SETS := ["Plain", "Miner", "Explorer", "Fisher", "Noble", "Pirate", "Farmer", "Golden", "Desert"]
const OUTFIT_FILES := ["", "outfit_miner", "outfit_explorer", "outfit_fisher", "outfit_noble", "outfit_pirate", "outfit_farmer", "outfit_golden", "outfit_desert"]
const GLASSES := ["None", "Round Glasses", "Sunglasses", "Monocle", "Star Shades"]
const GLASSES_FILES := ["", "glasses_round", "glasses_sun", "glasses_monocle", "glasses_star"]
const SCARVES := ["None", "Red Scarf", "Teal Scarf"]
const SCARF_FILES := ["", "scarf_red", "scarf_teal"]
const BAGS := ["None", "Backpack", "Satchel", "Gold Sack"]
const BAG_FILES := ["", "bag_backpack", "bag_satchel", "bag_gold"]
const SHOES := ["Barefoot", "Boots", "Sneakers", "Golden Boots"]
const SHOE_FILES := ["", "shoes_boots", "shoes_sneakers", "shoes_golden"]
const HAIR_COLORS := [Color(0.35,0.2,0.1), Color(0.1,0.1,0.12), Color(0.9,0.75,0.35), Color(0.8,0.3,0.15), Color(0.9,0.9,0.92), Color(0.3,0.6,0.9)]
const HAIR_COLOR_NAMES := ["Brown", "Black", "Blond", "Red", "Silver", "Blue"]
const ACCESSORIES := ["None", "Cap", "Cowboy Hat", "Bandana", "Flower"]
const OUTFITS := [Color.WHITE, Color(1.15,0.75,0.75), Color(0.75,0.85,1.15), Color(0.8,1.1,0.8), Color(1.05,0.85,1.15), Color(1.2,1.05,0.65)]
const OUTFIT_NAMES := ["Original", "Red", "Blue", "Green", "Purple", "Gold"]
var hair_style := 1
var hair_color := 0
var accessory := 0  # hat index (kept name for old saves)
var outfit := 0     # outfit colour tint index
var outfit_set := 1
var glasses := 0
var scarf := 0
var bag := 0
var shoes := 1
var joy_id := -1
var joy_vec := Vector2.ZERO
var joy_center := Vector2(150, 570)

func _ready() -> void:
	if OS.has_feature("prospera_web"):
		set_process(false); set_process_unhandled_input(false)
		get_tree().change_scene_to_file.call_deferred("res://scenes/multiplayer.tscn")
		return
	rng.seed = 42
	for n in ["sand", "grass", "forest", "jungle", "hill", "water", "path", "rock"]:
		tex[n] = load("res://assets/tile_%s.png" % n)
	for n in ["bld_tool_shop", "bld_land_office", "bld_gold_buyer", "bld_inn", "obj_dock_ship", "obj_plot", "obj_tree", "obj_gold_rock", "icon_pickaxe"]:
		tex[n] = load("res://assets/%s.png" % n)
	for c in ["cole", "june"]:
		for d in DIRS:
			for i in range(1, 5):
				tex["%s_%s_%d" % [c, d, i]] = load("res://assets/%s_%s_%d.png" % [c, d, i])
	for c in ["cole", "june"]:
		for d in DIRS:
			tex["base_%s_%s" % [c, d]] = load("res://assets/custom/base_%s_%s.png" % [c, d])
	for f in HAIR_FILES + HAT_FILES + OUTFIT_FILES + GLASSES_FILES + SCARF_FILES + BAG_FILES + SHOE_FILES:
		if f != "":
			tex[f] = load("res://assets/custom/%s.png" % f)
	# island starts empty (Van): rivals arrive gradually on later days
	_build_ui()
	if not _load_game():
		_show_select()
	_refresh_hud()

func _gen_rival_claims() -> void:
	# No fixed plots: rival miners have already claimed random spots of their
	# own. The player picks any remaining free spot and builds there.
	var tries := 0
	while plots.size() < 28 and tries < 4000:
		tries += 1
		var pos := Vector2(rng.randf_range(5, MW - 6), rng.randf_range(5, MH - 6))
		if _spot_error(pos) != "": continue
		var idx := _make_claim(pos, "rival", [30, 60, 180][rng.randi_range(0, 2)])
		# a few rivals are still building when the player arrives
		if plots.size() % 5 == 0:
			plots[idx]["build_progress"] = rng.randf_range(0.15, 0.8)
		else:
			plots[idx]["state"] = "ready"
			plots[idx]["build_progress"] = 1.0

func _richness_at(pos: Vector2) -> float:
	# Hidden gold richness 0..1: richer inland and further north, poor on
	# the coast, less again where the ground was already worked out.
	var d := Vector2(pos.x - MW / 2.0, pos.y - MH / 2.0).length()
	var r := clampf((27.0 - d) / 27.0 * 0.75 + (34.0 - pos.y) / 68.0, 0.0, 1.0)
	match tile_at(int(pos.x), int(pos.y)):
		"hill": r += 0.15
		"jungle": r += 0.05
		"sand": r -= 0.25
	for e in exhausted:
		if pos.distance_to(e["pos"]) < 4.5:
			r -= 0.35
	return clampf(r, 0.0, 1.0)

func _spot_error(pos: Vector2) -> String:
	var d := Vector2(pos.x - MW / 2.0, pos.y - MH / 2.0).length()
	if d > 26.5: return "Too close to the sea — pick dry land."
	var tt := tile_at(int(pos.x), int(pos.y))
	if tt in ["water", "deep", "shallow"]: return "That is water!"
	if tt in ["path", "plaza"]: return "That is a road — pick open ground."
	for c in cities:
		if pos.distance_to(c) < 6.0: return "Too close to town."
	for p in plots:
		if pos.distance_to(p["pos"]) < CLAIM_RADIUS * 2.4:
			return "Too close to another mine (%s)." % p["name"]
	return ""

func _region_name(pos: Vector2) -> String:
	if pos.y < 14: return "Crown Peaks"
	if pos.x < 18: return "West Forest"
	if pos.x > 46: return "Jade Jungle"
	if pos.y > 46: return "South Coast"
	if absf(pos.x - pos.y) < 4: return "River Bend"
	return "Island Heart"

func _make_claim(pos: Vector2, owner: String, days: int) -> int:
	# Reserve is rolled from the hidden richness of the chosen spot.
	var richness := _richness_at(pos)
	var roll := rng.randf()
	var tier := 0
	if roll < richness * 0.35: tier = 3
	elif roll < richness * 0.35 + 0.25: tier = 2
	elif roll < 0.75: tier = 1
	var t: Dictionary = TIERS[tier]
	var reserve := rng.randf_range(t["reserve"][0], t["reserve"][1])
	claim_seq += 1
	plots.append({
		"pos": pos, "tier": tier, "reserve": reserve, "max_reserve": reserve,
		"owner": owner, "expiry": day + days,
		"name": "%s Claim #%d" % [_region_name(pos), claim_seq],
		"state": "building", "build_progress": 0.0, "build_days": BUILD_DAYS,
		# rent follows the location, not the hidden tier, so it leaks nothing
		"rent_base": int(round(50.0 + richness * 320.0)),
	})
	return plots.size() - 1

func _build_hours_left(p: Dictionary) -> float:
	return maxf(0.0, (1.0 - p["build_progress"]) * p["build_days"] * 24.0)

func _advance_construction(dt_days: float) -> void:
	for i in plots.size():
		var p: Dictionary = plots[i]
		if p["state"] != "building": continue
		p["build_progress"] = minf(1.0, p["build_progress"] + dt_days / p["build_days"])
		if p["build_progress"] >= 1.0:
			p["state"] = "ready"
			if p["owner"] == "player":
				_toast("Construction finished: %s is ready to mine!" % p["name"])
		plots[i] = p

func iso(p: Vector2) -> Vector2:
	return Vector2((p.x - p.y) * TW * 0.5, (p.x + p.y) * TH * 0.5)

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _on_road(p: Vector2) -> bool:
	for road in ROADS:
		for i in road.size() - 1:
			if _seg_dist(p, road[i], road[i + 1]) < 0.88:
				return true
	return false

func tile_at(x: int, y: int) -> String:
	# Coastline with a wobble, in clear bands: deep sea -> sea -> shallow
	# turquoise -> sand beach -> land. Roads/plazas pave over dry ground
	# (and the beach, down to the dock), never over open water.
	var c := Vector2(x - MW / 2.0, y - MH / 2.0)
	var ang := atan2(c.y, c.x)
	var e := c.length() + sin(ang * 5.0 + 1.3) * 0.9 + sin(ang * 11.0) * 0.35
	if e > 30.0: return "deep"
	if e > 28.8: return "water"
	if e > 27.4: return "shallow"
	var p := Vector2(x, y)
	for city in cities:
		var dx := absf(p.x - city.x)
		var dy := absf(p.y - city.y)
		if dx <= 2.3 and dy <= 2.3: return "plaza"          # town square
		if dx <= 7.5 and dy <= 0.85: return "path"         # main street
		if dx <= 0.85 and dy <= 7.5: return "path"         # cross street
	if _on_road(p): return "path"
	if e > 25.6: return "sand"
	if y < 14: return "hill"
	if x < 18: return "forest"
	if x > 46: return "jungle"
	return "grass"

# ---------- UI ----------
func _mk_label(text: String, size := 18, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _mk_button(text: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(fn)
	return b

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var hud_bg := PanelContainer.new()
	hud_bg.position = Vector2(10, 10)
	ui.add_child(hud_bg)
	hud_label = _mk_label("", 19, Color(1, 0.9, 0.55))
	hud_bg.add_child(hud_label)
	prompt_label = _mk_label("", 19, Color(1, 1, 0.75))
	prompt_label.position = Vector2(10, 640)
	ui.add_child(prompt_label)
	interact_btn = _mk_button("Interact (E)", func() -> void: _interact())
	interact_btn.position = Vector2(1080, 620)
	interact_btn.size = Vector2(180, 56)
	ui.add_child(interact_btn)
	claim_btn = _mk_button("Claim land (B)", func() -> void: _toggle_placing())
	claim_btn.position = Vector2(10, 452)
	claim_btn.size = Vector2(210, 52)
	ui.add_child(claim_btn)
	confirm_btn = _mk_button("Build here!", func() -> void: _confirm_placement())
	confirm_btn.position = Vector2(880, 620)
	confirm_btn.size = Vector2(190, 56)
	confirm_btn.visible = false
	ui.add_child(confirm_btn)
	cancel_btn = _mk_button("Cancel", func() -> void: _cancel_placing())
	cancel_btn.position = Vector2(880, 556)
	cancel_btn.size = Vector2(190, 52)
	cancel_btn.visible = false
	ui.add_child(cancel_btn)
	var style_btn := _mk_button("Style", func() -> void:
		if character != "" and panel == "": _show_custom(character))
	style_btn.position = Vector2(1080, 10)
	style_btn.size = Vector2(180, 48)
	ui.add_child(style_btn)
	panel_box = PanelContainer.new()
	panel_box.position = Vector2(340, 110)
	panel_box.size = Vector2(600, 500)
	panel_box.visible = false
	ui.add_child(panel_box)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_box.add_child(scroll)
	panel_vbox = VBoxContainer.new()
	panel_vbox.custom_minimum_size = Vector2(500, 0)
	panel_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel_vbox)

func _refresh_hud() -> void:
	var tool_name := "No pick" if tool_idx < 0 else "%s (%d)" % [TOOLS[tool_idx]["name"], tool_durability]
	hud_label.text = "Coins: %d   Gold: %.0fg   Day: %d   Gold price: %.1f/g   Stamina: %.0f   %s" % [coins, gold_g, day, gold_price, stamina, tool_name]

func _toast(msg: String) -> void:
	toast = msg
	toast_t = 4.0

func _clear_panel() -> void:
	for c in panel_vbox.get_children():
		c.queue_free()

func _close_panel() -> void:
	panel = ""
	panel_plot = -1
	panel_box.visible = false
	_save_game()

func _open_panel(kind: String, plot_idx := -1) -> void:
	panel_box.position = Vector2(340, 110)
	panel_box.size = Vector2(600, 500)
	panel = kind
	panel_plot = plot_idx
	_clear_panel()
	panel_box.visible = true
	match kind:
		"shop": _panel_shop()
		"land": _panel_land()
		"buyer": _panel_buyer()
		"inn": _panel_inn()
		"plot": _panel_plot()
		"mine": _panel_mine()
		"claim": _panel_claim()
	panel_vbox.add_child(_mk_button("Close", func() -> void: _close_panel()))

# ---------- choosing & building on a spot ----------
func _toggle_placing() -> void:
	if placing:
		_cancel_placing()
	elif character != "" and panel == "" and inside == "":
		_start_placing()

func _screen_to_grid(screen: Vector2) -> Vector2:
	var vp := get_viewport_rect().size
	var off := vp * 0.5 - iso(player_pos)
	var s: Vector2 = screen - off
	return Vector2(s.x / TW + s.y / TH, -s.x / TW + s.y / TH)

func _start_placing() -> void:
	placing = true
	place_pos = player_pos + Vector2(2.5, 0)
	last_mouse = get_viewport().get_mouse_position()
	confirm_btn.visible = true
	cancel_btn.visible = true
	claim_btn.text = "Cancel claim (B)"
	_toast("Move the marker to any free spot — inland/north is richer, coast is poor.")

func _cancel_placing() -> void:
	placing = false
	confirm_btn.visible = false
	cancel_btn.visible = false
	claim_btn.text = "Claim land (B)"

func _confirm_placement() -> void:
	if not placing: return
	var err := _spot_error(place_pos)
	if err != "":
		_toast(err)
		return
	pending_pos = place_pos
	_cancel_placing()
	_open_panel("claim")

func _panel_claim() -> void:
	var richness := _richness_at(pending_pos)
	var hint := "The ground looks poor here." if richness < 0.3 else ("Promising ground." if richness < 0.6 else "Rich-looking ground — rivals will envy you.")
	panel_vbox.add_child(_mk_label("Claim this spot — %s" % _region_name(pending_pos), 24, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label(hint + " Exact gold is hidden until you dig."))
	panel_vbox.add_child(_mk_label("Land is rented, never sold. Building the mine takes %.0f game hours (workers + scaffolding, %d coins) — mining starts when it is finished." % [BUILD_DAYS * 24.0, BUILD_COST]))
	panel_vbox.add_child(_mk_label("Coins: %d" % coins))
	for days in [30, 60, 180]:
		var rent := _rent_price({"rent_base": int(round(50.0 + richness * 320.0)), "tier": 0}, days)
		var total := rent + BUILD_COST
		var b := _mk_button("Rent %d days + build — %d coins (rent %d + build %d)" % [days, total, rent, BUILD_COST], func() -> void: _claim_spot(pending_pos, days))
		b.disabled = coins < total
		panel_vbox.add_child(b)

func _claim_spot(pos: Vector2, days: int) -> int:
	if _spot_error(pos) != "": return -1
	var rent := _rent_price({"rent_base": int(round(50.0 + _richness_at(pos) * 320.0)), "tier": 0}, days)
	var total := rent + BUILD_COST
	if coins < total:
		_toast("Not enough coins (%d needed)." % total)
		return -1
	coins -= total
	var idx := _make_claim(pos, "player", days)
	_toast("Workers start building %s — ready in %.0f game hours." % [plots[idx]["name"], BUILD_DAYS * 24.0])
	_refresh_hud()
	_open_panel("plot", idx)
	return idx

func _panel_shop() -> void:
	panel_vbox.add_child(_mk_label("Tool Shop — you need a pick to mine", 24, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label("Coins: %d" % coins))
	for i in TOOLS.size():
		var t: Dictionary = TOOLS[i]
		var owned := "  [equipped]" if i == tool_idx else ""
		var btn := _mk_button("Buy %s — %d coins (power x%.1f, durability %d)%s" % [t["name"], t["price"], t["power"], t["durability"], owned], func() -> void: _buy_tool(i))
		btn.disabled = coins < t["price"] or i == tool_idx
		panel_vbox.add_child(btn)

func _buy_tool(i: int) -> void:
	var t: Dictionary = TOOLS[i]
	if coins < t["price"]: return
	coins -= t["price"]
	tool_idx = i
	tool_durability = t["durability"]
	_toast("Bought %s!" % t["name"])
	_refresh_hud()
	_open_panel("shop")

func _rent_price(plot: Dictionary, days: int) -> int:
	var base: int = int(plot.get("rent_base", TIERS[plot["tier"]]["rent30"]))
	var mult := 1.0 if days == 30 else (1.8 if days == 60 else 4.5)
	return int(round(base * mult))

func _panel_land() -> void:
	panel_vbox.add_child(_mk_label("Land Office — land is rented, never sold", 24, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label("There are no fixed plots: walk the island, choose any free spot yourself (Claim land / B), sign a 30/60/180-day contract and your workers build the mine there. Building takes %.0f game hours. Inland and northern ground is richer; the coast is poor; worked-out ground yields less." % (BUILD_DAYS * 24.0)))
	var rivals := 0
	for p in plots:
		if p["owner"] == "rival": rivals += 1
	panel_vbox.add_child(_mk_label("Rival miners hold %d claims across the island — the fastest explorer gets the best ground." % rivals))
	panel_vbox.add_child(_mk_button("Choose a spot on the island", func() -> void:
		_close_panel()
		if inside != "": _exit_building()
		_start_placing()))
	panel_vbox.add_child(_mk_label("Your mines:", 20, Color(1, 0.9, 0.55)))
	var any := false
	for p in plots:
		if p["owner"] == "player":
			any = true
			var status := "ready to mine" if p["state"] == "ready" else "building %.0f%% (%.0fh left)" % [p["build_progress"] * 100.0, _build_hours_left(p)]
			panel_vbox.add_child(_mk_label("• %s — %s, contract ends day %d" % [p["name"], status, p["expiry"]]))
	if not any:
		panel_vbox.add_child(_mk_label("• none yet — claim your first spot!"))

func _panel_buyer() -> void:
	panel_vbox.add_child(_mk_label("Gold Buyer", 24, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label("Today's price: %.1f coins/g (changes every day)" % gold_price))
	panel_vbox.add_child(_mk_label("You carry %.0fg — worth %d coins" % [gold_g, int(gold_g * gold_price)]))
	var hist := "Price history: "
	for v in price_history.slice(maxi(0, price_history.size() - 10)):
		hist += "%.1f  " % v
	panel_vbox.add_child(_mk_label(hist, 15))
	var sell_all := _mk_button("Sell all gold", func() -> void: _sell_gold(1.0))
	sell_all.disabled = gold_g < 1.0
	panel_vbox.add_child(sell_all)
	var sell_half := _mk_button("Sell half", func() -> void: _sell_gold(0.5))
	sell_half.disabled = gold_g < 1.0
	panel_vbox.add_child(sell_half)
	panel_vbox.add_child(_mk_label("Tip: hold gold when the price is low, sell when it spikes.", 15))

func _sell_gold(frac: float) -> void:
	var amount := gold_g * frac
	var earned := int(amount * gold_price)
	gold_g -= amount
	coins += earned
	_toast("Sold %.0fg for %d coins!" % [amount, earned])
	_refresh_hud()
	_open_panel("buyer")

func _panel_inn() -> void:
	panel_vbox.add_child(_mk_label("Inn", 24, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label("Rest to restore stamina. A new day dawns."))
	var b := _mk_button("Rest — 20 coins", func() -> void:
		if coins < 20:
			_toast("Not enough coins.")
			return
		coins -= 20
		stamina = 120.0 if character == "cole" else 100.0
		_next_day()
		_close_panel()
		_toast("You wake up on day %d. Gold price: %.1f/g" % [day, gold_price]))
	b.disabled = coins < 20
	panel_vbox.add_child(b)

func _panel_plot() -> void:
	var p: Dictionary = plots[panel_plot]
	panel_vbox.add_child(_mk_label(p["name"], 24, Color(1, 0.85, 0.4)))
	if p["owner"] == "player":
		panel_vbox.add_child(_mk_label("Your contract ends on day %d (today: day %d)" % [p["expiry"], day]))
		if p["state"] == "building":
			panel_vbox.add_child(_mk_label("Under construction: %.0f%% built, about %.0f game hours to go." % [p["build_progress"] * 100.0, _build_hours_left(p)]))
			panel_vbox.add_child(_mk_label("Workers are raising the frame and digging the shaft. Come back when it is finished — resting at the Inn passes the time.", 15))
		else:
			panel_vbox.add_child(_mk_label("Mine ready. Gold left is hidden — dig and see."))
			var mine_btn := _mk_button("Mine here", func() -> void: _open_panel("mine", panel_plot))
			mine_btn.disabled = tool_idx < 0 or p["reserve"] < 1.0
			panel_vbox.add_child(mine_btn)
			if tool_idx < 0:
				panel_vbox.add_child(_mk_label("You need a pick — buy one at the Tool Shop.", 15))
			if p["reserve"] < 1.0:
				panel_vbox.add_child(_mk_label("Mined out! Claim a fresh spot elsewhere.", 15))
	elif p["owner"] == "rival":
		var status := "being built (%.0f%%)" % (p["build_progress"] * 100.0) if p["state"] == "building" else "working"
		panel_vbox.add_child(_mk_label("A rival miner's claim, %s. Rented until day %d." % [status, p["expiry"]]))
		panel_vbox.add_child(_mk_label("Find your own free spot with Claim land (B).", 15))

func _panel_mine() -> void:
	var p: Dictionary = plots[panel_plot]
	panel_vbox.add_child(_mk_label("Mining — %s" % p["name"], 24, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label("Press STRIKE (or Space) when the needle is in the golden zone!"))
	panel_vbox.add_child(_mk_label("Combo: x%d   (how much gold is left stays hidden)" % mine_combo))
	panel_vbox.add_child(_mk_label(mine_msg, 20, Color(1, 0.95, 0.6)))
	# timing bar drawn in _draw while panel == "mine"
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(560, 90)
	panel_vbox.add_child(spacer)
	var b := _mk_button("STRIKE!", func() -> void: _strike())
	b.custom_minimum_size = Vector2(560, 64)
	panel_vbox.add_child(b)

func _golden_half() -> float:
	return 0.07 if character == "june" else 0.05

func _strike() -> void:
	if panel != "mine" or panel_plot < 0: return
	var p: Dictionary = plots[panel_plot]
	if p["state"] != "ready":
		mine_msg = "Still under construction — wait for the workers to finish."
		_open_panel("plot", panel_plot)
		return
	if tool_idx < 0 or tool_durability <= 0:
		mine_msg = "Your pick is broken! Buy a new one."
		tool_idx = -1
		_open_panel("mine", panel_plot)
		return
	if stamina < 4.0:
		mine_msg = "Too tired — rest at the Inn."
		_open_panel("mine", panel_plot)
		return
	if p["reserve"] < 1.0:
		mine_msg = "This plot is mined out!"
		_open_panel("mine", panel_plot)
		return
	var dist := absf(mine_needle - 0.5)
	var mult := 0.0
	var label := "Miss"
	if dist <= _golden_half():
		mult = 3.0; label = "GOLDEN!"
	elif dist <= 0.16:
		mult = 1.5; label = "Good"
	elif dist <= 0.30:
		mult = 0.6; label = "Graze"
	if mult > 0.0:
		mine_combo += 1
	else:
		mine_combo = 0
	var base: float = (2.0 + p["tier"] * 2.5) * TOOLS[tool_idx]["power"]
	var gained := minf(base * mult * (1.0 + mine_combo * 0.05), p["reserve"])
	p["reserve"] -= gained
	plots[panel_plot] = p
	gold_g += gained
	tool_durability -= 1
	stamina -= 4.0
	mine_msg = "%s  +%.0fg gold" % [label, gained] if gained > 0.0 else "Miss — the rock chips away."
	if tool_durability <= 0:
		mine_msg += "  Your pick broke!"
		tool_idx = -1
	_refresh_hud()
	_open_panel("mine", panel_plot)

func _show_select() -> void:
	panel = "select"
	_clear_panel()
	panel_box.visible = true
	panel_vbox.add_child(_mk_label("PROSPERA", 40, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label("An island full of gold. Rent plots, buy tools, mine smart, sell high."))
	panel_vbox.add_child(_mk_button("Play as Cole (stamina +20)", func() -> void: _show_custom("cole")))
	panel_vbox.add_child(_mk_button("Play as June (wider golden zone)", func() -> void: _show_custom("june")))

func _show_custom(c: String) -> void:
	character = c
	panel = "custom"
	panel_box.position = Vector2(620, 60)
	panel_box.size = Vector2(540, 600)
	_clear_panel()
	panel_box.visible = true
	panel_vbox.add_child(_mk_label("Create your character", 28, Color(1, 0.85, 0.4)))
	panel_vbox.add_child(_mk_label("Plain base body — every costume piece is a separate layer. Preview updates instantly; scroll for all options."))
	panel_vbox.add_child(_mk_button("Character: %s" % c.capitalize(), func() -> void:
		_show_custom("june" if character == "cole" else "cole")))
	panel_vbox.add_child(_mk_button("Outfit set: %s" % OUTFIT_SETS[outfit_set], func() -> void:
		outfit_set = (outfit_set + 1) % OUTFIT_SETS.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Outfit colour: %s" % OUTFIT_NAMES[outfit], func() -> void:
		outfit = (outfit + 1) % OUTFITS.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Hair style: %s" % HAIR_STYLES[hair_style], func() -> void:
		hair_style = (hair_style + 1) % HAIR_STYLES.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Hair colour: %s" % HAIR_COLOR_NAMES[hair_color], func() -> void:
		hair_color = (hair_color + 1) % HAIR_COLORS.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Hat: %s" % HATS[accessory], func() -> void:
		accessory = (accessory + 1) % HATS.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Glasses: %s" % GLASSES[glasses], func() -> void:
		glasses = (glasses + 1) % GLASSES.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Scarf: %s" % SCARVES[scarf], func() -> void:
		scarf = (scarf + 1) % SCARVES.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Bag: %s" % BAGS[bag], func() -> void:
		bag = (bag + 1) % BAGS.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Shoes: %s" % SHOES[shoes], func() -> void:
		shoes = (shoes + 1) % SHOES.size(); _show_custom(character)))
	panel_vbox.add_child(_mk_button("Randomize look", func() -> void:
		outfit_set = rng.randi_range(0, OUTFIT_SETS.size() - 1)
		hair_style = rng.randi_range(0, HAIR_STYLES.size() - 1)
		hair_color = rng.randi_range(0, HAIR_COLORS.size() - 1)
		accessory = rng.randi_range(0, HATS.size() - 1)
		glasses = rng.randi_range(0, GLASSES.size() - 1)
		scarf = rng.randi_range(0, SCARVES.size() - 1)
		bag = rng.randi_range(0, BAGS.size() - 1)
		shoes = rng.randi_range(0, SHOES.size() - 1)
		_show_custom(character)))
	panel_vbox.add_child(_mk_button("Start adventure!", func() -> void: _start_game(character)))

func _start_game(c: String) -> void:
	character = c
	stamina = 120.0 if c == "cole" else 100.0
	_close_panel()
	_toast("Welcome to Prospera! Buy a pick, then Claim land (B) on any free spot and build your mine.")
	_refresh_hud()

# ---------- world logic ----------
func _nearest_interact() -> Dictionary:
	var best := {}
	var best_d := 3.2
	for ci in cities.size():
		for b in BUILDINGS:
			var bp: Vector2 = cities[ci] + b["off"]
			var d := player_pos.distance_to(bp)
			if d < best_d:
				best_d = d
				best = {"kind": b["name"], "city": ci, "label": "Enter %s (%s)" % [b["name"], CITY_NAMES[ci]]}
	for i in plots.size():
		var d := player_pos.distance_to(plots[i]["pos"])
		if d < best_d:
			best_d = d
			var p: Dictionary = plots[i]
			var label: String = p["name"]
			if p["owner"] == "player":
				label += " (yours, building %.0f%%)" % (p["build_progress"] * 100.0) if p["state"] == "building" else " (your mine)"
			else:
				label += " (rival)"
			best = {"kind": "plot", "idx": i, "label": label}
	return best

func _interact() -> void:
	if character == "" or panel != "": return
	if inside != "":
		if room_pos.distance_to(Vector2(6, 8.4)) < 1.6:
			_exit_building()
		elif room_pos.distance_to(Vector2(6, 3.4)) < 2.2:
			match inside:
				"Tool Shop": _open_panel("shop")
				"Land Office": _open_panel("land")
				"Gold Buyer": _open_panel("buyer")
				"Inn": _open_panel("inn")
		return
	var near := _nearest_interact()
	if near.is_empty(): return
	if near["kind"] == "plot":
		_open_panel("plot", near["idx"])
	else:
		_enter_building(near["kind"], near.get("city", 0))

func _enter_building(kind: String, city: int) -> void:
	inside = kind
	inside_city = city
	outside_pos = player_pos
	room_pos = Vector2(6, 7.6)
	dir_name = "ne"
	move_target = Vector2(-1, -1)
	_toast("Inside the %s — talk to %s (E), door is south." % [kind, KEEPERS[kind]])

func _exit_building() -> void:
	inside = ""
	player_pos = outside_pos
	move_target = Vector2(-1, -1)
	_save_game()

func _next_day() -> void:
	day += 1
	day_t = 0.0
	gold_price = clampf(gold_price * rng.randf_range(0.82, 1.22), 5.0, 22.0)
	price_history.append(gold_price)
	if price_history.size() > 30: price_history.pop_front()
	_advance_construction(1.0)  # a full day of building (e.g. resting at the Inn)
	var kept: Array = []
	for p in plots:
		if day >= p["expiry"]:
			if p["owner"] == "player":
				_toast("Contract ended: %s — the land returns to the island." % p["name"])
			exhausted.append({"pos": p["pos"]})
		else:
			if p["owner"] == "rival" and p["state"] == "ready":
				p["reserve"] = maxf(0.0, p["reserve"] - rng.randf_range(2.0, 6.0))
			kept.append(p)
	plots = kept
	# island starts empty; rival miners arrive gradually from day 2,
	# ramping up over the first weeks (cap keeps land available)
	var rival_count := 0
	for p in plots:
		if p["owner"] == "rival": rival_count += 1
	var arrivals := 0
	if day >= 2 and rival_count < 40:
		arrivals = 1 if day < 6 else (2 if day < 14 else 3)
		if rng.randf() < 0.35: arrivals += 1
	for n in arrivals:
		for tries in 60:
			var pos := Vector2(rng.randf_range(5, MW - 6), rng.randf_range(5, MH - 6))
			if _spot_error(pos) == "":
				_make_claim(pos, "rival", [30, 60, 180][rng.randi_range(0, 2)])
				break
	_refresh_hud()
	_save_game()

func _process(dt: float) -> void:
	if toast_t > 0.0: toast_t -= dt
	if character != "" and panel == "":
		_advance_construction(dt / DAY_SECONDS)
		day_t += dt
		if day_t >= DAY_SECONDS:
			_next_day()
			_toast("Day %d — gold price %.1f/g" % [day, gold_price])
		var v := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
		if Input.is_key_pressed(KEY_A): v.x -= 1.0
		if Input.is_key_pressed(KEY_D): v.x += 1.0
		if Input.is_key_pressed(KEY_W): v.y -= 1.0
		if Input.is_key_pressed(KEY_S): v.y += 1.0
		if joy_vec.length() > 0.15: v = joy_vec
		if v.length() > 0.1:
			move_target = Vector2(-1, -1)
			_move(v.normalized(), dt)
		elif move_target.x >= 0.0:
			var to := move_target - player_pos
			if to.length() < 0.25:
				move_target = Vector2(-1, -1)
				frame = 0
			else:
				var screen_dir := (iso(move_target) - iso(player_pos)).normalized()
				_move(screen_dir, dt)
		else:
			frame = 0
		if inside != "":
			if room_pos.distance_to(Vector2(6, 8.4)) < 1.6:
				prompt_label.text = "Press E: Leave the " + inside
			elif room_pos.distance_to(Vector2(6, 3.4)) < 2.2:
				prompt_label.text = "Press E: Talk to " + KEEPERS[inside]
			else:
				prompt_label.text = inside + " — joystick to walk"
		elif placing:
			var mp := get_viewport().get_mouse_position()
			if mp.distance_to(last_mouse) > 3.0:
				last_mouse = mp
				var g := _screen_to_grid(mp)
				place_pos = Vector2(roundf(g.x * 2.0) / 2.0, roundf(g.y * 2.0) / 2.0)
			var err := _spot_error(place_pos)
			prompt_label.text = "Choosing a spot: move mouse / tap ground, walk with WASD. " + ("Good spot — Build here! (Enter)" if err == "" else err)
		else:
			var near := _nearest_interact()
			prompt_label.text = ("Press E: " + near["label"]) if not near.is_empty() else "Joystick / tap to walk — Claim land to build your mine"
	if panel == "mine":
		mine_needle += mine_dir * dt * 0.85
		if mine_needle > 1.0: mine_needle = 1.0; mine_dir = -1.0
		if mine_needle < 0.0: mine_needle = 0.0; mine_dir = 1.0
	queue_redraw()

func _move(v: Vector2, dt: float) -> void:
	var g := Vector2(v.x / TW + v.y / TH, -v.x / TW + v.y / TH).normalized()
	if inside != "":
		var np: Vector2 = room_pos + g * dt * 3.2
		np.x = clampf(np.x, 1.2, 10.8)
		np.y = clampf(np.y, 3.6, 8.6)  # counter blocks the north side
		room_pos = np
	else:
		var np := player_pos + g * dt * 4.0
		np.x = clampf(np.x, 2, MW - 3)
		np.y = clampf(np.y, 2, MH - 3)
		if tile_at(int(np.x), int(np.y)) in ["water", "deep", "shallow"]:
			# slide along the shoreline instead of entering the sea
			var nx := Vector2(np.x, player_pos.y)
			var ny := Vector2(player_pos.x, np.y)
			if tile_at(int(nx.x), int(nx.y)) not in ["water", "deep", "shallow"]:
				np = nx
			elif tile_at(int(ny.x), int(ny.y)) not in ["water", "deep", "shallow"]:
				np = ny
			else:
				np = player_pos
		player_pos = np
	dir_name = DIRS[int(round(v.angle() / (PI / 4.0))) & 7]
	anim_t += dt
	if anim_t > 0.28:
		anim_t = 0.0
		frame = (frame + 1) % 4

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B and character != "" and panel == "" and inside == "":
			_toggle_placing()
		elif event.keycode == KEY_ENTER and placing:
			_confirm_placement()
		elif event.keycode == KEY_E:
			if panel != "" and panel != "select": _close_panel()
			else: _interact()
		elif event.keycode == KEY_ESCAPE:
			if placing: _cancel_placing()
			elif panel != "" and panel != "select": _close_panel()
		elif event.keycode == KEY_SPACE and panel == "mine":
			_strike()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed and character != "" and panel == "" and event.position.distance_to(joy_center) < 110.0:
			joy_id = event.index
			joy_vec = (event.position - joy_center) / 70.0
			if joy_vec.length() > 1.0: joy_vec = joy_vec.normalized()
		elif not event.pressed and event.index == joy_id:
			joy_id = -1
			joy_vec = Vector2.ZERO
	elif event is InputEventScreenDrag and event.index == joy_id:
		joy_vec = (event.position - joy_center) / 70.0
		if joy_vec.length() > 1.0: joy_vec = joy_vec.normalized()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.distance_to(joy_center) < 110.0:
			pass  # joystick zone, not tap-to-walk
		elif character != "" and panel == "" and inside == "":
			var g := _screen_to_grid(event.position)
			if placing:
				place_pos = Vector2(roundf(g.x * 2.0) / 2.0, roundf(g.y * 2.0) / 2.0)
				last_mouse = event.position
			else:
				move_target = Vector2(clampf(g.x, 2, MW - 3), clampf(g.y, 2, MH - 3))

# ---------- save ----------
func _save_game() -> void:
	if character == "": return
	var claim_data: Array = []
	for p in plots:
		claim_data.append({
			"pos": [p["pos"].x, p["pos"].y], "tier": p["tier"], "reserve": p["reserve"],
			"max_reserve": p["max_reserve"], "owner": p["owner"], "expiry": p["expiry"],
			"name": p["name"], "state": p["state"], "build_progress": p["build_progress"],
			"build_days": p["build_days"], "rent_base": p["rent_base"],
		})
	var exhausted_data: Array = []
	for e in exhausted:
		exhausted_data.append([e["pos"].x, e["pos"].y])
	var data := {
		"version": 2,
		"character": character, "coins": coins, "gold_g": gold_g, "day": day,
		"gold_price": gold_price, "price_history": price_history,
		"tool_idx": tool_idx, "tool_durability": tool_durability, "stamina": stamina,
		"player_pos": [player_pos.x, player_pos.y], "claims": claim_data,
		"exhausted": exhausted_data, "claim_seq": claim_seq,
		"hair_style": hair_style, "hair_color": hair_color, "accessory": accessory, "outfit": outfit,
		"outfit_set": outfit_set, "glasses": glasses, "scarf": scarf, "bag": bag, "shoes": shoes,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(data))

func _load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH): return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f: return false
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary) or not data.has("character"): return false
	character = data["character"]
	coins = int(data["coins"]); gold_g = float(data["gold_g"]); day = int(data["day"])
	gold_price = float(data["gold_price"]); price_history = data["price_history"]
	tool_idx = int(data["tool_idx"]); tool_durability = int(data["tool_durability"])
	stamina = float(data["stamina"])
	player_pos = Vector2(data["player_pos"][0], data["player_pos"][1])
	hair_style = int(data.get("hair_style", 0)); hair_color = int(data.get("hair_color", 0))
	accessory = int(data.get("accessory", 0)); outfit = int(data.get("outfit", 0))
	if accessory >= HATS.size(): accessory = 0
	outfit_set = int(data.get("outfit_set", 1)); glasses = int(data.get("glasses", 0))
	scarf = int(data.get("scarf", 0)); bag = int(data.get("bag", 0)); shoes = int(data.get("shoes", 1))
	if int(data.get("version", 1)) >= 2 and data.has("claims"):
		plots.clear()
		for c in data["claims"]:
			plots.append({
				"pos": Vector2(c["pos"][0], c["pos"][1]), "tier": int(c["tier"]),
				"reserve": float(c["reserve"]), "max_reserve": float(c["max_reserve"]),
				"owner": c["owner"], "expiry": int(c["expiry"]), "name": c["name"],
				"state": c["state"], "build_progress": float(c["build_progress"]),
				"build_days": float(c["build_days"]), "rent_base": int(c["rent_base"]),
			})
		exhausted.clear()
		for e in data.get("exhausted", []):
			exhausted.append({"pos": Vector2(e[0], e[1])})
		claim_seq = int(data.get("claim_seq", plots.size()))
	# version 1 saves had fixed plots; stats carry over, claims start fresh
	_toast("Save loaded — day %d. Welcome back!" % day)
	return true

# ---------- drawing ----------
func _draw_layer_file(file: String, origin: Vector2, sc: float, mod := Color.WHITE) -> void:
	if file == "" or not tex.has(file): return
	draw_texture_rect(tex[file], Rect2(origin, Vector2(128, 128) * sc), false, mod)

func _draw_character(origin: Vector2, sc: float, facing: String, who: String) -> void:
	# plain base body + separate costume/cosmetic PNG layers, all aligned
	var back := facing in ["n", "ne", "nw"]
	if not back:
		_draw_layer_file(BAG_FILES[bag], origin, sc)
	draw_texture_rect(tex["base_%s_%s" % [who, facing]], Rect2(origin, Vector2(128, 128) * sc), false)
	_draw_layer_file(OUTFIT_FILES[outfit_set], origin, sc, OUTFITS[outfit])
	if back:
		_draw_layer_file(BAG_FILES[bag], origin, sc)
	_draw_layer_file(SCARF_FILES[scarf], origin, sc)
	_draw_layer_file(SHOE_FILES[shoes], origin, sc)
	_draw_layer_file(HAIR_FILES[hair_style], origin, sc, HAIR_TINTS[hair_color])
	_draw_layer_file(HAT_FILES[accessory], origin, sc)
	if not back:
		_draw_layer_file(GLASSES_FILES[glasses], origin, sc)

func _draw_layers(origin: Vector2, sc: float, facing: String) -> void:
	return  # replaced by PNG layers in _draw_character
	if false: pass
	# origin = top-left of the 128x128 sprite box, sc = scale
	var hc: Color = HAIR_COLORS[hair_color]
	var head := origin + Vector2(64, 40) * sc
	var back := facing in ["n", "ne", "nw"]
	if hair_style == 1:  # spiky
		for i in range(-2, 3):
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(i * 11 - 7, -14) * sc,
				head + Vector2(i * 11 + 7, -14) * sc,
				head + Vector2(i * 12, -38 + abs(i) * 5) * sc]), hc)
	elif hair_style == 2:  # long: top cap + side strands, face stays visible
		draw_arc(head + Vector2(0, -4) * sc, 25 * sc, PI, TAU, 24, hc, 8 * sc)
		draw_rect(Rect2(head + Vector2(-28, -12) * sc, Vector2(7, 62) * sc), hc)
		draw_rect(Rect2(head + Vector2(21, -12) * sc, Vector2(7, 62) * sc), hc)
	elif hair_style == 3:  # bun
		draw_arc(head + Vector2(0, -6) * sc, 24 * sc, PI, TAU, 24, hc, 8 * sc)
		draw_circle(head + Vector2(0, -38) * sc, 13 * sc, hc)
	elif hair_style == 4:  # mohawk
		draw_colored_polygon(PackedVector2Array([
			head + Vector2(-8, -12) * sc, head + Vector2(8, -12) * sc,
			head + Vector2(5, -46) * sc, head + Vector2(-5, -46) * sc]), hc)
	if accessory == 1:  # cap
		draw_circle(head + Vector2(0, -14) * sc, 24 * sc, Color(0.75, 0.25, 0.2))
		if not back:
			draw_rect(Rect2(head + Vector2(-24, -16) * sc, Vector2(48, 7) * sc), Color(0.6, 0.18, 0.15))
	elif accessory == 2:  # cowboy hat
		draw_circle(head + Vector2(0, -22) * sc, 19 * sc, Color(0.55, 0.38, 0.2))
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * i / 24.0
			pts.append(head + Vector2(cos(a) * 38, -14 + sin(a) * 10) * sc)
		draw_colored_polygon(pts, Color(0.65, 0.45, 0.25))
	elif accessory == 3:  # bandana
		draw_rect(Rect2(head + Vector2(-25, -24) * sc, Vector2(50, 13) * sc), Color(0.85, 0.2, 0.25))
	elif accessory == 4:  # flower
		for i in 5:
			var a := TAU * i / 5.0
			draw_circle(head + Vector2(20 + cos(a) * 8, -26 + sin(a) * 8) * sc, 7 * sc, Color(1, 0.55, 0.75))
		draw_circle(head + Vector2(20, -26) * sc, 5 * sc, Color(1, 0.9, 0.3))

const TILE_TINTS := {
	"grass": Color(0.92, 0.98, 0.88), "forest": Color(0.85, 0.95, 0.85),
	"jungle": Color(0.88, 0.98, 0.88), "sand": Color(1.0, 0.97, 0.9),
	"water": Color(0.92, 0.97, 1.0), "hill": Color(0.95, 0.94, 0.9),
	"path": Color(0.72, 0.70, 0.68), "rock": Color(0.94, 0.94, 0.95),
	"deep": Color(0.68, 0.82, 1.02), "shallow": Color(1.12, 1.22, 1.18),
	"plaza": Color(0.98, 0.94, 0.88),
}
const CHAR_SCALE := 0.58  # ~72px tall vs ~200px building: door reads ~1.3x with cropped base
const BLD_W := 270.0  # Van correction: buildings BIG relative to character
const PLOT_W := 175.0

func _soft_shadow(c: Vector2, rx: float, alpha := 0.30) -> void:
	# layered soft contact shadow, offset south-east like the sun is NW
	for i in range(4, 0, -1):
		var f := float(i) / 4.0
		var pts := PackedVector2Array()
		var ctr := c + Vector2(rx * 0.16, rx * 0.10)
		for k in 25:
			var a := TAU * k / 24.0
			pts.append(ctr + Vector2(cos(a) * rx * f, sin(a) * rx * 0.42 * f))
		draw_colored_polygon(pts, Color(0.08, 0.12, 0.05, alpha * 0.28))

func _edge_points(p: Vector2, nb: Vector2i) -> Array:
	# shared diamond edge between this tile and neighbour nb=(1,0) or (0,1)
	if nb == Vector2i(1, 0):
		return [p + Vector2(64, 0), p + Vector2(0, 32)]
	return [p + Vector2(-64, 0), p + Vector2(0, 32)]

func _draw_coast_edge(x: int, y: int, tt: String, p: Vector2) -> void:
	# Animated foam where shallow water meets the beach; a brown cliff lip
	# on the rocky northern coast. This is the visible sea/land divider.
	var t := Time.get_ticks_msec() / 1000.0
	for nb in [Vector2i(1, 0), Vector2i(0, 1)]:
		var nt: String = tile_at(x + nb.x, y + nb.y)
		var pair := [tt, nt]
		var foam := ("shallow" in pair and ("sand" in pair or "path" in pair))
		var cliff := ("sand" in pair and "shallow" in pair and y < 18)
		if not foam and not cliff: continue
		var ep := _edge_points(p, nb)
		var a: Vector2 = ep[0]
		var b: Vector2 = ep[1]
		var mid := (a + b) * 0.5
		var inward := (p - mid).normalized()  # toward this tile's centre
		if cliff:
			draw_line(a + inward * 3.0, b + inward * 3.0, Color(0.42, 0.3, 0.2, 0.9), 7.0)
			draw_line(a + inward * 7.0, b + inward * 7.0, Color(0.55, 0.42, 0.3, 0.8), 4.0)
		if foam:
			var phase := sin(t * 2.2 + float((x * 7 + y * 13) % 10))
			for k in 3:
				var off := inward * (2.0 + k * 5.0 + phase * 2.5)
				var alpha := (0.95 - k * 0.26) * (0.7 + 0.3 * phase)
				draw_line(a + off, b + off, Color(1, 1, 1, alpha), 5.5 - k * 1.2)
			for k2 in 5:
				var fp := a.lerp(b, float(k2) / 4.0) + inward * (3.0 + phase * 3.0)
				draw_circle(fp, 5.0 + phase * 1.5, Color(1, 1, 1, 0.55 + 0.3 * phase))

func _draw_town_decor(off: Vector2) -> void:
	# Plaza fountain, street lamps, signpost, crates: the town furniture
	# that makes the street/plaza layout read as a planned town.
	var t := Time.get_ticks_msec() / 1000.0
	for city in cities:
		var c := iso(city) + off
		if c.x < -400 or c.y < -400 or c.x > 1680 or c.y > 1120: continue
		# fountain in the middle of the square
		_soft_shadow(c + Vector2(0, 6), 52.0, 0.35)
		for k in 3:
			var r := 46.0 - k * 11.0
			var pts := PackedVector2Array()
			for i in 25:
				var a := TAU * i / 24.0
				pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.5 - k * 3.0))
			draw_colored_polygon(pts, [Color(0.62, 0.6, 0.58), Color(0.35, 0.65, 0.85), Color(0.55, 0.82, 0.95)][k])
		draw_rect(Rect2(c + Vector2(-4, -34), Vector2(8, 30)), Color(0.6, 0.58, 0.56))
		draw_circle(c + Vector2(0, -38), 7.0, Color(0.75, 0.9, 1.0))
		for i in 6:
			var a := t * 1.6 + i * TAU / 6.0
			draw_circle(c + Vector2(cos(a) * 20.0, -18.0 + sin(a) * 5.0), 2.6, Color(1, 1, 1, 0.8))
		# lamps lining the main street
		for lx in [-5.5, -1.8, 1.8, 5.5]:
			for ly in [-1.7, 1.7]:
				var lp := iso(city + Vector2(lx, ly)) + off
				_soft_shadow(lp + Vector2(0, 2), 12.0, 0.4)
				draw_line(lp, lp + Vector2(0, -44), Color(0.25, 0.2, 0.16), 4.0)
				draw_circle(lp + Vector2(0, -50), 13.0, Color(1, 0.85, 0.45, 0.28))
				draw_circle(lp + Vector2(0, -50), 6.5, Color(1, 0.88, 0.5))
		# signpost at the plaza corner + crates/barrels by the shops
		var sp := iso(city + Vector2(1.6, 1.6)) + off
		draw_line(sp, sp + Vector2(0, -40), Color(0.45, 0.32, 0.2), 5.0)
		draw_rect(Rect2(sp + Vector2(-4, -52), Vector2(34, 11)), Color(0.62, 0.45, 0.28))
		draw_rect(Rect2(sp + Vector2(-30, -38), Vector2(34, 11)), Color(0.55, 0.4, 0.25))

func _draw() -> void:
	var vp := get_viewport_rect().size
	if inside != "":
		_draw_interior(vp)
		if toast_t > 0.0 and toast != "":
			draw_string(ThemeDB.fallback_font, Vector2(vp.x / 2 - 450, 70), toast, HORIZONTAL_ALIGNMENT_CENTER, 900, 22, Color(1, 0.95, 0.7))
		_draw_joystick()
		if panel == "mine":
			_draw_mine_bar(vp)
		return
	var off := vp * 0.5 - iso(player_pos)
	for s in range(MW + MH):
		for x in range(MW):
			var y := s - x
			if y < 0 or y >= MH: continue
			var p := iso(Vector2(x, y)) + off
			if p.x < -160 or p.y < -160 or p.x > vp.x + 160 or p.y > vp.y + 160: continue
			var tt: String = tile_at(x, y)
			var hv := float((x * 73856093 ^ y * 19349663) & 1023) / 1023.0
			var tint: Color = TILE_TINTS.get(tt, Color.WHITE)
			var v := 0.94 + hv * 0.10
			if tt == "sand":
				# wet sand band where the beach meets the shallows
				for nb2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if tile_at(x + nb2.x, y + nb2.y) == "shallow":
						v *= 0.82
						break
			var tex_key := tt
			if tt in ["deep", "shallow"]: tex_key = "water"
			elif tt == "plaza": tex_key = "path"
			# draw 3px oversize so diamond edges overlap: no hard grid seams
			draw_texture_rect(tex[tex_key], Rect2(p - Vector2(TW / 2 + 2, TH / 2 + 1), Vector2(TW + 4, TH + 2)), false, Color(tint.r * v, tint.g * v, tint.b * v))
			_draw_coast_edge(x, y, tt, p)
			# soft transition: wash neighbour biome colour over shared edge
			for nb in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nt: String = tile_at(x + nb.x, y + nb.y)
				if nt != tt and TILE_TINTS.has(nt):
					var nc: Color = TILE_TINTS[nt]
					var edge := p + Vector2(nb.x - nb.y, (nb.x + nb.y) * 0.5) * TW * 0.25
					var pts2 := PackedVector2Array()
					for k in 17:
						var a2 := TAU * k / 16.0
						pts2.append(edge + Vector2(cos(a2) * 34.0, sin(a2) * 17.0))
					draw_colored_polygon(pts2, Color(nc.r * 0.55, nc.g * 0.75, nc.b * 0.55, 0.20))
	_draw_town_decor(off)
	if placing:
		_draw_claim_ghost(off)
	var ents: Array = []
	for i in plots.size():
		var p: Dictionary = plots[i]
		ents.append([p["pos"].x + p["pos"].y, "obj_plot", p["pos"], PLOT_W, i])
	for ci in cities.size():
		var c: Vector2 = cities[ci]
		for b in BUILDINGS:
			var bp: Vector2 = c + b["off"]
			ents.append([bp.x + bp.y, b["key"], bp, BLD_W, -1])
		ents.append([DOCKS[ci].x + DOCKS[ci].y, "obj_dock_ship", DOCKS[ci], 235.0, -1])
		for tx in [-6.2, 6.2]:
			for ty in [-3.6, 3.6]:
				var tp: Vector2 = c + Vector2(tx, ty)
				ents.append([tp.x + tp.y, "obj_tree", tp, 110.0, -1])
	var who := character if character != "" else "cole"
	ents.append([player_pos.x + player_pos.y + 0.5, who, player_pos, 128.0, -1])
	ents.sort_custom(func(a, b): return a[0] < b[0])
	for e in ents:
		var p: Vector2 = iso(e[2]) + off
		if p.x < -300 or p.y < -300 or p.x > vp.x + 300 or p.y > vp.y + 300: continue
		if e[1] == "cole" or e[1] == "june":
			var bob := -2.0 if frame % 2 == 1 else 0.0
			_soft_shadow(p + Vector2(0, 2), 26.0, 0.42)
			_draw_character(p - Vector2(64, 124) * CHAR_SCALE + Vector2(0, bob), CHAR_SCALE, dir_name, e[1])
		else:
			var t: Texture2D = tex[e[1]]
			var w: float = e[3]
			var h := w * t.get_height() / t.get_width()
			_soft_shadow(p + Vector2(0, 4), w * 0.42, 0.34)
			if e[1] == "obj_plot" and e[4] >= 0:
				var plot: Dictionary = plots[e[4]]
				if plot["state"] == "building":
					_draw_construction(p, plot)
				else:
					var mod := Color.WHITE
					if plot["owner"] == "player": mod = Color(1.15, 1.1, 0.7)
					elif plot["owner"] == "rival": mod = Color(0.8, 0.7, 0.7)
					if plot["reserve"] < 1.0: mod = Color(0.6, 0.6, 0.6)
					draw_texture_rect(t, Rect2(p - Vector2(w / 2, h - 10), Vector2(w, h)), false, mod)
					var tag := "YOUR MINE" if plot["owner"] == "player" else "RIVAL"
					var tag_col := Color(1, 0.85, 0.3) if plot["owner"] == "player" else Color(1, 0.55, 0.5)
					draw_string(ThemeDB.fallback_font, p + Vector2(-38, -h + 2), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tag_col)
			else:
				draw_texture_rect(t, Rect2(p - Vector2(w / 2, h - 10), Vector2(w, h)), false)
	draw_rect(Rect2(Vector2.ZERO, vp), Color(1.0, 0.92, 0.78, 0.06))  # warm grade unifies assets+tiles
	# day/night tint
	var phase := day_t / DAY_SECONDS
	if phase > 0.75:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.08, 0.25, (phase - 0.75) * 1.6))
	if toast_t > 0.0 and toast != "":
		draw_string(ThemeDB.fallback_font, Vector2(vp.x / 2 - 450, 70), toast, HORIZONTAL_ALIGNMENT_CENTER, 900, 22, Color(1, 0.95, 0.7))
	if panel == "custom" or panel == "select":
		_draw_preview(vp)
	_draw_joystick()
	if panel == "mine":
		_draw_mine_bar(vp)


func _draw_joystick() -> void:
	if character == "" or panel != "": return
	draw_circle(joy_center, 78.0, Color(0, 0, 0, 0.28))
	draw_arc(joy_center, 78.0, 0, TAU, 40, Color(1, 1, 1, 0.45), 3.0)
	draw_circle(joy_center + joy_vec * 46.0, 34.0, Color(1, 0.88, 0.45, 0.75))

func _draw_mine_bar(vp: Vector2) -> void:
	var bar := Rect2(vp.x / 2 - 280, 330, 560, 44)
	draw_rect(bar, Color(0.15, 0.12, 0.1, 0.95))
	# zones: graze / good / golden
	draw_rect(Rect2(bar.position.x + bar.size.x * 0.20, bar.position.y, bar.size.x * 0.60, bar.size.y), Color(0.55, 0.45, 0.3))
	draw_rect(Rect2(bar.position.x + bar.size.x * 0.34, bar.position.y, bar.size.x * 0.32, bar.size.y), Color(0.85, 0.65, 0.25))
	var gh := _golden_half()
	draw_rect(Rect2(bar.position.x + bar.size.x * (0.5 - gh), bar.position.y, bar.size.x * gh * 2.0, bar.size.y), Color(1.0, 0.85, 0.2))
	var nx := bar.position.x + bar.size.x * mine_needle
	draw_line(Vector2(nx, bar.position.y - 8), Vector2(nx, bar.position.y + bar.size.y + 8), Color.WHITE, 4.0)
	draw_string(ThemeDB.fallback_font, bar.position + Vector2(0, -14), "Miss   Graze   Good   GOLDEN   Good   Graze   Miss", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)


func _diamond(center: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0, -r * TH * 0.5), center + Vector2(r * TW * 0.5, 0),
		center + Vector2(0, r * TH * 0.5), center + Vector2(-r * TW * 0.5, 0)])

func _draw_claim_ghost(off: Vector2) -> void:
	var c := iso(place_pos) + off
	var ok := _spot_error(place_pos) == ""
	var col := Color(0.35, 1.0, 0.45, 0.85) if ok else Color(1.0, 0.3, 0.25, 0.9)
	draw_colored_polygon(_diamond(c, CLAIM_RADIUS), Color(col.r, col.g, col.b, 0.22))
	var pts := _diamond(c, CLAIM_RADIUS)
	pts.append(pts[0])
	draw_polyline(pts, col, 3.0)
	for corner in _diamond(c, CLAIM_RADIUS):
		draw_line(corner, corner + Vector2(0, -26), Color(0.55, 0.38, 0.2), 5.0)  # survey stakes
		draw_colored_polygon(PackedVector2Array([corner + Vector2(0, -26), corner + Vector2(16, -20), corner + Vector2(0, -14)]), col)
	var richness := _richness_at(place_pos)
	var hint := "Poor ground" if richness < 0.3 else ("Promising" if richness < 0.6 else "Rich-looking!")
	draw_string(ThemeDB.fallback_font, c + Vector2(-52, -86), hint if ok else _spot_error(place_pos), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)

func _draw_construction(c: Vector2, plot: Dictionary) -> void:
	_soft_shadow(c + Vector2(0, 6), 92.0, 0.36)
	var prog: float = plot["build_progress"]
	var t := Time.get_ticks_msec() / 1000.0
	# dug earth + foundation appear first
	draw_colored_polygon(_diamond(c, CLAIM_RADIUS), Color(0.45, 0.32, 0.2, 0.9))
	draw_colored_polygon(_diamond(c, CLAIM_RADIUS * 0.62), Color(0.3, 0.2, 0.13))
	if prog > 0.12:
		var fw := CLAIM_RADIUS * 0.62
		for corner in _diamond(c, fw):
			draw_rect(Rect2(corner - Vector2(9, 12), Vector2(18, 16)), Color(0.62, 0.6, 0.58))  # foundation stones
	# timber frame rises with progress
	var fh := 26.0 + prog * 78.0
	var posts: Array = []
	for corner in _diamond(c, CLAIM_RADIUS * 0.62):
		posts.append(corner)
		draw_line(corner, corner + Vector2(0, -fh), Color(0.5, 0.34, 0.18), 7.0)
	if prog > 0.3:
		for i in 4:
			var a: Vector2 = posts[i] + Vector2(0, -fh)
			var b: Vector2 = posts[(i + 1) % 4] + Vector2(0, -fh)
			draw_line(a, b, Color(0.58, 0.4, 0.22), 6.0)
			draw_line(posts[i], b, Color(0.58, 0.4, 0.22, 0.7), 4.0)  # scaffold cross-brace
	if prog > 0.62:
		# roof planks slide in
		var roof_t := clampf((prog - 0.62) / 0.3, 0.0, 1.0)
		var top := c + Vector2(0, -fh - 34.0 * roof_t)
		draw_colored_polygon(PackedVector2Array([
			posts[3] + Vector2(0, -fh), top, posts[1] + Vector2(0, -fh),
			c + Vector2(0, -fh + 18)]), Color(0.72, 0.45, 0.24, 0.35 + roof_t * 0.65))
	# workers hammering on both sides
	var worker_who := "june" if character == "cole" else "cole"
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var bob := absf(sin(t * 5.0 + i * 2.1)) * 7.0
		var wp := c + Vector2(side * 88.0, 14.0 - bob)
		_soft_shadow(wp + Vector2(0, 2), 20.0, 0.4)
		draw_texture_rect(tex["%s_%s_1" % [worker_who, "e" if side < 0 else "w"]], Rect2(wp - Vector2(32, 62), Vector2(64, 64)), false, Color(0.98, 0.94, 0.88))
		var hand := wp + Vector2(-side * 26.0, -42.0)
		var swing := sin(t * 5.0 + i * 2.1) * 0.7
		var hammer_end := hand + Vector2(-side * cos(swing) * 30.0, -sin(swing) * 30.0 - 8.0)
		draw_line(hand, hammer_end, Color(0.5, 0.34, 0.18), 5.0)
		draw_circle(hammer_end, 7.0, Color(0.45, 0.45, 0.5))
		if bob > 6.4:
			draw_circle(c + Vector2(side * 52.0, -6.0), 4.0, Color(1, 0.9, 0.5, 0.9))  # hammer spark
	# progress bar + label
	var bar := Rect2(c + Vector2(-70, -fh - 78), Vector2(140, 14))
	draw_rect(bar, Color(0.1, 0.09, 0.08, 0.85))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * prog, bar.size.y)), Color(1.0, 0.8, 0.25))
	var who := "YOUR MINE" if plot["owner"] == "player" else "RIVAL"
	draw_string(ThemeDB.fallback_font, c + Vector2(-86, -fh - 86), "%s building %.0f%%" % [who, prog * 100.0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 0.9, 0.55))

func _draw_preview(vp: Vector2) -> void:
	var who := character if character != "" else "cole"
	var origin := Vector2(80, vp.y / 2 - 190)
	draw_rect(Rect2(origin - Vector2(20, 20), Vector2(424, 424)), Color(0.12, 0.1, 0.08, 0.85))
	_draw_character(origin, 3.0, "s", who)
	draw_string(ThemeDB.fallback_font, origin + Vector2(120, 420), who.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(1, 0.9, 0.55))

func _draw_interior(vp: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.16, 0.12, 0.09))
	var origin := vp * 0.5 - iso(Vector2(6, 5))
	# floor 12x9 iso diamonds, wood tones
	for ssum in range(21):
		for x in range(12):
			var y := ssum - x
			if y < 0 or y >= 9: continue
			var c := iso(Vector2(x, y)) + origin
			var tone := Color(0.62, 0.45, 0.3) if (x + y) % 2 == 0 else Color(0.56, 0.4, 0.27)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -32), c + Vector2(64, 0), c + Vector2(0, 32), c + Vector2(-64, 0)]), tone)
	# back walls
	var tl := iso(Vector2(0, 0)) + origin
	var tr := iso(Vector2(12, 0)) + origin
	var bl := iso(Vector2(0, 9)) + origin
	draw_colored_polygon(PackedVector2Array([tl + Vector2(-64, 0), tr + Vector2(64, 0), tr + Vector2(64, -170), tl + Vector2(-64, -170)]), Color(0.45, 0.32, 0.22))
	draw_string(ThemeDB.fallback_font, tl + Vector2(190, -120), inside.to_upper() + " — " + CITY_NAMES[inside_city], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 0.88, 0.5))
	# counter
	var c1 := iso(Vector2(3.4, 3.2)) + origin
	var c2 := iso(Vector2(8.6, 3.2)) + origin
	draw_line(c1, c2, Color(0.4, 0.26, 0.15), 34.0)
	draw_line(c1 + Vector2(0, -17), c2 + Vector2(0, -17), Color(0.72, 0.52, 0.33), 8.0)
	# furniture per building (simple shapes + labels)
	var items := []
	match inside:
		"Tool Shop": items = [["Pickaxes", Vector2(2, 1.6)], ["Shovels", Vector2(10, 1.6)], ["Crates", Vector2(10.4, 6.5)]]
		"Land Office": items = [["Plot map", Vector2(2, 1.6)], ["Contracts", Vector2(10, 1.6)], ["Desk", Vector2(10.4, 6.5)]]
		"Gold Buyer": items = [["Scales", Vector2(2, 1.6)], ["Gold sacks", Vector2(10, 1.6)], ["Safe", Vector2(10.4, 6.5)]]
		"Inn": items = [["Beds", Vector2(2, 1.6)], ["Tables", Vector2(10, 1.6)], ["Fireplace", Vector2(10.4, 6.5)]]
	for it in items:
		var p: Vector2 = iso(it[1]) + origin
		draw_rect(Rect2(p - Vector2(52, 66), Vector2(104, 66)), Color(0.5, 0.36, 0.24))
		draw_rect(Rect2(p - Vector2(52, 66), Vector2(104, 14)), Color(0.66, 0.48, 0.3))
		draw_string(ThemeDB.fallback_font, p + Vector2(-46, -76), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 0.92, 0.7))
	# door mat south
	var door := iso(Vector2(6, 8.6)) + origin
	draw_colored_polygon(PackedVector2Array([door + Vector2(0, -26), door + Vector2(52, 0), door + Vector2(0, 26), door + Vector2(-52, 0)]), Color(0.7, 0.25, 0.2))
	draw_string(ThemeDB.fallback_font, door + Vector2(-24, 52), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	# keeper behind counter (other character, tinted) + player, depth sorted
	var keeper_who := "june" if character == "cole" else "cole"
	var ents := [
		[5.4, "keeper", Vector2(6, 2.4)],
		[room_pos.x + room_pos.y, "player", room_pos],
	]
	ents.sort_custom(func(a, b): return a[0] < b[0])
	for e in ents:
		var p: Vector2 = iso(e[2]) + origin
		if e[1] == "keeper":
			_soft_shadow(p + Vector2(0, 2), 26.0, 0.35)
			draw_texture_rect(tex["%s_s_1" % keeper_who], Rect2(p - Vector2(64, 124) * CHAR_SCALE, Vector2(128, 128) * CHAR_SCALE), false, Color(0.96, 0.93, 0.98))
			draw_string(ThemeDB.fallback_font, p + Vector2(-70, -84), KEEPERS[inside], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.95, 0.75))
		else:
			var who := character if character != "" else "cole"
			_soft_shadow(p + Vector2(0, 2), 26.0, 0.35)
			_draw_character(p - Vector2(64, 124) * CHAR_SCALE, CHAR_SCALE, dir_name, who)
