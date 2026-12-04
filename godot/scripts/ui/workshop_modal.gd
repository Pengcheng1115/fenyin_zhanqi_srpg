class_name WorkshopModal
extends Control

signal workshop_finished(node_id: String, next_node_id: String)
signal back_to_overwatch
signal state_changed

var _built: bool = false
var _repo: DataRepo = null
var _state: GameState = null
var _meta: Dictionary = {}
var _node_id: String = ""
var _next_node_id: String = ""
var _logs: Array[String] = []

var _title_lbl: Label = null
var _sub_lbl: Label = null
var _complete_btn: Button = null
var _feedback_panel: PanelContainer = null
var _feedback_lbl: Label = null
var _l_hdr: Label = null
var _r_hdr: Label = null
var _act_hdr: Label = null
var _btn_row: HBoxContainer = null
var _purse_lbl: Label = null
var _ammo_lbl: Label = null
var _actions_vbox: VBoxContainer = null
var _party_vbox: VBoxContainer = null
var _log_vbox: VBoxContainer = null


func _init() -> void:
	_ensure_built()


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg_tex: TextureRect = TextureRect.new()
	bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_tex.texture = AssetLoader.load_bg("east_wing_shed3")
	bg_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_tex)

	var veil: ColorRect = ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.05, 0.046, 0.042, 0.84)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 0.0
	add_child(center)

	var outer_panel: PanelContainer = PanelContainer.new()
	outer_panel.custom_minimum_size = Vector2(1540, 880)
	outer_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.95, ThemeFactory.COLOR_BRASS))
	center.add_child(outer_panel)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14)
	outer_panel.add_child(root_vbox)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	root_vbox.add_child(hdr)

	var title_col: VBoxContainer = VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 3)
	hdr.add_child(title_col)

	_title_lbl = Label.new()
	_title_lbl.text = "幕间工坊与账房：修械整备"
	_title_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	title_col.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "W1-01 · 军械调校与现银盘存"
	_sub_lbl.add_theme_font_size_override("font_size", 14)
	_sub_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	title_col.add_child(_sub_lbl)

	var back_btn: Button = Button.new()
	back_btn.text = "← 返回沙盘"
	back_btn.custom_minimum_size = Vector2(130, 40)
	back_btn.pressed.connect(func() -> void: back_to_overwatch.emit())
	hdr.add_child(back_btn)

	_complete_btn = Button.new()
	_complete_btn.text = "完成整备 · 进入下一幕 →"
	_complete_btn.custom_minimum_size = Vector2(230, 40)
	_complete_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(16, 6))
	_complete_btn.pressed.connect(_on_complete_pressed)
	hdr.add_child(_complete_btn)

	_feedback_panel = PanelContainer.new()
	_feedback_panel.visible = false
	_feedback_panel.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#262018"), ThemeFactory.COLOR_BRASS_BRIGHT, 1, 3, 14, 8))
	root_vbox.add_child(_feedback_panel)

	_feedback_lbl = Label.new()
	_feedback_lbl.add_theme_font_size_override("font_size", 15)
	_feedback_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	_feedback_panel.add_child(_feedback_lbl)

	var cols: HBoxContainer = HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	root_vbox.add_child(cols)

	var left_card: PanelContainer = PanelContainer.new()
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#181512"), Color(0.71, 0.54, 0.23, 0.45), 1, 4, 18, 16))
	cols.add_child(left_card)

	var left_vbox: VBoxContainer = VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 14)
	left_card.add_child(left_vbox)

	_l_hdr = Label.new()
	_l_hdr.text = "军械铸造与账房现银盘点"
	_l_hdr.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_l_hdr.add_theme_font_size_override("font_size", 19)
	_l_hdr.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	left_vbox.add_child(_l_hdr)

	var stats_box: PanelContainer = PanelContainer.new()
	stats_box.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#12100E"), Color(0.71, 0.54, 0.23, 0.38), 1, 3, 14, 12))
	left_vbox.add_child(stats_box)

	var stats_vbox: VBoxContainer = VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 6)
	stats_box.add_child(stats_vbox)

	_purse_lbl = Label.new()
	_purse_lbl.text = "可用现银: 9 金王冠 · 12 银马克 · 0 铜便士"
	_purse_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_purse_lbl.add_theme_font_size_override("font_size", 18)
	_purse_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	stats_vbox.add_child(_purse_lbl)

	_ammo_lbl = Label.new()
	_ammo_lbl.text = "缚银破甲独头弹库存: 6 发"
	_ammo_lbl.add_theme_font_size_override("font_size", 15)
	_ammo_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	stats_vbox.add_child(_ammo_lbl)

	_btn_row = HBoxContainer.new()
	_btn_row.add_theme_constant_override("separation", 12)
	left_vbox.add_child(_btn_row)

	var forge_btn: Button = Button.new()
	forge_btn.text = "熔铸 1 银马克 -> +2 缚银破甲弹 (-12 铜便士)"
	forge_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	forge_btn.custom_minimum_size = Vector2(0, 48)
	forge_btn.add_theme_stylebox_override("normal", ThemeFactory.make_button_box(Color("#29221A"), ThemeFactory.COLOR_BRASS, 1, 3, 12, 8))
	forge_btn.pressed.connect(_on_forge_bullets)
	_btn_row.add_child(forge_btn)

	var stipend_btn: Button = Button.new()
	stipend_btn.text = "试玩账房临时拨款 (+5 银马克)"
	stipend_btn.custom_minimum_size = Vector2(240, 48)
	stipend_btn.pressed.connect(_on_grant_stipend)
	_btn_row.add_child(stipend_btn)

	_act_hdr = Label.new()
	_act_hdr.text = "【本幕工坊整备事项】"
	_act_hdr.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_act_hdr.add_theme_font_size_override("font_size", 16)
	_act_hdr.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	left_vbox.add_child(_act_hdr)

	var act_scroll: ScrollContainer = ScrollContainer.new()
	act_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vbox.add_child(act_scroll)

	_actions_vbox = VBoxContainer.new()
	_actions_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions_vbox.add_theme_constant_override("separation", 8)
	act_scroll.add_child(_actions_vbox)

	var right_card: PanelContainer = PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#181512"), Color(0.71, 0.54, 0.23, 0.45), 1, 4, 18, 16))
	cols.add_child(right_card)

	var right_vbox: VBoxContainer = VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 12)
	right_card.add_child(right_vbox)

	_r_hdr = Label.new()
	_r_hdr.text = "小队银蚀警戒与圣血调拨台账"
	_r_hdr.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_r_hdr.add_theme_font_size_override("font_size", 19)
	_r_hdr.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	right_vbox.add_child(_r_hdr)

	var party_scroll: ScrollContainer = ScrollContainer.new()
	party_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(party_scroll)

	_party_vbox = VBoxContainer.new()
	_party_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_party_vbox.add_theme_constant_override("separation", 10)
	party_scroll.add_child(_party_vbox)

	var log_hdr: Label = Label.new()
	log_hdr.text = "工坊流水记录"
	log_hdr.add_theme_font_size_override("font_size", 14)
	log_hdr.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
	right_vbox.add_child(log_hdr)

	var log_panel: PanelContainer = PanelContainer.new()
	log_panel.custom_minimum_size = Vector2(0, 120)
	log_panel.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#100E0C"), Color(0.71, 0.54, 0.23, 0.30), 1, 3, 10, 8))
	right_vbox.add_child(log_panel)

	var log_scroll: ScrollContainer = ScrollContainer.new()
	log_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	log_panel.add_child(log_scroll)

	_log_vbox = VBoxContainer.new()
	_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_vbox.add_theme_constant_override("separation", 4)
	log_scroll.add_child(_log_vbox)


