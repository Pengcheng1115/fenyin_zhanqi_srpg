class_name CombatRules
extends RefCounted

const ZONE_LABEL_FALLBACK: Dictionary = {
	"cargo_hatch_extraction": "前舱保险舱口撤离区",
	"north_gangplank": "北侧登船跳板",
	"south_gangplank": "南侧登船跳板",
	"powder_barrels": "桐油松脂燃桶区",
}


static func coord_key(x: int, y: int) -> String:
	return "%d,%d" % [x, y]


static func manhattan(x1: int, y1: int, x2: int, y2: int) -> int:
	return absi(x1 - x2) + absi(y1 - y2)


static func classify_tile_category(symbol: String, spec: Dictionary) -> String:
	var tname: String = str(spec.get("name", ""))
	if symbol == "F" or tname.contains("白磷") or tname.contains("火海") or tname.contains("火酒") or tname.contains("燃火"):
		return "fire"
	if tname.contains("齿轮") or tname.contains("摆") or tname.contains("机械"):
		return "gear"
	if (bool(spec.get("destructible", false)) and (tname.contains("桶") or tname.contains("鲸油") or int(spec.get("explosion_damage", 0)) > 0)) or symbol == "O":
		return "barrel"
	if not bool(spec.get("passable", true)):
		if tname.contains("深水") or tname.contains("黑浪") or tname.contains("海") or tname.contains("深槽"):
			return "deep_water"
		if symbol == "#" or symbol == "X" or tname.contains("墙") or tname.contains("壁") or tname.contains("木棚") or tname.contains("围栏") or tname.contains("船舷"):
			return "wall"
		if symbol == "W":
			return "wall"
		return "obstacle"
	if int(spec.get("elevation", 0)) >= 1 or symbol == "^" or tname.contains("高台") or tname.contains("看台") or tname.contains("栈道"):
		return "elevated"
	if tname.contains("深沙") or tname.contains("沙坑") or (symbol == "~" and tname.contains("沙")):
		return "deep_sand"
	if symbol == "~" or tname.contains("水") or tname.contains("渠") or tname.contains("泥洼") or tname.contains("潮"):
		return "water"
	if symbol == "=" and tname.contains("木"):
		return "wood"
	if symbol == "." and tname.contains("沙"):
		return "sand"
	return "stone"


static func normalize_special_zones(input_zones: Variant) -> Array:
	var out: Array = []
	if input_zones == null:
		return out
	if input_zones is Array:
		for item in input_zones:
			if item is Dictionary:
				var coords: Array = []
				for c in item.get("coords", []):
					if c is Array and c.size() >= 2:
						coords.append(Vector2i(int(c[0]), int(c[1])))
				out.append({
					"zone_id": str(item.get("zone_id", "")),
					"name": str(item.get("name", "")),
					"coords": coords,
					"effect": str(item.get("effect", "")),
				})
		return out
	if input_zones is Dictionary:
		for zone_id in input_zones.keys():
			var raw_coords: Variant = input_zones[zone_id]
			if raw_coords is Array:
				var coords: Array = []
				for c in raw_coords:
					if c is Array and c.size() >= 2:
						coords.append(Vector2i(int(c[0]), int(c[1])))
				var zname: String = str(ZONE_LABEL_FALLBACK.get(zone_id, zone_id))
				out.append({
					"zone_id": str(zone_id),
					"name": zname,
					"coords": coords,
					"effect": "特殊战术区域：" + zname,
				})
	return out


