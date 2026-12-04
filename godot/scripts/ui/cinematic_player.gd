class_name CinematicPlayer
extends Control

signal finished

var _built: bool = false
var _frame_panel: PanelContainer = null
var _clip_area: Control = null
var _image_rect: TextureRect = null
var _particles: CPUParticles2D = null
var _title_lbl: Label = null
var _sfx_lbl: Label = null
var _progress_bar: ProgressBar = null
var _time_lbl: Label = null
var _skip_btn: Button = null

var _playing: bool = false
var _elapsed: float = 0.0
var _duration: float = 8.0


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
	z_index = 50

	var bg_dim: ColorRect = ColorRect.new()
	bg_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_dim.color = Color(0.025, 0.025, 0.025, 0.94)
	bg_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.custom_minimum_size = Vector2(1680, 38)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)

	var tag_lbl: Label = Label.new()
	tag_lbl.text = "2.35 : 1  宽银幕分镜实景演出"
	tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	tag_lbl.add_theme_font_size_override("font_size", 18)
	tag_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	top_row.add_child(tag_lbl)

	_skip_btn = Button.new()
	_skip_btn.text = "跳过分镜演出 (Esc)"
	_skip_btn.custom_minimum_size = Vector2(180, 36)
	_skip_btn.add_theme_stylebox_override("normal", ThemeFactory.make_wax_seal_box(14, 5))
	_skip_btn.pressed.connect(_on_skip_pressed)
	top_row.add_child(_skip_btn)

	_frame_panel = PanelContainer.new()
	_frame_panel.custom_minimum_size = Vector2(1680, 715)
	_frame_panel.add_theme_stylebox_override("panel", ThemeFactory.make_panel_box(Color("#050505"), ThemeFactory.COLOR_BRASS, 2, 2, 2, 2))
	_frame_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_frame_panel)

	_clip_area = Control.new()
	_clip_area.custom_minimum_size = Vector2(1672, 709)
	_clip_area.clip_contents = true
	_clip_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_panel.add_child(_clip_area)

	_image_rect = TextureRect.new()
	_image_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_image_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_image_rect.pivot_offset = Vector2(836.0, 354.5)
	_image_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip_area.add_child(_image_rect)

	_particles = CPUParticles2D.new()
	_particles.position = Vector2(836.0, -20.0)
	_particles.amount = 70
	_particles.lifetime = 2.8
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.emission_rect_extents = Vector2(880.0, 20.0)
	_particles.direction = Vector2(-0.35, 1.0)
	_particles.spread = 14.0
	_particles.initial_velocity_min = 160.0
	_particles.initial_velocity_max = 310.0
	_particles.gravity = Vector2(-20.0, 90.0)
	_particles.scale_amount_min = 1.5
	_particles.scale_amount_max = 3.2
	_particles.color = Color(0.88, 0.85, 0.78, 0.42)
	_clip_area.add_child(_particles)

	var top_bar: ColorRect = ColorRect.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 44.0
	top_bar.color = Color(0.02, 0.02, 0.02, 0.88)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip_area.add_child(top_bar)

	var bot_scrim: ColorRect = ColorRect.new()
	bot_scrim.anchor_left = 0.0
	bot_scrim.anchor_right = 1.0
	bot_scrim.anchor_top = 1.0
	bot_scrim.anchor_bottom = 1.0
	bot_scrim.offset_top = -118.0
	bot_scrim.color = Color(0.03, 0.028, 0.025, 0.86)
	bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip_area.add_child(bot_scrim)

	var cap_box: VBoxContainer = VBoxContainer.new()
	cap_box.anchor_left = 0.0
	cap_box.anchor_right = 1.0
	cap_box.anchor_top = 1.0
	cap_box.anchor_bottom = 1.0
	cap_box.offset_left = 28.0
	cap_box.offset_right = -28.0
	cap_box.offset_top = -104.0
	cap_box.offset_bottom = -14.0
	cap_box.add_theme_constant_override("separation", 6)
	cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip_area.add_child(cap_box)

	_title_lbl = Label.new()
	_title_lbl.text = "圣城索伦 · 分镜意象"
	_title_lbl.add_theme_font_override("font", ThemeFactory.get_serif_font())
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT)
	cap_box.add_child(_title_lbl)

	_sfx_lbl = Label.new()
	_sfx_lbl.text = "环境声效：冷雨敲打石砖屋顶，远方圣堂钟声低沉回荡。"
	_sfx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sfx_lbl.add_theme_font_override("font", ThemeFactory.get_body_font())
	_sfx_lbl.add_theme_font_size_override("font_size", 16)
	_sfx_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	cap_box.add_child(_sfx_lbl)

	var bot_row: HBoxContainer = HBoxContainer.new()
	bot_row.custom_minimum_size = Vector2(1680, 26)
	bot_row.add_theme_constant_override("separation", 14)
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bot_row)

	_progress_bar = ProgressBar.new()
	_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_bar.custom_minimum_size = Vector2(0, 12)
	_progress_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.show_percentage = false
	bot_row.add_child(_progress_bar)

	_time_lbl = Label.new()
	_time_lbl.text = "00:00 / 00:10"
	_time_lbl.add_theme_font_size_override("font_size", 14)
	_time_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_PARCHMENT_MUTED)
	bot_row.add_child(_time_lbl)

	var hint_lbl: Label = Label.new()
	hint_lbl.text = "点击画面或按 Space / Esc 结束分镜"
	hint_lbl.add_theme_font_size_override("font_size", 14)
	hint_lbl.add_theme_color_override("font_color", ThemeFactory.COLOR_BRASS_BRIGHT)
	bot_row.add_child(hint_lbl)


