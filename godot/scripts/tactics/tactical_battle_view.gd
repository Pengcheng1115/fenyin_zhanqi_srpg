class_name TacticalBattleView
extends Control

signal battle_finished(victory: bool, node_id: String, next_node_id: String)
signal proceed_after_battle(node_id: String, next_node_id: String)
signal back_to_overwatch()

const TILE_W: int = 96
const TILE_H: int = 96
const SIDEBAR_W: int = 380
const MIN_ZOOM: float = 0.62
const MAX_ZOOM: float = 1.35

var _repo: DataRepo
var _state: GameState
var _stage_id: String = ""
var _stage_script: Dictionary = {}
var _grid: Dictionary = {}
var _units: Array = []

var _turn: int = 1
var _phase: String = "player_turn"
var _outcome_reason: String = ""

var _selected_unit_uid: String = ""
var _selected_skill_id: String = ""
var _hovered_skill_id: String = ""
var _use_silver_slug: bool = false
var _ammo_spent_battle: int = 0

var _reachable_map: Dictionary = {}
var _attackable_unit_uids: Dictionary = {}
var _attackable_tile_keys: Dictionary = {}
var _range_tiles_preview: Array = []
var _move_backup: Dictionary = {}
var _hovered_coord: Vector2i = Vector2i(-1, -1)

var _logs: Array = []
var _triggered_dialogues: Dictionary = {}
var _first_shield_broken_triggered: bool = false
var _dispatch_queue: Array = []
var _dispatch_idx: int = 0

var _cam_offset: Vector2 = Vector2.ZERO
var _cam_zoom: float = 0.90
var _user_panned: bool = false
var _is_panning: bool = false
var _pan_last_pos: Vector2 = Vector2.ZERO

var _has_bg_tex: bool = false
var _has_tileset: bool = false
var _enabled_systems: Dictionary = {}
var _token_cache: Dictionary = {}
var _floating_fx: Array = []
var _anim_time: float = 0.0

var _ui_built: bool = false
var _main_hbox: HBoxContainer
var _board_viewport: Control
var _board_root: Node2D
var _bg_sprite: Sprite2D
var _tilemap_layer: TileMapLayer
var _terrain_layer: Node2D
var _ambient_particles: CPUParticles2D
var _highlight_layer: Node2D
var _unit_layer: Node2D
var _floating_fx_layer: Node2D

var _dispatch_toast: PanelContainer
var _dispatch_portrait: TextureRect
var _dispatch_speaker_lbl: Label
var _dispatch_text_lbl: Label
var _dispatch_next_btn: Button

var _sidebar: PanelContainer
var _stage_title_lbl: Label
var _turn_lbl: Label
var _goal_lbl: Label

var _unit_portrait: TextureRect
var _unit_portrait_badge: Label
var _unit_name_lbl: Label
var _unit_role_lbl: Label
var _unit_stats_lbl: Label
var _unit_shield_lbl: Label
var _erosion_lbl: Label
var _erosion_bar: ProgressBar

var _skills_vbox: VBoxContainer
var _facing_hbox: HBoxContainer
var _silver_slug_btn: Button
var _undo_move_btn: Button
var _forecast_lbl: Label
var _log_vbox: VBoxContainer

var _end_turn_btn: Button
var _quick_win_btn: Button
var _proceed_btn: Button
var _back_btn: Button

var _cutin_overlay: BattleCutinOverlay


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_ensure_ui()
	resized.connect(_on_view_resized)


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	var bg_fill: ColorRect = ColorRect.new()
	bg_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_fill.color = Color(0.055, 0.052, 0.050, 1.0)
	bg_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_fill)

	_main_hbox = HBoxContainer.new()
	_main_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_main_hbox.add_theme_constant_override("separation", 0)
	add_child(_main_hbox)

	_board_viewport = Control.new()
	_board_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_viewport.clip_contents = true
	_board_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_board_viewport.gui_input.connect(_on_board_gui_input)
	_board_viewport.mouse_exited.connect(_on_board_mouse_exited)
	_main_hbox.add_child(_board_viewport)

	_board_root = Node2D.new()
	_board_viewport.add_child(_board_root)

	_bg_sprite = Sprite2D.new()
	_bg_sprite.centered = false
	_board_root.add_child(_bg_sprite)

	_tilemap_layer = TileMapLayer.new()
	_board_root.add_child(_tilemap_layer)

	_terrain_layer = Node2D.new()
	_terrain_layer.draw.connect(_on_draw_terrain)
	_board_root.add_child(_terrain_layer)

	_ambient_particles = CPUParticles2D.new()
	_ambient_particles.amount = 28
	_ambient_particles.lifetime = 3.8
	_ambient_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_ambient_particles.emission_rect_extents = Vector2(720.0, 420.0)
	_ambient_particles.gravity = Vector2(14.0, -18.0)
	_ambient_particles.initial_velocity_min = 8.0
	_ambient_particles.initial_velocity_max = 24.0
	_ambient_particles.scale_amount_min = 1.5
	_ambient_particles.scale_amount_max = 3.5
	_ambient_particles.color = Color(0.95, 0.78, 0.45, 0.32)
	_board_root.add_child(_ambient_particles)

	_highlight_layer = Node2D.new()
	_highlight_layer.draw.connect(_on_draw_highlights)
	_board_root.add_child(_highlight_layer)

	_unit_layer = Node2D.new()
	_unit_layer.draw.connect(_on_draw_units)
	_board_root.add_child(_unit_layer)

	_floating_fx_layer = Node2D.new()
	_floating_fx_layer.draw.connect(_on_draw_floating_fx)
	_board_root.add_child(_floating_fx_layer)

	_build_dispatch_toast()
	_build_sidebar()

	_cutin_overlay = BattleCutinOverlay.new()
	_cutin_overlay.cutin_finished.connect(_on_cutin_finished)
	add_child(_cutin_overlay)


func _build_dispatch_toast() -> void:
	_dispatch_toast = PanelContainer.new()
	_dispatch_toast.visible = false
	_dispatch_toast.anchor_left = 0.0
	_dispatch_toast.anchor_top = 1.0
	_dispatch_toast.anchor_right = 0.0
	_dispatch_toast.anchor_bottom = 1.0
	_dispatch_toast.offset_left = 18.0
	_dispatch_toast.offset_top = -124.0
	_dispatch_toast.offset_right = 560.0
	_dispatch_toast.offset_bottom = -16.0

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.075, 0.07, 0.92)
	sb.border_color = Color(0.71, 0.54, 0.23, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_dispatch_toast.add_theme_stylebox_override("panel", sb)
	_board_viewport.add_child(_dispatch_toast)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_dispatch_toast.add_child(hb)

	_dispatch_portrait = TextureRect.new()
	_dispatch_portrait.custom_minimum_size = Vector2(72, 72)
	_dispatch_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dispatch_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(_dispatch_portrait)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	hb.add_child(vb)

	var top_row: HBoxContainer = HBoxContainer.new()
	vb.add_child(top_row)

	_dispatch_speaker_lbl = Label.new()
	_dispatch_speaker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dispatch_speaker_lbl.add_theme_font_size_override("font_size", 16)
	_dispatch_speaker_lbl.add_theme_color_override("font_color", Color(0.88, 0.72, 0.38, 1.0))
	top_row.add_child(_dispatch_speaker_lbl)

	_dispatch_next_btn = Button.new()
	_dispatch_next_btn.text = "下一条"
	_dispatch_next_btn.custom_minimum_size = Vector2(74, 26)
	_dispatch_next_btn.pressed.connect(_on_dispatch_next_pressed)
	top_row.add_child(_dispatch_next_btn)

	_dispatch_text_lbl = Label.new()
	_dispatch_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dispatch_text_lbl.add_theme_font_size_override("font_size", 15)
	_dispatch_text_lbl.add_theme_color_override("font_color", Color(0.92, 0.89, 0.83, 1.0))
	vb.add_child(_dispatch_text_lbl)


func _build_sidebar() -> void:
	_sidebar = PanelContainer.new()
	_sidebar.custom_minimum_size = Vector2(SIDEBAR_W, 0)
	_sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.085, 0.080, 0.075, 1.0)
	sb.border_color = Color(0.71, 0.54, 0.23, 0.90)
	sb.border_width_left = 2
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_sidebar.add_theme_stylebox_override("panel", sb)
	_main_hbox.add_child(_sidebar)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	_sidebar.add_child(root_vb)

	# 1. Stage Header & Objective
	var hdr_box: HBoxContainer = HBoxContainer.new()
	root_vb.add_child(hdr_box)

	_stage_title_lbl = Label.new()
	_stage_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage_title_lbl.add_theme_font_size_override("font_size", 18)
	_stage_title_lbl.add_theme_color_override("font_color", Color(0.92, 0.89, 0.83, 1.0))
	hdr_box.add_child(_stage_title_lbl)

	_turn_lbl = Label.new()
	_turn_lbl.add_theme_font_size_override("font_size", 15)
	_turn_lbl.add_theme_color_override("font_color", Color(0.88, 0.72, 0.38, 1.0))
	hdr_box.add_child(_turn_lbl)

	var goal_panel: PanelContainer = _make_card_panel(Color(0.12, 0.11, 0.10, 0.95), Color(0.45, 0.36, 0.20, 0.7))
	root_vb.add_child(goal_panel)
	_goal_lbl = Label.new()
	_goal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal_lbl.add_theme_font_size_override("font_size", 13)
	_goal_lbl.add_theme_color_override("font_color", Color(0.84, 0.80, 0.73, 1.0))
	goal_panel.add_child(_goal_lbl)

	# 2. Selected Unit Card
	var unit_card: PanelContainer = _make_card_panel(Color(0.11, 0.105, 0.10, 0.98), Color(0.71, 0.54, 0.23, 0.85))
	root_vb.add_child(unit_card)
	var u_vb: VBoxContainer = VBoxContainer.new()
	u_vb.add_theme_constant_override("separation", 6)
	unit_card.add_child(u_vb)

	var u_top: HBoxContainer = HBoxContainer.new()
	u_top.add_theme_constant_override("separation", 10)
	u_vb.add_child(u_top)

	var portrait_frame: PanelContainer = _make_card_panel(Color(0.06, 0.06, 0.07, 1.0), Color(0.55, 0.44, 0.24, 0.8))
	portrait_frame.custom_minimum_size = Vector2(88, 88)
	u_top.add_child(portrait_frame)

	_unit_portrait = TextureRect.new()
	_unit_portrait.custom_minimum_size = Vector2(82, 82)
	_unit_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_unit_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_frame.add_child(_unit_portrait)

	_unit_portrait_badge = Label.new()
	_unit_portrait_badge.custom_minimum_size = Vector2(82, 82)
	_unit_portrait_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_unit_portrait_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unit_portrait_badge.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_unit_portrait_badge.add_theme_font_size_override("font_size", 22)
	_unit_portrait_badge.add_theme_color_override("font_color", Color("#EAE2D3"))
	_unit_portrait_badge.visible = false
	portrait_frame.add_child(_unit_portrait_badge)

	var u_info: VBoxContainer = VBoxContainer.new()
	u_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	u_info.add_theme_constant_override("separation", 3)
	u_top.add_child(u_info)

	_unit_name_lbl = Label.new()
	_unit_name_lbl.add_theme_font_size_override("font_size", 17)
	_unit_name_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.84, 1.0))
	u_info.add_child(_unit_name_lbl)

	_unit_role_lbl = Label.new()
	_unit_role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unit_role_lbl.add_theme_font_size_override("font_size", 12)
	_unit_role_lbl.add_theme_color_override("font_color", Color(0.75, 0.65, 0.45, 1.0))
	u_info.add_child(_unit_role_lbl)

	_unit_stats_lbl = Label.new()
	_unit_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unit_stats_lbl.add_theme_font_size_override("font_size", 13)
	_unit_stats_lbl.add_theme_color_override("font_color", Color(0.86, 0.84, 0.80, 1.0))
	u_info.add_child(_unit_stats_lbl)

	_unit_shield_lbl = Label.new()
	_unit_shield_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unit_shield_lbl.add_theme_font_size_override("font_size", 12)
	_unit_shield_lbl.add_theme_color_override("font_color", Color(0.92, 0.72, 0.35, 1.0))
	u_info.add_child(_unit_shield_lbl)

	var er_row: HBoxContainer = HBoxContainer.new()
	u_vb.add_child(er_row)

	_erosion_lbl = Label.new()
	_erosion_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_erosion_lbl.add_theme_font_size_override("font_size", 13)
	_erosion_lbl.add_theme_color_override("font_color", Color(0.82, 0.86, 0.92, 1.0))
	er_row.add_child(_erosion_lbl)

	_erosion_bar = ProgressBar.new()
	_erosion_bar.custom_minimum_size = Vector2(0, 12)
	_erosion_bar.max_value = 100.0
	_erosion_bar.show_percentage = false
	var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.18, 0.17, 0.16, 1.0)
	bar_bg.set_corner_radius_all(3)
	var bar_fg: StyleBoxFlat = StyleBoxFlat.new()
	bar_fg.bg_color = Color(0.72, 0.78, 0.86, 1.0)
	bar_fg.set_corner_radius_all(3)
	_erosion_bar.add_theme_stylebox_override("background", bar_bg)
	_erosion_bar.add_theme_stylebox_override("fill", bar_fg)
	u_vb.add_child(_erosion_bar)

	# 3. Skills & Ammo
	var sk_hdr: Label = Label.new()
	sk_hdr.text = "战技与武器指令（悬停预览射程）"
	sk_hdr.add_theme_font_size_override("font_size", 14)
	sk_hdr.add_theme_color_override("font_color", Color(0.88, 0.72, 0.38, 1.0))
	root_vb.add_child(sk_hdr)

	_skills_vbox = VBoxContainer.new()
	_skills_vbox.add_theme_constant_override("separation", 5)
	root_vb.add_child(_skills_vbox)

	_facing_hbox = HBoxContainer.new()
	_facing_hbox.add_theme_constant_override("separation", 4)
	root_vb.add_child(_facing_hbox)
	var f_lbl: Label = Label.new()
	f_lbl.text = "调整朝向:"
	f_lbl.add_theme_font_size_override("font_size", 12)
	f_lbl.add_theme_color_override("font_color", Color(0.84, 0.80, 0.72, 1.0))
	_facing_hbox.add_child(f_lbl)
	for fspec in [["north", "北▲"], ["south", "南▼"], ["west", "西◀"], ["east", "东▶"]]:
		var fcode: String = str(fspec[0])
		var fbtn: Button = Button.new()
		fbtn.text = str(fspec[1])
		fbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fbtn.custom_minimum_size = Vector2(0, 28)
		fbtn.add_theme_font_size_override("font_size", 12)
		fbtn.pressed.connect(func() -> void: _on_rotate_selected_facing(fcode))
		_facing_hbox.add_child(fbtn)

	var util_hb: HBoxContainer = HBoxContainer.new()
	util_hb.add_theme_constant_override("separation", 6)
	root_vb.add_child(util_hb)

	_silver_slug_btn = Button.new()
	_silver_slug_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_silver_slug_btn.add_theme_font_size_override("font_size", 13)
	_silver_slug_btn.pressed.connect(_on_toggle_silver_slug)
	util_hb.add_child(_silver_slug_btn)

	_undo_move_btn = Button.new()
	_undo_move_btn.text = "撤销移动"
	_undo_move_btn.custom_minimum_size = Vector2(92, 32)
	_undo_move_btn.add_theme_font_size_override("font_size", 13)
	_undo_move_btn.pressed.connect(_on_undo_move_pressed)
	util_hb.add_child(_undo_move_btn)

	# 4. Hover Tile / Target Forecast
	var fc_panel: PanelContainer = _make_card_panel(Color(0.10, 0.11, 0.12, 0.96), Color(0.35, 0.45, 0.55, 0.8))
	root_vb.add_child(fc_panel)
	_forecast_lbl = Label.new()
	_forecast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_forecast_lbl.custom_minimum_size = Vector2(0, 56)
	_forecast_lbl.add_theme_font_size_override("font_size", 13)
	_forecast_lbl.add_theme_color_override("font_color", Color(0.88, 0.89, 0.90, 1.0))
	fc_panel.add_child(_forecast_lbl)

	# 5. Combat Log
	var log_hdr: Label = Label.new()
	log_hdr.text = "战场记录"
	log_hdr.add_theme_font_size_override("font_size", 13)
	log_hdr.add_theme_color_override("font_color", Color(0.75, 0.65, 0.45, 1.0))
	root_vb.add_child(log_hdr)

	var log_scroll: ScrollContainer = ScrollContainer.new()
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(log_scroll)

	_log_vbox = VBoxContainer.new()
	_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_vbox.add_theme_constant_override("separation", 4)
	log_scroll.add_child(_log_vbox)

	# 6. Action Buttons
	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 6)
	root_vb.add_child(btn_hb)

	_end_turn_btn = Button.new()
	_end_turn_btn.text = "结束回合"
	_end_turn_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_turn_btn.custom_minimum_size = Vector2(0, 38)
	_end_turn_btn.pressed.connect(end_player_turn)
	btn_hb.add_child(_end_turn_btn)

	_quick_win_btn = Button.new()
	_quick_win_btn.text = "速通本关"
	_quick_win_btn.custom_minimum_size = Vector2(88, 38)
	_quick_win_btn.pressed.connect(quick_resolve_victory)
	btn_hb.add_child(_quick_win_btn)

	_proceed_btn = Button.new()
	_proceed_btn.text = "前往整备 →"
	_proceed_btn.visible = false
	_proceed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_proceed_btn.custom_minimum_size = Vector2(0, 38)
	_proceed_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(12, 4))
	_proceed_btn.pressed.connect(_on_proceed_pressed)
	btn_hb.add_child(_proceed_btn)

	_back_btn = Button.new()
	_back_btn.text = "沙盘"
	_back_btn.custom_minimum_size = Vector2(68, 38)
	_back_btn.pressed.connect(_on_back_pressed)
	btn_hb.add_child(_back_btn)