static func parse_ascii_map(stage_script: Dictionary) -> Dictionary:
	var map_spec: Dictionary = stage_script.get("map_spec", {})
	var width: int = int(map_spec.get("width", 12))
	var height: int = int(map_spec.get("height", 10))
	var biome: String = str(map_spec.get("biome", ""))
	var ascii_rows: Array = map_spec.get("ascii_rows", [])
	var legend: Dictionary = map_spec.get("legend", {})
	var special_zones: Array = normalize_special_zones(map_spec.get("special_zones", []))

	var zone_lookup: Dictionary = {}
	for zone in special_zones:
		for c in zone.get("coords", []):
			var k: String = coord_key(c.x, c.y)
			if not zone_lookup.has(k):
				zone_lookup[k] = []
			zone_lookup[k].append(zone["zone_id"])

	var default_spec: Dictionary = {
		"name": "石板地面",
		"passable": true,
		"cover_def": 0,
		"move_cost": 1,
	}

	var tiles: Array = []
	for y in range(height):
		var row_str: String = str(ascii_rows[y]) if y < ascii_rows.size() else ""
		var row_tiles: Array = []
		for x in range(width):
			var symbol: String = row_str.substr(x, 1) if x < row_str.length() else "."
			var spec: Dictionary = legend.get(symbol, default_spec)
			var category: String = classify_tile_category(symbol, spec)
			var destructible: bool = bool(spec.get("destructible", false))
			var hp: int = int(spec.get("hp", 20 if destructible else 0))
			var exp_rad: int = int(spec.get("explosion_radius", 1 if category == "barrel" else 0))
			var exp_dmg: int = int(spec.get("explosion_damage", 28 if category == "barrel" else 0))
			var zids: Array = zone_lookup.get(coord_key(x, y), []).duplicate()

			row_tiles.append({
				"x": x,
				"y": y,
				"symbol": symbol,
				"name": str(spec.get("name", "地面")),
				"category": category,
				"passable": bool(spec.get("passable", true)),
				"cover_def": int(spec.get("cover_def", 0)),
				"elevation": int(spec.get("elevation", 0)),
				"move_cost": maxi(1, int(spec.get("move_cost", 1))),
				"destructible": destructible,
				"hp": hp,
				"max_hp": hp,
				"destroyed": false,
				"on_fire": (category == "fire" and symbol == "F"),
				"smoke_turns": 0,
				"explosion_radius": exp_rad,
				"explosion_damage": exp_dmg,
				"zone_ids": zids,
			})
		tiles.append(row_tiles)

	return {
		"width": width,
		"height": height,
		"biome": biome,
		"tiles": tiles,
		"special_zones": special_zones,
	}


static func get_tile_at(grid: Dictionary, x: int, y: int) -> Dictionary:
	var w: int = int(grid.get("width", 0))
	var h: int = int(grid.get("height", 0))
	if x < 0 or y < 0 or x >= w or y >= h:
		return {}
	var tiles: Array = grid.get("tiles", [])
	return tiles[y][x]


static func is_tile_walkable(tile: Dictionary) -> bool:
	if tile.is_empty():
		return false
	return bool(tile.get("passable", false)) or (bool(tile.get("destructible", false)) and bool(tile.get("destroyed", false)))


static func compute_facing_towards(from_x: int, from_y: int, to_x: int, to_y: int, fallback: String = "east") -> String:
	var dx: int = to_x - from_x
	var dy: int = to_y - from_y
	if dx == 0 and dy == 0:
		return fallback
	if absi(dx) >= absi(dy):
		return "east" if dx >= 0 else "west"
	return "south" if dy >= 0 else "north"


static func get_relative_hit_angle(attacker_x: int, attacker_y: int, defender_x: int, defender_y: int, defender_facing: String) -> String:
	var dx: int = attacker_x - defender_x
	var dy: int = attacker_y - defender_y
	if dx == 0 and dy == 0:
		return "front"
	var abs_x: int = absi(dx)
	var abs_y: int = absi(dy)
	match defender_facing:
		"west":
			if dx < 0 and abs_x >= abs_y:
				return "front"
			if dx > 0 and abs_x >= abs_y:
				return "back"
			return "flank"
		"east":
			if dx > 0 and abs_x >= abs_y:
				return "front"
			if dx < 0 and abs_x >= abs_y:
				return "back"
			return "flank"
		"north":
			if dy < 0 and abs_y >= abs_x:
				return "front"
			if dy > 0 and abs_y >= abs_x:
				return "back"
			return "flank"
		"south":
			if dy > 0 and abs_y >= abs_x:
				return "front"
			if dy < 0 and abs_y >= abs_x:
				return "back"
			return "flank"
	return "front"