func _translate_slot_desc_zh(slot_id: String, raw_sfx: String) -> String:
	var exact_map: Dictionary = {
		"VEO-S1-01-A": "环境声效：冷秋细雨敲打慈悲堂石顶，手术骨探针轻刮骨架，三层炭砂滤水器传出规律滴答声。",
		"VEO-S1-01-B": "环境声效：裹麻布的铁轮黑马车碾过湿滑青石板，五百斤铅棺沉重落地，远钟敲响后油灯骤熄。",
		"VEO-S1-02-A": "环境声效：六层钟楼阁楼羊杂大锅咕嘟微沸，塔轴老钟摆齿轮沉响，樟木军箱盖咔哒启封。",
		"VEO-S1-02-B": "环境声效：铁砧桥早市寒雾人语，铜便士落上石板脆响，木勺沿铁锅刮过滚烫白雾。",
		"VEO-S1-03-A": "环境声效：大圣堂四百尺穹顶冷风穿堂，三百尺纯银圣母像地底每隔十二息传来一次巨兽般心搏。",
		"VEO-S1-03-B": "环境声效：油灯下枯纸干涩翻页，牛角放大镜扫过红指印，骨刀划开硬书脊皮革发出细裂声。",
		"VEO-S1-04-A": "环境声效：雪夜青石拱桥寒风呼啸，双狮镀银怀表秒针轻跳，白银圣徒墓园铁门锁链摩擦声。",
		"VEO-S1-04-B": "环境声效：生铁撬棍别开厚铅棺盖，腐臭冷风涌出黑洞，地下排水暗渠回响着铁爪刮石声。",
		"veo_cutin_B1_01_shatter_three_shields": "环境声效：五尺重阔剑撕裂空气呼啸，铅白银印蒸汽迸发，三面铁箍橡木圆盾连环震碎爆响。"
	}
	if exact_map.has(slot_id):
		return str(exact_map[slot_id])

	var low: String = raw_sfx.to_lower()
	var parts: Array[String] = []
	if low.contains("rain") or low.contains("sleet") or low.contains("snow"):
		parts.append("秋雨寒雪敲打青石屋檐")
	if low.contains("bell") or low.contains("chime"):
		parts.append("圣堂青铜重钟低沉余韵")
	if low.contains("carriage") or low.contains("wheel") or low.contains("train"):
		parts.append("铁轮碾过湿冷石道沉响")
	if low.contains("water") or low.contains("drip") or low.contains("flood"):
		parts.append("地底暗渠积水滴答回响")
	if low.contains("soup") or low.contains("kettle") or low.contains("fire") or low.contains("blaze"):
		parts.append("炭火油炉烈焰噼啪作响")
	if low.contains("sword") or low.contains("shield") or low.contains("gun") or low.contains("shot"):
		parts.append("钢刃交击与火铳击发轰鸣")
	if low.contains("paper") or low.contains("quill") or low.contains("coins") or low.contains("clock"):
		parts.append("羊皮卷翻动与铜银清点脆响")

	if parts.is_empty():
		return "环境声效：索伦寒雾弥漫石廊，炭炉微火噼啪，远处钟楼传来沉重报时钟鸣。"
	return "环境声效：" + "，".join(parts) + "。"


