class_name EvidenceDrawer
extends Control

signal closed

const KEY_NUMBER_LABELS: Dictionary = {
	"warhorses_claimed_lost": "虚报阵亡挽马(匹)",
	"silver_marks_reimbursed": "核销军费(银马克)",
	"forage_stopped_days_prior": "提前停发精料(天)",
	"spice_price_silver_marks_per_ounce": "熏香单价(银马克/盎司)",
	"myrrh_to_frankincense_ratio": "没药与乳香配比",
	"helena_age": "海伦娜年龄",
	"actual_24_month_pension_silver_marks": "应领24月抚恤(银马克)",
	"monthly_rate_silver_marks": "月抚恤标准(银马克)",
	"months": "核算月数",
	"fake_settlement_silver_marks": "伪造削减额(银马克)",
	"forged_student_id": "冒填学号",
	"total_receipts": "假领条总数(张)",
	"knights_count": "涉及骑士(名)",
	"months_per_knight": "单人期数(月)",
	"red_thumbprints_count": "伪造红指印(枚)",
	"illiterate_households": "不识字遗属(户)",
	"duplicate_dead_thumbs_used": "复用死人拇指(枚)",
	"per_knight_total_silver_marks": "单名骑士总计(银马克)",
	"total_embezzled_silver_marks": "合计侵吞(银马克)",
	"inner_vault_80pct_silver_marks": "内库八成截留(银马克)",
	"outer_split_20pct_silver_marks": "外柜二成分润(银马克)",
	"coffins_count": "铅棺总口数",
	"gross_weight_jin": "重车毛重(斤)",
	"empty_wagons_tare_jin": "空车皮重(斤)",
	"net_coffins_weight_jin": "铅棺净重(斤)",
	"avg_weight_per_coffin_jin": "单棺均重(斤)",
	"extra_lead_mortar_per_coffin_jin": "每棺多灌生铅(斤)",
	"arthur_birthday_age": "受赠生辰年龄",
	"stop_time_later_vol6": "后卷停表时刻",
	"coffin_007_claw_marks": "007号内盖抓痕(道)",
	"coffin_031_bottom_hole_chi": "031号铅底破洞(尺)",
	"severed_thumbs_in_jar": "药酒罐断指(截)",
	"promissory_note_silver_marks": "缴获暗票(银马克)",
	"monthly_total_split": "月赃款总额(银马克)",
	"buck_cut": "巴克抽成(银马克)",
	"lucas_cut": "卢卡斯抽成(银马克)",
	"ian_saved_copper_pence": "小伊恩积蓄(铜便士)",
	"ian_saved_equivalent_marks": "折合银马克",
	"ian_saved_remainder_copper": "零余铜便士",
	"colin_neck_needle_holes": "科林后颈抽髓孔(处)",
	"leon_annual_rebate_silver_marks": "莱昂年防务回扣(银马克)",
	"knights_3yr_budget_silver_marks": "37人三年收容预算(银马克)",
	"fifty_fifty_share_silver_marks": "双方五五分账(银马克)",
	"northern_annual_runaway_knights": "北境年失控骑士(名)",
	"silver_needle_holes_thoracic": "胸椎抽髓孔(处)",
	"cargo_barrels": "走私原液桶数",
	"barrel_length_inches": "枪管长度(寸)",
	"silver_slugs_count": "独头弹存量(发)",
	"stiletto_length_chi": "放血刺剑长(尺)",
	"ancestor_execution_year": "先祖受刑圣历年",
	"imprisoned_veterans_count": "囚禁老兵(名)",
	"medici_bearer_drafts_count": "美第奇汇票(张)",
	"medici_laundered_silver_marks": "美第奇洗钱额(银马克)",
	"northern_subsidy_embezzled_silver_marks": "北邦协济吞没(银马克)",
	"attic_gold_crowns_paid": "阁楼买路(金王冠)",
	"attic_gold_crowns_returned": "退回金王冠",
	"northern_winter_pay_arrears": "北境冬饷欠款(银马克)",
	"northern_subsidy_and_pensions": "抚恤与协济黑账(银马克)",
	"south_medici_laundered": "南五邦洗钱额(银马克)",
	"total_black_ledger_silver_marks": "总黑账合拢(银马克)",
	"ssot_macro_annual_deficit_silver_marks": "帝国宏观年赤字(银马克)",
	"whistle_signal_pattern": "铜哨暗号",
	"chest_gold_crowns": "樟木箱金王冠",
	"chest_silver_marks": "樟木箱银马克",
	"total_equivalent_silver_marks": "折合总银马克",
	"target_recovery_silver_marks": "拟追缴目标(银马克)",
	"target_recovery_silver_jin": "拟追缴缚银(斤)"
}

