class_name SorenOverwatchView
extends Control

signal launch_node(node_id: String)
signal open_evidence()


class LanternBeacon extends Control:
	var pulse_phase: float = 0.0
	var is_selected: bool = false
	var is_hovered: bool = false
	var elapsed: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(54, 54)
		size = Vector2(54, 54)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		elapsed += delta
		queue_redraw()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var sway: float = sin(elapsed * 2.5 + pulse_phase)
		var base_r: float = 20.0 if is_selected else (17.0 if is_hovered else 14.0)
		var outer_r: float = base_r + 8.0 + sway * 3.0
		var alpha_scale: float = 1.0 if is_selected else (0.85 if is_hovered else 0.68)

		draw_circle(center, outer_r, Color(0.88, 0.65, 0.24, 0.16 * alpha_scale))
		draw_circle(center, outer_r * 0.68, Color(0.95, 0.74, 0.31, 0.28 * alpha_scale))
		draw_circle(center, 7.5 if is_selected else 6.0, Color(0.96, 0.80, 0.42, 0.94))
		draw_arc(center, 11.5 if is_selected else 9.0, 0.0, TAU, 24, ThemeFactory.COLOR_BRASS_BRIGHT if is_selected else Color(0.71, 0.54, 0.23, 0.85), 2.0 if is_selected else 1.5, true)


var _built: bool = false
var _repo: DataRepo = null
var _state: GameState = null
var _selected_district_id: String = "d1_monastery"

var _map_bg: TextureRect = null
var _soot_particles: CPUParticles2D = null
var _pins_layer: Control = null
var _roland_pawn_holder: Control = null
var _roland_pawn_tex: TextureRect = null
var _drawer_panel: PanelContainer = null
var _dist_name_lbl: Label = null
var _dist_sub_lbl: Label = null
var _nodes_vbox: VBoxContainer = null
var _legend_stats_lbl: Label = null
var _resume_btn: Button = null

var _pin_entries: Dictionary = {}
var _pawn_tween: Tween = null
var _pawn_base_pos: Vector2 = Vector2.ZERO
var _pawn_bob_time: float = 0.0


func _init() -> void:
	_ensure_built()