func play_slot(slot_data: Dictionary, fallback_bg_key: String = "", title_hint: String = "") -> void:
	_ensure_built()
	var slot_id: String = str(slot_data.get("slot_id", ""))
	var raw_sfx: String = str(slot_data.get("sfx_notes", ""))
	_duration = maxf(4.0, float(slot_data.get("duration_sec", 9.0)))
	_elapsed = 0.0
	_playing = true

	var tex: Texture2D = AssetLoader.load_cutscene_img(slot_id)
	if tex == null and not fallback_bg_key.is_empty():
		tex = AssetLoader.load_bg(fallback_bg_key)
	_image_rect.texture = tex
	_image_rect.scale = Vector2(1.0, 1.0)
	_image_rect.position = Vector2.ZERO

	var scene_label: String = title_hint if not title_hint.is_empty() else "圣城索伦实景空镜"
	_title_lbl.text = "%s · 分镜意象" % scene_label
	_sfx_lbl.text = _translate_slot_desc_zh(slot_id, raw_sfx)

	var is_fire_scene: bool = slot_id.to_lower().contains("b1") or fallback_bg_key.to_lower().contains("arena") or fallback_bg_key.to_lower().contains("fire")
	if is_fire_scene:
		_particles.color = Color(0.95, 0.68, 0.32, 0.58)
		_particles.direction = Vector2(0.45, -0.8)
		_particles.position = Vector2(836.0, 690.0)
		_particles.gravity = Vector2(15.0, -45.0)
	else:
		_particles.color = Color(0.86, 0.88, 0.90, 0.44)
		_particles.direction = Vector2(-0.35, 1.0)
		_particles.position = Vector2(836.0, -20.0)
		_particles.gravity = Vector2(-20.0, 90.0)

	_progress_bar.value = 0.0
	_time_lbl.text = "00:00 / 00:%02d" % int(round(_duration))
	visible = true


func stop_and_hide() -> void:
	_playing = false
	visible = false


func is_playing() -> bool:
	return _playing


func _on_skip_pressed() -> void:
	if not _playing:
		visible = false
		return
	stop_and_hide()
	finished.emit()


func _process(delta: float) -> void:
	if not _playing or not visible:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)
	var zoom: float = lerpf(1.0, 1.12, t)
	_image_rect.scale = Vector2(zoom, zoom)
	_image_rect.position = Vector2(lerpf(-16.0, 18.0, t), lerpf(6.0, -8.0, t))
	_progress_bar.value = t * 100.0
	_time_lbl.text = "00:%02d / 00:%02d" % [int(floor(_elapsed)), int(round(_duration))]
	if _elapsed >= _duration:
		stop_and_hide()
		finished.emit()


func _gui_input(event: InputEvent) -> void:
	if not _playing:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_on_skip_pressed()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _playing:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and (ke.keycode == KEY_ESCAPE or ke.keycode == KEY_SPACE or ke.keycode == KEY_ENTER):
			get_viewport().set_input_as_handled()
			_on_skip_pressed()