var _built: bool = false
var _repo: DataRepo = null
var _state: GameState = null
var _selected_card_id: String = ""

var _status_lbl: Label = null
var _list_vbox: VBoxContainer = null
var _art_rect: TextureRect = null
var _art_plaque: PanelContainer = null
var _art_plaque_lbl: Label = null
var _detail_id_lbl: Label = null
var _detail_title_lbl: Label = null
var _detail_meta_lbl: Label = null
var _numbers_grid: GridContainer = null
var _summary_lbl: Label = null
var _forensic_lbl: Label = null
var _card_buttons: Dictionary = {}


func _init() -> void:
	_ensure_built()
	visible = false


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 40

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.035, 0.030, 0.028, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_drawer()
	)
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var modal: PanelContainer = PanelContainer.new()
	modal.custom_minimum_size = Vector2(1580, 900)
	modal.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.97, ThemeFactory.COLOR_BRASS))
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(modal)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14)
	modal.add_child(root_vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var h_title: Label = Label.new()
	h_title.text = "圣城审计司 · 红字证物档案袋 (EV-V1-01 ~ EV-V1-18)"
	h_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_title.add_theme_font_override("font", ThemeFactory.get_serif_font())
	h_title.add_theme_font_size_override("font_size", 24)
	h_title.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	header.add_child(h_title)

	_status_lbl = Label.new()
	_status_lbl.text = "已归档 18 / 18"
	_status_lbl.add_theme_font_size_override("font_size", 15)
	_status_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	header.add_child(_status_lbl)

	var close_btn: Button = Button.new()
	close_btn.text = "× 关闭卷宗"
	close_btn.custom_minimum_size = Vector2(130, 38)
	close_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(14, 6))
	close_btn.pressed.connect(close_drawer)
	header.add_child(close_btn)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = Color(0.71, 0.54, 0.23, 0.55)
	root_vbox.add_child(divider)

	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root_vbox.add_child(body)

	var list_scroll: ScrollContainer = ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(470, 0)
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(list_scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 8)
	list_scroll.add_child(_list_vbox)

	var detail_panel: PanelContainer = PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#161411"), Color(0.71, 0.54, 0.23, 0.45), 1, 4, 22, 18))
	body.add_child(detail_panel)

	var detail_scroll: ScrollContainer = ScrollContainer.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_child(detail_scroll)

	var detail_vbox: VBoxContainer = VBoxContainer.new()
	detail_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_vbox.add_theme_constant_override("separation", 18)
	detail_scroll.add_child(detail_vbox)

	var top_card_row: HBoxContainer = HBoxContainer.new()
	top_card_row.add_theme_constant_override("separation", 20)
	detail_vbox.add_child(top_card_row)

	var art_frame: PanelContainer = PanelContainer.new()
	art_frame.custom_minimum_size = Vector2(424, 320)
	art_frame.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#0E0C0A"), ThemeFactory.COLOR_BRASS, 1, 3, 4, 4))
	top_card_row.add_child(art_frame)

	_art_rect = TextureRect.new()
	_art_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_frame.add_child(_art_rect)

	_art_plaque = PanelContainer.new()
	_art_plaque.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_plaque.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#1A1612"), Color(0.56, 0.16, 0.12, 0.8), 1, 3, 18, 18))
	art_frame.add_child(_art_plaque)

	_art_plaque_lbl = Label.new()
	_art_plaque_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_art_plaque_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_art_plaque_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_art_plaque_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_art_plaque_lbl.add_theme_font_size_override("font_size", 19)
	_art_plaque_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	_art_plaque.add_child(_art_plaque_lbl)

	var meta_col: VBoxContainer = VBoxContainer.new()
	meta_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_col.add_theme_constant_override("separation", 10)
	top_card_row.add_child(meta_col)

	_detail_id_lbl = Label.new()
	_detail_id_lbl.add_theme_font_size_override("font_size", 14)
	_detail_id_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	meta_col.add_child(_detail_id_lbl)

	_detail_title_lbl = Label.new()
	_detail_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_detail_title_lbl.add_theme_font_size_override("font_size", 24)
	_detail_title_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	meta_col.add_child(_detail_title_lbl)

	_detail_meta_lbl = Label.new()
	_detail_meta_lbl.add_theme_font_size_override("font_size", 14)
	_detail_meta_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
	meta_col.add_child(_detail_meta_lbl)

	_numbers_grid = GridContainer.new()
	_numbers_grid.columns = 2
	_numbers_grid.add_theme_constant_override("h_separation", 16)
	_numbers_grid.add_theme_constant_override("v_separation", 8)
	meta_col.add_child(_numbers_grid)

	var sum_hdr: Label = Label.new()
	sum_hdr.text = "【卷宗案情实录】"
	sum_hdr.add_theme_font_override("font", ThemeFactory.get_bold_font())
	sum_hdr.add_theme_font_size_override("font_size", 16)
	sum_hdr.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	detail_vbox.add_child(sum_hdr)

	_summary_lbl = Label.new()
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_lbl.add_theme_font_size_override("font_size", 18)
	_summary_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	detail_vbox.add_child(_summary_lbl)

	var red_box: PanelContainer = PanelContainer.new()
	red_box.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color(0.24, 0.07, 0.06, 0.78), ThemeFactory.COLOR_WAX_RED_BRIGHT, 2, 4, 18, 14))
	detail_vbox.add_child(red_box)

	var red_vbox: VBoxContainer = VBoxContainer.new()
	red_vbox.add_theme_constant_override("separation", 6)
	red_box.add_child(red_vbox)

	var red_hdr: Label = Label.new()
	red_hdr.text = "【审计司红字批注】"
	red_hdr.add_theme_font_override("font", ThemeFactory.get_serif_font())
	red_hdr.add_theme_font_size_override("font_size", 17)
	red_hdr.add_theme_color_override("font_color", Color("#F3A699"))
	red_vbox.add_child(red_hdr)

	_forensic_lbl = Label.new()
	_forensic_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_forensic_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_forensic_lbl.add_theme_font_size_override("font_size", 18)
	_forensic_lbl.add_theme_color_override("font_color", Color("#FCE6DD"))
	red_vbox.add_child(_forensic_lbl)


