class_name ThemeFactory
extends RefCounted

const COLOR_CHARCOAL: Color = Color("#141312")
const COLOR_CHARCOAL_DEEP: Color = Color("#0C0B0A")
const COLOR_CHARCOAL_PANEL: Color = Color("#1C1A17")
const COLOR_CHARCOAL_CARD: Color = Color("#24201B")
const COLOR_PARCHMENT: Color = Color("#EAE2D3")
const COLOR_PARCHMENT_MUTED: Color = Color("#B5AB99")
const COLOR_BRASS: Color = Color("#B5893A")
const COLOR_BRASS_BRIGHT: Color = Color("#DEB25E")
const COLOR_WAX_RED: Color = Color("#8F281E")
const COLOR_WAX_RED_BRIGHT: Color = Color("#B5382B")
const COLOR_STEEL_BLUE: Color = Color("#3B6E8C")

static var _cached_theme: Theme = null
static var _body_font: Font = null
static var _bold_font: Font = null
static var _serif_font: Font = null


static func _load_font_file(path: String) -> FontFile:
	var ff: FontFile = FontFile.new()
	if FileAccess.file_exists(path):
		var err: Error = ff.load_dynamic_font(path)
		if err == OK:
			return ff
		push_warning("[ThemeFactory] Failed to load font (" + str(err) + "): " + path)
	else:
		push_warning("[ThemeFactory] Font file not found: " + path)
	return null


static func _ensure_fonts() -> void:
	if _body_font != null:
		return
	var sans_raw: FontFile = _load_font_file("C:/Windows/Fonts/NotoSansSC-VF.ttf")
	var serif_raw: FontFile = _load_font_file("C:/Windows/Fonts/STZHONGS.TTF")

	if sans_raw != null:
		var fv_body: FontVariation = FontVariation.new()
		fv_body.base_font = sans_raw
		fv_body.variation_opentype = { "wght": 450 }
		if serif_raw != null:
			fv_body.fallbacks = [serif_raw]
		_body_font = fv_body

		var fv_bold: FontVariation = FontVariation.new()
		fv_bold.base_font = sans_raw
		fv_bold.variation_opentype = { "wght": 700 }
		if serif_raw != null:
			fv_bold.fallbacks = [serif_raw]
		_bold_font = fv_bold
	elif serif_raw != null:
		_body_font = serif_raw
		_bold_font = serif_raw
	else:
		_body_font = ThemeDB.fallback_font
		_bold_font = ThemeDB.fallback_font

	if serif_raw != null:
		var fv_serif: FontVariation = FontVariation.new()
		fv_serif.base_font = serif_raw
		if sans_raw != null:
			fv_serif.fallbacks = [sans_raw]
		_serif_font = fv_serif
	else:
		_serif_font = _bold_font


static func get_body_font() -> Font:
	_ensure_fonts()
	return _body_font


static func get_bold_font() -> Font:
	_ensure_fonts()
	return _bold_font


static func get_serif_font() -> Font:
	_ensure_fonts()
	return _serif_font


static func make_panel_box(
	bg_color: Color = COLOR_CHARCOAL_PANEL,
	border_color: Color = COLOR_BRASS,
	border_width: int = 1,
	radius: int = 4,
	pad_h: int = 14,
	pad_v: int = 10
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_button_box(
	bg_color: Color,
	border_color: Color,
	border_width: int = 1,
	radius: int = 3,
	pad_h: int = 14,
	pad_v: int = 8
) -> StyleBoxFlat:
	return make_panel_box(bg_color, border_color, border_width, radius, pad_h, pad_v)


static func make_parchment_box(alpha: float = 0.94, border_color: Color = COLOR_BRASS) -> StyleBoxFlat:
	var bg: Color = Color(COLOR_CHARCOAL.r, COLOR_CHARCOAL.g, COLOR_CHARCOAL.b, alpha)
	var sb: StyleBoxFlat = make_panel_box(bg, border_color, 1, 4, 16, 12)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 8
	return sb


static func make_light_parchment_box(alpha: float = 0.96) -> StyleBoxFlat:
	var bg: Color = Color(COLOR_PARCHMENT.r, COLOR_PARCHMENT.g, COLOR_PARCHMENT.b, alpha)
	return make_panel_box(bg, COLOR_BRASS, 1, 4, 16, 12)


static func make_wax_seal_box(pad_h: int = 14, pad_v: int = 8) -> StyleBoxFlat:
	return make_panel_box(COLOR_WAX_RED, Color("#D19D52"), 1, 3, pad_h, pad_v)


static func build_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	_ensure_fonts()

	var t: Theme = Theme.new()
	t.default_font = _body_font
	t.default_font_size = 16

	t.set_color("font_color", "Label", COLOR_PARCHMENT)
	t.set_font("font", "Label", _body_font)
	t.set_font_size("font_size", "Label", 16)

	t.set_color("default_color", "RichTextLabel", COLOR_PARCHMENT)
	t.set_font("normal_font", "RichTextLabel", _body_font)
	t.set_font("bold_font", "RichTextLabel", _bold_font)
	t.set_font_size("normal_font_size", "RichTextLabel", 17)

	var panel_sb: StyleBoxFlat = make_parchment_box(0.95, Color(COLOR_BRASS.r, COLOR_BRASS.g, COLOR_BRASS.b, 0.65))
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", make_panel_box(COLOR_CHARCOAL_PANEL, Color(COLOR_BRASS.r, COLOR_BRASS.g, COLOR_BRASS.b, 0.45), 1, 4, 0, 0))

	var btn_norm: StyleBoxFlat = make_button_box(Color("#231F1B"), Color(COLOR_BRASS.r, COLOR_BRASS.g, COLOR_BRASS.b, 0.65), 1, 3, 14, 8)
	var btn_hover: StyleBoxFlat = make_button_box(Color("#322B22"), COLOR_BRASS_BRIGHT, 1, 3, 14, 8)
	var btn_press: StyleBoxFlat = make_button_box(Color("#181512"), COLOR_BRASS, 1, 3, 14, 8)
	var btn_dis: StyleBoxFlat = make_button_box(Color("#1A1816"), Color(0.35, 0.33, 0.30, 0.5), 1, 3, 14, 8)
	t.set_stylebox("normal", "Button", btn_norm)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_press)
	t.set_stylebox("focus", "Button", btn_hover)
	t.set_stylebox("disabled", "Button", btn_dis)
	t.set_color("font_color", "Button", COLOR_PARCHMENT)
	t.set_color("font_hover_color", "Button", COLOR_BRASS_BRIGHT)
	t.set_color("font_pressed_color", "Button", COLOR_PARCHMENT)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.52, 0.48, 0.7))
	t.set_font("font", "Button", _body_font)
	t.set_font_size("font_size", "Button", 15)

	var pb_bg: StyleBoxFlat = make_panel_box(Color("#0E0D0C"), Color(COLOR_BRASS.r, COLOR_BRASS.g, COLOR_BRASS.b, 0.45), 1, 2, 0, 0)
	var pb_fill: StyleBoxFlat = make_panel_box(COLOR_BRASS, COLOR_BRASS_BRIGHT, 0, 2, 0, 0)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)

	var tip_panel: StyleBoxFlat = make_panel_box(Color("#161412"), COLOR_BRASS, 1, 3, 10, 6)
	t.set_stylebox("panel", "TooltipPanel", tip_panel)
	t.set_color("font_color", "TooltipLabel", COLOR_PARCHMENT)
	t.set_font("font", "TooltipLabel", _body_font)
	t.set_font_size("font_size", "TooltipLabel", 14)

	_cached_theme = t
	return _cached_theme
