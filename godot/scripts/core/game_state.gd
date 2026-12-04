class_name GameState
extends RefCounted

var purse_coppers: int = 13
var silver_bullets: int = 0
var silver_quota: int = 0
var purchased_upgrades: Dictionary = {}
var unlock_all_demo: bool = false
var current_node_id: String = "S1-01"
var selected_district_id: String = "d1_monastery"
var completed_nodes: Dictionary = {}
var unlocked_cards: Array = []
var party_erosion: Dictionary = {
	"roland_wynne": 0,
	"calvin_claudius": 18,
	"arthur_leonhardt": 12,
	"toby_watt": 0,
	"old_balder": 82
}


func sync_from_repo(repo: DataRepo) -> void:
	if repo == null:
		return
	for cid in repo.char_by_id.keys():
		if not party_erosion.has(cid):
			var prof: Dictionary = repo.char_by_id[cid] as Dictionary
			party_erosion[cid] = int(prof.get("initial_silver_erosion_pct", 0))


func breakdown_coppers() -> Dictionary:
	var total: int = maxi(0, purse_coppers)
	var crowns: int = int(floor(float(total) / 240.0))
	var rem: int = total % 240
	var marks: int = int(floor(float(rem) / 12.0))
	var pennies: int = rem % 12
	return {
		"crowns": crowns,
		"marks": marks,
		"pennies": pennies
	}


func format_purse() -> String:
	var b: Dictionary = breakdown_coppers()
	return "%d 金王冠 · %d 银马克 · %d 铜便士" % [int(b["crowns"]), int(b["marks"]), int(b["pennies"])]


func get_erosion(char_id: String, fallback: int = 0) -> int:
	if party_erosion.has(char_id):
		return int(party_erosion[char_id])
	return fallback


func add_erosion(char_id: String, delta: int) -> void:
	if char_id == "roland_wynne":
		party_erosion[char_id] = 0
		return
	var cur: int = get_erosion(char_id, 0)
	party_erosion[char_id] = clampi(cur + delta, 0, 100)


func complete_node(node_id: String) -> void:
	if node_id.is_empty():
		return
	completed_nodes[node_id] = true


func is_node_completed(node_id: String) -> bool:
	return bool(completed_nodes.get(node_id, false))


func unlock_card(card_id: String) -> void:
	if card_id.is_empty():
		return
	if not unlocked_cards.has(card_id):
		unlocked_cards.append(card_id)


func is_card_unlocked(card_id: String) -> bool:
	return unlock_all_demo or unlocked_cards.has(card_id)


func is_node_accessible(node_id: String, repo: DataRepo) -> bool:
	if unlock_all_demo:
		return true
	if repo != null and bool(repo.manifest.get("playable_slice_only", false)):
		var slice: Array = repo.manifest.get("playable_slice_nodes", [])
		if not slice.is_empty():
			var sidx: int = slice.find(node_id)
			if sidx < 0:
				return false
			if sidx == 0 or is_node_completed(node_id) or node_id == current_node_id:
				return true
			return is_node_completed(str(slice[sidx - 1]))
	if node_id == "S1-01" or is_node_completed(node_id) or node_id == current_node_id:
		return true
	if repo == null:
		return false
	var seq: Array = repo.manifest.get("path_sequence", [])
	var idx: int = seq.find(node_id)
	if idx <= 0:
		return true
	var prev_id: String = str(seq[idx - 1])
	return is_node_completed(prev_id)


func add_silver_quota(delta: int) -> void:
	silver_quota = maxi(0, silver_quota + delta)


func spend_silver_quota(upgrade_id: String, cost: int) -> bool:
	if upgrade_id.is_empty() or purchased_upgrades.get(upgrade_id, false):
		return false
	if silver_quota < cost:
		return false
	silver_quota -= cost
	purchased_upgrades[upgrade_id] = true
	return true