func _is_slice_workshop() -> bool:
	return _repo != null and bool(_repo.manifest.get("playable_slice_only", false)) and (_state == null or not _state.unlock_all_demo)


func purchase_upgrade_by_id(upgrade_id: String) -> bool:
	if _state == null:
		return false
	for item in _meta.get("workshop_upgrades", []):
		if item is Dictionary and str(item.get("upgrade_id", "")) == upgrade_id:
			var cost: int = int(item.get("cost_quota", 1))
			if _state.spend_silver_quota(upgrade_id, cost):
				_show_feedback("已完成初阶改械【%s】（消耗 %d 点配额 · 随身现钱维持 %d 铜便士）。" % [str(item.get("name", upgrade_id)), cost, _state.purse_coppers])
				return true
			return false
	return false


func start_workshop(node_id: String, repo: DataRepo, state: GameState) -> void:
	_ensure_built()
	_repo = repo
	_state = state
	_node_id = node_id
	_feedback_panel.visible = false

	var meta: Dictionary = _repo.get_node_meta(node_id) if _repo != null else {}
	_meta = meta
	_title_lbl.text = str(meta.get("title", "幕间工坊与账房"))

	var slice_mode: bool = _is_slice_workshop()
	if _btn_row != null:
		_btn_row.visible = not slice_mode

	if slice_mode:
		_next_node_id = ""
		if _state != null:
			var target_copper: int = int(meta.get("purse_copper", 38))
			if _state.purse_coppers < target_copper:
				_state.purse_coppers = target_copper
			if _state.silver_quota == 0 and _state.purchased_upgrades.is_empty():
				_state.add_silver_quota(int(meta.get("silver_quota_grant", 2)))
		_sub_lbl.text = "%s · 赌金核销复盘与初阶军械改制" % node_id
		_complete_btn.text = "完成试玩整备 · 返回索伦沙盘"
	else:
		_next_node_id = str(meta.get("next_node_id", ""))
		_sub_lbl.text = "%s · 幕间整备与银弹熔铸" % node_id
		_complete_btn.text = "完成整备 · 前往 %s →" % _next_node_id if not _next_node_id.is_empty() else "完成整备 →"

	if _state != null:
		_state.current_node_id = node_id

	_refresh_dynamic()
	state_changed.emit()