func _make_card_panel(bg: Color, border: Color) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func start_stage(stage_id: String, repo: DataRepo, state: GameState) -> void:
	_ensure_ui()
	_repo = repo
	_state = state
	_stage_id = stage_id
	_stage_script = repo.load_tactical_stage(stage_id)
	_grid = CombatRules.parse_ascii_map(_stage_script)

	_units.clear()
	_token_cache.clear()
	var erosion_map: Dictionary = state.party_erosion if state != null else {}
	var p_idx: int = 0
	for spec in _stage_script.get("units_player", []):
		_units.append(CombatRules.build_active_unit(spec, "player", p_idx, erosion_map))
		p_idx += 1
	var e_idx: int = 0
	for spec in _stage_script.get("units_enemy", []):
		_units.append(CombatRules.build_active_unit(spec, "enemy", e_idx, erosion_map))
		e_idx += 1
	var n_idx: int = 0
	for spec in _stage_script.get("units_npc", []):
		_units.append(CombatRules.build_active_unit(spec, "npc", n_idx, erosion_map))
		n_idx += 1

	_turn = 1
	_phase = "player_turn"
	_outcome_reason = ""
	_selected_unit_uid = ""
	_selected_skill_id = ""
	_hovered_skill_id = ""
	_use_silver_slug = false
	_ammo_spent_battle = 0
	_move_backup = {}
	_hovered_coord = Vector2i(-1, -1)
	_logs.clear()
	_triggered_dialogues.clear()
	_first_shield_broken_triggered = false
	_dispatch_queue.clear()
	_dispatch_idx = 0
	_dispatch_toast.visible = false
	_floating_fx.clear()
	_user_panned = false
	_cutin_overlay.close_cutin()
	_enabled_systems = CombatRules.parse_enabled_systems(_stage_script)
	if _proceed_btn != null:
		_proceed_btn.visible = false
	if _quick_win_btn != null:
		_quick_win_btn.visible = true
	if _end_turn_btn != null:
		_end_turn_btn.disabled = false

	_tilemap_layer.clear()
	_has_tileset = false
	var map_spec: Dictionary = _stage_script.get("map_spec", {})
	var stage_assets: Dictionary = _stage_script.get("stage_assets", {})
	var tileset_id: String = str(map_spec.get("tileset_id", stage_assets.get("tileset_id", "")))
	var ts_tex: Texture2D = AssetLoader.load_tileset() if not tileset_id.is_empty() else null
	if ts_tex != null:
		var ts: TileSet = TileSet.new()
		ts.tile_size = Vector2i(TILE_W, TILE_H)
		var atlas: TileSetAtlasSource = TileSetAtlasSource.new()
		atlas.texture = ts_tex
		atlas.texture_region_size = Vector2i(TILE_W, TILE_H)
		for ay_i in range(2):
			for ax_i in range(8):
				atlas.create_tile(Vector2i(ax_i, ay_i))
		ts.add_source(atlas, 0)
		_tilemap_layer.tile_set = ts
		var sym_atlas: Dictionary = {
			".": Vector2i(0, 0),
			"=": Vector2i(1, 0),
			"#": Vector2i(2, 0),
			"W": Vector2i(3, 0),
			"^": Vector2i(4, 0),
			"~": Vector2i(5, 0),
			"P": Vector2i(6, 0),
			"E": Vector2i(7, 0),
			"S": Vector2i(0, 1),
			",": Vector2i(1, 1),
			"D": Vector2i(2, 1),
			"C": Vector2i(3, 1),
			"L": Vector2i(4, 1),
			"B": Vector2i(5, 1),
			"F": Vector2i(6, 1),
			"G": Vector2i(7, 1),
		}
		var gh_i: int = int(_grid.get("height", 12))
		var gw_i: int = int(_grid.get("width", 16))
		for gy in range(gh_i):
			for gx in range(gw_i):
				var tile: Dictionary = CombatRules.get_tile_at(_grid, gx, gy)
				var sym: String = str(tile.get("symbol", "."))
				var ac: Vector2i = sym_atlas.get(sym, Vector2i(0, 0))
				if not sym_atlas.has(sym):
					var cat: String = str(tile.get("category", "stone"))
					match cat:
						"wall":
							ac = Vector2i(2, 0)
						"obstacle":
							ac = Vector2i(3, 0)
						"elevated":
							ac = Vector2i(4, 0)
						"water", "deep_water":
							ac = Vector2i(5, 0)
						"wood":
							ac = Vector2i(1, 0)
						"barrel":
							ac = Vector2i(2, 1)
						"fire":
							ac = Vector2i(6, 1)
						_:
							ac = Vector2i(0, 0)
				_tilemap_layer.set_cell(Vector2i(gx, gy), 0, ac)
		_has_tileset = true
		_bg_sprite.texture = null
		_bg_sprite.visible = false
		_has_bg_tex = false
	else:
		var bg_tex: Texture2D = AssetLoader.load_map_bg(stage_id)
		_has_bg_tex = (bg_tex != null)
		if _has_bg_tex:
			_bg_sprite.texture = bg_tex
			_bg_sprite.visible = true
			var tw: float = float(bg_tex.get_width())
			var th: float = float(bg_tex.get_height())
			var gw: float = float(int(_grid.get("width", 22)) * TILE_W)
			var gh: float = float(int(_grid.get("height", 16)) * TILE_H)
			_bg_sprite.scale = Vector2(gw / maxf(1.0, tw), gh / maxf(1.0, th))
		else:
			_bg_sprite.texture = null
			_bg_sprite.visible = false

	var map_px_w: float = float(int(_grid.get("width", 22)) * TILE_W)
	var map_px_h: float = float(int(_grid.get("height", 16)) * TILE_H)
	_ambient_particles.position = Vector2(map_px_w * 0.5, map_px_h * 0.5)
	_ambient_particles.emission_rect_extents = Vector2(map_px_w * 0.45, map_px_h * 0.45)

	_add_log("system", "进入战术关 [%s] %s" % [stage_id, str(_stage_script.get("title", ""))])

	var first_unit: Dictionary = _find_first_ready_player()
	if not first_unit.is_empty():
		_selected_unit_uid = str(first_unit["uid"])
	_recompute_selected_options()
	_center_camera()

	_trigger_stage_dialogues("pre_battle")
	_trigger_stage_dialogues("turn == 1")
	_refresh_sidebar()
	_redraw_all()


func get_grid_size() -> Vector2i:
	return Vector2i(int(_grid.get("width", 0)), int(_grid.get("height", 0)))


func get_unit_by_id(unit_id: String) -> Dictionary:
	for u in _units:
		if str(u.get("id", "")) == unit_id:
			return u
	return {}


func get_phase() -> String:
	return _phase


func get_turn() -> int:
	return _turn


