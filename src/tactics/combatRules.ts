import type {
  ActiveBattleUnit,
  CombatSkillSpec,
  DamageForecast,
  FacingDirection,
  HitAngle,
  NormalizedCombatSkill,
  ParsedMapGrid,
  ParsedTile,
  ReachableTileInfo,
  SpecialZoneSpec,
  SpecialZonesInput,
  TacticalStageScript,
  TileLegendSpec,
  TileTerrainCategory,
} from '../types';

export function coordKey(x: number, y: number): string {
  return String(x) + ',' + String(y);
}

export function manhattan(x1: number, y1: number, x2: number, y2: number): number {
  return Math.abs(x1 - x2) + Math.abs(y1 - y2);
}

export function classifyTileCategory(
  symbol: string,
  spec: TileLegendSpec
): TileTerrainCategory {
  const name = spec.name || '';
  if (symbol === 'F' || name.includes('白磷') || name.includes('火海') || name.includes('火酒') || name.includes('燃火')) {
    return 'fire';
  }
  if (name.includes('齿轮') || name.includes('摆') || name.includes('机械')) {
    return 'gear';
  }
  if (
    (spec.destructible && (name.includes('桶') || name.includes('鲸油') || (spec.explosion_damage || 0) > 0)) ||
    symbol === 'O'
  ) {
    return 'barrel';
  }
  if (!spec.passable) {
    if (name.includes('深水') || name.includes('黑浪') || name.includes('海') || name.includes('深槽') || symbol === 'W') {
      return 'deep_water';
    }
    if (symbol === '#' || symbol === 'X' || name.includes('墙') || name.includes('壁') || name.includes('围栏') || name.includes('船舷')) {
      return 'wall';
    }
    return 'obstacle';
  }
  if ((spec.elevation || 0) >= 1 || symbol === '^' || name.includes('高台') || name.includes('栈道')) {
    return 'elevated';
  }
  if (symbol === '~' || name.includes('水') || name.includes('渠') || name.includes('泥洼') || name.includes('潮')) {
    return 'water';
  }
  if (symbol === '.' && name.includes('沙')) {
    return 'sand';
  }
  return 'stone';
}

const ZONE_LABEL_FALLBACK: Record<string, string> = {
  cargo_hatch_extraction: '前舱保险舱口撤离区',
  north_gangplank: '北侧登船跳板',
  south_gangplank: '南侧登船跳板',
  powder_barrels: '桐油松脂燃桶区',
};

function normalizeSpecialZones(input: SpecialZonesInput | undefined): SpecialZoneSpec[] {
  if (!input) {
    return [];
  }
  if (Array.isArray(input)) {
    return input;
  }
  const out: SpecialZoneSpec[] = [];
  for (const [zoneId, coords] of Object.entries(input)) {
    if (Array.isArray(coords)) {
      out.push({
        zone_id: zoneId,
        name: ZONE_LABEL_FALLBACK[zoneId] || zoneId,
        coords,
        effect: '特殊战术区域：' + (ZONE_LABEL_FALLBACK[zoneId] || zoneId),
      });
    }
  }
  return out;
}

export function parseAsciiMap(script: TacticalStageScript): ParsedMapGrid {
  const { map_spec } = script;
  const height = map_spec.height;
  const width = map_spec.width;
  const specialZones = normalizeSpecialZones(map_spec.special_zones);

  const zoneLookup = new Map<string, string[]>();
  for (const zone of specialZones) {
    for (const coord of zone.coords) {
      const k = coordKey(coord[0], coord[1]);
      const arr = zoneLookup.get(k) || [];
      arr.push(zone.zone_id);
      zoneLookup.set(k, arr);
    }
  }

  const tiles: ParsedTile[][] = [];
  for (let y = 0; y < height; y++) {
    const rowStr = map_spec.ascii_rows[y] || '';
    const rowTiles: ParsedTile[] = [];
    for (let x = 0; x < width; x++) {
      const symbol = rowStr[x] || '.';
      const spec: TileLegendSpec = map_spec.legend[symbol] || {
        name: '石板地面',
        passable: true,
        cover_def: 0,
        move_cost: 1,
      };
      const category = classifyTileCategory(symbol, spec);
      const hp = typeof spec.hp === 'number' ? spec.hp : spec.destructible ? 20 : 0;

      rowTiles.push({
        x,
        y,
        symbol,
        name: spec.name,
        category,
        passable: Boolean(spec.passable),
        coverDef: Number(spec.cover_def || 0),
        elevation: Number(spec.elevation || 0),
        moveCost: Number(spec.move_cost || 1),
        destructible: Boolean(spec.destructible),
        hp,
        maxHp: hp,
        destroyed: false,
        onFire: category === 'fire' && symbol === 'F',
        smokeTurns: 0,
        explosionRadius: Number(spec.explosion_radius || (category === 'barrel' ? 1 : 0)),
        explosionDamage: Number(spec.explosion_damage || (category === 'barrel' ? 28 : 0)),
        zoneIds: zoneLookup.get(coordKey(x, y)) || [],
      });
    }
    tiles.push(rowTiles);
  }

  return {
    width,
    height,
    biome: map_spec.biome,
    tiles,
    specialZones,
  };
}

