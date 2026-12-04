class_name BattleCutinOverlay
extends Control

signal cutin_finished()

const TOTAL_DURATION: float = 1.5

var _backdrop: ColorRect
var _shake_root: Control
var _banner_canvas: Control
var _attacker_rect: TextureRect
var _defender_rect: TextureRect
var _attacker_placeholder: PanelContainer
var _attacker_ph_name: Label
var _attacker_ph_meta: Label
var _defender_placeholder: PanelContainer
var _defender_ph_name: Label
var _defender_ph_meta: Label
var _fx_canvas: Control
var _steam_particles: CPUParticles2D
var _spark_particles: CPUParticles2D

var _skill_pill: PanelContainer
var _skill_label: Label
var _crit_label: Label
var _damage_label: Label
var _shatter_panel: PanelContainer
var _shatter_label: Label
var _notes_panel: PanelContainer
var _notes_label: Label

var _attacker_card: PanelContainer
var _attacker_name_lbl: Label
var _attacker_meta_lbl: Label
var _defender_card: PanelContainer
var _defender_name_lbl: Label
var _defender_meta_lbl: Label

var _active: bool = false
var _freeze_mode: bool = false
var _elapsed: float = 0.0
var _payload: Dictionary = {}
var _ui_built: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_ensure_ui()


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.035, 0.035, 0.045, 0.92)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	_shake_root = Control.new()
	_shake_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shake_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shake_root)

	_banner_canvas = Control.new()
	_banner_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_canvas.draw.connect(_on_draw_banner)
	_shake_root.add_child(_banner_canvas)

	_attacker_rect = TextureRect.new()
	_attacker_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_attacker_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_attacker_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shake_root.add_child(_attacker_rect)

	_attacker_placeholder = _build_standee_placeholder(Color(0.28, 0.50, 0.64, 0.92), "❖ 圣城战列 · 攻方 ❖")
	_attacker_ph_name = _attacker_placeholder.get_meta("ph_name")
	_attacker_ph_meta = _attacker_placeholder.get_meta("ph_meta")
	_shake_root.add_child(_attacker_placeholder)

	_defender_rect = TextureRect.new()
	_defender_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_defender_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_defender_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shake_root.add_child(_defender_rect)

	_defender_placeholder = _build_standee_placeholder(Color(0.68, 0.22, 0.18, 0.92), "❖ 圣城战列 · 守方 ❖")
	_defender_ph_name = _defender_placeholder.get_meta("ph_name")
	_defender_ph_meta = _defender_placeholder.get_meta("ph_meta")
	_shake_root.add_child(_defender_placeholder)

	_fx_canvas = Control.new()
	_fx_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_canvas.draw.connect(_on_draw_fx)
	_shake_root.add_child(_fx_canvas)

	_steam_particles = CPUParticles2D.new()
	_steam_particles.emitting = false
	_steam_particles.amount = 36
	_steam_particles.lifetime = 0.85
	_steam_particles.one_shot = false
	_steam_particles.explosiveness = 0.72
	_steam_particles.spread = 180.0
	_steam_particles.gravity = Vector2(0.0, -55.0)
	_steam_particles.initial_velocity_min = 90.0
	_steam_particles.initial_velocity_max = 260.0
	_steam_particles.scale_amount_min = 5.0
	_steam_particles.scale_amount_max = 14.0
	_steam_particles.color = Color(0.88, 0.91, 0.95, 0.65)
	_shake_root.add_child(_steam_particles)

	_spark_particles = CPUParticles2D.new()
	_spark_particles.emitting = false
	_spark_particles.amount = 28
	_spark_particles.lifetime = 0.60
	_spark_particles.one_shot = false
	_spark_particles.explosiveness = 0.85
	_spark_particles.spread = 140.0
	_spark_particles.gravity = Vector2(0.0, 220.0)
	_spark_particles.initial_velocity_min = 180.0
	_spark_particles.initial_velocity_max = 460.0
	_spark_particles.scale_amount_min = 2.5
	_spark_particles.scale_amount_max = 6.0
	_spark_particles.color = Color(0.95, 0.75, 0.30, 0.92)
	_shake_root.add_child(_spark_particles)

	_skill_pill = PanelContainer.new()
	var skill_sb: StyleBoxFlat = StyleBoxFlat.new()
	skill_sb.bg_color = Color(0.08, 0.075, 0.07, 0.94)
	skill_sb.border_color = Color(0.71, 0.54, 0.23, 0.95)
	skill_sb.set_border_width_all(2)
	skill_sb.set_corner_radius_all(4)
	skill_sb.content_margin_left = 22
	skill_sb.content_margin_right = 22
	skill_sb.content_margin_top = 8
	skill_sb.content_margin_bottom = 8
	_skill_pill.add_theme_stylebox_override("panel", skill_sb)
	_skill_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shake_root.add_child(_skill_pill)

	_skill_label = Label.new()
	_skill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_label.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_skill_label.add_theme_font_size_override("font_size", 24)
	_skill_label.add_theme_color_override("font_color", Color(0.92, 0.89, 0.83, 1.0))
	_skill_pill.add_child(_skill_label)

	_crit_label = Label.new()
	_crit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crit_label.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_crit_label.add_theme_font_size_override("font_size", 22)
	_crit_label.add_theme_color_override("font_color", Color(0.96, 0.78, 0.30, 1.0))
	_crit_label.add_theme_color_override("font_outline_color", Color(0.08, 0.07, 0.06, 1.0))
	_crit_label.add_theme_constant_override("outline_size", 5)
	_crit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shake_root.add_child(_crit_label)

	_damage_label = Label.new()
	_damage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_damage_label.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_damage_label.add_theme_font_size_override("font_size", 96)
	_damage_label.add_theme_color_override("font_color", Color(0.94, 0.24, 0.20, 1.0))
	_damage_label.add_theme_color_override("font_outline_color", Color(0.07, 0.06, 0.06, 1.0))
	_damage_label.add_theme_constant_override("outline_size", 10)
	_damage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shake_root.add_child(_damage_label)

	_shatter_panel = PanelContainer.new()
	var sh_sb: StyleBoxFlat = StyleBoxFlat.new()
	sh_sb.bg_color = Color(0.56, 0.16, 0.12, 0.96)
	sh_sb.border_color = Color(0.90, 0.72, 0.36, 1.0)
	sh_sb.set_border_width_all(2)
	sh_sb.set_corner_radius_all(3)
	sh_sb.content_margin_left = 24
	sh_sb.content_margin_right = 24
	sh_sb.content_margin_top = 10
	sh_sb.content_margin_bottom = 10
	_shatter_panel.add_theme_stylebox_override("panel", sh_sb)
	_shatter_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shake_root.add_child(_shatter_panel)

	_shatter_label = Label.new()
	_shatter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shatter_label.add_theme_font_override("font", ThemeFactory.get_bold_font())
	_shatter_label.add_theme_font_size_override("font_size", 26)
	_shatter_label.add_theme_color_override("font_color", Color(0.99, 0.92, 0.70, 1.0))
	_shatter_label.add_theme_color_override("font_outline_color", Color(0.10, 0.06, 0.05, 1.0))
	_shatter_label.add_theme_constant_override("outline_size", 4)
	_shatter_panel.add_child(_shatter_label)

	_notes_panel = PanelContainer.new()
	var np_sb: StyleBoxFlat = StyleBoxFlat.new()
	np_sb.bg_color = Color(0.06, 0.06, 0.07, 0.94)
	np_sb.border_color = Color(0.71, 0.54, 0.23, 0.78)
	np_sb.set_border_width_all(1)
	np_sb.set_corner_radius_all(4)
	np_sb.content_margin_left = 18
	np_sb.content_margin_right = 18
	np_sb.content_margin_top = 8
	np_sb.content_margin_bottom = 8
	_notes_panel.add_theme_stylebox_override("panel", np_sb)
	_notes_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shake_root.add_child(_notes_panel)

	_notes_label = Label.new()
	_notes_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notes_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes_label.add_theme_font_override("font", ThemeFactory.get_body_font())
	_notes_label.add_theme_font_size_override("font_size", 17)
	_notes_label.add_theme_color_override("font_color", Color(0.90, 0.87, 0.81, 0.98))
	_notes_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes_panel.add_child(_notes_label)

	_attacker_card = _build_nameplate(Color(0.23, 0.43, 0.55, 1.0))
	_attacker_name_lbl = _attacker_card.get_meta("name_lbl")
	_attacker_meta_lbl = _attacker_card.get_meta("meta_lbl")
	_shake_root.add_child(_attacker_card)

	_defender_card = _build_nameplate(Color(0.65, 0.20, 0.16, 1.0))
	_defender_name_lbl = _defender_card.get_meta("name_lbl")
	_defender_meta_lbl = _defender_card.get_meta("meta_lbl")
	_shake_root.add_child(_defender_card)


