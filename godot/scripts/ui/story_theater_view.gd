class_name StoryTheaterView
extends Control

signal node_finished(node_id: String, next_node_id: String)
signal back_to_overwatch
signal open_evidence(card_id: String)

const VARIANT_LABELS: Dictionary = {
	"cold_glasses": "平光镜 · 冷峻审视",
	"flat_glasses": "平静 · 账算神态",
	"examining_corpse": "验尸 · 持骨探针",
	"examining_clue": "牛角镜 · 细察证物",
	"calculating": "心算 · 毫厘不差",
	"deadpan_tired": "倦容 · 压抑克制",
	"deadpan_cold": "冷漠 · 掩锋",
	"alert_window": "警觉 · 窥窗",
	"shocked_still": "屏息凝滞",
	"surprised_still": "微怔收敛",
	"worried_eyebrow": "焦灼 · 秃半截眉",
	"grinning_soot": "沾灰兴奋 · 炫耀器械",
	"confused_nerd": "困惑抓耳",
	"snoring_asleep": "熟睡 · 裹毯",
	"grumpy_prosthetic": "暴躁 · 削假肢垫",
	"squinting_cane": "眯眼审视",
	"shocked_grim": "骤然阴沉",
	"bitter_handout": "苦涩 · 塞铜板",
	"fierce_whisper": "低吼威慑",
	"serious_noble": "端重 · 军纪立场",
	"restrained_nod": "克制颔首",
	"gentle_smile": "温厚微哂",
	"weary_chalk": "倦怠 · 持粉笔",
	"reading_case": "宣读沙盘考题",
	"impatient_badge": "不耐 · 拍案",
	"warning_glare": "冷眼警告",
	"sneer_ledger": "轻蔑翻档",
	"whisper_corridor": "压声窃语",
	"arrogant_earring": "傲慢 · 晃蓝宝坠",
	"annoyed_glare": "恼怒逼视"
}

var _built: bool = false
var _repo: DataRepo = null
var _state: GameState = null
var _node_id: String = ""
var _script_data: Dictionary = {}
var _lines: Array = []
var _veo_slots: Array = []
var _line_index: int = 0
var _left_char_id: String = "roland_wynne"
var _right_char_id: String = ""

var _bg_rect: TextureRect = null
var _scene_title_lbl: Label = null
var _scene_loc_lbl: Label = null
var _veo_bar: HBoxContainer = null
var _left_holder: Control = null
var _left_sprite: TextureRect = null
var _left_fallback: PanelContainer = null
var _left_fallback_lbl: Label = null
var _right_holder: Control = null
var _right_sprite: TextureRect = null
var _right_fallback: PanelContainer = null
var _right_fallback_lbl: Label = null

var _speaker_lbl: Label = null
var _variant_lbl: Label = null
var _cue_lbl: Label = null
var _counter_lbl: Label = null
var _evidence_btn: Button = null
var _active_card_id: String = ""
var _dialogue_lbl: Label = null
var _next_btn: Button = null