export function getTileAt(grid: ParsedMapGrid, x: number, y: number): ParsedTile | null {
  if (x < 0 || y < 0 || x >= grid.width || y >= grid.height) {
    return null;
  }
  return grid.tiles[y][x];
}

export function isTileWalkable(tile: ParsedTile): boolean {
  return tile.passable || (tile.destructible && tile.destroyed);
}

export function computeFacingTowards(
  fromX: number,
  fromY: number,
  toX: number,
  toY: number,
  fallback: FacingDirection = 'east'
): FacingDirection {
  const dx = toX - fromX;
  const dy = toY - fromY;
  if (dx === 0 && dy === 0) {
    return fallback;
  }
  if (Math.abs(dx) >= Math.abs(dy)) {
    return dx >= 0 ? 'east' : 'west';
  }
  return dy >= 0 ? 'south' : 'north';
}

export function getRelativeHitAngle(
  attackerX: number,
  attackerY: number,
  defenderX: number,
  defenderY: number,
  defenderFacing: FacingDirection
): HitAngle {
  const dx = attackerX - defenderX;
  const dy = attackerY - defenderY;
  if (dx === 0 && dy === 0) {
    return 'front';
  }
  const absX = Math.abs(dx);
  const absY = Math.abs(dy);

  switch (defenderFacing) {
    case 'west':
      if (dx < 0 && absX >= absY) return 'front';
      if (dx > 0 && absX >= absY) return 'back';
      return 'flank';
    case 'east':
      if (dx > 0 && absX >= absY) return 'front';
      if (dx < 0 && absX >= absY) return 'back';
      return 'flank';
    case 'north':
      if (dy < 0 && absY >= absX) return 'front';
      if (dy > 0 && absY >= absX) return 'back';
      return 'flank';
    case 'south':
      if (dy > 0 && absY >= absX) return 'front';
      if (dy < 0 && absY >= absX) return 'back';
      return 'flank';
  }
}

export function computeReachableTiles(
  grid: ParsedMapGrid,
  units: ActiveBattleUnit[],
  mover: ActiveBattleUnit
): Map<string, ReachableTileInfo> {
  const result = new Map<string, ReachableTileInfo>();
  const startKey = coordKey(mover.x, mover.y);
  result.set(startKey, { x: mover.x, y: mover.y, cost: 0, parentKey: null });

  if (mover.stunnedTurns > 0 || mover.mov <= 0) {
    return result;
  }

  const occupiedByOther = new Map<string, ActiveBattleUnit>();
  for (const u of units) {
    if (u.alive && u.uid !== mover.uid) {
      occupiedByOther.set(coordKey(u.x, u.y), u);
    }
  }

  const bestCost = new Map<string, number>();
  bestCost.set(startKey, 0);

  const queue: Array<{ x: number; y: number; cost: number }> = [
    { x: mover.x, y: mover.y, cost: 0 },
  ];

  const dirs: Array<[number, number]> = [
    [1, 0],
    [-1, 0],
    [0, 1],
    [0, -1],
  ];

  while (queue.length > 0) {
    queue.sort((a, b) => a.cost - b.cost);
    const cur = queue.shift()!;
    const curKey = coordKey(cur.x, cur.y);
    if (cur.cost > (bestCost.get(curKey) ?? Infinity)) {
      continue;
    }

    for (const [ox, oy] of dirs) {
      const nx = cur.x + ox;
      const ny = cur.y + oy;
      const tile = getTileAt(grid, nx, ny);
      if (!tile || !isTileWalkable(tile)) {
        continue;
      }

      const nKey = coordKey(nx, ny);
      const occupant = occupiedByOther.get(nKey);
      if (occupant && occupant.faction !== mover.faction) {
        continue;
      }

      const stepCost = Math.max(1, tile.moveCost);
      const nextCost = cur.cost + stepCost;
      if (nextCost > mover.mov) {
        continue;
      }

      if (nextCost < (bestCost.get(nKey) ?? Infinity)) {
        bestCost.set(nKey, nextCost);
        result.set(nKey, {
          x: nx,
          y: ny,
          cost: nextCost,
          parentKey: curKey,
        });
        queue.push({ x: nx, y: ny, cost: nextCost });
      }
    }
  }

  // 不能停在被其他单位占据的格子上（自身起点除外）
  for (const [key, unit] of occupiedByOther.entries()) {
    if (unit && key !== startKey) {
      result.delete(key);
    }
  }

  return result;
}