func _build_nameplate(accent: Color) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.070, 0.065, 0.97)
	sb.border_color = accent
	sb.border_width_left = 5
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	var nl: Label = Label.new()
	nl.add_theme_font_size_override("font_size", 22)
	nl.add_theme_color_override("font_color", Color(0.92, 0.89, 0.83, 1.0))
	vb.add_child(nl)

	var ml: Label = Label.new()
	ml.add_theme_font_size_override("font_size", 15)
	ml.add_theme_color_override("font_color", Color(0.75, 0.65, 0.45, 1.0))
	vb.add_child(ml)

	pc.set_meta("name_lbl", nl)
	pc.set_meta("meta_lbl", ml)
	return pc


func _build_standee_placeholder(accent: Color, role_tag: String) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.075, 0.08, 0.96)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.visible = false

	var vb: VBoxContainer = VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	var crest: Label = Label.new()
	crest.text = role_tag
	crest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crest.add_theme_font_override("font", ThemeFactory.get_bold_font())
	crest.add_theme_font_size_override("font_size", 15)
	crest.add_theme_color_override("font_color", Color(0.84, 0.68, 0.36, 0.95))
	vb.add_child(crest)

	var sep_top: ColorRect = ColorRect.new()
	sep_top.custom_minimum_size = Vector2(0, 1)
	sep_top.color = accent
	vb.add_child(sep_top)

	var nm: Label = Label.new()
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.add_theme_font_override("font", ThemeFactory.get_serif_font())
	nm.add_theme_font_size_override("font_size", 32)
	nm.add_theme_color_override("font_color", Color(0.95, 0.91, 0.84, 1.0))
	vb.add_child(nm)

	var mt: Label = Label.new()
	mt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mt.add_theme_font_override("font", ThemeFactory.get_body_font())
	mt.add_theme_font_size_override("font_size", 16)
	mt.add_theme_color_override("font_color", Color(0.82, 0.78, 0.72, 0.92))
	vb.add_child(mt)

	card.set_meta("ph_name", nm)
	card.set_meta("ph_meta", mt)
	return card