var _log_overlay: PanelContainer = null
var _log_vbox: VBoxContainer = null
var _cinematic_player: CinematicPlayer = null
var _black_card_overlay: PanelContainer = null
var _black_card_lbl: Label = null
var _shown_transition_line: int = -1
var suppress_transitions: bool = false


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

	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	var veil: ColorRect = ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.04, 0.038, 0.035, 0.38)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	var top_bar: PanelContainer = PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 36.0
	top_bar.offset_right = -36.0
	top_bar.offset_top = 18.0
	top_bar.offset_bottom = 72.0
	top_bar.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.88, Color(0.71, 0.54, 0.23, 0.6)))
	add_child(top_bar)

	var top_hbox: HBoxContainer = HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	top_bar.add_child(top_hbox)

	var back_btn: Button = Button.new()
	back_btn.text = "← 返回沙盘"
	back_btn.custom_minimum_size = Vector2(126, 34)
	back_btn.pressed.connect(func() -> void: back_to_overwatch.emit())
	top_hbox.add_child(back_btn)

	_scene_title_lbl = Label.new()
	_scene_title_lbl.text = "S1-01 · 十月煤价与老马修的火漆"
	_scene_title_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_scene_title_lbl.add_theme_font_size_override("font_size", 19)
	_scene_title_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	top_hbox.add_child(_scene_title_lbl)

	_scene_loc_lbl = Label.new()
	_scene_loc_lbl.text = "圣历792年10月 · 圣城审计学院"
	_scene_loc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene_loc_lbl.clip_text = true
	_scene_loc_lbl.add_theme_font_size_override("font_size", 14)
	_scene_loc_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	top_hbox.add_child(_scene_loc_lbl)

	_veo_bar = HBoxContainer.new()
	_veo_bar.add_theme_constant_override("separation", 8)
	top_hbox.add_child(_veo_bar)

	var stage_layer: Control = Control.new()
	stage_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage_layer)

	_left_holder = Control.new()
	_left_holder.anchor_left = 0.0
	_left_holder.anchor_right = 0.0
	_left_holder.anchor_top = 0.0
	_left_holder.anchor_bottom = 1.0
	_left_holder.offset_left = 70.0
	_left_holder.offset_right = 650.0
	_left_holder.offset_top = 82.0
	_left_holder.offset_bottom = -305.0
	_left_holder.clip_contents = true
	_left_holder.pivot_offset = Vector2(290.0, 693.0)
	_left_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_layer.add_child(_left_holder)

	_left_sprite = TextureRect.new()
	_left_sprite.anchor_left = 0.0
	_left_sprite.anchor_right = 1.0
	_left_sprite.anchor_top = 0.0
	_left_sprite.anchor_bottom = 1.0
	_left_sprite.offset_top = 18.0
	_left_sprite.offset_bottom = 360.0
	_left_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_left_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_left_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_holder.add_child(_left_sprite)

	_left_fallback = _make_actor_fallback_card()
	_left_fallback.visible = false
	_left_holder.add_child(_left_fallback)
	_left_fallback_lbl = _left_fallback.get_node("CardVBox/ActorName") as Label

	_right_holder = Control.new()
	_right_holder.anchor_left = 1.0
	_right_holder.anchor_right = 1.0
	_right_holder.anchor_top = 0.0
	_right_holder.anchor_bottom = 1.0
	_right_holder.offset_left = -650.0
	_right_holder.offset_right = -70.0
	_right_holder.offset_top = 82.0
	_right_holder.offset_bottom = -305.0
	_right_holder.clip_contents = true
	_right_holder.pivot_offset = Vector2(290.0, 693.0)
	_right_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_layer.add_child(_right_holder)

	_right_sprite = TextureRect.new()
	_right_sprite.anchor_left = 0.0
	_right_sprite.anchor_right = 1.0
	_right_sprite.anchor_top = 0.0
	_right_sprite.anchor_bottom = 1.0
	_right_sprite.offset_top = 18.0
	_right_sprite.offset_bottom = 360.0
	_right_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_right_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_right_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_holder.add_child(_right_sprite)

	_right_fallback = _make_actor_fallback_card()
	_right_fallback.visible = false
	_right_holder.add_child(_right_fallback)
	_right_fallback_lbl = _right_fallback.get_node("CardVBox/ActorName") as Label

	var dlg_panel: PanelContainer = PanelContainer.new()
	dlg_panel.anchor_left = 0.0
	dlg_panel.anchor_right = 1.0
	dlg_panel.anchor_top = 1.0
	dlg_panel.anchor_bottom = 1.0
	dlg_panel.offset_left = 140.0
	dlg_panel.offset_right = -140.0
	dlg_panel.offset_top = -305.0
	dlg_panel.offset_bottom = -24.0
	dlg_panel.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.94, ThemeFactory.COLOR_BRASS))
	dlg_panel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				advance_line()
	)
	add_child(dlg_panel)

	var dlg_vbox: VBoxContainer = VBoxContainer.new()
	dlg_vbox.add_theme_constant_override("separation", 12)
	dlg_panel.add_child(dlg_vbox)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	dlg_vbox.add_child(hdr_row)

	var sp_pill: PanelContainer = PanelContainer.new()
	sp_pill.add_theme_stylebox_override("panel", ThemeFactory.make_wax_seal_box(16, 6))
	hdr_row.add_child(sp_pill)

	_speaker_lbl = Label.new()
	_speaker_lbl.text = "罗兰"
	_speaker_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_speaker_lbl.add_theme_font_size_override("font_size", 20)
	_speaker_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	sp_pill.add_child(_speaker_lbl)

	_variant_lbl = Label.new()
	_variant_lbl.text = "平光镜 · 冷峻审视"
	_variant_lbl.add_theme_font_size_override("font_size", 14)
	_variant_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
	hdr_row.add_child(_variant_lbl)

	_cue_lbl = Label.new()
	_cue_lbl.text = ""
	_cue_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cue_lbl.clip_text = true
	_cue_lbl.add_theme_font_size_override("font_size", 15)
	_cue_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	hdr_row.add_child(_cue_lbl)

	_evidence_btn = Button.new()
	_evidence_btn.text = "◆ 证物解锁"
	_evidence_btn.visible = false
	_evidence_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(12, 4))
	_evidence_btn.pressed.connect(func() -> void:
		if not _active_card_id.is_empty():
			open_evidence.emit(_active_card_id)
	)
	hdr_row.add_child(_evidence_btn)

	_counter_lbl = Label.new()
	_counter_lbl.text = "1 / 41"
	_counter_lbl.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_counter_lbl.add_theme_font_size_override("font_size", 15)
	_counter_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	hdr_row.add_child(_counter_lbl)

	_dialogue_lbl = Label.new()
	_dialogue_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dialogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_dialogue_lbl.add_theme_font_override("font", ThemeFactory.get_body_font())
	_dialogue_lbl.add_theme_font_size_override("font_size", 25)
	_dialogue_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	dlg_vbox.add_child(_dialogue_lbl)

	var foot_row: HBoxContainer = HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 12)
	dlg_vbox.add_child(foot_row)

	var tip_lbl: Label = Label.new()
	tip_lbl.text = "点击对话框或按 Space / Enter 推进台词"
	tip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_lbl.add_theme_font_size_override("font_size", 13)
	tip_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
	foot_row.add_child(tip_lbl)

	var log_btn: Button = Button.new()
	log_btn.text = "回顾记录 (Log)"
	log_btn.custom_minimum_size = Vector2(140, 38)
	log_btn.pressed.connect(_toggle_log_overlay)
	foot_row.add_child(log_btn)

	var skip_btn: Button = Button.new()
	skip_btn.text = "跳过本幕 >>"
	skip_btn.custom_minimum_size = Vector2(126, 38)
	skip_btn.pressed.connect(_finish_story_node)
	foot_row.add_child(skip_btn)

	_next_btn = Button.new()
	_next_btn.text = "继续下一句 →"
	_next_btn.custom_minimum_size = Vector2(180, 38)
	_next_btn.add_theme_stylebox_override("normal", ThemeFactory.make_button_box(Color("#362B1D"), ThemeFactory.COLOR_BRASS_BRIGHT, 1, 3, 14, 6))
	_next_btn.pressed.connect(advance_line)
	foot_row.add_child(_next_btn)

	_log_overlay = PanelContainer.new()
	_log_overlay.anchor_left = 0.14
	_log_overlay.anchor_right = 0.86
	_log_overlay.anchor_top = 0.12
	_log_overlay.anchor_bottom = 0.86
	_log_overlay.visible = false
	_log_overlay.z_index = 20
	_log_overlay.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.97, ThemeFactory.COLOR_BRASS))
	add_child(_log_overlay)

	var log_wrap: VBoxContainer = VBoxContainer.new()
	log_wrap.add_theme_constant_override("separation", 10)
	_log_overlay.add_child(log_wrap)

	var log_hdr: HBoxContainer = HBoxContainer.new()
	log_wrap.add_child(log_hdr)

	var log_title: Label = Label.new()
	log_title.text = "剧场对白回看档案"
	log_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_title.add_theme_font_override("font", ThemeFactory.get_serif_font())
	log_title.add_theme_font_size_override("font_size", 22)
	log_title.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	log_hdr.add_child(log_title)

	var close_log_btn: Button = Button.new()
	close_log_btn.text = "× 关闭回看"
	close_log_btn.pressed.connect(func() -> void: _log_overlay.visible = false)
	log_hdr.add_child(close_log_btn)

	var log_scroll: ScrollContainer = ScrollContainer.new()
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_wrap.add_child(log_scroll)

	_log_vbox = VBoxContainer.new()
	_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_vbox.add_theme_constant_override("separation", 8)
	log_scroll.add_child(_log_vbox)

	_cinematic_player = CinematicPlayer.new()
	_cinematic_player.finished.connect(func() -> void: pass)
	add_child(_cinematic_player)