func select_unit_by_id(unit_id: String) -> bool:
	for u in _units:
		if bool(u.get("alive", false)) and str(u.get("id", "")) == unit_id:
			_selected_unit_uid = str(u["uid"])
			_selected_skill_id = ""
			_hovered_skill_id = ""
			_recompute_selected_options()
			_refresh_sidebar()
			_redraw_all()
			return true
	return false


func preview_skill_by_id(skill_id: String) -> bool:
	var unit: Dictionary = _get_selected_unit()
	if unit.is_empty():
		return false
	for sk in unit.get("skills", []):
		if str(sk.get("skill_id", "")) == skill_id:
			_selected_skill_id = skill_id
			_hovered_skill_id = skill_id
			_recompute_selected_options()
			_refresh_sidebar()
			_redraw_all()
			return true
	return false


func execute_scripted_strike(
	attacker_id: String,
	move_to: Vector2i,
	skill_id: String,
	target_id: String,
	freeze_cutin: bool = false
) -> Dictionary:
	var attacker: Dictionary = {}
	var target: Dictionary = {}
	for u in _units:
		if bool(u.get("alive", false)):
			if str(u.get("id", "")) == attacker_id and attacker.is_empty():
				attacker = u
			if str(u.get("id", "")) == target_id and target.is_empty():
				target = u
	if attacker.is_empty() or target.is_empty():
		return {"ok": false, "reason": "attacker or target not found"}

	_selected_unit_uid = str(attacker["uid"])
	if move_to.x >= 0 and move_to.y >= 0:
		var tile: Dictionary = CombatRules.get_tile_at(_grid, move_to.x, move_to.y)
		if not tile.is_empty() and CombatRules.is_tile_walkable(tile):
			attacker["x"] = move_to.x
			attacker["y"] = move_to.y
			attacker["has_moved"] = true

	var chosen_skill: Dictionary = {}
	for sk in attacker.get("skills", []):
		if str(sk.get("skill_id", "")) == skill_id:
			chosen_skill = sk
			break
	if not chosen_skill.is_empty():
		_selected_skill_id = skill_id
	else:
		_selected_skill_id = ""

	var result: Dictionary = _perform_attack(attacker, target, chosen_skill, freeze_cutin)
	result["ok"] = true
	return result


func close_cutin() -> void:
	if _cutin_overlay != null:
		_cutin_overlay.close_cutin()


func _process(delta: float) -> void:
	_anim_time += delta
	var fx_dirty: bool = false
	for i in range(_floating_fx.size() - 1, -1, -1):
		var item: Dictionary = _floating_fx[i]
		item["life"] = float(item["life"]) - delta
		item["pos"] = Vector2(item["pos"]) + Vector2(0.0, -28.0 * delta)
		if float(item["life"]) <= 0.0:
			_floating_fx.remove_at(i)
		fx_dirty = true
	if fx_dirty:
		_floating_fx_layer.queue_redraw()
	if not _grid.is_empty():
		_terrain_layer.queue_redraw()
		_highlight_layer.queue_redraw()


func _on_view_resized() -> void:
	if not _user_panned and not _grid.is_empty():
		_center_camera()


func _center_camera() -> void:
	if _grid.is_empty():
		return
	var vp_w: float = _board_viewport.size.x if _board_viewport.size.x > 64.0 else maxf(640.0, (size.x if size.x > SIDEBAR_W else 1920.0) - SIDEBAR_W)
	var vp_h: float = _board_viewport.size.y if _board_viewport.size.y > 64.0 else maxf(480.0, size.y if size.y > 64.0 else 1016.0)
	var map_w: float = float(int(_grid.get("width", 22)) * TILE_W)
	var map_h: float = float(int(_grid.get("height", 16)) * TILE_H)
	var fit_x: float = (vp_w - 40.0) / maxf(1.0, map_w)
	var fit_y: float = (vp_h - 40.0) / maxf(1.0, map_h)
	_cam_zoom = clampf(minf(fit_x, fit_y), MIN_ZOOM, 1.15)
	_cam_offset = Vector2((vp_w - map_w * _cam_zoom) * 0.5, (vp_h - map_h * _cam_zoom) * 0.5)
	_apply_camera_transform()


func _apply_camera_transform() -> void:
	_board_root.position = _cam_offset
	_board_root.scale = Vector2(_cam_zoom, _cam_zoom)


func _screen_to_grid(local_pos: Vector2) -> Vector2i:
	if _grid.is_empty():
		return Vector2i(-1, -1)
	var board_pos: Vector2 = (local_pos - _cam_offset) / maxf(0.1, _cam_zoom)
	var gx: int = floori(board_pos.x / float(TILE_W))
	var gy: int = floori(board_pos.y / float(TILE_H))
	if gx < 0 or gy < 0 or gx >= int(_grid["width"]) or gy >= int(_grid["height"]):
		return Vector2i(-1, -1)
	return Vector2i(gx, gy)


func _on_board_mouse_exited() -> void:
	_hovered_coord = Vector2i(-1, -1)
	_highlight_layer.queue_redraw()
	_update_forecast_label()


func _on_board_gui_input(event: InputEvent) -> void:
	if _cutin_overlay != null and _cutin_overlay.visible:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_is_panning = true
				_pan_last_pos = mb.position
			else:
				_is_panning = false
			return
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var old_zoom: float = _cam_zoom
			var factor: float = 1.08 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 0.92
			_cam_zoom = clampf(_cam_zoom * factor, MIN_ZOOM, MAX_ZOOM)
			var world_before: Vector2 = (mb.position - _cam_offset) / maxf(0.1, old_zoom)
			_cam_offset = mb.position - world_before * _cam_zoom
			_user_panned = true
			_apply_camera_transform()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _phase != "player_turn":
				return
			var coord: Vector2i = _screen_to_grid(mb.position)
			if coord.x >= 0:
				_handle_tile_click(coord.x, coord.y)
			return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _is_panning:
			_cam_offset += mm.position - _pan_last_pos
			_pan_last_pos = mm.position
			_user_panned = true
			_apply_camera_transform()
			return
		var hover: Vector2i = _screen_to_grid(mm.position)
		if hover != _hovered_coord:
			_hovered_coord = hover
			_highlight_layer.queue_redraw()
			_update_forecast_label()


func _handle_tile_click(x: int, y: int) -> void:
	var clicked_unit: Dictionary = _get_unit_at(x, y)
	var selected: Dictionary = _get_selected_unit()

	if not selected.is_empty() and not bool(selected["has_acted"]) and not clicked_unit.is_empty():
		var c_uid: String = str(clicked_unit["uid"])
		if _attackable_unit_uids.has(c_uid):
			var sk: Dictionary = _get_selected_skill(selected)
			_perform_attack(selected, clicked_unit, sk, false)
			return

	var pos: Vector2i = Vector2i(x, y)
	if not selected.is_empty() and not bool(selected["has_acted"]) and clicked_unit.is_empty() and _attackable_tile_keys.has(pos):
		var tile: Dictionary = CombatRules.get_tile_at(_grid, x, y)
		if not tile.is_empty():
			_execute_attack_on_tile(selected, tile)
			return

	if not clicked_unit.is_empty():
		if str(clicked_unit["faction"]) == "player" and not bool(clicked_unit["non_combatant"]):
			_selected_unit_uid = str(clicked_unit["uid"])
			_selected_skill_id = ""
			_recompute_selected_options()
			_refresh_sidebar()
			_redraw_all()
			return
		_add_log("system", "侦查 [%s]：HP %d/%d，防御 %d" % [str(clicked_unit["name"]), int(clicked_unit["hp"]), int(clicked_unit["max_hp"]), int(clicked_unit["def"])])
		_refresh_sidebar()
		return

	if not selected.is_empty() and not bool(selected["has_moved"]) and not bool(selected["has_acted"]) and _reachable_map.has(pos):
		if x == int(selected["x"]) and y == int(selected["y"]):
			return
		_move_backup = {
			"uid": str(selected["uid"]),
			"x": int(selected["x"]),
			"y": int(selected["y"]),
			"facing": str(selected["facing"]),
		}
		selected["facing"] = CombatRules.compute_facing_towards(int(selected["x"]), int(selected["y"]), x, y, str(selected["facing"]))
		selected["x"] = x
		selected["y"] = y
		selected["has_moved"] = true

		var tile2: Dictionary = CombatRules.get_tile_at(_grid, x, y)
		if not tile2.is_empty() and bool(tile2.get("on_fire", false)):
			selected["hp"] = maxi(1, int(selected["hp"]) - 10)
			_spawn_floating_text(x, y, "灼烧 -10", Color(0.98, 0.45, 0.09, 1.0))
			_add_log("gimmick", "%s 踏入烈焰，受到 10 点灼烧伤害。" % str(selected["name"]))

		if x >= 7:
			_trigger_stage_dialogues("on_pos_x7")
		if x >= 11:
			_trigger_stage_dialogues("on_pos_x11")
		if y <= 9:
			_trigger_stage_dialogues("on_pos_y9")

		_recompute_selected_options()
		_refresh_sidebar()
		_redraw_all()