func _ready() -> void:
	_ensure_built()
	_layout_pins()


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	_map_bg = TextureRect.new()
	_map_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_map_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_bg.texture = AssetLoader.load_tex("res://assets/maps/soren_overwatch_map.png")
	add_child(_map_bg)

	var shade: ColorRect = ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.045, 0.04, 0.16)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_soot_particles = CPUParticles2D.new()
	_soot_particles.position = Vector2(960.0, -20.0)
	_soot_particles.amount = 65
	_soot_particles.lifetime = 6.5
	_soot_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_soot_particles.emission_rect_extents = Vector2(1020.0, 20.0)
	_soot_particles.direction = Vector2(-0.25, 1.0)
	_soot_particles.spread = 22.0
	_soot_particles.initial_velocity_min = 28.0
	_soot_particles.initial_velocity_max = 65.0
	_soot_particles.gravity = Vector2(-6.0, 12.0)
	_soot_particles.scale_amount_min = 1.6
	_soot_particles.scale_amount_max = 3.5
	_soot_particles.color = Color(0.82, 0.72, 0.56, 0.34)
	add_child(_soot_particles)

	_pins_layer = Control.new()
	_pins_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pins_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	_pins_layer.resized.connect(_layout_pins)
	add_child(_pins_layer)

	_roland_pawn_holder = Control.new()
	_roland_pawn_holder.custom_minimum_size = Vector2(76, 76)
	_roland_pawn_holder.size = Vector2(76, 76)
	_roland_pawn_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roland_pawn_holder.z_index = 8
	_pins_layer.add_child(_roland_pawn_holder)

	_roland_pawn_tex = TextureRect.new()
	_roland_pawn_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_roland_pawn_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_roland_pawn_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_roland_pawn_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var roland_tok: Texture2D = AssetLoader.load_unit_token("roland_wynne")
	if roland_tok == null:
		roland_tok = AssetLoader.load_portrait("roland_wynne")
	_roland_pawn_tex.texture = roland_tok
	_roland_pawn_holder.add_child(_roland_pawn_tex)

	var legend_panel: PanelContainer = PanelContainer.new()
	legend_panel.anchor_left = 0.0
	legend_panel.anchor_right = 0.0
	legend_panel.anchor_top = 1.0
	legend_panel.anchor_bottom = 1.0
	legend_panel.offset_left = 22.0
	legend_panel.offset_right = 530.0
	legend_panel.offset_top = -132.0
	legend_panel.offset_bottom = -18.0
	legend_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.90, ThemeFactory.COLOR_BRASS))
	add_child(legend_panel)

	var leg_vbox: VBoxContainer = VBoxContainer.new()
	leg_vbox.add_theme_constant_override("separation", 8)
	legend_panel.add_child(leg_vbox)

	var leg_title: Label = Label.new()
	leg_title.text = "圣城索伦战略沙盘 · 六大城区节点总览"
	leg_title.add_theme_font_override("font", ThemeFactory.get_serif_font())
	leg_title.add_theme_font_size_override("font_size", 18)
	leg_title.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	leg_vbox.add_child(leg_title)

	_legend_stats_lbl = Label.new()
	_legend_stats_lbl.text = "点击地图灯火切换城区 · 已完成 0 / 18 节点"
	_legend_stats_lbl.add_theme_font_size_override("font_size", 14)
	_legend_stats_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
	leg_vbox.add_child(_legend_stats_lbl)

	var leg_btns: HBoxContainer = HBoxContainer.new()
	leg_btns.add_theme_constant_override("separation", 10)
	leg_vbox.add_child(leg_btns)

	_resume_btn = Button.new()
	_resume_btn.text = "▶ 进入当前主线 (S1-01)"
	_resume_btn.custom_minimum_size = Vector2(220, 34)
	_resume_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(12, 5))
	_resume_btn.pressed.connect(func() -> void:
		var target_id: String = _state.current_node_id if _state != null else "S1-01"
		launch_node.emit(target_id)
	)
	leg_btns.add_child(_resume_btn)

	var ev_btn: Button = Button.new()
	ev_btn.text = "查验红字证物卷宗"
	ev_btn.custom_minimum_size = Vector2(180, 34)
	ev_btn.pressed.connect(func() -> void: open_evidence.emit())
	leg_btns.add_child(ev_btn)

	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 1.0
	_drawer_panel.anchor_right = 1.0
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_bottom = 1.0
	_drawer_panel.offset_left = -388.0
	_drawer_panel.offset_right = -16.0
	_drawer_panel.offset_top = 20.0
	_drawer_panel.offset_bottom = -18.0
	_drawer_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.92, ThemeFactory.COLOR_BRASS))
	add_child(_drawer_panel)

	var dr_vbox: VBoxContainer = VBoxContainer.new()
	dr_vbox.add_theme_constant_override("separation", 10)
	_drawer_panel.add_child(dr_vbox)

	var dr_badge: Label = Label.new()
	dr_badge.text = "城区案卷 · 行动派驻"
	dr_badge.add_theme_font_size_override("font_size", 13)
	dr_badge.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	dr_vbox.add_child(dr_badge)

	_dist_name_lbl = Label.new()
	_dist_name_lbl.text = "圣三一修道院与演武场"
	_dist_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dist_name_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_dist_name_lbl.add_theme_font_size_override("font_size", 22)
	_dist_name_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	dr_vbox.add_child(_dist_name_lbl)

	_dist_sub_lbl = Label.new()
	_dist_sub_lbl.text = "东翼三号木棚 · 八角黄沙擂台"
	_dist_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dist_sub_lbl.add_theme_font_size_override("font_size", 14)
	_dist_sub_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
	dr_vbox.add_child(_dist_sub_lbl)

	var sep: ColorRect = ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.71, 0.54, 0.23, 0.55)
	dr_vbox.add_child(sep)

	var nodes_scroll: ScrollContainer = ScrollContainer.new()
	nodes_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nodes_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dr_vbox.add_child(nodes_scroll)

	_nodes_vbox = VBoxContainer.new()
	_nodes_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nodes_vbox.add_theme_constant_override("separation", 10)
	nodes_scroll.add_child(_nodes_vbox)


func get_drawer_panel() -> Control:
	_ensure_built()
	return _drawer_panel


func setup(repo: DataRepo, state: GameState) -> void:
	_ensure_built()
	_repo = repo
	_state = state
	_build_district_pins()

	var initial_dist: String = "d1_monastery"
	if _state != null and not _state.selected_district_id.is_empty():
		initial_dist = _state.selected_district_id
	elif _repo != null and _repo.districts.size() > 0:
		initial_dist = str((_repo.districts[0] as Dictionary).get("id", "d1_monastery"))

	_refresh_legend()
	select_district(initial_dist)