func play_cutin(payload: Dictionary, freeze_mode: bool = false) -> void:
	_ensure_ui()
	_payload = payload.duplicate(true)
	_freeze_mode = freeze_mode
	_active = true
	_elapsed = 0.36 if freeze_mode else 0.0
	visible = true

	var attacker_id: String = str(payload.get("attacker_id", ""))
	var defender_id: String = str(payload.get("defender_id", ""))
	var att_tex: Texture2D = AssetLoader.load_fullbody(attacker_id)
	if att_tex == null:
		att_tex = AssetLoader.load_portrait(attacker_id, "neutral")
	var def_tex: Texture2D = AssetLoader.load_fullbody(defender_id)
	if def_tex == null:
		def_tex = AssetLoader.load_portrait(defender_id, "neutral")

	var attacker_name: String = str(payload.get("attacker_name", attacker_id))
	var defender_name: String = str(payload.get("defender_name", defender_id))
	var target_hp: int = int(payload.get("target_hp", 0))
	var target_max_hp: int = int(payload.get("target_max_hp", 1))
	var shield_shattered: bool = bool(payload.get("shield_shattered", false))

	_attacker_rect.texture = att_tex
	_attacker_rect.visible = (att_tex != null)
	_attacker_placeholder.visible = (att_tex == null)
	_attacker_ph_name.text = attacker_name
	_attacker_ph_meta.text = "银蚀 %d%%  ·  重剑突击" % int(payload.get("attacker_erosion", 0))

	_defender_rect.texture = def_tex
	_defender_rect.visible = (def_tex != null)
	_defender_placeholder.visible = (def_tex == null)
	_defender_ph_name.text = defender_name
	_defender_ph_meta.text = "%s\nHP %d / %d" % ["圆盾震碎 · 护甲崩解" if shield_shattered else "持盾防线迎击", target_hp, target_max_hp]

	var skill_name: String = str(payload.get("skill_name", "重击"))
	var angle_str: String = str(payload.get("hit_angle", "front"))
	var angle_zh: String = "正面交锋"
	if angle_str == "back":
		angle_zh = "背刺弱点 · 1.4x"
	elif angle_str == "flank":
		angle_zh = "侧翼破防 · 1.2x"
	_skill_label.text = "【%s】  ·  %s" % [skill_name, angle_zh]

	var dmg: int = int(payload.get("damage", 0))
	var is_crit: bool = bool(payload.get("is_crit", false))

	_crit_label.visible = is_crit
	_crit_label.text = "破盾强击 · 暴击" if shield_shattered else "要害暴击"
	_damage_label.text = "-%d" % dmg

	_shatter_panel.visible = shield_shattered
	_shatter_label.text = "【圆盾震碎 · 护甲击穿】"

	var notes_arr: Array = payload.get("notes", [])
	var notes_joined: String = ""
	for i in range(notes_arr.size()):
		if i > 0:
			notes_joined += "  |  "
		notes_joined += str(notes_arr[i])
	_notes_label.text = notes_joined
	_notes_panel.visible = not notes_joined.is_empty()

	_attacker_name_lbl.text = attacker_name
	_attacker_meta_lbl.text = "攻方  ·  银蚀度 %d%%" % int(payload.get("attacker_erosion", 0))
	_defender_name_lbl.text = defender_name
	_defender_meta_lbl.text = "守方  ·  HP %d / %d%s" % [target_hp, target_max_hp, "  ·  圆盾碎裂" if shield_shattered else ""]

	_layout_for_time(_elapsed)
	if freeze_mode:
		_steam_particles.emitting = false
		_spark_particles.emitting = false
	else:
		_steam_particles.restart()
		_steam_particles.emitting = true
		_spark_particles.restart()
		_spark_particles.emitting = true