func _make_actor_fallback_card() -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.anchor_left = 0.22
	card.anchor_right = 0.78
	card.anchor_top = 0.22
	card.anchor_bottom = 0.65
	card.add_theme_stylebox_override("panel", ThemeFactory.make_parchment_box(0.84, Color(0.71, 0.54, 0.23, 0.75)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.visible = false

	var vb: VBoxContainer = VBoxContainer.new()
	vb.name = "CardVBox"
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	var crest: Label = Label.new()
	crest.text = "❖ 圣城索伦卷宗人物 ❖"
	crest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crest.add_theme_font_size_override("font_size", 14)
	crest.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	vb.add_child(crest)

	var actor_lbl: Label = Label.new()
	actor_lbl.name = "ActorName"
	actor_lbl.text = "出场人物"
	actor_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	actor_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	actor_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	actor_lbl.add_theme_font_size_override("font_size", 28)
	actor_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	vb.add_child(actor_lbl)

	return card


func start_story(node_id: String, repo: DataRepo, state: GameState) -> void:
	_ensure_built()
	_repo = repo
	_state = state
	_node_id = node_id
	_line_index = 0
	_left_char_id = "roland_wynne"
	_right_char_id = ""
	_log_overlay.visible = false
	_cinematic_player.stop_and_hide()

	_script_data = _repo.load_story_node(node_id) if _repo != null else {}
	_lines = _script_data.get("dialogue_lines", [])
	_veo_slots = _script_data.get("veo_slots", [])

	var title_txt: String = str(_script_data.get("title", node_id))
	var time_txt: String = str(_script_data.get("timeline", ""))
	var loc_txt: String = str(_script_data.get("location", ""))
	_scene_title_lbl.text = "%s · %s" % [node_id, title_txt]
	_scene_loc_lbl.text = "%s  |  %s" % [time_txt, loc_txt]

	if _state != null:
		_state.current_node_id = node_id
		var card_refs: Array = _script_data.get("ledger_card_refs", [])
		for cr in card_refs:
			_state.unlock_card(str(cr))

	_rebuild_veo_buttons()
	_update_bg_for_line(0)
	_render_current_line()


func _rebuild_veo_buttons() -> void:
	for child in _veo_bar.get_children():
		child.queue_free()

	for i in range(_veo_slots.size()):
		var slot_idx: int = i
		var btn: Button = Button.new()
		btn.text = "▶ 分镜空镜 %d" % (i + 1)
		btn.custom_minimum_size = Vector2(132, 34)
		btn.add_theme_stylebox_override("normal", ThemeFactory.make_button_box(Color("#2B231A"), ThemeFactory.COLOR_BRASS, 1, 3, 10, 4))
		btn.pressed.connect(func() -> void: trigger_veo(slot_idx))
		_veo_bar.add_child(btn)


func _ensure_black_card() -> void:
	if _black_card_overlay != null:
		return
	_black_card_overlay = PanelContainer.new()
	_black_card_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black_card_overlay.z_index = 40
	_black_card_overlay.visible = false
	_black_card_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.035, 0.96)
	_black_card_overlay.add_theme_stylebox_override("panel", sb)
	_black_card_overlay.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_dismiss_black_card()
	)
	add_child(_black_card_overlay)

	var cc: CenterContainer = CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black_card_overlay.add_child(cc)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(vb)

	_black_card_lbl = Label.new()
	_black_card_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_black_card_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_black_card_lbl.add_theme_font_size_override("font_size", 32)
	_black_card_lbl.add_theme_color_override("font_color", Color("#EAE2D3"))
	vb.add_child(_black_card_lbl)

	var hint: Label = Label.new()
	hint.text = "— 点击屏幕或按空格继续 —"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	vb.add_child(hint)