func _is_slice_locked() -> bool:
	return _state != null and not _state.unlock_all_demo and _repo != null and bool(_repo.manifest.get("playable_slice_only", false))


func _filter_node_ids(raw_ids: Array) -> Array:
	if not _is_slice_locked():
		return raw_ids
	var allowed: Array = _repo.manifest.get("playable_slice_nodes", [])
	if allowed.is_empty():
		return raw_ids
	var out: Array = []
	for x in raw_ids:
		var sx: String = str(x)
		if allowed.has(sx):
			out.append(sx)
	return out


func _refresh_legend() -> void:
	if _state == null:
		return
	if _is_slice_locked():
		var slice: Array = _repo.manifest.get("playable_slice_nodes", [])
		var done_cnt: int = 0
		for nid in slice:
			if _state.is_node_completed(str(nid)):
				done_cnt += 1
		_legend_stats_lbl.text = "最小试玩切片（%s）· 已完成 %d / %d 节点" % [" → ".join(slice), done_cnt, slice.size()]
		_resume_btn.text = "▶ 进入当前节点 (%s)" % _state.current_node_id
		return
	var total_n: int = _repo.manifest.get("path_sequence", []).size() if _repo != null else 18
	if total_n == 0:
		total_n = 18
	var done_n: int = _state.completed_nodes.size()
	_legend_stats_lbl.text = "点击地图灯火切换城区 · 已完成 %d / %d 节点" % [done_n, total_n]
	_resume_btn.text = "▶ 进入当前主线 (%s)" % _state.current_node_id


func _build_district_pins() -> void:
	for k in _pin_entries.keys():
		var entry: Dictionary = _pin_entries[k] as Dictionary
		var root_node: Control = entry.get("root") as Control
		if root_node != null:
			root_node.queue_free()
	_pin_entries.clear()

	if _repo == null:
		return

	var idx: int = 0
	for d in _repo.districts:
		if not (d is Dictionary):
			continue
		var dd: Dictionary = d as Dictionary
		var dist_id: String = str(dd.get("id", ""))
		var dist_name: String = str(dd.get("name", dist_id))
		var node_ids: Array = _filter_node_ids(dd.get("node_ids", []))
		if node_ids.is_empty():
			continue
		var pos_norm_arr: Array = dd.get("pos_norm", [0.5, 0.5])
		var pos_norm: Vector2 = Vector2(float(pos_norm_arr[0]), float(pos_norm_arr[1]))

		var pin_root: Control = Control.new()
		pin_root.custom_minimum_size = Vector2(54, 54)
		pin_root.size = Vector2(54, 54)
		pin_root.mouse_filter = Control.MOUSE_FILTER_PASS
		_pins_layer.add_child(pin_root)

		var beacon: LanternBeacon = LanternBeacon.new()
		beacon.pulse_phase = float(idx) * 1.1
		pin_root.add_child(beacon)

		var hit_btn: Button = Button.new()
		hit_btn.text = "%s (%d)" % [dist_name, node_ids.size()]
		hit_btn.add_theme_font_override("font", ThemeFactory.get_bold_font())
		hit_btn.add_theme_font_size_override("font_size", 14)
		hit_btn.add_theme_stylebox_override("normal", ThemeFactory.make_panel_box(Color(0.09, 0.08, 0.07, 0.88), ThemeFactory.COLOR_BRASS, 1, 3, 10, 5))
		hit_btn.add_theme_stylebox_override("hover", ThemeFactory.make_panel_box(Color(0.20, 0.16, 0.12, 0.95), ThemeFactory.COLOR_BRASS_BRIGHT, 1, 3, 10, 5))
		hit_btn.pressed.connect(func() -> void: select_district(dist_id))
		hit_btn.mouse_entered.connect(func() -> void: beacon.is_hovered = true)
		hit_btn.mouse_exited.connect(func() -> void: beacon.is_hovered = false)
		pin_root.add_child(hit_btn)

		var dot_btn: Button = Button.new()
		dot_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		dot_btn.flat = true
		dot_btn.text = ""
		dot_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		dot_btn.pressed.connect(func() -> void: select_district(dist_id))
		dot_btn.mouse_entered.connect(func() -> void: beacon.is_hovered = true)
		dot_btn.mouse_exited.connect(func() -> void: beacon.is_hovered = false)
		pin_root.add_child(dot_btn)

		_pin_entries[dist_id] = {
			"root": pin_root,
			"beacon": beacon,
			"label_btn": hit_btn,
			"pos_norm": pos_norm
		}
		idx += 1

	_pins_layer.move_child(_roland_pawn_holder, _pins_layer.get_child_count() - 1)
	_layout_pins()