func _perform_attack(attacker: Dictionary, defender: Dictionary, skill: Dictionary, freeze_cutin: bool) -> Dictionary:
	var is_ally_skill: bool = str(skill.get("target_type", "enemy")) == "ally"
	var avail_slugs: int = _get_available_silver_slugs()
	var consume_slug: bool = _use_silver_slug and avail_slugs > 0 and not is_ally_skill

	attacker["facing"] = CombatRules.compute_facing_towards(
		int(attacker["x"]), int(attacker["y"]), int(defender["x"]), int(defender["y"]), str(attacker["facing"])
	)

	var forecast: Dictionary = CombatRules.calculate_combat_damage(_grid, attacker, defender, skill, consume_slug, _turn, _enabled_systems)
	if consume_slug:
		_ammo_spent_battle += 1
		_use_silver_slug = false

	if not skill.is_empty():
		var sk_id: String = str(skill["skill_id"])
		var ammo_cost: int = int(skill.get("ammo_cost", 0))
		if ammo_cost > 0:
			var spent_already: int = 1 if consume_slug else 0
			var extra_cost: int = maxi(0, ammo_cost - spent_already)
			var rem_slugs: int = maxi(0, avail_slugs - spent_already)
			if extra_cost > 0 and rem_slugs > 0:
				_ammo_spent_battle += mini(rem_slugs, extra_cost)
		var cd: int = int(skill.get("cooldown_turns", 0))
		if cd > 0:
			attacker["cooldowns"][sk_id] = cd
		var ammo_left: Dictionary = attacker["ammo_left"]
		if ammo_left.has(sk_id):
			ammo_left[sk_id] = maxi(0, int(ammo_left[sk_id]) - 1)
		var edelta: int = int(forecast.get("erosion_delta", 0))
		if edelta > 0 and str(attacker["id"]) != "roland_wynne":
			attacker["silver_erosion_pct"] = mini(100, int(attacker["silver_erosion_pct"]) + edelta)

	if bool(forecast.get("is_heal", false)):
		var heal_amt: int = int(forecast.get("heal", 0))
		defender["hp"] = mini(int(defender["max_hp"]), int(defender["hp"]) + heal_amt)
		_spawn_floating_text(int(defender["x"]), int(defender["y"]), "+%d" % heal_amt, Color(0.22, 0.86, 0.48, 1.0))
		_add_log("player", "%s 施展【%s】为 %s 恢复 %d 点生命" % [str(attacker["name"]), str(skill.get("name", "治疗")), str(defender["name"]), heal_amt])
		attacker["has_moved"] = true
		attacker["has_acted"] = true
		if not skill.is_empty():
			var hcd: int = int(skill.get("cooldown", 0))
			if hcd > 0:
				attacker["cooldowns"][str(skill.get("skill_id", ""))] = hcd
		_use_silver_slug = false
		_move_backup.clear()
		_selected_unit_uid = ""
		_recompute_selected_options()
		_refresh_sidebar()
		_redraw_all()
		_check_battle_outcome()
		return {
			"ok": true,
			"is_heal": true,
			"heal": heal_amt,
			"damage": 0,
			"target_hp": int(defender["hp"]),
			"erosion_delta": 0,
		}

	var dmg: int = int(forecast.get("damage", 0))
	defender["hp"] = maxi(0, int(defender["hp"]) - dmg)
	var shield_abs: int = int(forecast.get("shield_absorbed", 0))
	if shield_abs > 0 and int(defender.get("shield_hp", 0)) > 0:
		defender["shield_hp"] = maxi(0, int(defender["shield_hp"]) - shield_abs)
	var shattered: bool = bool(forecast.get("shield_shattered", false))
	if shattered:
		defender["shield_broken"] = true
		defender["shield_hp"] = 0

	var angle_str: String = str(forecast.get("hit_angle", "front"))
	var angle_tag: String = "【背刺】" if angle_str == "back" else ("【侧袭】" if angle_str == "flank" else "")
	var sk_label: String = "【%s】" % str(skill["name"]) if not skill.is_empty() else "常规攻击"
	_add_log("player", "%s 施展%s%s命中 %s，造成 %d 点伤害" % [str(attacker["name"]), sk_label, angle_tag, str(defender["name"]), dmg])

	_spawn_floating_text(int(defender["x"]), int(defender["y"]), ("暴击 -" if bool(forecast.get("is_crit", false)) else "-") + str(dmg), Color(0.98, 0.75, 0.14, 1.0) if bool(forecast.get("is_crit", false)) else Color(0.94, 0.27, 0.27, 1.0))
	if shattered:
		_spawn_floating_text(int(defender["x"]), int(defender["y"]), "圆盾碎裂！", Color(0.85, 0.90, 0.96, 1.0))
		if not _first_shield_broken_triggered:
			_first_shield_broken_triggered = true
			_trigger_stage_dialogues("first_shield_broken")
			_trigger_stage_dialogues("on_first_shield_shattered")

	if not skill.is_empty():
		_apply_special_skill_effects(attacker, defender, skill)
		_trigger_stage_dialogues("on_skill('" + str(skill["skill_id"]) + "')")
		_trigger_stage_dialogues("on_skill_name:" + str(skill["name"]))

	if str(defender["id"]) == "casso_pirate_bosun" or str(defender["role"]).contains("Boss") or str(defender["role"]).contains("首领"):
		_trigger_stage_dialogues("on_boss_engaged")

	if int(defender["hp"]) <= 0:
		defender["alive"] = false
		var is_drill: bool = str(_stage_script.get("battle_rules", {}).get("casualty_mode", "")) == "drill_retreat"
		_add_log("player", "%s %s" % [str(defender["name"]), "体尽退场！" if is_drill else "被击溃倒地！"])
		if str(defender["id"]) == "scarface_hook":
			_trigger_stage_dialogues("on_scarface_defeated")
	elif str(defender["id"]) == "crooked_nose_buck" and int(defender["hp"]) <= int(defender["max_hp"]) / 2:
		_trigger_stage_dialogues("on_barker_hp_below_50")
	elif str(defender["id"]) == "pablo_eel" and int(defender["hp"]) <= roundi(float(defender["max_hp"]) * 0.7):
		_trigger_stage_dialogues("on_boss_hp_70")
	elif str(defender["id"]) == "evelyn_nightcarol" and int(defender["hp"]) <= roundi(float(defender["max_hp"]) * 0.45):
		_trigger_stage_dialogues("on_boss_hp_45")

	var living_enemies: int = _count_living_faction("enemy")
	if living_enemies == 1:
		_trigger_stage_dialogues("on_enemy_remaining == 1")
	if living_enemies <= 3:
		_trigger_stage_dialogues("on_enemy_remaining <= 3")

	if str(attacker["id"]) == "old_balder" and int(attacker["silver_erosion_pct"]) >= 90:
		_trigger_stage_dialogues("on_balder_erosion >= 90")

	attacker["has_acted"] = true
	attacker["has_moved"] = true
	_move_backup = {}
	_selected_skill_id = ""
	_hovered_skill_id = ""

	# Play 1.5s battle cut-in overlay (temporarily hide dispatch toast to prevent bleed-through)
	if _cutin_overlay != null:
		if _dispatch_toast != null:
			_dispatch_toast.visible = false
		_cutin_overlay.play_cutin({
			"attacker_id": str(attacker["id"]),
			"attacker_name": str(attacker["name"]),
			"attacker_erosion": int(attacker["silver_erosion_pct"]),
			"defender_id": str(defender["id"]),
			"defender_name": str(defender["name"]),
			"target_hp": int(defender["hp"]),
			"target_max_hp": int(defender["max_hp"]),
			"skill_name": str(skill["name"]) if not skill.is_empty() else "重剑斩击",
			"damage": dmg,
			"is_crit": bool(forecast.get("is_crit", false)),
			"hit_angle": angle_str,
			"shield_shattered": shattered,
			"notes": forecast.get("notes", []),
		}, freeze_cutin)

	_check_battle_outcome()
	if _phase == "player_turn":
		var next_ready: Dictionary = _find_first_ready_player()
		if not next_ready.is_empty():
			_selected_unit_uid = str(next_ready["uid"])
		_recompute_selected_options()
	else:
		_reachable_map.clear()
		_attackable_unit_uids.clear()
		_attackable_tile_keys.clear()
		_range_tiles_preview.clear()

	_refresh_sidebar()
	_redraw_all()

	return {
		"damage": dmg,
		"is_crit": bool(forecast.get("is_crit", false)),
		"hit_angle": angle_str,
		"shield_shattered": shattered,
		"attacker_erosion": int(attacker["silver_erosion_pct"]),
		"target_hp": int(defender["hp"]),
		"target_shield_broken": bool(defender["shield_broken"]),
	}


func _apply_special_skill_effects(attacker: Dictionary, defender: Dictionary, skill: Dictionary) -> void:
	var sid: String = str(skill.get("skill_id", ""))
	if sid == "sleeve_flintlock_shot":
		var mid_x: int = roundi(float(int(attacker["x"]) + int(defender["x"])) * 0.5)
		var mid_y: int = roundi(float(int(attacker["y"]) + int(defender["y"])) * 0.5)
		for pt in [Vector2i(mid_x, mid_y), Vector2i(int(defender["x"]), int(defender["y"])), Vector2i(int(attacker["x"]), int(attacker["y"]))]:
			var t: Dictionary = CombatRules.get_tile_at(_grid, pt.x, pt.y)
			if not t.is_empty():
				t["smoke_turns"] = 2
		_add_log("gimmick", "黑火药浓烟弥漫窄巷，2 回合内阻断敌方远程视线！")
	elif sid == "hook_sickle_deflection":
		defender["stunned_turns"] = maxi(int(defender["stunned_turns"]), 1)
		_spawn_floating_text(int(defender["x"]), int(defender["y"]), "卡刀定身", Color(0.98, 0.75, 0.14, 1.0))
	elif sid == "magnesium_flash_lamp":
		defender["blinded_turns"] = 2
		defender["shield_broken"] = true
		_spawn_floating_text(int(defender["x"]), int(defender["y"]), "强光致盲！", Color(0.99, 0.94, 0.54, 1.0))
		for u in _units:
			if str(u["id"]) == "roland_wynne" and bool(u["alive"]):
				u["awakened"] = true
				u["silver_seal_tier"] = 2
				_spawn_floating_text(int(u["x"]), int(u["y"]), "解构之瞳觉醒", Color(0.89, 0.91, 0.94, 1.0))
				_add_log("gimmick", "罗兰瞳仁亮起银白几何刻度，【解构之瞳】觉醒！")
	elif sid == "waterproof_tar_flash":
		defender["blinded_turns"] = maxi(int(defender["blinded_turns"]), 1)
		_spawn_floating_text(int(defender["x"]), int(defender["y"]), "松脂致盲！", Color(0.99, 0.94, 0.54, 1.0))
	elif sid == "deconstruct_eye_awakening" or sid == "deconstruct_eye":
		if str(attacker["id"]) == "roland_wynne":
			attacker["awakened"] = true
	elif sid == "double_thunderbuss_whale_oil":
		for oy in range(-2, 3):
			for ox in range(-2, 3):
				var tile: Dictionary = CombatRules.get_tile_at(_grid, int(defender["x"]) + ox, int(defender["y"]) + oy)
				if not tile.is_empty():
					if str(tile["category"]) == "barrel" and not bool(tile["destroyed"]):
						_detonate_barrel_tile(tile)
					elif str(tile["symbol"]) == "J":
						tile["on_fire"] = true
	elif sid == "death_bell_buckshot" or sid == "experimental_copper_primer" or sid.contains("buckshot") or sid.contains("primer"):
		for oy in range(-1, 2):
			for ox in range(-1, 2):
				var tile2: Dictionary = CombatRules.get_tile_at(_grid, int(defender["x"]) + ox, int(defender["y"]) + oy)
				if not tile2.is_empty() and str(tile2["category"]) == "barrel" and not bool(tile2["destroyed"]):
					_detonate_barrel_tile(tile2)


func _execute_attack_on_tile(attacker: Dictionary, tile: Dictionary) -> void:
	var tx: int = int(tile["x"])
	var ty: int = int(tile["y"])
	attacker["facing"] = CombatRules.compute_facing_towards(int(attacker["x"]), int(attacker["y"]), tx, ty, str(attacker["facing"]))
	tile["hp"] = maxi(0, int(tile["hp"]) - int(attacker["atk"]))
	_spawn_floating_text(tx, ty, "-%d" % int(attacker["atk"]), Color(0.98, 0.45, 0.09, 1.0))
	_add_log("player", "%s 击打 [%s]" % [str(attacker["name"]), str(tile["name"])])

	if int(tile["hp"]) <= 0:
		if str(tile["category"]) == "barrel":
			_detonate_barrel_tile(tile)
		else:
			tile["destroyed"] = true
			_add_log("gimmick", "%s 已被击毁打通！" % str(tile["name"]))
			_trigger_stage_dialogues("on_barrel_detonated")

	attacker["has_acted"] = true
	attacker["has_moved"] = true
	_move_backup = {}
	_selected_skill_id = ""
	_check_battle_outcome()
	_recompute_selected_options()
	_refresh_sidebar()
	_redraw_all()


func _detonate_barrel_tile(barrel_tile: Dictionary) -> void:
	if bool(barrel_tile.get("destroyed", false)):
		return
	barrel_tile["destroyed"] = true
	barrel_tile["hp"] = 0
	barrel_tile["on_fire"] = true
	var radius: int = maxi(1, int(barrel_tile.get("explosion_radius", 1)))
	var dmg: int = int(barrel_tile.get("explosion_damage", 28))
	var bx: int = int(barrel_tile["x"])
	var by: int = int(barrel_tile["y"])
	_spawn_floating_text(bx, by, "燃桶爆燃！", Color(0.98, 0.45, 0.09, 1.0))
	_add_log("gimmick", "%s 剧烈爆燃（半径 %d 格，造成 %d 点爆炸伤害）！" % [str(barrel_tile["name"]), radius, dmg])

	for oy in range(-radius, radius + 1):
		for ox in range(-radius, radius + 1):
			var adj: Dictionary = CombatRules.get_tile_at(_grid, bx + ox, by + oy)
			if adj.is_empty():
				continue
			if bool(adj["passable"]) or bool(adj["destroyed"]):
				adj["on_fire"] = true
			for u in _units:
				if bool(u["alive"]) and str(u["faction"]) == "enemy" and int(u["x"]) == int(adj["x"]) and int(u["y"]) == int(adj["y"]):
					u["hp"] = maxi(0, int(u["hp"]) - dmg)
					_spawn_floating_text(int(u["x"]), int(u["y"]), "爆燃 -%d" % dmg, Color(0.94, 0.27, 0.27, 1.0))
					if int(u["hp"]) <= 0:
						u["alive"] = false
						_add_log("gimmick", "%s 在烈焰爆燃中倒下！" % str(u["name"]))
	_trigger_stage_dialogues("on_barrel_detonated")


func end_player_turn() -> void:
	if _phase != "player_turn":
		return
	_phase = "enemy_turn"
	_move_backup = {}
	_reachable_map.clear()
	_attackable_unit_uids.clear()
	_attackable_tile_keys.clear()
	_range_tiles_preview.clear()
	_run_enemy_phase()


