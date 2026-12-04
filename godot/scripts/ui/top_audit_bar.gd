class_name TopAuditBar
extends PanelContainer

signal back_to_overwatch
signal open_evidence
signal toggle_unlock_all

var _built: bool = false
var _back_btn: Button = null
var _title_lbl: Label = null
var _subtitle_lbl: Label = null
var _purse_lbl: Label = null
var _ammo_lbl: Label = null
var _erosion_lbl: Label = null
var _unlock_btn: Button = null
var _evidence_btn: Button = null


func _init() -> void:
	_ensure_built()


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 56)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bar_sb: StyleBoxFlat = ThemeFactory.make_panel_box(
		Color(0.075, 0.070, 0.066, 0.96),
		Color(0.71, 0.54, 0.23, 0.72),
		0,
		0,
		18,
		8
	)
	bar_sb.border_width_bottom = 1
	add_theme_stylebox_override("panel", bar_sb)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_theme_constant_override("separation", 12)
	add_child(hbox)

	_back_btn = Button.new()
	_back_btn.text = "← 返回索伦沙盘"
	_back_btn.custom_minimum_size = Vector2(154, 36)
	_back_btn.add_theme_stylebox_override("normal", ThemeFactory.make_button_box(Color("#25201B"), ThemeFactory.COLOR_BRASS, 1, 3, 12, 5))
	_back_btn.add_theme_stylebox_override("hover", ThemeFactory.make_button_box(Color("#382F25"), ThemeFactory.COLOR_BRASS_BRIGHT, 1, 3, 12, 5))
	_back_btn.pressed.connect(func() -> void: back_to_overwatch.emit())
	hbox.add_child(_back_btn)

	_title_lbl = Label.new()
	_title_lbl.text = "焚银 · 圣城审计台账"
	_title_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_title_lbl.add_theme_font_size_override("font_size", 21)
	_title_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	hbox.add_child(_title_lbl)

	var sep: ColorRect = ColorRect.new()
	sep.color = Color(0.71, 0.54, 0.23, 0.45)
	sep.custom_minimum_size = Vector2(1, 24)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(sep)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.text = "第一卷《灰塔与腐骨》"
	_subtitle_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtitle_lbl.clip_text = true
	_subtitle_lbl.add_theme_font_override("font", ThemeFactory.get_body_font())
	_subtitle_lbl.add_theme_font_size_override("font_size", 15)
	_subtitle_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	hbox.add_child(_subtitle_lbl)

	_purse_lbl = _make_pill_label("现钱: 13 铜便士", ThemeFactory.COLOR_BRASS_BRIGHT, hbox)
	_ammo_lbl = _make_pill_label("军费配额: 0 点", Color("#CBD5E1"), hbox)
	_erosion_lbl = _make_pill_label("加尔文银蚀: 18%", Color("#D6C6AA"), hbox)

	_unlock_btn = Button.new()
	_unlock_btn.text = "试玩全开: 关"
	_unlock_btn.custom_minimum_size = Vector2(126, 36)
	_unlock_btn.pressed.connect(func() -> void: toggle_unlock_all.emit())
	hbox.add_child(_unlock_btn)

	_evidence_btn = Button.new()
	_evidence_btn.text = "红字证物卷宗 (0/18)"
	_evidence_btn.custom_minimum_size = Vector2(176, 36)
	_evidence_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(14, 5))
	_evidence_btn.add_theme_stylebox_override("hover", ThemeFactory.make_button_box(ThemeFactory.COLOR_WAX_RED_BRIGHT, ThemeFactory.COLOR_BRASS_BRIGHT, 1, 3, 14, 5))
	_evidence_btn.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	_evidence_btn.pressed.connect(func() -> void: open_evidence.emit())
	hbox.add_child(_evidence_btn)


func _make_pill_label(initial_text: String, text_col: Color, parent_box: HBoxContainer) -> Label:
	var pill: PanelContainer = PanelContainer.new()
	pill.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#1A1714"), Color(0.71, 0.54, 0.23, 0.45), 1, 3, 10, 4))
	parent_box.add_child(pill)
	var lbl: Label = Label.new()
	lbl.text = initial_text
	lbl.add_theme_font_override("font", ThemeFactory.get_body_font())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", text_col)
	pill.add_child(lbl)
	return lbl


func refresh(repo: DataRepo, state: GameState, subtitle: String, show_back: bool) -> void:
	_ensure_built()
	_back_btn.visible = show_back
	_subtitle_lbl.text = subtitle if not subtitle.is_empty() else "第一卷《灰塔与腐骨》 · 圣历 792 年秋"

	if state != null:
		var is_slice: bool = repo != null and bool(repo.manifest.get("playable_slice_only", false)) and not state.unlock_all_demo
		var b: Dictionary = state.breakdown_coppers()
		if int(b["crowns"]) > 0:
			_purse_lbl.text = "现银: %d 金 %d 银 %d 铜" % [int(b["crowns"]), int(b["marks"]), int(b["pennies"])]
		elif int(b["marks"]) > 0:
			_purse_lbl.text = "现钱: %d 铜便士（%d 银 %d 铜）" % [state.purse_coppers, int(b["marks"]), int(b["pennies"])]
		else:
			_purse_lbl.text = "现钱: %d 铜便士" % state.purse_coppers

		if is_slice:
			_ammo_lbl.text = "军费配额: %d 点" % state.silver_quota
			_erosion_lbl.get_parent().visible = false
			_unlock_btn.visible = false
		else:
			_ammo_lbl.text = "缚银弹: %d 发  |  配额: %d" % [state.silver_bullets, state.silver_quota]
			_erosion_lbl.get_parent().visible = true
			_unlock_btn.visible = true
		var calvin_ero: int = state.get_erosion("calvin_claudius", 18)
		_erosion_lbl.text = "加尔文银蚀: %d%%" % calvin_ero
		if calvin_ero >= 85:
			_erosion_lbl.add_theme_color_override("font_color", Color("#E86A5A"))
		elif calvin_ero >= 50:
			_erosion_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
		else:
			_erosion_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
		_unlock_btn.text = "试玩全开: 开" if state.unlock_all_demo else "试玩全开: 关"
		var total_cards: int = 2 if is_slice else (repo.cards.size() if repo != null and repo.cards.size() > 0 else 18)
		var unlocked_cnt: int = total_cards if state.unlock_all_demo else state.unlocked_cards.size()
		_evidence_btn.text = "红字证物卷宗 (%d/%d)" % [unlocked_cnt, total_cards]
