class_name TacticalAI
extends RefCounted


static func plan_enemy_action(grid: Dictionary, units: Array, enemy: Dictionary, enabled_systems: Dictionary = {}) -> Dictionary:
	var sys_facing: bool = enabled_systems.is_empty() or bool(enabled_systems.get("facing", true))
	var sys_cover: bool = enabled_systems.is_empty() or bool(enabled_systems.get("cover", true))
	var sys_elev: bool = enabled_systems.is_empty() or bool(enabled_systems.get("elevation", true))

	var player_targets: Array = []
	for u in units:
		if bool(u.get("alive", false)) and str(u.get("faction", "")) == "player" and not bool(u.get("non_combatant", false)):
			player_targets.append(u)

	var ex: int = int(enemy.get("x", 0))
	var ey: int = int(enemy.get("y", 0))
	var start_pos: Vector2i = Vector2i(ex, ey)
	if player_targets.is_empty():
		return {
			"move_path": [start_pos],
			"dest": start_pos,
			"target_uid": "",
			"skill": {},
		}

	var active_skill: Dictionary = {}
	for sk in enemy.get("skills", []):
		if str(sk.get("type", "")) == "active":
			active_skill = sk
			break

	var eff_range: int = maxi(1, int(active_skill.get("range", enemy.get("rng", 1))))
	var min_range: int = int(active_skill.get("range_min", 1))
	var reachable: Dictionary = CombatRules.compute_reachable_tiles(grid, units, enemy)

	var best_score: float = -1000000.0
	var best_dest: Vector2i = start_pos
	var best_target: Dictionary = {}

	for tile_pos in reachable.keys():
		var tile_info: Dictionary = reachable[tile_pos]
		for target in player_targets:
			var tx: int = int(target.get("x", 0))
			var ty: int = int(target.get("y", 0))
			var dist: int = CombatRules.manhattan(tile_pos.x, tile_pos.y, tx, ty)
			if dist >= min_range and dist <= eff_range:
				if eff_range >= 3 and CombatRules.has_smoke_between(grid, tile_pos.x, tile_pos.y, tx, ty):
					continue
				var angle: String = CombatRules.get_relative_hit_angle(
					tile_pos.x, tile_pos.y, tx, ty, str(target.get("facing", "east"))
				) if sys_facing else "front"
				var angle_bonus: float = 28.0 if angle == "back" else (14.0 if angle == "flank" else 0.0)
				var low_hp_bonus: float = maxf(0.0, 120.0 - float(target.get("hp", 100))) * 0.4
				var tile: Dictionary = CombatRules.get_tile_at(grid, tile_pos.x, tile_pos.y)
				var cover_bonus: float = float(tile.get("cover_def", 0)) * 3.0 if sys_cover else 0.0
				var elev_bonus: float = float(tile.get("elevation", 0)) * 5.0 if sys_elev else 0.0
				var score: float = 1000.0 + angle_bonus + low_hp_bonus + cover_bonus + elev_bonus - float(tile_info.get("cost", 0)) * 2.0
				if score > best_score:
					best_score = score
					best_dest = tile_pos
					best_target = target

	if best_target.is_empty():
		var nearest_target: Dictionary = player_targets[0]
		var nearest_dist: int = 999999
		for pt in player_targets:
			var d: int = CombatRules.manhattan(ex, ey, int(pt["x"]), int(pt["y"]))
			if d < nearest_dist:
				nearest_dist = d
				nearest_target = pt
		var min_post_dist: int = 999999
		for tile_pos in reachable.keys():
			var d2: int = CombatRules.manhattan(tile_pos.x, tile_pos.y, int(nearest_target["x"]), int(nearest_target["y"]))
			if d2 < min_post_dist:
				min_post_dist = d2
				best_dest = tile_pos

	var move_path: Array = CombatRules.reconstruct_path(reachable, best_dest)
	if move_path.is_empty():
		move_path = [start_pos]

	return {
		"move_path": move_path,
		"dest": best_dest,
		"target_uid": str(best_target.get("uid", "")) if not best_target.is_empty() else "",
		"skill": active_skill if not best_target.is_empty() else {},
	}