func open(repo: DataRepo, state: GameState, initial_card_id: String = "") -> void:
	_ensure_built()
	_repo = repo
	_state = state
	_rebuild_list()

	var target_id: String = initial_card_id
	if target_id.is_empty() and _repo != null and _repo.cards.size() > 0:
		target_id = str((_repo.cards[0] as Dictionary).get("card_id", ""))
	if not target_id.is_empty():
		select_card(target_id)
	visible = true


func open_drawer(repo: DataRepo, state: GameState, initial_card_id: String = "") -> void:
	open(repo, state, initial_card_id)


func close_drawer() -> void:
	visible = false
	closed.emit()


func _rebuild_list() -> void:
	for child in _list_vbox.get_children():
		child.queue_free()
	_card_buttons.clear()

	if _repo == null:
		return

	var total: int = _repo.cards.size()
	var unlocked_cnt: int = 0
	for c in _repo.cards:
		if not (c is Dictionary):
			continue
		var cd: Dictionary = c as Dictionary
		var cid: String = str(cd.get("card_id", ""))
		var is_unlocked: bool = _state == null or _state.is_card_unlocked(cid)
		if is_unlocked:
			unlocked_cnt += 1

		var btn: Button = Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 62)
		var cat: String = str(cd.get("category", "卷宗"))
		var card_title: String = str(cd.get("title", cid))
		var mark_str: String = "已查验" if is_unlocked else "未解锁"
		btn.text = "%s · [%s] (%s)\n%s" % [cid, cat, mark_str, card_title]
		btn.clip_text = true
		btn.disabled = not is_unlocked
		btn.pressed.connect(func() -> void: select_card(cid))
		_list_vbox.add_child(btn)
		_card_buttons[cid] = btn

	if _state != null and _state.unlock_all_demo:
		_status_lbl.text = "试玩全档案开放 (%d / %d)" % [total, total]
	else:
		_status_lbl.text = "已解锁证物 %d / %d" % [unlocked_cnt, total]