func close_cutin() -> void:
	if not _active and not visible:
		return
	_active = false
	_freeze_mode = false
	visible = false
	_steam_particles.emitting = false
	_spark_particles.emitting = false
	cutin_finished.emit()


func _gui_input(event: InputEvent) -> void:
	if not _active or _freeze_mode:
		return
	if event is InputEventMouseButton and event.pressed:
		close_cutin()


func _process(delta: float) -> void:
	if not _active:
		return
	if _freeze_mode:
		_layout_for_time(0.36)
		return

	_elapsed += delta
	if _elapsed >= TOTAL_DURATION:
		close_cutin()
		return
	_layout_for_time(_elapsed)


func _layout_for_time(t: float) -> void:
	var w: float = maxf(size.x, 1280.0)
	var h: float = maxf(size.y, 720.0)

	var slide_p: float = clampf(t / 0.22, 0.0, 1.0)
	var ease_slide: float = 1.0 - pow(1.0 - slide_p, 3.0)
	var fade_alpha: float = 1.0
	if not _freeze_mode and t > 1.22:
		fade_alpha = clampf((TOTAL_DURATION - t) / 0.28, 0.0, 1.0)
	modulate = Color(1.0, 1.0, 1.0, fade_alpha)

	# Shake decay after impact at t = 0.18s
	if _freeze_mode:
		_shake_root.position = Vector2(2.0, -1.0)
	elif t >= 0.16 and t <= 0.55:
		var decay: float = 1.0 - (t - 0.16) / 0.39
		var sx: float = sin(t * 78.0) * 9.0 * decay
		var sy: float = cos(t * 64.0) * 6.0 * decay
		_shake_root.position = Vector2(sx, sy)
	else:
		_shake_root.position = Vector2.ZERO

	# Attacker portrait (left wing, never occluded by center banner text)
	var att_w: float = w * 0.31
	var att_h: float = h * 0.80
	var att_x_target: float = w * 0.03
	var att_x: float = lerpf(-att_w * 0.65, att_x_target, ease_slide)
	var att_lunge: float = 0.0
	if t >= 0.16:
		att_lunge = sin(clampf((t - 0.16) / 0.22, 0.0, 1.0) * PI) * 28.0
	_attacker_rect.position = Vector2(att_x + att_lunge, h * 0.06)
	_attacker_rect.size = Vector2(att_w, att_h)
	_attacker_rect.modulate = Color(1.0, 1.0, 1.0, ease_slide)
	_attacker_placeholder.position = Vector2(att_x + att_lunge + att_w * 0.14, h * 0.25)
	_attacker_placeholder.size = Vector2(att_w * 0.72, h * 0.42)
	_attacker_placeholder.modulate = Color(1.0, 1.0, 1.0, ease_slide)

	# Defender portrait (right wing, recoils slightly on hit)
	var def_w: float = w * 0.31
	var def_h: float = h * 0.80
	var def_x_target: float = w * 0.66
	var def_x: float = lerpf(w + def_w * 0.4, def_x_target, ease_slide)
	var recoil_x: float = 0.0
	var hit_tint: Color = Color(1.0, 1.0, 1.0, ease_slide)
	if t >= 0.18:
		var hit_decay: float = clampf(1.0 - (t - 0.18) / 0.45, 0.0, 1.0)
		recoil_x = 18.0 * hit_decay
		hit_tint = Color(1.0, 0.72 + 0.28 * (1.0 - hit_decay), 0.72 + 0.28 * (1.0 - hit_decay), ease_slide)
	_defender_rect.position = Vector2(def_x + recoil_x, h * 0.07)
	_defender_rect.size = Vector2(def_w, def_h)
	_defender_rect.modulate = hit_tint
	_defender_placeholder.position = Vector2(def_x + recoil_x + def_w * 0.14, h * 0.25)
	_defender_placeholder.size = Vector2(def_w * 0.72, h * 0.42)
	_defender_placeholder.modulate = hit_tint

	# Center particles anchor
	var clash_pt: Vector2 = Vector2(w * 0.50, h * 0.44)
	_steam_particles.position = clash_pt
	_spark_particles.position = clash_pt

	# Center UI elements (strictly inside center corridor x: 0.32*W .. 0.68*W)
	var center_w: float = w * 0.36
	var center_x: float = (w - center_w) * 0.5

	_skill_pill.position = Vector2(center_x + 20.0, h * 0.14)
	_skill_pill.size = Vector2(center_w - 40.0, 50.0)

	var pop_scale: float = 1.0
	var impact_alpha: float = clampf((t - 0.14) / 0.12, 0.0, 1.0)
	if t >= 0.14 and t < 0.32:
		var pt: float = (t - 0.14) / 0.18
		pop_scale = lerpf(1.45, 1.0, pt)

	_crit_label.position = Vector2(center_x, h * 0.32)
	_crit_label.size = Vector2(center_w, 32.0)
	_crit_label.modulate = Color(1.0, 1.0, 1.0, impact_alpha)

	_damage_label.position = Vector2(center_x, h * 0.35)
	_damage_label.size = Vector2(center_w, 128.0)
	_damage_label.pivot_offset = _damage_label.size * 0.5
	_damage_label.scale = Vector2(pop_scale, pop_scale)
	_damage_label.modulate = Color(1.0, 1.0, 1.0, impact_alpha)

	_shatter_panel.position = Vector2(center_x + 18.0, h * 0.53)
	_shatter_panel.size = Vector2(center_w - 36.0, 56.0)
	_shatter_panel.modulate = Color(1.0, 1.0, 1.0, impact_alpha)

	_notes_panel.position = Vector2(center_x - 30.0, h * 0.71)
	_notes_panel.size = Vector2(center_w + 60.0, 50.0)
	_notes_panel.modulate = Color(1.0, 1.0, 1.0, impact_alpha)

	# Bottom left / right nameplates
	_attacker_card.position = Vector2(w * 0.04, h * 0.85)
	_attacker_card.size = Vector2(w * 0.28, 78.0)

	_defender_card.position = Vector2(w * 0.68, h * 0.85)
	_defender_card.size = Vector2(w * 0.28, 78.0)

	_banner_canvas.queue_redraw()
	_fx_canvas.queue_redraw()