func _run_enemy_phase() -> void:
	for enemy in _units:
		if _phase != "enemy_turn":
			break
		if not bool(enemy["alive"]) or str(enemy["faction"]) != "enemy":
			continue
		if int(enemy["stunned_turns"]) > 0:
			enemy["stunned_turns"] = int(enemy["stunned_turns"]) - 1
			_add_log("enemy", "%s 处于定身硬直状态，本回合跳过。" % str(enemy["name"]))
			_spawn_floating_text(int(enemy["x"]), int(enemy["y"]), "硬直跳过", Color(0.58, 0.64, 0.72, 1.0))
			continue

		var plan: Dictionary = TacticalAI.plan_enemy_action(_grid, _units, enemy, _enabled_systems)
		var dest: Vector2i = plan.get("dest", Vector2i(int(enemy["x"]), int(enemy["y"])))
		if dest.x != int(enemy["x"]) or dest.y != int(enemy["y"]):
			enemy["facing"] = CombatRules.compute_facing_towards(int(enemy["x"]), int(enemy["y"]), dest.x, dest.y, str(enemy["facing"]))
			enemy["x"] = dest.x
			enemy["y"] = dest.y
			var t: Dictionary = CombatRules.get_tile_at(_grid, dest.x, dest.y)
			if not t.is_empty() and bool(t.get("on_fire", false)):
				enemy["hp"] = maxi(0, int(enemy["hp"]) - 12)
				_spawn_floating_text(dest.x, dest.y, "火海 -12", Color(0.98, 0.45, 0.09, 1.0))
				if int(enemy["hp"]) <= 0:
					enemy["alive"] = false
					_add_log("gimmick", "%s 被火海吞没！" % str(enemy["name"]))
					continue

		var target_uid: String = str(plan.get("target_uid", ""))
		if not target_uid.is_empty():
			var target: Dictionary = _find_unit_by_uid(target_uid)
			if not target.is_empty() and bool(target["alive"]):
				if _stage_id == "B1-03" and str(enemy["id"]) == "colin_warr" and str(target["id"]) == "toby_watt":
					var arthur: Dictionary = get_unit_by_id("arthur_leonhardt")
					if not arthur.is_empty() and bool(arthur["alive"]) and CombatRules.manhattan(int(arthur["x"]), int(arthur["y"]), int(target["x"]), int(target["y"])) <= 3:
						_trigger_stage_dialogues("on_colin_targets_toby")
						_trigger_stage_dialogues("on_colin_targets(toby)")
						_add_log("gimmick", "亚瑟发动【狮心壁垒】替托比硬挡科林巨爪！")
						_spawn_floating_text(int(arthur["x"]), int(arthur["y"]), "狮心壁垒援护", Color(0.71, 0.54, 0.23, 1.0))
						target = arthur

				enemy["facing"] = CombatRules.compute_facing_towards(int(enemy["x"]), int(enemy["y"]), int(target["x"]), int(target["y"]), str(enemy["facing"]))
				var dmg_res: Dictionary = CombatRules.calculate_combat_damage(_grid, enemy, target, plan.get("skill", {}), false, _turn, _enabled_systems)
				var edmg: int = int(dmg_res["damage"])
				target["hp"] = maxi(0, int(target["hp"]) - edmg)
				var t_abs: int = int(dmg_res.get("shield_absorbed", 0))
				if t_abs > 0 and int(target.get("shield_hp", 0)) > 0:
					target["shield_hp"] = maxi(0, int(target["shield_hp"]) - t_abs)
				var t_shattered: bool = bool(dmg_res.get("shield_shattered", false))
				if t_shattered:
					target["shield_broken"] = true
					target["shield_hp"] = 0
				_spawn_floating_text(int(target["x"]), int(target["y"]), "-%d" % edmg, Color(0.94, 0.27, 0.27, 1.0))
				if t_shattered:
					_spawn_floating_text(int(target["x"]), int(target["y"]), "圆盾碎裂！", Color(0.85, 0.90, 0.96, 1.0))
				_add_log("enemy", "%s 攻击 %s，造成 %d 点伤害。" % [str(enemy["name"]), str(target["name"]), edmg])
				if int(target["hp"]) <= 0:
					target["alive"] = false
					var is_drill_e: bool = str(_stage_script.get("battle_rules", {}).get("casualty_mode", "")) == "drill_retreat"
					_add_log("enemy", "%s %s" % [str(target["name"]), "体尽退场！" if is_drill_e else "重伤倒地！"])

	_tick_terrain_effects()
	_check_battle_outcome()
	if _phase == "victory" or _phase == "defeat":
		_refresh_sidebar()
		_redraw_all()
		return

	_turn += 1
	var turn_limit: int = int(_stage_script.get("battle_rules", {}).get("turn_limit", 8))
	if _turn > turn_limit:
		_finish_battle(false, "超过 %d 回合时限未能完成战术目标。" % turn_limit)
		_refresh_sidebar()
		_redraw_all()
		return

	for u in _units:
		if not bool(u["alive"]):
			continue
		if str(u["faction"]) == "player" and not bool(u["non_combatant"]):
			u["has_moved"] = false
			u["has_acted"] = false
		if int(u["blinded_turns"]) > 0:
			u["blinded_turns"] = int(u["blinded_turns"]) - 1
		if int(u["stunned_turns"]) > 0 and str(u["faction"]) == "player":
			u["stunned_turns"] = int(u["stunned_turns"]) - 1
		var cds: Dictionary = u["cooldowns"]
		for sk_k in cds.keys():
			if int(cds[sk_k]) > 0:
				cds[sk_k] = int(cds[sk_k]) - 1

	_phase = "player_turn"
	_add_log("system", "第 %d 回合开始 — 我方行动阶段。" % _turn)
	_trigger_stage_dialogues("turn == %d" % _turn)
	var first_ready: Dictionary = _find_first_ready_player()
	if not first_ready.is_empty():
		_selected_unit_uid = str(first_ready["uid"])
	_recompute_selected_options()
	_refresh_sidebar()
	_redraw_all()


func _tick_terrain_effects() -> void:
	var tiles: Array = _grid.get("tiles", [])
	for y in range(int(_grid.get("height", 0))):
		for x in range(int(_grid.get("width", 0))):
			var t: Dictionary = tiles[y][x]
			if int(t["smoke_turns"]) > 0:
				t["smoke_turns"] = int(t["smoke_turns"]) - 1
			if bool(t["on_fire"]):
				var standing: Dictionary = _get_unit_at(x, y)
				if not standing.is_empty() and str(standing["faction"]) == "enemy":
					standing["hp"] = maxi(0, int(standing["hp"]) - 12)
					_spawn_floating_text(x, y, "火灼 -12", Color(0.98, 0.45, 0.09, 1.0))
					if int(standing["hp"]) <= 0:
						standing["alive"] = false
						_add_log("gimmick", "%s 在烈焰中倒下！" % str(standing["name"]))


func _check_battle_outcome() -> void:
	if _phase == "victory" or _phase == "defeat":
		return
	var vconds: Array = _stage_script.get("battle_rules", {}).get("victory_conditions", [])
	if _count_living_faction("enemy") == 0:
		var msg: String = str(vconds[0]) if not vconds.is_empty() else "击破全部敌方单位，战术胜利！"
		_finish_battle(true, msg)
		return
	if _stage_id == "B1-01":
		var julian_down: bool = false
		for u in _units:
			if str(u.get("id", "")) == "julian_mohr" and not bool(u["alive"]):
				julian_down = true
				break
		if julian_down and _count_living_faction("enemy") < 3:
			var msg_j: String = str(vconds[0]) if not vconds.is_empty() else "击倒乙组主将朱利安·莫尔且剩余敌方少于 3 人，演习胜利！"
			_finish_battle(true, msg_j)
			return
	for u in _units:
		if str(u["faction"]) == "player" and bool(u.get("is_commander", false)) and not bool(u["alive"]):
			_finish_battle(false, "%s 体力归零退场，战术指挥失守。" % str(u["name"]))
			return
	var living_players: int = 0
	for u in _units:
		if bool(u["alive"]) and str(u["faction"]) == "player" and not bool(u["non_combatant"]):
			living_players += 1
	if living_players == 0:
		_finish_battle(false, "我方战斗单位全部倒下。")


func _finish_battle(victory: bool, reason: String) -> void:
	if _phase == "victory" or _phase == "defeat":
		return
	_phase = "victory" if victory else "defeat"
	_outcome_reason = reason
	_add_log("result", ("【战斗胜利】" if victory else "【战斗失败】") + reason)
	if victory:
		_trigger_stage_dialogues("victory")
		_trigger_stage_dialogues("on_victory")
		_trigger_stage_dialogues("post_battle_cutscene")
		_trigger_stage_dialogues("on_balder_erosion >= 100 OR on_victory")
		if _state != null:
			for u in _units:
				if str(u["faction"]) == "player":
					_state.party_erosion[str(u["id"])] = int(u["silver_erosion_pct"])
			_state.complete_node(_stage_id)
			var rewards: Dictionary = _stage_script.get("rewards_and_mutations", {})
			for cid in rewards.get("ledger_cards_unlocked", []):
				_state.unlock_card(str(cid))
			var sq_reward: int = int(rewards.get("silver_quota_reward", 0))
			if sq_reward > 0:
				_state.add_silver_quota(sq_reward)
			var sm: Dictionary = rewards.get("state_mutations", {})
			if sm.has("roland_purse_copper"):
				_state.purse_coppers = int(sm["roland_purse_copper"])
	if _proceed_btn != null:
		_proceed_btn.visible = victory
	if _quick_win_btn != null:
		_quick_win_btn.visible = false
	if _end_turn_btn != null:
		_end_turn_btn.disabled = true
	var next_id: String = str(_stage_script.get("next_node_id", ""))
	battle_finished.emit(victory, _stage_id, next_id)


func _on_proceed_pressed() -> void:
	var next_id: String = str(_stage_script.get("next_node_id", ""))
	proceed_after_battle.emit(_stage_id, next_id)


func _on_rotate_selected_facing(fcode: String) -> void:
	if _phase != "player_turn":
		return
	var u: Dictionary = _get_selected_unit()
	if u.is_empty() or str(u.get("faction", "")) != "player" or not bool(u.get("alive", false)):
		return
	u["facing"] = CombatRules.normalize_facing(fcode, str(u.get("facing", "east")))
	_refresh_sidebar()
	_redraw_all()


func has_tileset_active() -> bool:
	return _has_tileset


func quick_resolve_victory() -> void:
	if _phase == "victory":
		return
	for u in _units:
		if str(u["faction"]) == "enemy":
			u["hp"] = 0
			u["alive"] = false
			u["shield_broken"] = true
	if _stage_id == "B1-04":
		var balder: Dictionary = get_unit_by_id("old_balder")
		if not balder.is_empty():
			balder["silver_erosion_pct"] = 100
	_add_log("result", "已执行【速通本关】，按剧本定稿结算。")
	_redraw_all()
	_finish_battle(true, "速通结算完成：" + str(_stage_script.get("title", "")))
	_refresh_sidebar()


func _overclock_silver_erosion(unit: Dictionary) -> void:
	if str(unit["id"]) == "roland_wynne":
		_add_log("erosion", "罗兰系逆银骨髓，银蚀永久锁死 0%。")
		_refresh_sidebar()
		return
	var prev: int = int(unit["silver_erosion_pct"])
	var nxt: int = mini(99, prev + 4)
	if str(unit["id"]) == "old_balder":
		nxt = 90 if prev < 90 else (96 if prev < 96 else 100)
	unit["silver_erosion_pct"] = nxt
	unit["atk"] = int(unit["atk"]) + 4
	_spawn_floating_text(int(unit["x"]), int(unit["y"]), "银蚀 %d%%" % nxt, Color(0.80, 0.85, 0.90, 1.0))
	_add_log("erosion", "%s 催动银印开炉：银蚀 %d%% -> %d%%（不可逆）" % [str(unit["name"]), prev, nxt])
	if str(unit["id"]) == "old_balder" and nxt >= 100 and _stage_id == "B1-04":
		quick_resolve_victory()
		return
	_refresh_sidebar()
	_redraw_all()


func _on_toggle_silver_slug() -> void:
	var avail: int = _get_available_silver_slugs()
	if not _use_silver_slug and avail <= 0:
		_add_log("system", "当前无可用【缚银破甲弹】。")
		_refresh_sidebar()
		return
	_use_silver_slug = not _use_silver_slug
	_add_log("system", "已装填 1 发【缚银破甲弹】。" if _use_silver_slug else "已卸下【缚银破甲弹】。")
	_refresh_sidebar()


func _on_undo_move_pressed() -> void:
	if _phase != "player_turn" or _move_backup.is_empty():
		return
	var u: Dictionary = _find_unit_by_uid(str(_move_backup["uid"]))
	if u.is_empty() or bool(u["has_acted"]):
		return
	u["x"] = int(_move_backup["x"])
	u["y"] = int(_move_backup["y"])
	u["facing"] = str(_move_backup["facing"])
	u["has_moved"] = false
	_move_backup = {}
	_recompute_selected_options()
	_refresh_sidebar()
	_redraw_all()


func _on_back_pressed() -> void:
	back_to_overwatch.emit()