func _refresh_dynamic() -> void:
	for child in _actions_vbox.get_children():
		child.queue_free()
	for child in _party_vbox.get_children():
		child.queue_free()

	if _is_slice_workshop():
		if _l_hdr != null:
			_l_hdr.text = "个人账本盘存与军费配额改械"
		if _act_hdr != null:
			_act_hdr.text = "【账目核销与初阶改械工单】"
		if _r_hdr != null:
			_r_hdr.text = "东翼三号木棚 · 甲组同窗驻地交谈"
		var cur_copper: int = _state.purse_coppers if _state != null else 38
		var cur_quota: int = _state.silver_quota if _state != null else 0
		var done_upgs: int = _state.purchased_upgrades.size() if _state != null else 0
		var upgs: Array = _meta.get("workshop_upgrades", [])
		_purse_lbl.text = "随身现钱: %d 铜便士（演习耗材已由两院公账核销）" % cur_copper
		_ammo_lbl.text = "可用军费配额: %d 点  ·  已改械: %d / %d 项" % [cur_quota, done_upgs, upgs.size()]

		for line_item in _meta.get("ledger_summary", []):
			var lbox: PanelContainer = PanelContainer.new()
			lbox.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#1D1914"), Color(0.71, 0.54, 0.23, 0.30), 1, 3, 12, 8))
			_actions_vbox.add_child(lbox)
			var ll: Label = Label.new()
			ll.text = "• " + str(line_item)
			ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ll.add_theme_font_size_override("font_size", 14)
			ll.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
			lbox.add_child(ll)

		for upg in upgs:
			if not (upg is Dictionary):
				continue
			var uid: String = str(upg.get("upgrade_id", ""))
			var cost: int = int(upg.get("cost_quota", 1))
			var bought: bool = _state != null and bool(_state.purchased_upgrades.get(uid, false))
			var ucard: PanelContainer = PanelContainer.new()
			ucard.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#221D16"), ThemeFactory.COLOR_BRASS if not bought else Color(0.24, 0.55, 0.36, 0.75), 1, 3, 14, 10))
			_actions_vbox.add_child(ucard)
			var uv: VBoxContainer = VBoxContainer.new()
			uv.add_theme_constant_override("separation", 6)
			ucard.add_child(uv)
			var uh: HBoxContainer = HBoxContainer.new()
			uv.add_child(uh)
			var uname: Label = Label.new()
			uname.text = str(upg.get("name", uid))
			uname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			uname.add_theme_font_override("font", ThemeFactory.get_bold_font())
			uname.add_theme_font_size_override("font_size", 16)
			uname.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
			uh.add_child(uname)
			var utgt: Label = Label.new()
			utgt.text = "适用：" + str(upg.get("target", ""))
			utgt.add_theme_font_size_override("font_size", 13)
			utgt.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
			uh.add_child(utgt)
			var ueff: Label = Label.new()
			ueff.text = str(upg.get("effect", ""))
			ueff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ueff.add_theme_font_size_override("font_size", 14)
			ueff.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
			uv.add_child(ueff)
			var ubtn: Button = Button.new()
			ubtn.text = "✓ 已完成改械" if bought else ("消耗 %d 点配额解锁" % cost)
			ubtn.disabled = bought or (_state == null or _state.silver_quota < cost)
			ubtn.custom_minimum_size = Vector2(0, 34)
			ubtn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(12, 4) if not bought else ThemeFactory.make_button_box(Color("#1A2B21"), Color("#3C8858"), 1, 3, 12, 4))
			ubtn.pressed.connect(func() -> void: purchase_upgrade_by_id(uid))
			uv.add_child(ubtn)

		for dlg in _meta.get("camp_dialogues", []):
			if not (dlg is Dictionary):
				continue
			var dcard: PanelContainer = PanelContainer.new()
			dcard.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#161310"), Color(0.71, 0.54, 0.23, 0.34), 1, 3, 12, 10))
			_party_vbox.add_child(dcard)
			var dv: VBoxContainer = VBoxContainer.new()
			dv.add_theme_constant_override("separation", 4)
			dcard.add_child(dv)
			var spk: Label = Label.new()
			spk.text = str(dlg.get("speaker", ""))
			spk.add_theme_font_override("font", ThemeFactory.get_bold_font())
			spk.add_theme_font_size_override("font_size", 15)
			spk.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
			dv.add_child(spk)
			var dtxt: Label = Label.new()
			dtxt.text = str(dlg.get("text", ""))
			dtxt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			dtxt.add_theme_font_size_override("font_size", 14)
			dtxt.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
			dv.add_child(dtxt)
	else:
		if _l_hdr != null:
			_l_hdr.text = "军械铸造与账房现银盘点"
		if _act_hdr != null:
			_act_hdr.text = "【本幕工坊整备事项】"
		if _r_hdr != null:
			_r_hdr.text = "小队银蚀警戒与圣血调拨台账"
		if _state != null:
			_purse_lbl.text = "可用现银: %s" % _state.format_purse()
			_ammo_lbl.text = "缚银破甲独头弹库存: %d 发" % _state.silver_bullets

		for act in _meta.get("workshop_actions", []):
			var item_box: PanelContainer = PanelContainer.new()
			item_box.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#201C17"), Color(0.71, 0.54, 0.23, 0.35), 1, 3, 12, 8))
			_actions_vbox.add_child(item_box)
			var lbl: Label = Label.new()
			lbl.text = "• " + str(act)
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.add_theme_font_size_override("font_size", 15)
			lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
			item_box.add_child(lbl)

		var party_ids: Array[String] = ["roland_wynne", "calvin_claudius", "arthur_leonhardt", "old_balder"]
		for cid in party_ids:
			var prof: Dictionary = _repo.get_character(cid) if _repo != null else {}
			var name_zh: String = str(prof.get("name_zh", cid))
			var role_str: String = str(prof.get("silver_seal_tier", ""))
			var fallback_ero: int = int(prof.get("initial_silver_erosion_pct", 0))
			var ero: int = _state.get_erosion(cid, fallback_ero) if _state != null else fallback_ero

			var card: PanelContainer = PanelContainer.new()
			card.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#13110E"), Color(0.71, 0.54, 0.23, 0.35), 1, 3, 12, 10))
			_party_vbox.add_child(card)

			var cv: VBoxContainer = VBoxContainer.new()
			cv.add_theme_constant_override("separation", 6)
			card.add_child(cv)

			var top_r: HBoxContainer = HBoxContainer.new()
			cv.add_child(top_r)

			var n_lbl: Label = Label.new()
			n_lbl.text = "%s  (%s)" % [name_zh, role_str]
			n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
			n_lbl.add_theme_font_size_override("font_size", 15)
			n_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
			top_r.add_child(n_lbl)

			var pct_lbl: Label = Label.new()
			pct_lbl.text = "%d%%" % ero
			pct_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
			pct_lbl.add_theme_font_size_override("font_size", 16)
			if ero >= 85:
				pct_lbl.add_theme_color_override("font_color", Color("#E86A5A"))
			elif ero >= 50:
				pct_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
			else:
				pct_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
			top_r.add_child(pct_lbl)

			var pb: ProgressBar = ProgressBar.new()
			pb.min_value = 0.0
			pb.max_value = 100.0
			pb.value = float(ero)
			pb.custom_minimum_size = Vector2(0, 10)
			pb.show_percentage = false
			cv.add_child(pb)

			if cid == "roland_wynne":
				var note: Label = Label.new()
				note.text = "逆银骨髓体质：零孢子免疫，银蚀永久锁死 0%"
				note.add_theme_font_size_override("font_size", 12)
				note.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
				cv.add_child(note)
			elif ero >= 100:
				var warn: Label = Label.new()
				warn.text = "已达 100% 死亡线，禁止继续注射圣血"
				warn.add_theme_font_size_override("font_size", 12)
				warn.add_theme_color_override("font_color", Color("#E86A5A"))
				cv.add_child(warn)
			else:
				var blood_btn: Button = Button.new()
				blood_btn.text = "调拨三等圣血强化 (50 银马克 · 不可逆 +10%% 银蚀)"
				blood_btn.custom_minimum_size = Vector2(0, 32)
				blood_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(10, 4))
				blood_btn.pressed.connect(func() -> void: _on_administer_blood(cid, name_zh))
				cv.add_child(blood_btn)

	for child in _log_vbox.get_children():
		child.queue_free()
	for entry in _logs:
		var l: Label = Label.new()
		l.text = entry
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
		_log_vbox.add_child(l)