static func parse_enabled_systems(stage_script: Dictionary) -> Dictionary:
	var br: Dictionary = stage_script.get("battle_rules", {})
	if not br.has("enabled_systems"):
		return {
			"move_attack": true,
			"facing": true,
			"shield": true,
			"elevation": true,
			"cover": true,
			"silver_erosion": true,
			"ammo_reload": true,
			"misfire": true,
		}
	var raw: Array = br.get("enabled_systems", [])
	var out: Dictionary = {
		"move_attack": false,
		"facing": false,
		"shield": false,
		"elevation": false,
		"cover": false,
		"silver_erosion": false,
		"ammo_reload": false,
		"misfire": false,
	}
	for s in raw:
		out[str(s)] = true
	return out


static func normalize_facing(raw_facing: String, fallback: String = "east") -> String:
	var f: String = raw_facing.strip_edges().to_lower()
	match f:
		"e", "east":
			return "east"
		"w", "west":
			return "west"
		"n", "north":
			return "north"
		"s", "south":
			return "south"
	return fallback


static func normalize_combat_skill(raw: Dictionary) -> Dictionary:
	var skill_id: String = str(raw.get("skill_id", raw.get("id", raw.get("name", "unnamed_skill"))))
	var effect: String = str(raw.get("effect", raw.get("desc", "")))
	var stype: String = str(raw.get("type", ""))
	if stype.is_empty():
		if skill_id.contains("passive") or effect.contains("被动"):
			stype = "passive"
		else:
			stype = "active"
	var rmin: int = int(raw.get("range_min", 1))
	var rmax: int = int(raw.get("range_max", raw.get("range", 0)))
	var has_rng: bool = raw.has("range") or raw.has("range_max")
	var out: Dictionary = {
		"skill_id": skill_id,
		"name": str(raw.get("name", skill_id)),
		"type": stype,
		"target_type": str(raw.get("target_type", "enemy")),
		"cost_erosion": int(raw.get("cost_erosion", 0)),
		"cooldown_turns": int(raw.get("cooldown_turns", 0)),
		"has_ammo": raw.has("ammo"),
		"ammo": int(raw.get("ammo", 0)),
		"ammo_cost": int(raw.get("ammo_cost", 0)),
		"has_range": has_rng,
		"range_min": rmin,
		"range_max": rmax,
		"range": rmax,
		"power_mult": float(raw.get("power_mult", 1.0)),
		"breaks_shield": bool(raw.get("breaks_shield", false)),
		"heal_amount": int(raw.get("heal_amount", 0)),
		"damage": int(raw.get("damage", 0)),
		"trigger_condition": str(raw.get("trigger_condition", "")),
		"trigger_erosion_pct": int(raw.get("trigger_erosion_pct", 0)),
		"effect": effect,
	}
	return out