func _dismiss_black_card() -> void:
	if _black_card_overlay != null:
		_black_card_overlay.visible = false


func _update_bg_for_line(idx: int) -> void:
	var explicit_bg: String = ""
	var cue: String = ""
	if idx >= 0 and idx < _lines.size():
		var ld: Dictionary = _lines[idx] as Dictionary
		explicit_bg = str(ld.get("bg_id", "")).strip_edges()
		cue = str(ld.get("stage_cue", "")) + " " + str(ld.get("text", ""))

	if not explicit_bg.is_empty():
		_bg_rect.texture = AssetLoader.load_bg(explicit_bg)
		return

	var bg_key: String = ""
	if cue.contains("慈悲堂") or cue.contains("停尸") or cue.contains("溺") or cue.contains("棺") or cue.contains("暗渠"):
		bg_key = "mercy_morgue"
	elif cue.contains("钟楼") or cue.contains("早市") or cue.contains("羊杂") or cue.contains("茶棚") or cue.contains("巷"):
		bg_key = "bell_tower"
	elif cue.contains("木棚") or cue.contains("演武") or cue.contains("工坊"):
		bg_key = "east_wing_shed3"
	elif cue.contains("北四室") or cue.contains("教室") or cue.contains("圣堂") or cue.contains("审计"):
		bg_key = "audit_coal_hall"

	if bg_key.is_empty():
		var assets: Dictionary = _script_data.get("stage_assets", {})
		var bg_ids: Array = assets.get("bg_4k_ids", [])
		if bg_ids.size() > 0:
			bg_key = str(bg_ids[0])
		else:
			bg_key = str(_script_data.get("location", "audit_coal_hall"))

	_bg_rect.texture = AssetLoader.load_bg(bg_key)