func _on_cutin_finished() -> void:
	if _dispatch_idx < _dispatch_queue.size():
		_show_current_dispatch()
	_redraw_all()
	_refresh_sidebar()


func _recompute_selected_options() -> void:
	_reachable_map.clear()
	_attackable_unit_uids.clear()
	_attackable_tile_keys.clear()
	_range_tiles_preview.clear()

	var unit: Dictionary = _get_selected_unit()
	if unit.is_empty() or str(unit["faction"]) != "player" or bool(unit["non_combatant"]) or _phase != "player_turn":
		return

	if not bool(unit["has_moved"]) and not bool(unit["has_acted"]):
		_reachable_map = CombatRules.compute_reachable_tiles(_grid, _units, unit)

	if not bool(unit["has_acted"]) and int(unit["stunned_turns"]) <= 0:
		var preview_id: String = _hovered_skill_id if not _hovered_skill_id.is_empty() else _selected_skill_id
		var sk: Dictionary = _find_skill_on_unit(unit, preview_id)
		var atk_res: Dictionary = CombatRules.compute_attackable_targets(_grid, _units, unit, sk)
		for uid_str in atk_res["unit_uids"]:
			_attackable_unit_uids[uid_str] = true
		for pos in atk_res["tile_positions"]:
			_attackable_tile_keys[pos] = true
		if not preview_id.is_empty():
			_range_tiles_preview = atk_res["range_tiles"]


func _refresh_sidebar() -> void:
	if _stage_script.is_empty():
		return
	_stage_title_lbl.text = "%s  %s" % [_stage_id, str(_stage_script.get("title", ""))]
	var limit: int = int(_stage_script.get("battle_rules", {}).get("turn_limit", 8))
	_turn_lbl.text = "第 %d / %d 回合" % [_turn, limit]

	var vconds: Array = _stage_script.get("battle_rules", {}).get("victory_conditions", [])
	_goal_lbl.text = "胜负目标：" + (str(vconds[0]) if not vconds.is_empty() else "全灭敌军")

	var u: Dictionary = _get_selected_unit()
	var sys_facing: bool = _enabled_systems.is_empty() or bool(_enabled_systems.get("facing", true))
	var sys_shield: bool = _enabled_systems.is_empty() or bool(_enabled_systems.get("shield", true))
	var sys_erosion: bool = _enabled_systems.is_empty() or bool(_enabled_systems.get("silver_erosion", true))
	var sys_ammo: bool = _enabled_systems.is_empty() or bool(_enabled_systems.get("ammo_reload", true))
	if _facing_hbox != null:
		_facing_hbox.visible = sys_facing and (not u.is_empty()) and str(u.get("faction", "")) == "player" and bool(u.get("alive", false)) and _phase == "player_turn"
	if u.is_empty():
		_unit_name_lbl.text = "未选择单位"
		_unit_role_lbl.text = ""
		_unit_stats_lbl.text = ""
		_unit_shield_lbl.text = ""
		_erosion_lbl.visible = sys_erosion
		_erosion_bar.visible = sys_erosion
		_erosion_lbl.text = "银蚀警戒：--"
		_erosion_bar.value = 0.0
		_unit_portrait.texture = null
		if _unit_portrait_badge != null:
			_unit_portrait_badge.visible = false
	else:
		var p_tex: Texture2D = AssetLoader.load_portrait(str(u["id"]), "neutral")
		_unit_portrait.texture = p_tex
		if _unit_portrait_badge != null:
			if p_tex == null:
				_unit_portrait_badge.text = str(u.get("short_label", str(u["name"]).left(2)))
				_unit_portrait_badge.visible = true
			else:
				_unit_portrait_badge.visible = false
		_unit_name_lbl.text = str(u["name"])
		_unit_role_lbl.text = str(u["role"])
		var facing_zh: String = _facing_to_zh(str(u["facing"]))
		_unit_stats_lbl.text = "HP %d/%d  |  攻 %d  防 %d  移 %d  |  面朝 %s" % [
			int(u["hp"]), int(u["max_hp"]), int(u["atk"]), int(u["def"]), int(u["mov"]), facing_zh
		]
		var s_dr: int = int(u.get("shield_frontal_dr_pct", 0))
		if sys_shield and s_dr > 0:
			_unit_shield_lbl.text = "圆盾已碎裂" if bool(u["shield_broken"]) else ("圆盾：正面减伤 %d%%（%d/%d）" % [s_dr, int(u.get("shield_hp", 0)), int(u.get("shield_max_hp", 0))])
		else:
			_unit_shield_lbl.text = "武器：" + str(u.get("weapon", ""))

		_erosion_lbl.visible = sys_erosion
		_erosion_bar.visible = sys_erosion
		if sys_erosion:
			var epct: int = int(u.get("silver_erosion_pct", 0))
			var status_tag: String = "无垢" if epct == 0 else ("稳定" if epct < 20 else ("警戒" if epct < 80 else "临界"))
			_erosion_lbl.text = "银蚀警戒：%d%%（%s · 不可逆）" % [epct, status_tag]
			_erosion_bar.value = float(epct)

	for ch in _skills_vbox.get_children():
		ch.queue_free()

	if not u.is_empty() and str(u["faction"]) == "player" and not bool(u["non_combatant"]):
		for sk in u.get("skills", []):
			var stype: String = str(sk.get("type", "active"))
			if stype == "passive" or stype == "pre_battle":
				continue
			var sk_id: String = str(sk["skill_id"])
			var btn: Button = Button.new()
			var cost_e: int = int(sk.get("cost_erosion", 0))
			var is_ally_sk: bool = str(sk.get("target_type", "enemy")) == "ally"
			var tag_extra: String = ""
			if is_ally_sk:
				tag_extra = " [友方+%d]" % int(sk.get("heal_amount", 28))
			elif sys_erosion and cost_e > 0:
				tag_extra = " [银蚀+%d%%]" % cost_e
			var is_sel: bool = (_selected_skill_id == sk_id)
			var cd_left: int = int(u.get("cooldowns", {}).get(sk_id, 0))
			btn.text = "%s%s%s" % [str(sk["name"]), tag_extra, (" (CD:%d)" % cd_left) if cd_left > 0 else ""]
			btn.disabled = (cd_left > 0) or bool(u.get("has_acted", false)) or (_phase != "player_turn")
			btn.tooltip_text = str(sk.get("effect", ""))
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 32)
			btn.add_theme_font_size_override("font_size", 13)
			if is_sel:
				var sb_sel: StyleBoxFlat = StyleBoxFlat.new()
				sb_sel.bg_color = Color(0.14, 0.42, 0.25, 0.95) if is_ally_sk else Color(0.55, 0.16, 0.12, 0.95)
				sb_sel.border_color = Color(0.36, 0.88, 0.58, 1.0) if is_ally_sk else Color(0.90, 0.72, 0.36, 1.0)
				sb_sel.set_border_width_all(1)
				sb_sel.set_corner_radius_all(3)
				btn.add_theme_stylebox_override("normal", sb_sel)
			btn.pressed.connect(_on_skill_btn_pressed.bind(sk_id))
			btn.mouse_entered.connect(_on_skill_btn_hover.bind(sk_id))
			btn.mouse_exited.connect(_on_skill_btn_unhover)
			_skills_vbox.add_child(btn)

	var avail_slugs: int = _get_available_silver_slugs()
	_silver_slug_btn.visible = sys_ammo
	_silver_slug_btn.text = ("已装填 缚银破甲弹 (%d)" if _use_silver_slug else "缚银破甲弹 (%d发)") % avail_slugs
	_undo_move_btn.disabled = _move_backup.is_empty() or _phase != "player_turn"

	for ch2 in _log_vbox.get_children():
		ch2.queue_free()
	var max_show: int = mini(10, _logs.size())
	for i in range(max_show):
		var entry: Dictionary = _logs[i]
		var lbl: Label = Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.text = "[T%d] %s" % [int(entry["turn"]), str(entry["text"])]
		var kind: String = str(entry["kind"])
		if kind == "result":
			lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.35, 1.0))
		elif kind == "gimmick" or kind == "erosion":
			lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95, 1.0))
		elif kind == "enemy":
			lbl.add_theme_color_override("font_color", Color(0.92, 0.48, 0.45, 1.0))
		else:
			lbl.add_theme_color_override("font_color", Color(0.82, 0.80, 0.76, 1.0))
		_log_vbox.add_child(lbl)

	_update_forecast_label()


func _update_forecast_label() -> void:
	if _hovered_coord.x < 0:
		_forecast_lbl.text = "悬停格子或单位查看朝向加成、正面盾防与伤害/治疗预估。"
		return
	var tile: Dictionary = CombatRules.get_tile_at(_grid, _hovered_coord.x, _hovered_coord.y)
	if tile.is_empty():
		return
	var hovered_unit: Dictionary = _get_unit_at(_hovered_coord.x, _hovered_coord.y)
	var selected: Dictionary = _get_selected_unit()
	if not hovered_unit.is_empty() and not selected.is_empty() and _attackable_unit_uids.has(str(hovered_unit["uid"])):
		var sk: Dictionary = _get_selected_skill(selected)
		var fc: Dictionary = CombatRules.calculate_combat_damage(_grid, selected, hovered_unit, sk, _use_silver_slug, _turn, _enabled_systems)
		if bool(fc.get("is_heal", false)):
			_forecast_lbl.text = "医护预览 [%s]\n预计恢复：+%d 生命 (当前 HP %d/%d)" % [
				str(hovered_unit["name"]),
				int(fc.get("heal", 0)),
				int(hovered_unit["hp"]),
				int(hovered_unit["max_hp"]),
			]
			return
		var azh: String = "背面+30%暴击" if str(fc["hit_angle"]) == "back" else ("侧翼+15%绕盾" if str(fc["hit_angle"]) == "flank" else "正面")
		_forecast_lbl.text = "攻击预览 [%s] (%s)\n预计伤害：%d%s%s" % [
			str(hovered_unit["name"]),
			azh,
			int(fc["damage"]),
			" | 暴击" if bool(fc["is_crit"]) else "",
			" | 震碎圆盾" if bool(fc["shield_shattered"]) else "",
		]
		return

	var unit_desc: String = ""
	if not hovered_unit.is_empty():
		unit_desc = "\n单位：%s (HP %d/%d)" % [str(hovered_unit["name"]), int(hovered_unit["hp"]), int(hovered_unit["max_hp"])]
	var parts: PackedStringArray = ["(%d,%d) %s" % [_hovered_coord.x, _hovered_coord.y, str(tile["name"])]]
	if _enabled_systems.is_empty() or bool(_enabled_systems.get("cover", true)):
		parts.append("掩体 +%d" % int(tile.get("cover_def", 0)))
	if _enabled_systems.is_empty() or bool(_enabled_systems.get("elevation", true)):
		parts.append("海拔 +%d" % int(tile.get("elevation", 0)))
	parts.append("消耗 %d" % int(tile.get("move_cost", 1)))
	var exit_tag: String = " | [撤离口]" if str(tile.get("symbol", "")) == "E" else ""
	_forecast_lbl.text = "%s%s%s" % [" | ".join(parts), exit_tag, unit_desc]


func _on_skill_btn_pressed(skill_id: String) -> void:
	var unit: Dictionary = _get_selected_unit()
	if unit.is_empty():
		return
	var sk: Dictionary = _find_skill_on_unit(unit, skill_id)
	if sk.is_empty():
		return
	if CombatRules.is_self_buff_skill(sk):
		_overclock_silver_erosion(unit)
		return
	_selected_skill_id = "" if _selected_skill_id == skill_id else skill_id
	_recompute_selected_options()
	_refresh_sidebar()
	_redraw_all()


func _on_skill_btn_hover(skill_id: String) -> void:
	_hovered_skill_id = skill_id
	_recompute_selected_options()
	_highlight_layer.queue_redraw()


func _on_skill_btn_unhover() -> void:
	_hovered_skill_id = ""
	_recompute_selected_options()
	_highlight_layer.queue_redraw()


func _trigger_stage_dialogues(cond_key: String) -> void:
	var triggers: Array = _stage_script.get("mid_battle_dialogue", [])
	for trig in triggers:
		var tid: String = str(trig.get("trigger_id", ""))
		if _triggered_dialogues.has(tid):
			continue
		if _matches_dialogue_condition(str(trig.get("condition", "")), cond_key):
			_triggered_dialogues[tid] = true
			var lines: Array = trig.get("lines", [])
			if not lines.is_empty():
				for ln in lines:
					_dispatch_queue.append(ln)
				if not _dispatch_toast.visible:
					_show_current_dispatch()