static func build_active_unit(spec: Dictionary, faction: String, index: int, erosion_map: Dictionary) -> Dictionary:
	var stats: Dictionary = spec.get("stats", {})
	var uid_raw: String = str(spec.get("id", "unit"))
	var non_combatant: bool = bool(stats.get("non_combatant_observer", false))
	var raw_erosion: int = int(stats.get("initial_silver_erosion", stats.get("silver_erosion", 0)))
	var initial_erosion: int = raw_erosion
	if faction == "player" and erosion_map.has(uid_raw):
		initial_erosion = maxi(raw_erosion, int(erosion_map[uid_raw]))
	if uid_raw == "roland_wynne":
		initial_erosion = 0

	var fallback_facing: String = "west" if faction == "enemy" else "east"
	var raw_facing: String = str(spec.get("facing", stats.get("facing", fallback_facing)))
	var default_facing: String = normalize_facing(raw_facing, fallback_facing)
	var normalized_skills: Array = []
	var ammo_left: Dictionary = {}
	var first_ranged: int = 0
	for raw_sk in spec.get("skills", []):
		if raw_sk is Dictionary:
			var sk: Dictionary = normalize_combat_skill(raw_sk)
			normalized_skills.append(sk)
			if bool(sk["has_ammo"]):
				ammo_left[sk["skill_id"]] = int(sk["ammo"])
			if first_ranged == 0 and bool(sk["has_range"]) and int(sk["range"]) > 0:
				first_ranged = int(sk["range"])

	var unit_rng: int = int(stats.get("rng", first_ranged if first_ranged > 0 else 1))
	var spawn: Array = spec.get("spawn", [0, 0])
	var sx: int = int(spawn[0]) if spawn.size() >= 1 else 0
	var sy: int = int(spawn[1]) if spawn.size() >= 2 else 0
	var s_dr_pct: int = int(stats.get("shield_frontal_dr_pct", 0))
	if s_dr_pct <= 0 and stats.has("shield_front_dr"):
		s_dr_pct = roundi(float(stats["shield_front_dr"]) * 100.0)
	var s_hp: int = int(stats.get("shield_hp", 50 if s_dr_pct > 0 else 0))

	return {
		"uid": "%s_%s_%d" % [faction, uid_raw, index],
		"id": uid_raw,
		"name": str(spec.get("name", uid_raw)),
		"short_label": str(spec.get("short_label", str(spec.get("name", uid_raw)).left(2))),
		"is_commander": bool(spec.get("is_commander", false)),
		"is_boss": bool(spec.get("is_boss", false)),
		"role": str(spec.get("role", "")),
		"faction": faction,
		"x": sx,
		"y": sy,
		"facing": default_facing,
		"hp": int(stats.get("hp", 50)),
		"max_hp": int(stats.get("hp", 50)),
		"atk": int(stats.get("atk", 15)),
		"def": int(stats.get("def", 8)),
		"mov": int(stats.get("mov", 4)),
		"rng": unit_rng,
		"silver_seal_tier": int(stats.get("silver_seal_tier", 0)),
		"silver_erosion_pct": initial_erosion,
		"shield_type": str(stats.get("shield_type", "")),
		"shield_hp": s_hp,
		"shield_max_hp": s_hp,
		"shield_frontal_dr_pct": s_dr_pct,
		"shield_broken": false,
		"weapon": str(stats.get("weapon", "")),
		"non_combatant": non_combatant,
		"alive": true,
		"has_moved": false,
		"has_acted": non_combatant,
		"stunned_turns": 0,
		"blinded_turns": 0,
		"awakened": (uid_raw == "roland_wynne" and int(stats.get("silver_seal_tier", 1)) >= 2),
		"cooldowns": {},
		"ammo_left": ammo_left,
		"skills": normalized_skills,
		"status_label": str(stats.get("status", "")),
	}


static func get_skill_effective_range(unit: Dictionary, skill: Dictionary) -> int:
	if not skill.is_empty() and bool(skill.get("has_range", false)) and int(skill.get("range", 0)) > 0:
		return int(skill["range"])
	return maxi(1, int(unit.get("rng", 1)))


static func is_self_buff_skill(skill: Dictionary) -> bool:
	if skill.is_empty():
		return false
	if str(skill.get("skill_id", "")) == "overclock_erosion_90_96":
		return true
	if not bool(skill.get("has_range", false)) and int(skill.get("cost_erosion", 0)) > 0:
		return true
	return false


static func has_smoke_between(grid: Dictionary, x1: int, y1: int, x2: int, y2: int) -> bool:
	var steps: int = maxi(absi(x2 - x1), absi(y2 - y1))
	if steps <= 1:
		return false
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var sx: int = roundi(lerpf(float(x1), float(x2), t))
		var sy: int = roundi(lerpf(float(y1), float(y2), t))
		var tile: Dictionary = get_tile_at(grid, sx, sy)
		if not tile.is_empty() and int(tile.get("smoke_turns", 0)) > 0:
			return true
	return false