func _show_feedback(msg: String) -> void:
	_feedback_lbl.text = msg
	_feedback_panel.visible = true
	_logs.push_front(msg)
	if _logs.size() > 16:
		_logs.resize(16)
	_refresh_dynamic()
	state_changed.emit()


func _on_forge_bullets() -> void:
	if _state == null:
		return
	if _state.purse_coppers < 12:
		_show_feedback("现银不足 1 银马克（12 铜便士），无法熔铸缚银破甲弹。")
		return
	_state.purse_coppers -= 12
	_state.silver_bullets += 2
	_show_feedback("已熔化 1 枚银马克（20克纯银），铸成 2 发十字刻痕缚银破甲弹。")


func _on_grant_stipend() -> void:
	if _state == null:
		return
	_state.purse_coppers += 60
	_show_feedback("账房临时拨付差旅试玩款 5 银马克（60 铜便士）。")


func _on_administer_blood(cid: String, name_zh: String) -> void:
	if _state == null:
		return
	var cost_coppers: int = 50 * 12
	if _state.purse_coppers < cost_coppers:
		_show_feedback("现银不足 50 银马克（600 铜便士），无法调拨三等圣血。")
		return
	_state.purse_coppers -= cost_coppers
	_state.add_erosion(cid, 10)
	_show_feedback("已为 %s 调拨三等圣血强化，银蚀度不可逆上升至 %d%%。" % [name_zh, _state.get_erosion(cid, 0)])


func _on_complete_pressed() -> void:
	if _state != null:
		_state.complete_node(_node_id)
	workshop_finished.emit(_node_id, _next_node_id)