func _layout_pins() -> void:
	if _pins_layer == null:
		return
	var area_size: Vector2 = _pins_layer.size
	if area_size.x < 100.0 or area_size.y < 100.0:
		area_size = Vector2(1920.0, 1024.0)

	for dist_id in _pin_entries.keys():
		var entry: Dictionary = _pin_entries[dist_id] as Dictionary
		var pin_root: Control = entry["root"] as Control
		var label_btn: Button = entry["label_btn"] as Button
		var pos_norm: Vector2 = entry["pos_norm"] as Vector2

		var px: float = clampf(pos_norm.x * area_size.x, 48.0, area_size.x - 432.0)
		var py: float = clampf(pos_norm.y * area_size.y, 88.0, area_size.y - 52.0)
		pin_root.position = Vector2(px - 27.0, py - 27.0)

		var lbl_w: float = label_btn.get_combined_minimum_size().x
		if pos_norm.x >= 0.65:
			label_btn.position = Vector2(-lbl_w - 6.0, 10.0)
		else:
			label_btn.position = Vector2(27.0 - lbl_w * 0.5, 48.0)

	_update_pawn_target(false)


func _update_pawn_target(animate: bool) -> void:
	if _roland_pawn_holder == null or not _pin_entries.has(_selected_district_id):
		return
	var entry: Dictionary = _pin_entries[_selected_district_id] as Dictionary
	var pin_root: Control = entry["root"] as Control
	var target_pos: Vector2 = pin_root.position + Vector2(-11.0, -68.0)
	_pawn_base_pos = target_pos

	if animate and is_inside_tree():
		if _pawn_tween != null and _pawn_tween.is_valid():
			_pawn_tween.kill()
		_pawn_tween = create_tween()
		_pawn_tween.set_trans(Tween.TRANS_CUBIC)
		_pawn_tween.set_ease(Tween.EASE_OUT)
		_pawn_tween.tween_property(_roland_pawn_holder, "position", target_pos, 0.30)
	else:
		_roland_pawn_holder.position = target_pos


func _process(delta: float) -> void:
	if not visible or _roland_pawn_holder == null:
		return
	_pawn_bob_time += delta
	if _pawn_tween == null or not _pawn_tween.is_running():
		_roland_pawn_holder.position = _pawn_base_pos + Vector2(0.0, sin(_pawn_bob_time * 2.8) * 4.5)


func select_district(dist_id: String) -> void:
	_ensure_built()
	if _repo == null:
		return
	var dd: Dictionary = _repo.get_district(dist_id)
	if dd.is_empty() and _repo.districts.size() > 0:
		dd = _repo.districts[0] as Dictionary
		dist_id = str(dd.get("id", dist_id))

	_selected_district_id = dist_id
	if _state != null:
		_state.selected_district_id = dist_id

	for k in _pin_entries.keys():
		var entry: Dictionary = _pin_entries[k] as Dictionary
		var beacon: LanternBeacon = entry["beacon"] as LanternBeacon
		var label_btn: Button = entry["label_btn"] as Button
		var active: bool = (k == dist_id)
		beacon.is_selected = active
		if active:
			label_btn.add_theme_stylebox_override("normal", ThemeFactory.make_panel_box(Color("#342618"), ThemeFactory.COLOR_BRASS_BRIGHT, 2, 3, 10, 5))
			label_btn.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
		else:
			label_btn.add_theme_stylebox_override("normal", ThemeFactory.make_panel_box(Color(0.09, 0.08, 0.07, 0.88), ThemeFactory.COLOR_BRASS, 1, 3, 10, 5))
			label_btn.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)

	_update_pawn_target(true)
	_populate_drawer(dd)