func _show_current_dispatch() -> void:
	if _dispatch_idx >= _dispatch_queue.size():
		_dispatch_toast.visible = false
		return
	var ln: Dictionary = _dispatch_queue[_dispatch_idx]
	_dispatch_speaker_lbl.text = "战中传令 · " + str(ln.get("speaker_name", ""))
	_dispatch_text_lbl.text = str(ln.get("text", ""))
	_dispatch_portrait.texture = AssetLoader.load_portrait(str(ln.get("speaker_id", "")), "neutral")
	_dispatch_toast.visible = true


func _on_dispatch_next_pressed() -> void:
	_dispatch_idx += 1
	_show_current_dispatch()


func _matches_dialogue_condition(raw_cond: String, key: String) -> bool:
	if raw_cond.is_empty():
		return false
	if raw_cond == key:
		return true
	if key == "turn == 1":
		return raw_cond.contains("第1回合") or raw_cond.contains("第 1 回合")
	if key == "turn == 2":
		return raw_cond.contains("第2回合") or raw_cond.contains("第 2 回合")
	if key == "on_victory":
		return raw_cond.contains("胜利") or raw_cond.contains("全灭")
	if key == "on_barrel_detonated":
		return raw_cond.contains("引爆") or raw_cond.contains("油桶")
	if key.begins_with("on_skill_name:"):
		var sname: String = key.substr("on_skill_name:".length())
		return not sname.is_empty() and raw_cond.contains(sname)
	return false


func _redraw_all() -> void:
	_terrain_layer.queue_redraw()
	_highlight_layer.queue_redraw()
	_unit_layer.queue_redraw()
	_floating_fx_layer.queue_redraw()


func _on_draw_terrain() -> void:
	if _grid.is_empty():
		return
	var w: int = int(_grid["width"])
	var h: int = int(_grid["height"])
	var tiles: Array = _grid["tiles"]

	for y in range(h):
		for x in range(w):
			var tile: Dictionary = tiles[y][x]
			var px: float = float(x * TILE_W)
			var py: float = float(y * TILE_H)
			var rect: Rect2 = Rect2(px, py, float(TILE_W), float(TILE_H))
			var cat: String = str(tile["category"])

			if not _has_bg_tex and not _has_tileset:
				var fill_c: Color = _get_procedural_tile_color(tile)
				_terrain_layer.draw_rect(rect, fill_c, true)
				if not bool(tile["passable"]) and not bool(tile["destroyed"]):
					_terrain_layer.draw_rect(Rect2(px + 2.0, py + float(TILE_H) - 6.0, float(TILE_W) - 4.0, 6.0), fill_c.darkened(0.45), true)
				elif int(tile["elevation"]) > 0:
					_terrain_layer.draw_rect(Rect2(px + 2.0, py + float(TILE_H) - 5.0, float(TILE_W) - 4.0, 5.0), Color(0.18, 0.14, 0.10, 0.9), true)
				if cat == "deep_sand":
					_terrain_layer.draw_line(Vector2(px + 10.0, py + 20.0), Vector2(px + float(TILE_W) - 12.0, py + 23.0), Color(0.62, 0.49, 0.31, 0.42), 1.4)
					_terrain_layer.draw_line(Vector2(px + 14.0, py + 37.0), Vector2(px + float(TILE_W) - 10.0, py + 34.0), Color(0.58, 0.45, 0.28, 0.36), 1.2)
				elif cat == "water" or cat == "deep_water":
					_terrain_layer.draw_line(Vector2(px + 10.0, py + 22.0), Vector2(px + float(TILE_W) - 12.0, py + 22.0), Color(0.42, 0.62, 0.74, 0.45), 1.5)
					_terrain_layer.draw_line(Vector2(px + 16.0, py + 38.0), Vector2(px + float(TILE_W) - 8.0, py + 38.0), Color(0.42, 0.62, 0.74, 0.35), 1.2)
				elif cat == "barrel" and not bool(tile["destroyed"]):
					_terrain_layer.draw_circle(Vector2(px + float(TILE_W) * 0.5, py + float(TILE_H) * 0.5), 14.0, Color(0.55, 0.22, 0.14, 0.95))
					_terrain_layer.draw_arc(Vector2(px + float(TILE_W) * 0.5, py + float(TILE_H) * 0.5), 14.0, 0.0, TAU, 16, Color(0.88, 0.55, 0.18, 0.95), 2.0)

			# Low-contrast crisp tactical grid lines
			var grid_c: Color = Color(0.88, 0.82, 0.70, 0.18 if (_has_bg_tex or _has_tileset) else 0.26)
			_terrain_layer.draw_rect(rect, grid_c, false, 1.0)

			# Wall / Shed shadow outline (# / W)
			if cat == "wall" and not _has_tileset:
				_terrain_layer.draw_rect(Rect2(px + 1.0, py + 1.0, float(TILE_W) - 2.0, float(TILE_H) - 2.0), Color(0.03, 0.03, 0.04, 0.26), true)
				_terrain_layer.draw_rect(Rect2(px + 2.0, py + 2.0, float(TILE_W) - 4.0, float(TILE_H) - 4.0), Color(0.18, 0.18, 0.22, 0.42), false, 1.5)

			# Elevated tile (+1 / +2) gold corner badge
			var elev: int = int(tile.get("elevation", 0))
			if elev > 0 and (_enabled_systems.is_empty() or bool(_enabled_systems.get("elevation", true))):
				_terrain_layer.draw_rect(Rect2(px + 2.0, py + 2.0, float(TILE_W) - 4.0, float(TILE_H) - 4.0), Color(0.85, 0.68, 0.28, 0.36), false, 1.5)
				var badge_pos: Vector2 = Vector2(px + float(TILE_W) - 23.0, py + 14.0)
				_terrain_layer.draw_rect(Rect2(px + float(TILE_W) - 26.0, py + 2.0, 24.0, 15.0), Color(0.10, 0.08, 0.05, 0.78), true)
				_terrain_layer.draw_string(_ui_font(), badge_pos, "+%d" % elev, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.80, 0.34, 0.95))

			# Cover post (P) / Anvil (B) tactical shadow & icon
			var sym: String = str(tile.get("symbol", "."))
			if sym == "P" and not bool(tile["destroyed"]) and not _has_tileset:
				var pcx: float = px + float(TILE_W) * 0.5
				var pcy: float = py + float(TILE_H) * 0.54
				_terrain_layer.draw_circle(Vector2(pcx, pcy + 4.0), 12.0, Color(0.05, 0.04, 0.03, 0.42))
				_terrain_layer.draw_arc(Vector2(pcx, pcy), 11.0, 0.0, TAU, 16, Color(0.75, 0.58, 0.30, 0.78), 2.0)
				_terrain_layer.draw_string(_ui_font(), Vector2(px + 4.0, py + 13.0), "桩", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.88, 0.76, 0.52, 0.90))
			elif sym == "B" and not _has_tileset:
				var bcx: float = px + float(TILE_W) * 0.5
				var bcy: float = py + float(TILE_H) * 0.52
				_terrain_layer.draw_rect(Rect2(bcx - 11.0, bcy - 6.0, 22.0, 12.0), Color(0.22, 0.24, 0.28, 0.75), true)
				_terrain_layer.draw_rect(Rect2(bcx - 11.0, bcy - 6.0, 22.0, 12.0), Color(0.71, 0.54, 0.23, 0.85), false, 1.5)
				_terrain_layer.draw_string(_ui_font(), Vector2(px + 4.0, py + 13.0), "砧", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.90, 0.74, 0.40, 0.92))

			if bool(tile.get("on_fire", false)):
				var pulse: float = 0.28 + 0.12 * sin(_anim_time * 5.0 + float(x + y))
				_terrain_layer.draw_rect(Rect2(px + 3.0, py + 3.0, float(TILE_W) - 6.0, float(TILE_H) - 6.0), Color(0.95, 0.42, 0.12, pulse), true)

			if int(tile.get("smoke_turns", 0)) > 0:
				_terrain_layer.draw_circle(Vector2(px + float(TILE_W) * 0.5, py + float(TILE_H) * 0.5), 24.0, Color(0.72, 0.78, 0.85, 0.42))

	# Warm brazier breathing glows along perimeter corners (multi-ring soft falloff)
	var glow_pulse: float = 0.08 + 0.03 * sin(_anim_time * 2.4)
	var brazier_pts: Array = [
		Vector2(float(TILE_W) * 5.5, float(TILE_H) * 1.5),
		Vector2(float(TILE_W) * 5.5, float(h - 1.5) * float(TILE_H)),
		Vector2(float(w - 2.0) * float(TILE_W), float(TILE_H) * 2.0),
		Vector2(float(w - 2.0) * float(TILE_W), float(h - 2.0) * float(TILE_H)),
	]
	for bp in brazier_pts:
		for ring_i in range(5):
			var frac: float = 1.0 - float(ring_i) * 0.17
			var rad: float = 56.0 * frac
			var ring_a: float = glow_pulse * (0.35 + 0.20 * float(ring_i))
			_terrain_layer.draw_circle(bp, rad, Color(0.96, 0.66, 0.24, ring_a))


func _get_procedural_tile_color(tile: Dictionary) -> Color:
	if bool(tile.get("destroyed", false)):
		return Color(0.18, 0.16, 0.15, 1.0)
	match str(tile.get("category", "stone")):
		"sand":
			return Color(0.32, 0.26, 0.19, 1.0)
		"deep_sand":
			return Color(0.39, 0.30, 0.20, 1.0)
		"wood":
			return Color(0.24, 0.18, 0.13, 1.0)
		"water":
			return Color(0.12, 0.21, 0.26, 1.0)
		"deep_water":
			return Color(0.06, 0.10, 0.14, 1.0)
		"fire":
			return Color(0.35, 0.14, 0.10, 1.0)
		"gear":
			return Color(0.25, 0.20, 0.14, 1.0)
		"elevated":
			return Color(0.25, 0.28, 0.33, 1.0)
		"wall":
			return Color(0.09, 0.10, 0.13, 1.0)
		"barrel":
			return Color(0.30, 0.17, 0.13, 1.0)
		"obstacle":
			return Color(0.19, 0.17, 0.16, 1.0)
		_:
			return Color(0.16, 0.18, 0.22, 1.0)