export function reconstructPath(
  reachable: Map<string, ReachableTileInfo>,
  destX: number,
  destY: number
): Array<{ x: number; y: number }> {
  const path: Array<{ x: number; y: number }> = [];
  let cursorKey: string | null = coordKey(destX, destY);
  while (cursorKey) {
    const info = reachable.get(cursorKey);
    if (!info) {
      break;
    }
    path.unshift({ x: info.x, y: info.y });
    cursorKey = info.parentKey;
  }
  return path;
}

export function hasSmokeBetween(
  grid: ParsedMapGrid,
  x1: number,
  y1: number,
  x2: number,
  y2: number
): boolean {
  const steps = Math.max(Math.abs(x2 - x1), Math.abs(y2 - y1));
  if (steps <= 1) {
    return false;
  }
  for (let i = 1; i < steps; i++) {
    const t = i / steps;
    const sx = Math.round(x1 + (x2 - x1) * t);
    const sy = Math.round(y1 + (y2 - y1) * t);
    const tile = getTileAt(grid, sx, sy);
    if (tile && tile.smokeTurns > 0) {
      return true;
    }
  }
  return false;
}

export function normalizeCombatSkill(raw: CombatSkillSpec): NormalizedCombatSkill {
  const skillId = raw.skill_id || raw.id || raw.name || 'unnamed_skill';
  const effect = raw.effect || raw.desc || '';
  let type = raw.type;
  if (!type) {
    if (skillId.includes('passive') || effect.includes('被动')) {
      type = 'passive';
    } else {
      type = 'active';
    }
  }
  return {
    skill_id: skillId,
    name: raw.name,
    type,
    cost_erosion: raw.cost_erosion,
    cooldown_turns: raw.cooldown_turns,
    ammo: raw.ammo,
    ammo_cost: raw.ammo_cost,
    range: raw.range,
    damage: raw.damage,
    trigger_condition: raw.trigger_condition,
    trigger_erosion_pct: raw.trigger_erosion_pct,
    effect,
  };
}

export function getSkillEffectiveRange(
  unit: ActiveBattleUnit,
  skill: NormalizedCombatSkill | null
): number {
  if (skill && typeof skill.range === 'number' && skill.range > 0) {
    return skill.range;
  }
  return Math.max(1, unit.rng);
}

export function isSelfBuffSkill(skill: NormalizedCombatSkill): boolean {
  if (skill.skill_id === 'overclock_erosion_90_96') {
    return true;
  }
  if (typeof skill.range !== 'number' && (skill.cost_erosion || 0) > 0) {
    return true;
  }
  return false;
}