func _apply_actor_slot(sprite_rect: TextureRect, fallback_card: PanelContainer, fallback_lbl: Label, char_id: String, _display_name: String) -> void:
	fallback_card.visible = false
	fallback_lbl.text = ""
	if char_id.is_empty() or char_id == "narrator":
		sprite_rect.texture = null
		sprite_rect.visible = false
		return

	var tex: Texture2D = AssetLoader.load_fullbody(char_id)
	if tex == null:
		tex = AssetLoader.load_portrait(char_id)

	if tex != null:
		sprite_rect.texture = tex
		sprite_rect.visible = true
	else:
		sprite_rect.texture = null
		sprite_rect.visible = false


func _render_current_line() -> void:
	if _lines.is_empty():
		_speaker_lbl.text = "剧场旁白"
		_variant_lbl.text = ""
		_cue_lbl.text = ""
		_counter_lbl.text = "0 / 0"
		_dialogue_lbl.text = "本幕暂无台词数据。"
		_next_btn.text = "返回沙盘"
		return

	_line_index = clampi(_line_index, 0, _lines.size() - 1)
	var line_data: Dictionary = _lines[_line_index] as Dictionary
	var sp_id: String = str(line_data.get("speaker_id", "roland_wynne"))
	var sp_name: String = str(line_data.get("speaker_name", sp_id))
	var subtitle: String = str(line_data.get("speaker_subtitle", ""))
	var variant: String = str(line_data.get("portrait_variant", ""))
	var cue: String = str(line_data.get("stage_cue", ""))
	var body_text: String = str(line_data.get("text", ""))
	var ui_ev: String = str(line_data.get("ui_event", ""))
	var trans_card: String = str(line_data.get("transition_card", "")).strip_edges()

	_update_bg_for_line(_line_index)
	_ensure_black_card()
	if not trans_card.is_empty() and not suppress_transitions and _shown_transition_line != _line_index:
		_shown_transition_line = _line_index
		_black_card_lbl.text = trans_card
		_black_card_overlay.visible = true
	else:
		_black_card_overlay.visible = false

	var is_narrator: bool = (sp_id == "narrator")
	var left_active: bool = (sp_id == "roland_wynne")
	if left_active:
		_left_char_id = "roland_wynne"
	elif not is_narrator and AssetLoader.load_fullbody(sp_id) != null:
		_right_char_id = sp_id

	var left_name: String = "罗兰·维恩"
	if _repo != null:
		var prof_l: Dictionary = _repo.get_character(_left_char_id)
		if not prof_l.is_empty():
			left_name = str(prof_l.get("name_zh", left_name))
	_apply_actor_slot(_left_sprite, _left_fallback, _left_fallback_lbl, _left_char_id, left_name)
	_apply_actor_slot(_right_sprite, _right_fallback, _right_fallback_lbl, _right_char_id, "")

	if is_narrator:
		_left_holder.modulate = Color(0.62, 0.60, 0.57, 0.90)
		_left_holder.scale = Vector2(0.98, 0.98)
		_right_holder.modulate = Color(0.55, 0.53, 0.50, 0.85)
		_right_holder.scale = Vector2(0.96, 0.96)
	elif left_active:
		_left_holder.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_left_holder.scale = Vector2(1.02, 1.02)
		_right_holder.modulate = Color(0.50, 0.48, 0.45, 0.88)
		_right_holder.scale = Vector2(0.96, 0.96)
	else:
		_left_holder.modulate = Color(0.50, 0.48, 0.45, 0.88)
		_left_holder.scale = Vector2(0.96, 0.96)
		_right_holder.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_right_holder.scale = Vector2(1.02, 1.02)

	_speaker_lbl.text = "剧场旁白" if is_narrator else sp_name
	_variant_lbl.text = subtitle if not subtitle.is_empty() else str(VARIANT_LABELS.get(variant, ""))
	_cue_lbl.text = ("[舞台指示] " + cue) if not cue.is_empty() else ""
	_counter_lbl.text = "%d / %d" % [_line_index + 1, _lines.size()]
	_dialogue_lbl.text = body_text

	_active_card_id = ""
	if ui_ev.begins_with("show_card:"):
		_active_card_id = ui_ev.substr("show_card:".length()).strip_edges()
		if _state != null:
			_state.unlock_card(_active_card_id)
		_evidence_btn.text = "◆ 解锁证物 %s · 点击核阅" % _active_card_id
		_evidence_btn.visible = true
	else:
		_evidence_btn.visible = false

	var next_id: String = _get_effective_next_node_id()
	if _line_index >= _lines.size() - 1:
		_next_btn.text = "完成本幕 · 前往 %s →" % next_id if not next_id.is_empty() else "完成本幕 →"
	else:
		_next_btn.text = "继续下一句 →"


