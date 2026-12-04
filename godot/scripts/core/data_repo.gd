class_name DataRepo
extends RefCounted

var ssot: Dictionary = {}
var roster: Dictionary = {}
var char_by_id: Dictionary = {}
var manifest: Dictionary = {}
var cards: Array = []
var card_by_id: Dictionary = {}
var districts: Array = []
var node_by_id: Dictionary = {}

var _data_root: String = ""


func _read_json_dict(abs_path: String) -> Dictionary:
	if not FileAccess.file_exists(abs_path):
		push_warning("[DataRepo] JSON file missing: " + abs_path)
		return {}
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		push_warning("[DataRepo] Cannot open JSON file: " + abs_path)
		return {}
	var text_data: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text_data)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_warning("[DataRepo] Invalid JSON root dictionary: " + abs_path)
	return {}


func _default_districts() -> Array:
	return [
		{
			"id": "d1_monastery",
			"name": "圣三一修道院与演武场",
			"subtitle": "东翼三号木棚 · 八角黄沙擂台 · 军械坊",
			"pos_norm": [0.78, 0.28],
			"node_ids": ["S1-01", "B1-01", "W1-01"]
		},
		{
			"id": "d2_bell_square",
			"name": "钟楼广场与铁砧桥早市",
			"subtitle": "西钟楼阁楼赌盘 · 羊杂汤摊 · 两便士代书摊",
			"pos_norm": [0.54, 0.62],
			"node_ids": ["S1-02", "S1-07", "S1-08"]
		},
		{
			"id": "d3_audit_hall",
			"name": "圣座审计院与大圣堂银像",
			"subtitle": "三百尺纯银圣母像 · 888张领条 · 四号秘库",
			"pos_norm": [0.48, 0.42],
			"node_ids": ["S1-03", "S1-05", "S1-06"]
		},
		{
			"id": "d4_tannery_alley",
			"name": "下城硝皮窄巷",
			"subtitle": "灰鹫军属信局 · 染皮污水沟 · 十息截杀局",
			"pos_norm": [0.74, 0.72],
			"node_ids": ["B1-02"]
		},
		{
			"id": "d5_ancient_aqueduct",
			"name": "地下三层古暗渠",
			"subtitle": "白银圣徒铅棺墓园 · 37口铅棺 · 蓄水池祭台",
			"pos_norm": [0.24, 0.68],
			"node_ids": ["S1-04", "B1-03", "W1-02"]
		},
		{
			"id": "d6_mercy_northgate",
			"name": "慈悲堂与北门蒸汽车站",
			"subtitle": "老巴德尔停尸房 · 裁判所死牢 · 黑帆港专列",
			"pos_norm": [0.22, 0.28],
			"node_ids": ["B1-04", "W1-03", "S1-09", "S1-10", "Skirmish-01"]
		}
	]


func load_all() -> bool:
	_data_root = ProjectSettings.globalize_path("res://../data")
	while _data_root.ends_with("/") or _data_root.ends_with("\\"):
		_data_root = _data_root.substr(0, _data_root.length() - 1)

	ssot = _read_json_dict(_data_root + "/ssot/world_ssot_ledger.json")
	roster = _read_json_dict(_data_root + "/ssot/characters_roster_v1.json")
	manifest = _read_json_dict(_data_root + "/vol01_grey_tower/volume_01_manifest.json")
	var cards_doc: Dictionary = _read_json_dict(_data_root + "/vol01_grey_tower/ledger_cards_v1.json")

	char_by_id.clear()
	var chars_arr: Variant = roster.get("characters", [])
	if chars_arr is Array:
		for item in chars_arr:
			if item is Dictionary:
				var cid: String = str((item as Dictionary).get("char_id", ""))
				if not cid.is_empty():
					char_by_id[cid] = item

	card_by_id.clear()
	cards = []
	var raw_cards: Variant = cards_doc.get("cards", [])
	if raw_cards is Array:
		for c in raw_cards:
			if c is Dictionary:
				var cd: Dictionary = c as Dictionary
				cards.append(cd)
				var card_id: String = str(cd.get("card_id", ""))
				if not card_id.is_empty():
					card_by_id[card_id] = cd

	node_by_id.clear()
	var raw_nodes: Variant = manifest.get("nodes", [])
	if raw_nodes is Array:
		for n in raw_nodes:
			if n is Dictionary:
				var nd: Dictionary = n as Dictionary
				var nid: String = str(nd.get("node_id", ""))
				if not nid.is_empty():
					node_by_id[nid] = nd
				var aid: String = str(nd.get("alias_id", ""))
				if not aid.is_empty():
					node_by_id[aid] = nd

	var raw_districts: Variant = manifest.get("overwatch_districts", [])
	if raw_districts is Array and (raw_districts as Array).size() > 0:
		districts = (raw_districts as Array).duplicate(true)
	else:
		districts = _default_districts()

	return (not ssot.is_empty()) and (not roster.is_empty()) and (not manifest.is_empty()) and (cards.size() > 0)


func _resolve_vol01_file(node_id: String, subdir: String) -> String:
	var file_mapping: Dictionary = manifest.get("file_mapping", {})
	if file_mapping.has(node_id):
		return str(file_mapping[node_id])
	if node_by_id.has(node_id):
		var nd: Dictionary = node_by_id[node_id] as Dictionary
		var fp: String = str(nd.get("file_path", ""))
		if not fp.is_empty():
			return fp
	if node_id == "Skirmish-01" or node_id == "vol02_prelude_skirmish":
		return "tactical_stages/Skirmish-01_storm_sea_escort.json"
	var folder: String = _data_root + "/vol01_grey_tower/" + subdir
	var dir: DirAccess = DirAccess.open(folder)
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and fname.ends_with(".json") and fname.begins_with(node_id):
				dir.list_dir_end()
				return subdir + "/" + fname
			fname = dir.get_next()
		dir.list_dir_end()
	return ""


func load_story_node(node_id: String) -> Dictionary:
	var rel: String = _resolve_vol01_file(node_id, "story_nodes")
	if rel.is_empty():
		push_warning("[DataRepo] Cannot resolve story node: " + node_id)
		return {}
	return _read_json_dict(_data_root + "/vol01_grey_tower/" + rel)


func load_tactical_stage(stage_id: String) -> Dictionary:
	var rel: String = _resolve_vol01_file(stage_id, "tactical_stages")
	if rel.is_empty():
		push_warning("[DataRepo] Cannot resolve tactical stage: " + stage_id)
		return {}
	return _read_json_dict(_data_root + "/vol01_grey_tower/" + rel)


func get_node_meta(node_id: String) -> Dictionary:
	if node_by_id.has(node_id):
		return node_by_id[node_id] as Dictionary
	return {}


func get_character(char_id: String) -> Dictionary:
	if char_by_id.has(char_id):
		return char_by_id[char_id] as Dictionary
	return {}


func get_card(card_id: String) -> Dictionary:
	if card_by_id.has(card_id):
		return card_by_id[card_id] as Dictionary
	return {}


func get_district(dist_id: String) -> Dictionary:
	for d in districts:
		if d is Dictionary and str((d as Dictionary).get("id", "")) == dist_id:
			return d as Dictionary
	return {}