export function computeAttackableTargets(
  grid: ParsedMapGrid,
  units: ActiveBattleUnit[],
  attacker: ActiveBattleUnit,
  skill: NormalizedCombatSkill | null
): { unitTargets: ActiveBattleUnit[]; tileTargets: ParsedTile[] } {
  const range = getSkillEffectiveRange(attacker, skill);
  const unitTargets: ActiveBattleUnit[] = [];
  const tileTargets: ParsedTile[] = [];

  for (const target of units) {
    if (!target.alive || target.nonCombatant) {
      continue;
    }
    if (target.faction === attacker.faction) {
      continue;
    }
    if (attacker.faction === 'player' && target.faction === 'npc') {
      continue;
    }
    if (attacker.faction === 'enemy' && target.faction === 'npc') {
      continue;
    }
    const dist = manhattan(attacker.x, attacker.y, target.x, target.y);
    if (dist <= range) {
      if (range >= 3 && hasSmokeBetween(grid, attacker.x, attacker.y, target.x, target.y)) {
        if (attacker.faction === 'enemy') {
          continue;
        }
      }
      unitTargets.push(target);
    }
  }

  if (attacker.faction === 'player') {
    for (let y = 0; y < grid.height; y++) {
      for (let x = 0; x < grid.width; x++) {
        const tile = grid.tiles[y][x];
        if (!tile.destructible || tile.destroyed) {
          continue;
        }
        const occupied = units.some((u) => u.alive && u.x === x && u.y === y);
        if (occupied) {
          continue;
        }
        if (manhattan(attacker.x, attacker.y, x, y) <= range) {
          tileTargets.push(tile);
        }
      }
    }
  }

  return { unitTargets, tileTargets };
}