func _on_draw_banner() -> void:
	var w: float = maxf(size.x, 1280.0)
	var h: float = maxf(size.y, 720.0)

	# Diagonal dark-iron + brass double-lined cinematic banner across the backdrop
	var slant: float = h * 0.09
	var y_top_l: float = h * 0.31
	var y_bot_l: float = h * 0.67
	var y_top_r: float = y_top_l - slant
	var y_bot_r: float = y_bot_l - slant

	var poly: PackedVector2Array = PackedVector2Array([
		Vector2(-20.0, y_top_l),
		Vector2(w + 20.0, y_top_r),
		Vector2(w + 20.0, y_bot_r),
		Vector2(-20.0, y_bot_l),
	])
	_banner_canvas.draw_colored_polygon(poly, Color(0.08, 0.075, 0.07, 0.92))

	# Inner charcoal sheen stripe
	var mid_poly: PackedVector2Array = PackedVector2Array([
		Vector2(-20.0, y_top_l + 26.0),
		Vector2(w + 20.0, y_top_r + 26.0),
		Vector2(w + 20.0, y_bot_r - 26.0),
		Vector2(-20.0, y_bot_l - 26.0),
	])
	_banner_canvas.draw_colored_polygon(mid_poly, Color(0.12, 0.11, 0.10, 0.55))

	# Subtle radial warm spotlight in center clash zone
	_banner_canvas.draw_circle(Vector2(w * 0.50, h * 0.45), h * 0.22, Color(0.71, 0.54, 0.23, 0.10))
	_banner_canvas.draw_circle(Vector2(w * 0.50, h * 0.45), h * 0.12, Color(0.85, 0.35, 0.22, 0.11))

	# Double brass lines top and bottom
	var outer_brass: Color = Color(0.71, 0.54, 0.23, 0.96)
	var inner_brass: Color = Color(0.90, 0.73, 0.38, 0.85)
	_banner_canvas.draw_line(Vector2(-20.0, y_top_l), Vector2(w + 20.0, y_top_r), outer_brass, 3.5, true)
	_banner_canvas.draw_line(Vector2(-20.0, y_top_l + 9.0), Vector2(w + 20.0, y_top_r + 9.0), inner_brass, 1.5, true)
	_banner_canvas.draw_line(Vector2(-20.0, y_bot_l), Vector2(w + 20.0, y_bot_r), outer_brass, 3.5, true)
	_banner_canvas.draw_line(Vector2(-20.0, y_bot_l - 9.0), Vector2(w + 20.0, y_bot_r - 9.0), inner_brass, 1.5, true)