func _get_effective_next_node_id() -> String:
	if _state != null and not _state.unlock_all_demo and _script_data.has("slice_next_node_id"):
		return str(_script_data.get("slice_next_node_id", ""))
	return str(_script_data.get("next_node_id", ""))


func advance_line() -> void:
	_ensure_built()
	if _cinematic_player != null and _cinematic_player.is_playing():
		return
	if _black_card_overlay != null and _black_card_overlay.visible:
		_dismiss_black_card()
		return
	if _lines.is_empty():
		_finish_story_node()
		return
	if _line_index < _lines.size() - 1:
		_line_index += 1
		_render_current_line()
	else:
		_finish_story_node()


func _finish_story_node() -> void:
	if _black_card_overlay != null:
		_black_card_overlay.visible = false
	if _state != null:
		_state.complete_node(_node_id)
		if _node_id == "S1-01" and _state.purse_coppers < 38:
			_state.purse_coppers = 38
	var next_id: String = _get_effective_next_node_id()
	node_finished.emit(_node_id, next_id)


func trigger_veo(idx: int) -> void:
	_ensure_built()
	if _veo_slots.is_empty():
		return
	var safe_idx: int = clampi(idx, 0, _veo_slots.size() - 1)
	var slot_data: Dictionary = _veo_slots[safe_idx] as Dictionary
	var fallback_bg: String = str(_script_data.get("location", "audit_coal_hall"))
	var title_hint: String = str(_script_data.get("title", _node_id))
	_cinematic_player.play_slot(slot_data, fallback_bg, title_hint)


func close_cinematic() -> void:
	if _cinematic_player != null:
		_cinematic_player.stop_and_hide()


func get_current_line_index() -> int:
	return _line_index


func get_total_lines() -> int:
	return _lines.size()


func get_current_node_id() -> String:
	return _node_id


func _toggle_log_overlay() -> void:
	if _log_overlay.visible:
		_log_overlay.visible = false
		return
	for child in _log_vbox.get_children():
		child.queue_free()

	for i in range(mini(_line_index + 1, _lines.size())):
		var ld: Dictionary = _lines[i] as Dictionary
		var row: PanelContainer = PanelContainer.new()
		row.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#1A1714"), Color(0.71, 0.54, 0.23, 0.28), 1, 3, 12, 8))
		_log_vbox.add_child(row)
		var lbl: Label = Label.new()
		lbl.text = "%d. 【%s】 %s" % [i + 1, str(ld.get("speaker_name", "")), str(ld.get("text", ""))]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
		row.add_child(lbl)

	_log_overlay.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _cinematic_player != null and _cinematic_player.is_playing():
		return
	if _log_overlay != null and _log_overlay.visible:
		if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_log_overlay.visible = false
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER):
			get_viewport().set_input_as_handled()
			advance_line()