export function calculateCombatDamage(params: {
  grid: ParsedMapGrid;
  attacker: ActiveBattleUnit;
  defender: ActiveBattleUnit;
  skill: NormalizedCombatSkill | null;
  useSilverSlug: boolean;
  turn: number;
}): DamageForecast {
  const { grid, attacker, defender, skill, useSilverSlug, turn } = params;
  const attackerTile = getTileAt(grid, attacker.x, attacker.y);
  const defenderTile = getTileAt(grid, defender.x, defender.y);
  const hitAngle = getRelativeHitAngle(
    attacker.x,
    attacker.y,
    defender.x,
    defender.y,
    defender.facing
  );

  const notes: string[] = [];
  const skillId = skill ? skill.skill_id : 'basic_attack';

  // B1-03 第一回合潮湿火铳哑火机制
  if (
    (skillId === 'damp_flintlock_attempt' || skillId === 'damp_shotgun_ping') &&
    turn === 1
  ) {
    notes.push('暗渠水汽溅湿引药池，弹丸未能击穿六角银鳞');
    return {
      damage: 4,
      isCrit: false,
      hitAngle,
      ignoredShield: false,
      shieldShattered: false,
      usedSilverSlug: false,
      erosionDelta: 0,
      notes,
    };
  }

  let multiplier = 1.0;
  let ignoreShield = hitAngle !== 'front';
  let shatterShield = false;
  let isCrit = false;
  const erosionDelta = Number(skill?.cost_erosion || 0);

  if (skillId === 'heavy_overhead_cleave') {
    multiplier = 1.25;
    if (hitAngle !== 'front') {
      shatterShield = true;
      notes.push('侧背重劈破防');
    }
  } else if (skillId === 'backhand_sweep_calibrated') {
    multiplier = 1.4;
    if (hitAngle !== 'front') {
      shatterShield = true;
      isCrit = true;
    }
    notes.push('无滞反手横拉');
  } else if (skillId === 'crack_armor_force' || skillId === 'crack_armor_barrage') {
    multiplier = 1.85;
    ignoreShield = true;
    shatterShield = true;
    isCrit = true;
    notes.push('银印裂甲劲无视正面圆盾 45% 减伤并震碎护盾');
  } else if (skillId === 'sleeve_flintlock_shot') {
    multiplier = 1.95;
    ignoreShield = true;
    isCrit = true;
    notes.push('五寸袖铳十步破甲，击发后生成火药浓烟遮蔽视线');
  } else if (skillId === 'anatomical_dissection_strike') {
    multiplier = hitAngle !== 'front' ? 1.85 : 1.3;
    if (hitAngle !== 'front') {
      isCrit = true;
      notes.push('内圈滑步解剖弱点暴击');
    }
  } else if (skillId === 'hook_sickle_deflection') {
    multiplier = 1.65;
    ignoreShield = true;
    shatterShield = true;
    notes.push('挑镰卡刀破势并钉墙定身');
  } else if (skillId === 'magnesium_flash_lamp') {
    multiplier = 0.7;
    ignoreShield = true;
    notes.push('三钱镁粉强光爆闪：目标致盲 2 回合，唤醒罗兰【解构之瞳】');
  } else if (skillId === 'deconstruct_eye_awakening') {
    multiplier = 1.75;
    ignoreShield = true;
    isCrit = true;
    notes.push('【解构之瞳】锁定应力死穴，弱点暴击');
  } else if (skillId === 'broadsword_leap_c3_execution') {
    ignoreShield = true;
    isCrit = true;
    if (defender.blindedTurns > 0 || attacker.awakened) {
      multiplier = 9.5;
      notes.push('踏剑跃刺 45 度仰切第三颈椎 3mm 应力断层！');
    } else {
      multiplier = 1.8;
      notes.push('先以强光灯致盲科林或觉醒解构之瞳可触发一击截髓暴击');
    }
  } else if (skillId === 'double_thunderbuss_whale_oil') {
    multiplier = 2.0;
    ignoreShield = true;
    shatterShield = true;
    isCrit = true;
    notes.push('双管雷铳碎银喷射，附带破甲爆燃');
  } else if (skillId === 'narrow_door_100pct_martyrdom') {
    multiplier = 10.0;
    ignoreShield = true;
    shatterShield = true;
    isCrit = true;
    notes.push('100% 银化锁喉坠入两千度火海同归于尽');
  } else if (skillId === 'death_bell_buckshot' || skillId === 'experimental_copper_primer') {
    multiplier = 1.45;
    ignoreShield = true;
    isCrit = true;
    notes.push('定装霰弹/防潮底火穿甲暴击');
  } else if (skillId === 'waterproof_tar_flash') {
    multiplier = 0.6;
    ignoreShield = true;
    notes.push('松脂闪光削弱闪避并驱散海雾');
  }

  if (hitAngle === 'flank') {
    multiplier += 0.2;
    notes.push('侧翼夹击 (+20%)');
  } else if (hitAngle === 'back') {
    multiplier += 0.35;
    isCrit = true;
    notes.push('背刺弱点 (+35%)');
  }

  if (attackerTile && defenderTile && attackerTile.elevation > defenderTile.elevation) {
    multiplier += 0.15;
    notes.push('高地压制 (+15%)');
  }

  if (useSilverSlug) {
    multiplier *= 1.4;
    ignoreShield = true;
    notes.push('【缚银破甲弹】+40% 破甲伤害');
  }

  // 老巴德尔高银蚀燃血增幅
  if (attacker.id === 'old_balder' && attacker.silverErosionPct >= 90) {
    const bonus = attacker.silverErosionPct >= 96 ? 1.45 : 1.25;
    multiplier *= bonus;
    notes.push('银蚀开炉高燃增伤');
  }

  const effectiveDef = useSilverSlug
    ? Math.round(defender.def * 0.45)
    : ignoreShield
      ? Math.round(defender.def * 0.7)
      : defender.def;

  const coverDef = defenderTile ? defenderTile.coverDef : 0;
  const flatCoverBonus = coverDef > 0 && coverDef <= 5 && !ignoreShield ? coverDef * 2 : 0;
  const pctCoverDr =
    coverDef > 5 && !ignoreShield ? Math.min(0.35, coverDef / 100) : 0;

  const baseAttackPower =
    skill && typeof skill.damage === 'number' && skill.damage > 0
      ? Math.max(attacker.atk * multiplier, skill.damage * (useSilverSlug ? 1.4 : 1.0))
      : attacker.atk * multiplier;

  let rawDamage = Math.max(
    6,
    Math.round(baseAttackPower - (effectiveDef + flatCoverBonus) * 0.45)
  );

  if (pctCoverDr > 0) {
    rawDamage = Math.max(4, Math.round(rawDamage * (1 - pctCoverDr)));
    notes.push('掩体减伤 ' + String(Math.round(pctCoverDr * 100)) + '%');
  }

  // 圆盾正面减伤
  const hasActiveShield =
    !defender.shieldBroken && defender.shieldFrontalDrPct > 0;
  if (hasActiveShield && !ignoreShield && hitAngle === 'front') {
    const drFactor = 1 - defender.shieldFrontalDrPct / 100;
    rawDamage = Math.max(3, Math.round(rawDamage * drFactor));
    notes.push('圆盾正面减伤 ' + String(defender.shieldFrontalDrPct) + '%');
  }

  // 科林六角银鳞 75% 拱券减伤（未致盲且未使用破防/解构之瞳时）
  if (
    defender.id === 'colin_warr' &&
    defender.blindedTurns <= 0 &&
    !attacker.awakened &&
    skillId !== 'magnesium_flash_lamp' &&
    skillId !== 'broadsword_leap_c3_execution'
  ) {
    rawDamage = Math.max(4, Math.round(rawDamage * 0.25));
    notes.push('哥特拱券六角银鳞减伤 75%（需镁粉强光灯致盲破甲）');
  }

  if (attacker.blindedTurns > 0) {
    rawDamage = Math.max(3, Math.round(rawDamage * 0.55));
    notes.push('致盲状态命中下降 (-45%)');
  }

  return {
    damage: rawDamage,
    isCrit,
    hitAngle,
    ignoredShield: ignoreShield,
    shieldShattered: hasActiveShield && shatterShield,
    usedSilverSlug: useSilverSlug,
    erosionDelta,
    notes,
  };
}