func select_card(card_id: String) -> void:
	if _repo == null:
		return
	var cd: Dictionary = _repo.get_card(card_id)
	if cd.is_empty():
		return
	_selected_card_id = card_id

	for k in _card_buttons.keys():
		var b: Button = _card_buttons[k] as Button
		if k == card_id:
			b.add_theme_stylebox_override("normal", ThemeFactory.make_button_box(Color("#342A20"), ThemeFactory.COLOR_BRASS_BRIGHT, 2, 3, 12, 8))
		else:
			b.add_theme_stylebox_override("normal", ThemeFactory.make_button_box(Color("#201C18"), Color(0.71, 0.54, 0.23, 0.45), 1, 3, 12, 8))

	var tex: Texture2D = AssetLoader.load_card_art(card_id)
	if tex != null:
		_art_rect.texture = tex
		_art_rect.visible = true
		_art_plaque.visible = false
	else:
		_art_rect.texture = null
		_art_rect.visible = false
		_art_plaque.visible = true
		_art_plaque_lbl.text = "圣城审计档案封签\n\n%s\n[%s]\n解锁节点：%s" % [
			card_id,
			str(cd.get("category", "密档")),
			str(cd.get("unlock_node", ""))
		]

	_detail_id_lbl.text = "%s  |  %s" % [card_id, str(cd.get("category", "证物"))]
	_detail_title_lbl.text = str(cd.get("title", ""))
	_detail_meta_lbl.text = "关联节点：%s   ·   原著第 %s 章" % [
		str(cd.get("unlock_node", "")),
		str(cd.get("source_chapter", ""))
	]

	for child in _numbers_grid.get_children():
		child.queue_free()

	var key_nums: Variant = cd.get("key_numbers", {})
	if key_nums is Dictionary:
		var kd: Dictionary = key_nums as Dictionary
		for raw_key in kd.keys():
			var label_zh: String = str(KEY_NUMBER_LABELS.get(raw_key, raw_key))
			var val_str: String = str(kd[raw_key])
			var cell: PanelContainer = PanelContainer.new()
			cell.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#1F1B17"), Color(0.71, 0.54, 0.23, 0.35), 1, 3, 10, 6))
			_numbers_grid.add_child(cell)
			var cell_vbox: VBoxContainer = VBoxContainer.new()
			cell_vbox.add_theme_constant_override("separation", 2)
			cell.add_child(cell_vbox)
			var k_lbl: Label = Label.new()
			k_lbl.text = label_zh
			k_lbl.add_theme_font_size_override("font_size", 12)
			k_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
			cell_vbox.add_child(k_lbl)
			var v_lbl: Label = Label.new()
			v_lbl.text = val_str
			v_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
			v_lbl.add_theme_font_size_override("font_size", 15)
			v_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
			cell_vbox.add_child(v_lbl)

	_summary_lbl.text = str(cd.get("summary", ""))
	_forensic_lbl.text = str(cd.get("forensic_conclusion", ""))


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close_drawer()
