class_name AssetLoader
extends RefCounted

static var _tex_cache: Dictionary = {}
static var _warned_missing: Dictionary = {}


static func _disk_exists(res_path: String) -> bool:
	if res_path.is_empty():
		return false
	if FileAccess.file_exists(res_path):
		return true
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	return FileAccess.file_exists(abs_path)


static func load_tex(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D

	if FileAccess.file_exists(res_path + ".import") and ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			_tex_cache[res_path] = res
			return res as Texture2D

	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path) or FileAccess.file_exists(res_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			var tex: ImageTexture = ImageTexture.create_from_image(img)
			_tex_cache[res_path] = tex
			return tex

	if not _warned_missing.has(res_path):
		_warned_missing[res_path] = true
		push_warning("[AssetLoader] Missing texture: " + res_path)
	return null


static func load_portrait(char_id: String, variant: String = "neutral") -> Texture2D:
	if char_id.is_empty() or char_id == "narrator":
		return null
	var v: String = variant if not variant.is_empty() and variant != "none" else "neutral"
	var p_var: String = "res://assets/portraits/%s_%s.png" % [char_id, v]
	if _disk_exists(p_var):
		return load_tex(p_var)
	if v != "neutral":
		var p_neu: String = "res://assets/portraits/%s_neutral.png" % char_id
		if _disk_exists(p_neu):
			return load_tex(p_neu)
	var p_plain: String = "res://assets/portraits/%s.png" % char_id
	if _disk_exists(p_plain):
		return load_tex(p_plain)
	return null


static func load_fullbody(char_id: String) -> Texture2D:
	if char_id.is_empty() or char_id == "narrator":
		return null
	var p: String = "res://assets/fullbody/%s.png" % char_id
	if _disk_exists(p):
		return load_tex(p)
	return null


static func load_unit_token(char_id: String) -> Texture2D:
	if char_id.is_empty() or char_id == "narrator":
		return null
	var p_tok: String = "res://assets/units/%s_token.png" % char_id
	if _disk_exists(p_tok):
		return load_tex(p_tok)
	var p_raw: String = "res://assets/units/%s.png" % char_id
	if _disk_exists(p_raw):
		return load_tex(p_raw)
	return null


static func load_tileset() -> Texture2D:
	return load_tex("res://assets/tilesets/tactical_gothic_96.png")


static func load_map_bg(stage_id: String) -> Texture2D:
	var key: String = stage_id.strip_edges().to_lower()
	if key.begins_with("b1-01") or key.begins_with("b1_01"):
		return load_tex("res://assets/maps/b1_01_arena_22x16.png")
	if key.contains("overwatch") or key.contains("soren"):
		return load_tex("res://assets/maps/soren_overwatch_map.png")
	var cand_a: String = "res://assets/maps/%s.png" % key
	if _disk_exists(cand_a):
		return load_tex(cand_a)
	var cand_b: String = "res://assets/maps/%s.png" % key.replace("-", "_")
	if _disk_exists(cand_b):
		return load_tex(cand_b)
	return null


static func load_bg(bg_key: String) -> Texture2D:
	var key: String = bg_key.strip_edges().to_lower()
	if not bg_key.is_empty():
		var direct: String = "res://assets/backgrounds/" + bg_key
		if _disk_exists(direct):
			return load_tex(direct)
		var direct_png: String = "res://assets/backgrounds/%s.png" % key
		if _disk_exists(direct_png):
			return load_tex(direct_png)

	if key == "bg_audit_lecture_hall" or key.contains("coal") or key.contains("audit") or key.contains("lecture") or key.contains("hall") or key.contains("north_wing") or key.contains("room_4") or key.contains("cathedral") or key.contains("审计") or key.contains("圣堂"):
		return load_tex("res://assets/backgrounds/bg_audit_coal_hall.png")
	if key == "bg_mercy_hall_mortuary" or key.contains("mercy") or key.contains("morgue") or key.contains("mortuary") or key.contains("cistern") or key.contains("corpse") or key.contains("lamp") or key.contains("慈悲") or key.contains("停尸") or key.contains("墓") or key.contains("暗渠"):
		return load_tex("res://assets/backgrounds/bg_mercy_morgue_lamp.png")
	if key == "bg_bell_tower_rain_stall" or key.contains("bell") or key.contains("scribe") or key.contains("rain") or key.contains("market") or key.contains("bridge") or key.contains("tea") or key.contains("courtyard") or key.contains("tannery") or key.contains("钟楼") or key.contains("早市") or key.contains("代书") or key.contains("巷"):
		return load_tex("res://assets/backgrounds/bg_bell_tower_rain_stall.png")
	if key == "bg_east_wing_shed3" or key.contains("east") or key.contains("shed") or key.contains("arena") or key.contains("training") or key.contains("workshop") or key.contains("演武") or key.contains("木棚") or key.contains("工坊"):
		return load_tex("res://assets/backgrounds/bg_east_wing_shed3.png")
	return load_tex("res://assets/backgrounds/bg_audit_coal_hall.png")


static func load_cutscene_img(slot_id: String) -> Texture2D:
	var raw: String = slot_id.strip_edges()
	var low: String = raw.to_lower()
	var slug: String = low.replace("-", "_")
	for cand in [
		"res://assets/cutscenes/%s.png" % raw,
		"res://assets/cutscenes/%s.png" % low,
		"res://assets/cutscenes/%s.png" % slug
	]:
		if _disk_exists(cand):
			return load_tex(cand)

	if low.contains("b1-01") or low.contains("b1_01") or low.contains("cleave") or low.contains("shatter"):
		var p_b1: String = "res://assets/cutscenes/veo_b1_01_cleave.png"
		if _disk_exists(p_b1):
			return load_tex(p_b1)
	if low.contains("s1-01") or low.contains("s1_01") or low.contains("soren") or low.contains("statue"):
		var p_s1: String = "res://assets/cutscenes/veo_s1_01_a.png"
		if _disk_exists(p_s1):
			return load_tex(p_s1)
	return load_bg(slot_id)


static func load_card_art(card_id: String) -> Texture2D:
	if card_id.is_empty():
		return null
	var p1: String = "res://assets/cards/%s.png" % card_id
	if _disk_exists(p1):
		return load_tex(p1)
	var p2: String = "res://assets/cards/%s.png" % card_id.to_lower()
	if _disk_exists(p2):
		return load_tex(p2)
	return null