export interface EnemyActionPlan {
  movePath: Array<{ x: number; y: number }>;
  destX: number;
  destY: number;
  targetUid: string | null;
  skill: NormalizedCombatSkill | null;
}

export function planEnemyAction(
  grid: ParsedMapGrid,
  units: ActiveBattleUnit[],
  enemy: ActiveBattleUnit
): EnemyActionPlan {
  const playerTargets = units.filter(
    (u) => u.alive && u.faction === 'player' && !u.nonCombatant
  );
  if (playerTargets.length === 0) {
    return {
      movePath: [{ x: enemy.x, y: enemy.y }],
      destX: enemy.x,
      destY: enemy.y,
      targetUid: null,
      skill: null,
    };
  }

  const activeSkill =
    enemy.skills.find((s) => s.type === 'active') || null;
  const effRange = Math.max(1, activeSkill?.range || enemy.rng || 1);
  const reachable = computeReachableTiles(grid, units, enemy);

  let bestScore = -Infinity;
  let bestDest = { x: enemy.x, y: enemy.y };
  let bestTarget: ActiveBattleUnit | null = null;

  for (const tileInfo of reachable.values()) {
    for (const target of playerTargets) {
      const dist = manhattan(tileInfo.x, tileInfo.y, target.x, target.y);
      if (dist <= effRange) {
        if (effRange >= 3 && hasSmokeBetween(grid, tileInfo.x, tileInfo.y, target.x, target.y)) {
          continue;
        }
        const angle = getRelativeHitAngle(
          tileInfo.x,
          tileInfo.y,
          target.x,
          target.y,
          target.facing
        );
        const angleBonus = angle === 'back' ? 28 : angle === 'flank' ? 14 : 0;
        const lowHpBonus = Math.max(0, 120 - target.hp) * 0.4;
        const tile = getTileAt(grid, tileInfo.x, tileInfo.y);
        const coverBonus = (tile?.coverDef || 0) * 3;
        const score = 1000 + angleBonus + lowHpBonus + coverBonus - tileInfo.cost * 2;
        if (score > bestScore) {
          bestScore = score;
          bestDest = { x: tileInfo.x, y: tileInfo.y };
          bestTarget = target;
        }
      }
    }
  }

  if (!bestTarget) {
    // 若本回合打不到，向最近我方目标靠近
    let nearestTarget = playerTargets[0];
    let nearestDist = Infinity;
    for (const pt of playerTargets) {
      const d = manhattan(enemy.x, enemy.y, pt.x, pt.y);
      if (d < nearestDist) {
        nearestDist = d;
        nearestTarget = pt;
      }
    }
    let minPostMoveDist = Infinity;
    for (const tileInfo of reachable.values()) {
      const d = manhattan(tileInfo.x, tileInfo.y, nearestTarget.x, nearestTarget.y);
      if (d < minPostMoveDist) {
        minPostMoveDist = d;
        bestDest = { x: tileInfo.x, y: tileInfo.y };
      }
    }
  }

  const movePath = reconstructPath(reachable, bestDest.x, bestDest.y);
  return {
    movePath: movePath.length > 0 ? movePath : [{ x: enemy.x, y: enemy.y }],
    destX: bestDest.x,
    destY: bestDest.y,
    targetUid: bestTarget ? bestTarget.uid : null,
    skill: bestTarget ? activeSkill : null,
  };
}