func _on_draw_fx() -> void:
	if _elapsed < 0.14 and not _freeze_mode:
		return
	var w: float = maxf(size.x, 1280.0)
	var h: float = maxf(size.y, 720.0)
	var cx: float = w * 0.50
	var cy: float = h * 0.44

	var shield_shattered: bool = bool(_payload.get("shield_shattered", false))

	# Lead-white silver seal steam puffs drawn crisply in center clash zone
	var steam_offsets: Array = [
		Vector2(-95.0, -35.0), Vector2(-45.0, -65.0), Vector2(30.0, -55.0),
		Vector2(90.0, -20.0), Vector2(-70.0, 45.0), Vector2(75.0, 40.0),
		Vector2(-130.0, 10.0), Vector2(125.0, -5.0),
	]
	for idx in range(steam_offsets.size()):
		var off: Vector2 = steam_offsets[idx]
		var r: float = 28.0 + float(idx % 3) * 14.0
		_fx_canvas.draw_circle(Vector2(cx, cy) + off, r, Color(0.86, 0.90, 0.95, 0.14))
		_fx_canvas.draw_circle(Vector2(cx, cy) + off * 0.65, r * 0.55, Color(0.95, 0.97, 1.0, 0.18))

	# Crescent sword slash arc strictly in center clash corridor
	var p0: Vector2 = Vector2(w * 0.34, h * 0.56)
	var p1: Vector2 = Vector2(w * 0.50, h * 0.43)
	var p2: Vector2 = Vector2(w * 0.66, h * 0.27)
	var arc_outer: PackedVector2Array = PackedVector2Array()
	var arc_core: PackedVector2Array = PackedVector2Array()
	var steps: int = 24
	for i in range(steps + 1):
		var u: float = float(i) / float(steps)
		var q0: Vector2 = p0.lerp(p1, u)
		var q1: Vector2 = p1.lerp(p2, u)
		var pt: Vector2 = q0.lerp(q1, u)
		var thickness: float = sin(u * PI) * 16.0
		var perp: Vector2 = Vector2(-0.52, -0.85).normalized()
		arc_outer.append(pt + perp * thickness)
		arc_core.append(pt + perp * (thickness * 0.42))
	for i in range(steps, -1, -1):
		var u2: float = float(i) / float(steps)
		var q0b: Vector2 = p0.lerp(p1, u2)
		var q1b: Vector2 = p1.lerp(p2, u2)
		var ptb: Vector2 = q0b.lerp(q1b, u2)
		var thickness_b: float = sin(u2 * PI) * 5.0
		var perp_b: Vector2 = Vector2(0.52, 0.85).normalized()
		arc_outer.append(ptb + perp_b * thickness_b)
		arc_core.append(ptb + perp_b * (thickness_b * 0.35))

	_fx_canvas.draw_colored_polygon(arc_outer, Color(0.78, 0.86, 0.95, 0.48))
	_fx_canvas.draw_colored_polygon(arc_core, Color(0.98, 0.99, 1.0, 0.92))

	# Brass impact rays
	var ray_angles: Array = [-2.5, -1.8, -0.7, 0.4, 1.3, 2.2]
	for a in ray_angles:
		var dir: Vector2 = Vector2(cos(a), sin(a))
		_fx_canvas.draw_line(
			Vector2(cx, cy) + dir * 24.0,
			Vector2(cx, cy) + dir * 135.0,
			Color(0.95, 0.74, 0.30, 0.82),
			2.5,
			true
		)

	# Shield shatter splinters when shield_shattered is true
	if shield_shattered:
		var shards: Array = [
			[Vector2(85, -70), Vector2(125, -92), Vector2(110, -52)],
			[Vector2(105, 18), Vector2(148, 28), Vector2(124, 54)],
			[Vector2(-95, -55), Vector2(-132, -78), Vector2(-115, -36)],
			[Vector2(-80, 58), Vector2(-120, 82), Vector2(-90, 92)],
		]
		for s in shards:
			var spoly: PackedVector2Array = PackedVector2Array([
				Vector2(cx, cy) + s[0],
				Vector2(cx, cy) + s[1],
				Vector2(cx, cy) + s[2],
			])
			_fx_canvas.draw_colored_polygon(spoly, Color(0.45, 0.28, 0.16, 0.92))
			_fx_canvas.draw_polyline(spoly, Color(0.82, 0.65, 0.35, 0.95), 1.8, true)