static func compute_reachable_tiles(grid: Dictionary, units: Array, mover: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var mx: int = int(mover.get("x", 0))
	var my: int = int(mover.get("y", 0))
	var start_pos: Vector2i = Vector2i(mx, my)
	result[start_pos] = {"pos": start_pos, "cost": 0, "parent": null}

	var mov: int = int(mover.get("mov", 0))
	if int(mover.get("stunned_turns", 0)) > 0 or mov <= 0:
		return result

	var occupied_by_other: Dictionary = {}
	var mover_uid: String = str(mover.get("uid", ""))
	var mover_faction: String = str(mover.get("faction", "player"))
	for u in units:
		if bool(u.get("alive", false)) and str(u.get("uid", "")) != mover_uid:
			occupied_by_other[Vector2i(int(u["x"]), int(u["y"]))] = u

	var best_cost: Dictionary = {start_pos: 0}
	var queue: Array = [{"pos": start_pos, "cost": 0}]
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	while queue.size() > 0:
		var best_idx: int = 0
		var best_c: int = int(queue[0]["cost"])
		for i in range(1, queue.size()):
			var c: int = int(queue[i]["cost"])
			if c < best_c:
				best_c = c
				best_idx = i
		var cur: Dictionary = queue[best_idx]
		queue.remove_at(best_idx)
		var cur_pos: Vector2i = cur["pos"]
		var cur_cost: int = int(cur["cost"])
		if cur_cost > int(best_cost.get(cur_pos, 999999)):
			continue

		for d in dirs:
			var np: Vector2i = cur_pos + d
			var tile: Dictionary = get_tile_at(grid, np.x, np.y)
			if tile.is_empty() or not is_tile_walkable(tile):
				continue
			if occupied_by_other.has(np):
				var occ: Dictionary = occupied_by_other[np]
				if str(occ.get("faction", "")) != mover_faction:
					continue
			var step_cost: int = maxi(1, int(tile.get("move_cost", 1)))
			var next_cost: int = cur_cost + step_cost
			if next_cost > mov:
				continue
			if next_cost < int(best_cost.get(np, 999999)):
				best_cost[np] = next_cost
				result[np] = {"pos": np, "cost": next_cost, "parent": cur_pos}
				queue.append({"pos": np, "cost": next_cost})

	for occ_pos in occupied_by_other.keys():
		if occ_pos != start_pos and result.has(occ_pos):
			result.erase(occ_pos)

	return result


static func reconstruct_path(reachable: Dictionary, dest: Vector2i) -> Array:
	var path: Array = []
	var cursor: Variant = dest
	while cursor != null and reachable.has(cursor):
		var info: Dictionary = reachable[cursor]
		path.push_front(info["pos"])
		cursor = info["parent"]
	return path


static func compute_attackable_targets(grid: Dictionary, units: Array, attacker: Dictionary, skill: Dictionary) -> Dictionary:
	var eff_range: int = get_skill_effective_range(attacker, skill)
	var min_range: int = int(skill.get("range_min", 1)) if not skill.is_empty() else 1
	var target_type: String = str(skill.get("target_type", "enemy")) if not skill.is_empty() else "enemy"
	var unit_uids: Array = []
	var tile_positions: Array = []
	var range_tiles: Array = []

	var ax: int = int(attacker.get("x", 0))
	var ay: int = int(attacker.get("y", 0))
	var afaction: String = str(attacker.get("faction", "player"))

	var w: int = int(grid.get("width", 0))
	var h: int = int(grid.get("height", 0))
	for ty in range(h):
		for tx in range(w):
			var dist_tile: int = manhattan(ax, ay, tx, ty)
			if dist_tile >= min_range and dist_tile <= eff_range:
				range_tiles.append(Vector2i(tx, ty))

	if target_type == "ally":
		for ally in units:
			if not bool(ally.get("alive", false)) or bool(ally.get("non_combatant", false)):
				continue
			if str(ally.get("faction", "")) != afaction:
				continue
			var lx: int = int(ally.get("x", 0))
			var ly: int = int(ally.get("y", 0))
			var dist_a: int = manhattan(ax, ay, lx, ly)
			if dist_a >= min_range and dist_a <= eff_range:
				unit_uids.append(str(ally.get("uid", "")))
		return {
			"unit_uids": unit_uids,
			"tile_positions": tile_positions,
			"range_tiles": range_tiles,
		}

	for target in units:
		if not bool(target.get("alive", false)) or bool(target.get("non_combatant", false)):
			continue
		var tfaction: String = str(target.get("faction", ""))
		if tfaction == afaction:
			continue
		if (afaction == "player" or afaction == "enemy") and tfaction == "npc":
			continue
		var tx2: int = int(target.get("x", 0))
		var ty2: int = int(target.get("y", 0))
		var dist: int = manhattan(ax, ay, tx2, ty2)
		if dist >= min_range and dist <= eff_range:
			if eff_range >= 3 and has_smoke_between(grid, ax, ay, tx2, ty2) and afaction == "enemy":
				continue
			unit_uids.append(str(target.get("uid", "")))

	if afaction == "player":
		var occupied: Dictionary = {}
		for u in units:
			if bool(u.get("alive", false)):
				occupied[Vector2i(int(u["x"]), int(u["y"]))] = true
		var tiles: Array = grid.get("tiles", [])
		for ty3 in range(h):
			for tx3 in range(w):
				var t: Dictionary = tiles[ty3][tx3]
				if not bool(t.get("destructible", false)) or bool(t.get("destroyed", false)):
					continue
				if occupied.has(Vector2i(tx3, ty3)):
					continue
				var dist_t: int = manhattan(ax, ay, tx3, ty3)
				if dist_t >= min_range and dist_t <= eff_range:
					tile_positions.append(Vector2i(tx3, ty3))

	return {
		"unit_uids": unit_uids,
		"tile_positions": tile_positions,
		"range_tiles": range_tiles,
	}


static func calculate_combat_damage(
	grid: Dictionary,
	attacker: Dictionary,
	defender: Dictionary,
	skill: Dictionary,
	use_silver_slug: bool,
	turn: int,
	enabled_systems: Dictionary = {}
) -> Dictionary:
	var sys_facing: bool = enabled_systems.is_empty() or bool(enabled_systems.get("facing", true))
	var sys_shield: bool = enabled_systems.is_empty() or bool(enabled_systems.get("shield", true))
	var sys_elev: bool = enabled_systems.is_empty() or bool(enabled_systems.get("elevation", true))
	var sys_cover: bool = enabled_systems.is_empty() or bool(enabled_systems.get("cover", true))
	var sys_erosion: bool = enabled_systems.is_empty() or bool(enabled_systems.get("silver_erosion", true))

	var ax: int = int(attacker.get("x", 0))
	var ay: int = int(attacker.get("y", 0))
	var dx: int = int(defender.get("x", 0))
	var dy: int = int(defender.get("y", 0))
	var attacker_tile: Dictionary = get_tile_at(grid, ax, ay)
	var defender_tile: Dictionary = get_tile_at(grid, dx, dy)
	var hit_angle: String = get_relative_hit_angle(ax, ay, dx, dy, str(defender.get("facing", "west"))) if sys_facing else "front"

	var notes: Array = []
	var skill_id: String = str(skill.get("skill_id", "basic_attack")) if not skill.is_empty() else "basic_attack"

	if str(skill.get("target_type", "enemy")) == "ally":
		var heal_val: int = maxi(10, int(skill.get("heal_amount", 28)))
		notes.append("战地医护包扎 +%d HP" % heal_val)
		return {
			"damage": 0,
			"heal": heal_val,
			"is_heal": true,
			"is_crit": false,
			"hit_angle": "ally",
			"ignored_shield": false,
			"shield_shattered": false,
			"shield_absorbed": 0,
			"used_silver_slug": false,
			"erosion_delta": 0,
			"notes": notes,
		}

	if (skill_id == "damp_flintlock_attempt" or skill_id == "damp_shotgun_ping") and turn == 1:
		notes.append("暗渠水汽溅湿引药池，弹丸未能击穿六角银鳞")
		return {
			"damage": 4,
			"is_crit": false,
			"hit_angle": hit_angle,
			"ignored_shield": false,
			"shield_shattered": false,
			"used_silver_slug": false,
			"erosion_delta": 0,
			"notes": notes,
		}

	var multiplier: float = float(skill.get("power_mult", 1.0)) if not skill.is_empty() else 1.0
	var breaks_sh: bool = bool(skill.get("breaks_shield", false)) if not skill.is_empty() else false
	var ignore_shield: bool = (hit_angle != "front") or breaks_sh
	var shatter_shield: bool = breaks_sh
	var is_crit: bool = false
	var erosion_delta: int = (int(skill.get("cost_erosion", 0)) if not skill.is_empty() else 0) if sys_erosion else 0

	if breaks_sh:
		is_crit = true
		notes.append("破盾战技直接粉碎正面圆盾防御")
	elif skill_id == "heavy_overhead_cleave":
		multiplier = 1.25
		if hit_angle != "front":
			shatter_shield = true
			notes.append("侧背重劈破防")
	elif skill_id == "backhand_sweep_calibrated":
		multiplier = 1.4
		if hit_angle != "front":
			shatter_shield = true
			is_crit = true
		notes.append("无滞反手横拉")
	elif skill_id == "crack_armor_force" or skill_id == "crack_armor_barrage":
		multiplier = 1.85
		ignore_shield = true
		shatter_shield = true
		is_crit = true
		notes.append("银印裂甲劲无视正面圆盾 45% 减伤并震碎护盾")
	elif skill_id == "sleeve_flintlock_shot":
		multiplier = 1.95
		ignore_shield = true
		is_crit = true
		notes.append("五寸袖铳十步破甲，击发后生成火药浓烟遮蔽视线")
	elif skill_id == "anatomical_dissection_strike":
		multiplier = 1.85 if hit_angle != "front" else 1.3
		if hit_angle != "front":
			is_crit = true
			notes.append("内圈滑步解剖弱点暴击")
	elif skill_id == "hook_sickle_deflection":
		multiplier = 1.65
		ignore_shield = true
		shatter_shield = true
		notes.append("挑镰卡刀破势并钉墙定身")
	elif skill_id == "magnesium_flash_lamp":
		multiplier = 0.7
		ignore_shield = true
		notes.append("三钱镁粉强光爆闪：目标致盲 2 回合，唤醒罗兰【解构之瞳】")
	elif skill_id == "deconstruct_eye_awakening":
		multiplier = 1.75
		ignore_shield = true
		is_crit = true
		notes.append("【解构之瞳】锁定应力死穴，弱点暴击")
	elif skill_id == "broadsword_leap_c3_execution":
		ignore_shield = true
		is_crit = true
		if int(defender.get("blinded_turns", 0)) > 0 or bool(attacker.get("awakened", false)):
			multiplier = 9.5
			notes.append("踏剑跃刺 45 度仰切第三颈椎 3mm 应力断层")
		else:
			multiplier = 1.8
			notes.append("先以强光灯致盲科林或觉醒解构之瞳可触发一击截髓暴击")
	elif skill_id == "double_thunderbuss_whale_oil":
		multiplier = 2.0
		ignore_shield = true
		shatter_shield = true
		is_crit = true
		notes.append("双管雷铳碎银喷射，附带破甲爆燃")
	elif skill_id == "narrow_door_100pct_martyrdom":
		multiplier = 10.0
		ignore_shield = true
		shatter_shield = true
		is_crit = true
		notes.append("100% 银化锁喉坠入两千度火海同归于尽")
	elif skill_id == "death_bell_buckshot" or skill_id == "experimental_copper_primer":
		multiplier = 1.45
		ignore_shield = true
		is_crit = true
		notes.append("定装霰弹/防潮底火穿甲暴击")
	elif skill_id == "waterproof_tar_flash":
		multiplier = 0.6
		ignore_shield = true
		notes.append("松脂闪光削弱闪避并驱散海雾")

	if sys_facing:
		if hit_angle == "flank":
			multiplier += 0.15
			notes.append("侧翼夹击 (+15% 绕盾)")
		elif hit_angle == "back":
			multiplier += 0.30
			is_crit = true
			notes.append("背刺弱点 (+30% 必暴无视盾牌)")

	if sys_elev:
		var a_elev: int = int(attacker_tile.get("elevation", 0))
		var d_elev: int = int(defender_tile.get("elevation", 0))
		if a_elev > d_elev:
			multiplier += 0.15
			notes.append("高地压制 (+15%)")

	if use_silver_slug:
		multiplier *= 1.4
		ignore_shield = true
		notes.append("【缚银破甲弹】+40% 破甲伤害")

	if sys_erosion and str(attacker.get("id", "")) == "old_balder" and int(attacker.get("silver_erosion_pct", 0)) >= 90:
		var bonus: float = 1.45 if int(attacker.get("silver_erosion_pct", 0)) >= 96 else 1.25
		multiplier *= bonus
		notes.append("银蚀开炉高燃增伤")

	var def_val: int = int(defender.get("def", 0))
	var effective_def: int = def_val
	if use_silver_slug:
		effective_def = roundi(float(def_val) * 0.45)
	elif ignore_shield:
		effective_def = roundi(float(def_val) * 0.7)

	var flat_cover_bonus: int = 0
	var pct_cover_dr: float = 0.0
	if sys_cover:
		var cover_def: int = int(defender_tile.get("cover_def", 0))
		flat_cover_bonus = cover_def * 2 if (cover_def > 0 and cover_def <= 5 and not ignore_shield) else 0
		pct_cover_dr = minf(0.35, float(cover_def) / 100.0) if (cover_def > 5 and not ignore_shield) else 0.0

	var atk_val: float = float(attacker.get("atk", 15))
	var skill_dmg: int = int(skill.get("damage", 0)) if not skill.is_empty() else 0
	var base_attack_power: float = atk_val * multiplier
	if skill_dmg > 0:
		base_attack_power = maxf(base_attack_power, float(skill_dmg) * (1.4 if use_silver_slug else 1.0))

	var raw_damage: int = maxi(6, roundi(base_attack_power - float(effective_def + flat_cover_bonus) * 0.45))
	if pct_cover_dr > 0.0:
		raw_damage = maxi(4, roundi(float(raw_damage) * (1.0 - pct_cover_dr)))
		notes.append("掩体减伤 %d%%" % roundi(pct_cover_dr * 100.0))

	var shield_dr: int = int(defender.get("shield_frontal_dr_pct", 0)) if sys_shield else 0
	var has_active_shield: bool = sys_shield and (not bool(defender.get("shield_broken", false))) and shield_dr > 0
	var shield_absorbed: int = 0
	if has_active_shield and not ignore_shield and hit_angle == "front":
		var dr_factor: float = 1.0 - float(shield_dr) / 100.0
		var blocked_dmg: int = maxi(3, roundi(float(raw_damage) * dr_factor))
		shield_absorbed = maxi(1, raw_damage - blocked_dmg)
		raw_damage = blocked_dmg
		notes.append("盾牌正面减伤 %d%%" % shield_dr)
		if int(defender.get("shield_hp", 0)) > 0 and (int(defender.get("shield_hp", 0)) - shield_absorbed) <= 0:
			shatter_shield = true
			notes.append("盾牌耐久耗尽碎裂")

	if str(defender.get("id", "")) == "colin_warr" and int(defender.get("blinded_turns", 0)) <= 0 and not bool(attacker.get("awakened", false)) and skill_id != "magnesium_flash_lamp" and skill_id != "broadsword_leap_c3_execution":
		raw_damage = maxi(4, roundi(float(raw_damage) * 0.25))
		notes.append("哥特拱券六角银鳞减伤 75%（需镁粉强光灯致盲破甲）")

	if int(attacker.get("blinded_turns", 0)) > 0:
		raw_damage = maxi(3, roundi(float(raw_damage) * 0.55))
		notes.append("致盲状态命中下降 (-45%)")

	return {
		"damage": raw_damage,
		"heal": 0,
		"is_heal": false,
		"is_crit": is_crit,
		"hit_angle": hit_angle,
		"ignored_shield": ignore_shield,
		"shield_shattered": has_active_shield and shatter_shield,
		"shield_absorbed": shield_absorbed,
		"used_silver_slug": use_silver_slug,
		"erosion_delta": erosion_delta,
		"notes": notes,
	}