func _populate_drawer(dd: Dictionary) -> void:
	_dist_name_lbl.text = str(dd.get("name", "城区"))
	_dist_sub_lbl.text = str(dd.get("subtitle", ""))

	for child in _nodes_vbox.get_children():
		child.queue_free()

	var node_ids: Array = _filter_node_ids(dd.get("node_ids", []))
	for raw_nid in node_ids:
		var nid: String = str(raw_nid)
		var meta: Dictionary = _repo.get_node_meta(nid) if _repo != null else {}
		var node_type: String = str(meta.get("node_type", "story_node"))
		var n_title: String = str(meta.get("title", nid))
		var est_min: float = float(meta.get("est_play_minutes", 5.0))
		var chapters: Array = meta.get("source_chapters", [])
		var is_done: bool = _state != null and _state.is_node_completed(nid)
		var is_open: bool = _state == null or _state.is_node_accessible(nid, _repo)
		var is_curr: bool = _state != null and _state.current_node_id == nid

		var card: PanelContainer = PanelContainer.new()
		var card_border: Color = ThemeFactory.COLOR_BRASS_BRIGHT if is_curr else Color(0.71, 0.54, 0.23, 0.50)
		card.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#1F1B17"), card_border, 2 if is_curr else 1, 4, 12, 10))
		_nodes_vbox.add_child(card)

		var cv: VBoxContainer = VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var top_line: HBoxContainer = HBoxContainer.new()
		top_line.add_theme_constant_override("separation", 8)
		cv.add_child(top_line)

		var type_str: String = "剧情剧场"
		var type_col: Color = ThemeFactory.COLOR_BRASS_BRIGHT
		var action_str: String = "进入剧情剧场 →"
		if node_type == "tactical_stage":
			type_str = "战棋实景"
			type_col = Color("#E06D5E")
			action_str = "出战演武棋盘 →"
		elif node_type == "workshop_intermission":
			type_str = "幕间工坊"
			type_col = Color("#74A7C7")
			action_str = "开启军械账房 →"
		elif node_type == "optional_skirmish":
			type_str = "可选遭遇战"
			type_col = Color("#D69E4E")
			action_str = "进入护航遭遇战 →"

		var id_lbl: Label = Label.new()
		id_lbl.text = "%s · %s" % [nid, type_str]
		id_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		id_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
		id_lbl.add_theme_font_size_override("font_size", 13)
		id_lbl.add_theme_color_override("font_color", type_col)
		top_line.add_child(id_lbl)

		var state_lbl: Label = Label.new()
		if is_done:
			state_lbl.text = "已完成 ✓"
			state_lbl.add_theme_color_override("font_color", Color("#8FBC7B"))
		elif is_curr:
			state_lbl.text = "当前主线"
			state_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
		elif is_open:
			state_lbl.text = "可进入"
			state_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
		else:
			state_lbl.text = "未解锁"
			state_lbl.add_theme_color_override("font_color", Color(0.55, 0.52, 0.48, 0.75))
		state_lbl.add_theme_font_size_override("font_size", 12)
		top_line.add_child(state_lbl)

		var title_lbl: Label = Label.new()
		title_lbl.text = n_title
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
		title_lbl.add_theme_font_size_override("font_size", 16)
		title_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
		cv.add_child(title_lbl)

		var meta_parts: Array[String] = []
		if chapters.size() > 0:
			meta_parts.append("原著第 %s-%s 章" % [str(chapters[0]), str(chapters[chapters.size() - 1])] if chapters.size() > 1 else "原著第 %s 章" % str(chapters[0]))
		meta_parts.append("约 %d 分钟" % int(round(est_min)))
		if meta.has("map_size"):
			var ms: Array = meta.get("map_size", [])
			if ms.size() == 2:
				meta_parts.append("地图 %d×%d" % [int(ms[0]), int(ms[1])])

		var meta_lbl: Label = Label.new()
		meta_lbl.text = " · ".join(meta_parts)
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
		cv.add_child(meta_lbl)

		var go_btn: Button = Button.new()
		go_btn.text = action_str
		go_btn.disabled = not is_open
		go_btn.custom_minimum_size = Vector2(0, 34)
		if node_type == "tactical_stage":
			go_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(12, 5))
		elif is_curr:
			go_btn.add_theme_stylebox_override("normal", ThemeFactory.make_button_box(Color("#362B1D"), ThemeFactory.COLOR_BRASS_BRIGHT, 1, 3, 12, 5))
		go_btn.pressed.connect(func() -> void: launch_node.emit(nid))
		cv.add_child(go_btn)