func _on_draw_highlights() -> void:
	if _grid.is_empty():
		return

	# Reachable movement tiles (Steel Blue)
	for pos in _reachable_map.keys():
		var rx: float = float(pos.x * TILE_W)
		var ry: float = float(pos.y * TILE_H)
		_highlight_layer.draw_rect(Rect2(rx + 2.0, ry + 2.0, float(TILE_W) - 4.0, float(TILE_H) - 4.0), Color(0.23, 0.45, 0.62, 0.32), true)
		_highlight_layer.draw_rect(Rect2(rx + 2.0, ry + 2.0, float(TILE_W) - 4.0, float(TILE_H) - 4.0), Color(0.42, 0.70, 0.88, 0.72), false, 1.5)

	# Skill attack / ally heal range tiles
	var sel_u: Dictionary = _get_selected_unit()
	var prev_sk_id: String = _hovered_skill_id if not _hovered_skill_id.is_empty() else _selected_skill_id
	var prev_sk: Dictionary = _find_skill_on_unit(sel_u, prev_sk_id)
	var is_ally_hl: bool = str(prev_sk.get("target_type", "enemy")) == "ally"
	var rng_fill: Color = Color(0.18, 0.62, 0.36, 0.26) if is_ally_hl else Color(0.68, 0.18, 0.16, 0.24)
	var rng_border: Color = Color(0.36, 0.88, 0.58, 0.86) if is_ally_hl else Color(0.86, 0.30, 0.25, 0.70)
	for rpos in _range_tiles_preview:
		var ax: float = float(rpos.x * TILE_W)
		var ay: float = float(rpos.y * TILE_H)
		_highlight_layer.draw_rect(Rect2(ax + 4.0, ay + 4.0, float(TILE_W) - 8.0, float(TILE_H) - 8.0), rng_fill, true)
		_highlight_layer.draw_rect(Rect2(ax + 4.0, ay + 4.0, float(TILE_W) - 8.0, float(TILE_H) - 8.0), rng_border, false, 1.5)

	# Valid enemy / ally / destructible targets
	var pulse_a: float = 0.70 + 0.25 * sin(_anim_time * 4.5)
	var tgt_fill: Color = Color(0.18, 0.62, 0.36, 0.28) if is_ally_hl else Color(0.75, 0.18, 0.14, 0.28)
	var tgt_border: Color = Color(0.36, 0.88, 0.58, pulse_a) if is_ally_hl else Color(0.95, 0.34, 0.28, pulse_a)
	for u in _units:
		if bool(u["alive"]) and _attackable_unit_uids.has(str(u["uid"])):
			var ux: float = float(int(u["x"]) * TILE_W)
			var uy: float = float(int(u["y"]) * TILE_H)
			_highlight_layer.draw_rect(Rect2(ux + 2.0, uy + 2.0, float(TILE_W) - 4.0, float(TILE_H) - 4.0), tgt_fill, true)
			_highlight_layer.draw_rect(Rect2(ux + 2.0, uy + 2.0, float(TILE_W) - 4.0, float(TILE_H) - 4.0), tgt_border, false, 2.5)

	for tpos in _attackable_tile_keys.keys():
		var tx: float = float(tpos.x * TILE_W)
		var ty: float = float(tpos.y * TILE_H)
		_highlight_layer.draw_rect(Rect2(tx + 3.0, ty + 3.0, float(TILE_W) - 6.0, float(TILE_H) - 6.0), Color(0.90, 0.52, 0.18, pulse_a), false, 2.0)

	# Selected unit gold bracket
	var sel: Dictionary = _get_selected_unit()
	if not sel.is_empty():
		var sx: float = float(int(sel["x"]) * TILE_W)
		var sy: float = float(int(sel["y"]) * TILE_H)
		_highlight_layer.draw_rect(Rect2(sx + 1.0, sy + 1.0, float(TILE_W) - 2.0, float(TILE_H) - 2.0), Color(0.92, 0.74, 0.34, 0.95), false, 2.5)

	# Hovered tile cursor & movement path preview
	if _hovered_coord.x >= 0:
		var hx: float = float(_hovered_coord.x * TILE_W)
		var hy: float = float(_hovered_coord.y * TILE_H)
		_highlight_layer.draw_rect(Rect2(hx + 1.0, hy + 1.0, float(TILE_W) - 2.0, float(TILE_H) - 2.0), Color(0.95, 0.88, 0.72, 0.90), false, 2.0)
		if _reachable_map.has(_hovered_coord):
			var path: Array = CombatRules.reconstruct_path(_reachable_map, _hovered_coord)
			for i in range(1, path.size()):
				var p_prev: Vector2i = path[i - 1]
				var p_cur: Vector2i = path[i]
				var c1: Vector2 = Vector2((float(p_prev.x) + 0.5) * float(TILE_W), (float(p_prev.y) + 0.5) * float(TILE_H))
				var c2: Vector2 = Vector2((float(p_cur.x) + 0.5) * float(TILE_W), (float(p_cur.y) + 0.5) * float(TILE_H))
				_highlight_layer.draw_line(c1, c2, Color(0.55, 0.84, 0.98, 0.88), 3.0, true)


func _on_draw_units() -> void:
	if _units.is_empty():
		return

	var sorted_units: Array = []
	for u in _units:
		if bool(u.get("alive", false)):
			sorted_units.append(u)
	sorted_units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay: int = int(a["y"])
		var by: int = int(b["y"])
		if ay != by:
			return ay < by
		return int(a["x"]) < int(b["x"])
	)

	var sys_facing: bool = _enabled_systems.is_empty() or bool(_enabled_systems.get("facing", true))
	var sys_shield: bool = _enabled_systems.is_empty() or bool(_enabled_systems.get("shield", true))
	var sys_erosion: bool = _enabled_systems.is_empty() or bool(_enabled_systems.get("silver_erosion", true))

	for u in sorted_units:
		var ux: int = int(u["x"])
		var uy: int = int(u["y"])
		var uid_raw: String = str(u["id"])
		var faction: String = str(u["faction"])
		var cx: float = (float(ux) + 0.5) * float(TILE_W)
		var cy: float = (float(uy) + 0.5) * float(TILE_H)

		var faction_col: Color = Color(0.23, 0.43, 0.55, 1.0)
		if faction == "enemy":
			faction_col = Color(0.65, 0.20, 0.16, 1.0)
		elif faction == "npc":
			faction_col = Color(0.71, 0.54, 0.23, 1.0)

		var tex: Texture2D = _get_token_tex(uid_raw)
		var tint: Color = Color(1.0, 1.0, 1.0, 1.0)
		if faction == "player" and not bool(u["non_combatant"]) and bool(u["has_acted"]):
			tint = Color(0.66, 0.66, 0.70, 0.95)

		_unit_layer.draw_circle(Vector2(cx, cy + 3.0), 38.0, Color(0.03, 0.03, 0.04, 0.48))

		if tex != null:
			_unit_layer.draw_texture_rect(tex, Rect2(cx - 41.0, cy - 41.0, 82.0, 82.0), false, tint)
			_unit_layer.draw_arc(Vector2(cx, cy), 38.0, 0.0, TAU, 32, faction_col.lightened(0.22) * tint, 2.4)
		else:
			_unit_layer.draw_circle(Vector2(cx, cy), 36.0, Color(0.13, 0.14, 0.17, 0.96))
			_unit_layer.draw_circle(Vector2(cx, cy), 31.0, faction_col.darkened(0.28) * tint)
			_unit_layer.draw_arc(Vector2(cx, cy), 36.0, 0.0, TAU, 32, faction_col.lightened(0.25) * tint, 2.6)
			_unit_layer.draw_arc(Vector2(cx, cy), 31.0, 0.0, TAU, 28, Color(0.86, 0.72, 0.38, 0.65) * tint, 1.2)
			var short_lbl: String = str(u.get("short_label", str(u["name"]).left(2)))
			_unit_layer.draw_string(_ui_font(), Vector2(cx - 30.0, cy + 6.0), short_lbl, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 16, Color(0.96, 0.93, 0.86, 1.0) * tint)

		var facing: String = str(u.get("facing", "east"))
		var f_dir: Vector2 = Vector2(1.0, 0.0)
		var base_ang: float = 0.0
		if facing == "west":
			f_dir = Vector2(-1.0, 0.0)
			base_ang = PI
		elif facing == "north":
			f_dir = Vector2(0.0, -1.0)
			base_ang = -PI * 0.5
		elif facing == "south":
			f_dir = Vector2(0.0, 1.0)
			base_ang = PI * 0.5

		if sys_shield and int(u.get("shield_frontal_dr_pct", 0)) > 0:
			if not bool(u["shield_broken"]):
				_unit_layer.draw_arc(Vector2(cx, cy), 41.5, base_ang - 0.68, base_ang + 0.68, 16, Color(0.94, 0.80, 0.38, 0.96), 4.0)
			else:
				var bx: float = cx + 24.0
				var by: float = cy - 28.0
				_unit_layer.draw_line(Vector2(bx - 5.0, by - 5.0), Vector2(bx + 5.0, by + 5.0), Color(0.94, 0.24, 0.20, 0.96), 2.2)
				_unit_layer.draw_line(Vector2(bx + 5.0, by - 5.0), Vector2(bx - 5.0, by + 5.0), Color(0.94, 0.24, 0.20, 0.96), 2.2)

		if sys_facing:
			var tip: Vector2 = Vector2(cx, cy) + f_dir * 39.0
			var side_v: Vector2 = Vector2(-f_dir.y, f_dir.x)
			var tri: PackedVector2Array = PackedVector2Array([
				tip + f_dir * 7.0,
				tip - f_dir * 3.0 + side_v * 5.5,
				tip - f_dir * 3.0 - side_v * 5.5,
			])
			_unit_layer.draw_colored_polygon(tri, Color(0.96, 0.82, 0.38, 0.98))

		# Compact HP bar inside bottom of square cell
		var bar_w: float = 58.0
		var bar_h: float = 5.0
		var bar_x: float = cx - 29.0
		var bar_y: float = cy + 34.0

		_unit_layer.draw_rect(Rect2(bar_x - 1.0, bar_y - 1.0, bar_w + 2.0, bar_h + 2.0), Color(0.06, 0.05, 0.05, 0.92), true)
		var hp_ratio: float = clampf(float(u["hp"]) / maxf(1.0, float(u["max_hp"])), 0.0, 1.0)
		_unit_layer.draw_rect(Rect2(bar_x, bar_y, bar_w * hp_ratio, bar_h), faction_col.lightened(0.24), true)

		# Silver Erosion % pill only when enabled
		var epct: int = int(u.get("silver_erosion_pct", 0))
		if sys_erosion and epct > 0:
			var e_col: Color = Color(0.84, 0.88, 0.94, 0.95) if epct < 20 else (Color(0.96, 0.72, 0.28, 0.98) if epct < 80 else Color(0.95, 0.28, 0.24, 0.98))
			_unit_layer.draw_rect(Rect2(bar_x - 33.0, bar_y - 3.0, 29.0, 12.0), Color(0.08, 0.08, 0.09, 0.88), true)
			_unit_layer.draw_string(_ui_font(), Vector2(bar_x - 31.0, bar_y + 7.0), "%d%%" % epct, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, e_col)


func _on_draw_floating_fx() -> void:
	for item in _floating_fx:
		var alpha: float = clampf(float(item["life"]) / maxf(0.1, float(item["max_life"])), 0.0, 1.0)
		var col: Color = Color(item["color"])
		col.a = alpha
		_floating_fx_layer.draw_string(_ui_font(), Vector2(item["pos"]), str(item["text"]), HORIZONTAL_ALIGNMENT_CENTER, -1, 16, col)


func _ui_font() -> Font:
	var tf: Font = ThemeFactory.get_body_font()
	if tf != null:
		return tf
	var f: Font = get_theme_font("font")
	if f != null:
		return f
	return ThemeDB.fallback_font


func _spawn_floating_text(gx: int, gy: int, text: String, col: Color) -> void:
	_floating_fx.append({
		"pos": Vector2((float(gx) + 0.5) * float(TILE_W) - 24.0, float(gy) * float(TILE_H) - 8.0),
		"text": text,
		"color": col,
		"life": 1.35,
		"max_life": 1.35,
	})
	_floating_fx_layer.queue_redraw()


func _get_token_tex(unit_id: String) -> Texture2D:
	if _token_cache.has(unit_id):
		return _token_cache[unit_id]
	var tex: Texture2D = AssetLoader.load_unit_token(unit_id)
	_token_cache[unit_id] = tex
	return tex


func _get_selected_unit() -> Dictionary:
	if _selected_unit_uid.is_empty():
		return {}
	for u in _units:
		if str(u["uid"]) == _selected_unit_uid and bool(u["alive"]):
			return u
	return {}


func _get_selected_skill(unit: Dictionary) -> Dictionary:
	if _selected_skill_id.is_empty():
		return {}
	return _find_skill_on_unit(unit, _selected_skill_id)


func _find_skill_on_unit(unit: Dictionary, skill_id: String) -> Dictionary:
	if skill_id.is_empty():
		return {}
	for sk in unit.get("skills", []):
		if str(sk.get("skill_id", "")) == skill_id:
			return sk
	return {}


func _find_unit_by_uid(uid: String) -> Dictionary:
	for u in _units:
		if str(u["uid"]) == uid:
			return u
	return {}


func _get_unit_at(x: int, y: int) -> Dictionary:
	for u in _units:
		if bool(u["alive"]) and int(u["x"]) == x and int(u["y"]) == y:
			return u
	return {}


func _find_first_ready_player() -> Dictionary:
	for u in _units:
		if bool(u["alive"]) and str(u["faction"]) == "player" and not bool(u["non_combatant"]) and not bool(u["has_acted"]):
			return u
	for u2 in _units:
		if bool(u2["alive"]) and str(u2["faction"]) == "player" and not bool(u2["non_combatant"]):
			return u2
	return {}


func _count_living_faction(faction: String) -> int:
	var c: int = 0
	for u in _units:
		if bool(u["alive"]) and str(u["faction"]) == faction:
			c += 1
	return c


func _get_available_silver_slugs() -> int:
	if _state == null:
		return 0
	return maxi(0, _state.silver_bullets - _ammo_spent_battle)


func _add_log(kind: String, text: String) -> void:
	_logs.push_front({"turn": _turn, "kind": kind, "text": text})
	if _logs.size() > 40:
		_logs.resize(40)


func _facing_to_zh(facing: String) -> String:
	match facing:
		"east":
			return "东"
		"west":
			return "西"
		"north":
			return "北"
		"south":
			return "南"
	return "东"
