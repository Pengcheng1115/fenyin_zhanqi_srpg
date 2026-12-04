import { Application, Container, Graphics, Text, type FederatedPointerEvent } from 'pixi.js';
import { gameStore } from '../state/gameStore';
import type {
  ActiveBattleUnit,
  BattleLogEntry,
  BattlePhase,
  BattleStateSnapshot,
  BattleUnitSpec,
  FacingDirection,
  NormalizedCombatSkill,
  ParsedMapGrid,
  ParsedTile,
  ReachableTileInfo,
  TacticalBoardCallbacks,
  TacticalStageScript,
} from '../types';
import {
  calculateCombatDamage,
  computeAttackableTargets,
  computeFacingTowards,
  computeReachableTiles,
  coordKey,
  getTileAt,
  isSelfBuffSkill,
  manhattan,
  normalizeCombatSkill,
  parseAsciiMap,
  planEnemyAction,
} from './combatRules';

interface FloatingFxItem {
  container: Container;
  vy: number;
  life: number;
  maxLife: number;
}

const FONT_UI =
  '"Inter", "PingFang SC", "Microsoft YaHei UI", "Noto Sans SC", sans-serif';
const FONT_MONO =
  '"JetBrains Mono", "Cascadia Code", Consolas, monospace';

function buildActiveUnit(
  spec: BattleUnitSpec,
  faction: 'player' | 'enemy' | 'npc',
  index: number,
  storeErosionMap: Record<string, number>
): ActiveBattleUnit {
  const stats = spec.stats;
  const nonCombatant = Boolean(stats.non_combatant_observer);
  const storeErosion = storeErosionMap[spec.id];
  const rawErosion = Number(stats.initial_silver_erosion ?? stats.silver_erosion ?? 0);
  const initialErosion =
    faction === 'player' && typeof storeErosion === 'number'
      ? Math.max(rawErosion, storeErosion)
      : rawErosion;

  const defaultFacing: FacingDirection =
    stats.facing || (faction === 'enemy' ? 'west' : 'east');

  const normalizedSkills = (spec.skills || []).map(normalizeCombatSkill);
  const ammoLeft: Record<string, number> = {};
  for (const sk of normalizedSkills) {
    if (typeof sk.ammo === 'number') {
      ammoLeft[sk.skill_id] = sk.ammo;
    }
  }
  const firstRangedSkill = normalizedSkills.find(
    (sk) => typeof sk.range === 'number' && sk.range > 0
  );
  const unitRng = Number(stats.rng || firstRangedSkill?.range || 1);

  return {
    uid: faction + '_' + spec.id + '_' + String(index),
    id: spec.id,
    name: spec.name,
    role: spec.role,
    faction,
    x: spec.spawn[0],
    y: spec.spawn[1],
    facing: defaultFacing,
    hp: Number(stats.hp || 50),
    maxHp: Number(stats.hp || 50),
    atk: Number(stats.atk || 15),
    def: Number(stats.def || 8),
    mov: Number(stats.mov || 3),
    rng: unitRng,
    silverSealTier: Number(stats.silver_seal_tier || 0),
    silverErosionPct: spec.id === 'roland_wynne' ? 0 : initialErosion,
    shieldFrontalDrPct: Number(stats.shield_frontal_dr_pct || 0),
    shieldBroken: false,
    weapon: String(stats.weapon || ''),
    nonCombatant,
    alive: true,
    hasMoved: false,
    hasActed: nonCombatant,
    stunnedTurns: 0,
    blindedTurns: 0,
    awakened: spec.id === 'roland_wynne' && Number(stats.silver_seal_tier || 1) >= 2,
    cooldowns: {},
    ammoLeft,
    skills: normalizedSkills,
    statusLabel: typeof stats.status === 'string' ? stats.status : '',
  };
}

function matchesDialogueCondition(rawCondition: string, conditionKey: string): boolean {
  if (!rawCondition) {
    return false;
  }
  if (rawCondition === conditionKey) {
    return true;
  }
  const c = rawCondition;
  if (conditionKey === 'turn == 1') {
    return c.includes('第1回合') || c.includes('第 1 回合');
  }
  if (conditionKey === 'turn == 2') {
    return c.includes('第2回合') || c.includes('第 2 回合') || c.includes('第2至3回合');
  }
  if (conditionKey === 'turn == 4') {
    return c.includes('第4回合') || c.includes('第 4 回合');
  }
  if (conditionKey === 'turn == 6') {
    return c.includes('第6回合') || c.includes('第 6 回合');
  }
  if (conditionKey === 'on_barrel_detonated') {
    return c.includes('引爆') || c.includes('松脂桶') || c.includes('鲸油桶') || c.includes('警哨柱');
  }
  if (conditionKey === 'on_boss_engaged') {
    return c.includes('卡索交战') || c.includes('交战') || c.includes('拔刀对峙');
  }
  if (conditionKey === 'on_victory') {
    return c.includes('胜利') || c.includes('击败伊芙琳') || c.includes('全灭');
  }
  if (conditionKey === 'on_pos_x7') {
    return c.includes('x>=7');
  }
  if (conditionKey === 'on_pos_x11') {
    return c.includes('x>=11');
  }
  if (conditionKey === 'on_pos_y9') {
    return c.includes('y<=9');
  }
  if (conditionKey === 'on_boss_hp_70') {
    return c.includes('70%');
  }
  if (conditionKey === 'on_boss_hp_45') {
    return c.includes('45%');
  }
  if (conditionKey.startsWith('on_skill_name:')) {
    const skName = conditionKey.slice('on_skill_name:'.length);
    return skName.length > 0 && c.includes(skName);
  }
  return false;
}

function getTileColors(tile: ParsedTile): {
  top: number;
  side: number;
  border: number;
  accent: number;
} {
  if (tile.destroyed) {
    return { top: 0x2a2724, side: 0x1a1816, border: 0x47413a, accent: 0x645c52 };
  }
  switch (tile.category) {
    case 'sand':
      return { top: 0x3b3328, side: 0x262018, border: 0x564a3a, accent: 0x8b775c };
    case 'water':
      return { top: 0x1b303c, side: 0x112028, border: 0x2c4c5d, accent: 0x5c8da6 };
    case 'deep_water':
      return { top: 0x0d1720, side: 0x080e14, border: 0x1b2d3c, accent: 0x385770 };
    case 'fire':
      return { top: 0x4f1e18, side: 0x31110d, border: 0x8a3124, accent: 0xd97706 };
    case 'gear':
      return { top: 0x392f22, side: 0x251e16, border: 0x735b38, accent: 0xb4833e };
    case 'elevated':
      return { top: 0x353c48, side: 0x1e242c, border: 0x5d6a7f, accent: 0x94a3b8 };
    case 'wall':
      return { top: 0x12151b, side: 0x090b0e, border: 0x232833, accent: 0x333c4c };
    case 'barrel':
      return { top: 0x4b2920, side: 0x2c1610, border: 0x8c422f, accent: 0xd97706 };
    case 'obstacle':
      return { top: 0x282625, side: 0x171514, border: 0x4b4642, accent: 0x78716c };
    case 'stone':
    default:
      return { top: 0x222731, side: 0x15181f, border: 0x353d4c, accent: 0x64748b };
  }
}

function getUnitBadgeText(name: string): string {
  const clean = name.replace(/·/g, '');
  if (clean.includes('科林')) return '科';
  if (clean.includes('巴克')) return '巴';
  if (clean.includes('克劳斯')) return '克';
  if (clean.includes('罗兰')) return '罗';
  if (clean.includes('加尔文')) return '加';
  if (clean.includes('亚瑟')) return '亚';
  if (clean.includes('托比')) return '托';
  if (clean.includes('老巴德尔')) return '老';
  if (clean.includes('小伊恩')) return '伊';
  if (clean.includes('小泥鳅')) return '泥';
  if (clean.includes('伊芙琳')) return '鸦';
  if (clean.includes('薇薇安')) return '薇';
  if (clean.includes('唐纳德')) return '唐';
  if (clean.includes('博尔吉亚')) return '鲨';
  return clean.slice(0, 1) || '兵';
}

export class TacticalBoardController {
  private container: HTMLElement;
  private stageScript: TacticalStageScript;
  private callbacks: TacticalBoardCallbacks;

  private app: Application | null = null;
  private destroyed = false;
  private resizeObserver: ResizeObserver | null = null;

  private worldRoot: Container = new Container();
  private terrainLayer: Container = new Container();
  private zoneLayer: Container = new Container();
  private highlightLayer: Container = new Container();
  private unitLayer: Container = new Container();
  private fxLayer: Container = new Container();

  private grid!: ParsedMapGrid;
  private units: ActiveBattleUnit[] = [];
  private turn = 1;
  private phase: BattlePhase = 'player_turn';
  private outcomeReason = '';

  private selectedUnitUid: string | null = null;
  private selectedSkillId: string | null = null;
  private useSilverSlugAmmo = false;
  private ammoSpentThisBattle = 0;

  private reachableMap: Map<string, ReachableTileInfo> = new Map();
  private attackableUnitUids: Set<string> = new Set();
  private attackableTileKeys: Set<string> = new Set();

  private moveBackup: {
    uid: string;
    x: number;
    y: number;
    facing: FacingDirection;
  } | null = null;

  private hoveredCoord: { x: number; y: number } | null = null;
  private logs: BattleLogEntry[] = [];
  private logCounter = 1;

  private triggeredDialogueIds: Set<string> = new Set();
  private firstShieldBrokenTriggered = false;
  private animTime = 0;
  private floatingFx: FloatingFxItem[] = [];

  private tileSize = 48;
  private boardOffsetX = 0;
  private boardOffsetY = 0;

  constructor(
    container: HTMLElement,
    stageScript: TacticalStageScript,
    callbacks: TacticalBoardCallbacks = {}
  ) {
    this.container = container;
    this.stageScript = stageScript;
    this.callbacks = callbacks;
    this.resetInternalState();
  }

  private resetInternalState(): void {
    this.grid = parseAsciiMap(this.stageScript);
    const storeErosion = gameStore.getState().partyErosion;

    this.units = [
      ...this.stageScript.units_player.map((u, idx) =>
        buildActiveUnit(u, 'player', idx, storeErosion)
      ),
      ...this.stageScript.units_enemy.map((u, idx) =>
        buildActiveUnit(u, 'enemy', idx, storeErosion)
      ),
      ...(this.stageScript.units_npc || []).map((u, idx) =>
        buildActiveUnit(u, 'npc', idx, storeErosion)
      ),
    ];

    this.turn = 1;
    this.phase = 'player_turn';
    this.outcomeReason = '';
    this.selectedUnitUid = null;
    this.selectedSkillId = null;
    this.useSilverSlugAmmo = false;
    this.ammoSpentThisBattle = 0;
    this.moveBackup = null;
    this.reachableMap.clear();
    this.attackableUnitUids.clear();
    this.attackableTileKeys.clear();
    this.logs = [];
    this.triggeredDialogueIds.clear();
    this.firstShieldBrokenTriggered = false;
    this.floatingFx = [];

    this.addLog(
      'system',
      '进入战术关 [' +
        this.stageScript.stage_id +
        '] ' +
        this.stageScript.title +
        '（回合上限 ' +
        String(this.stageScript.battle_rules.turn_limit) +
        '）'
    );

    const firstPlayable = this.units.find(
      (u) => u.alive && u.faction === 'player' && !u.nonCombatant
    );
    if (firstPlayable) {
      this.selectUnitInternal(firstPlayable.uid, false);
    }
  }

  public async init(): Promise<void> {
    if (this.destroyed) {
      return;
    }
    const app = new Application();
    const width = Math.max(480, this.container.clientWidth || 760);
    const height = Math.max(420, this.container.clientHeight || 560);

    await app.init({
      width,
      height,
      backgroundColor: 0x0e1014,
      antialias: true,
      resolution: Math.min(window.devicePixelRatio || 1, 2),
      autoDensity: true,
    });

    if (this.destroyed) {
      app.destroy({ removeView: true }, true);
      return;
    }

    this.app = app;
    this.container.innerHTML = '';
    app.canvas.style.display = 'block';
    app.canvas.style.width = '100%';
    app.canvas.style.height = '100%';
    this.container.appendChild(app.canvas);

    this.worldRoot = new Container();
    this.terrainLayer = new Container();
    this.zoneLayer = new Container();
    this.highlightLayer = new Container();
    this.unitLayer = new Container();
    this.fxLayer = new Container();

    this.worldRoot.addChild(
      this.terrainLayer,
      this.zoneLayer,
      this.highlightLayer,
      this.unitLayer,
      this.fxLayer
    );
    app.stage.addChild(this.worldRoot);

    app.stage.eventMode = 'static';
    app.stage.hitArea = app.screen;
    app.stage.on('pointerdown', (e) => this.handlePointerDown(e));
    app.stage.on('pointermove', (e) => this.handlePointerMove(e));

    app.ticker.add((ticker) => {
      this.animTime += ticker.deltaMS * 0.001;
      this.updateFloatingFx(ticker.deltaMS * 0.001);
    });

    if (typeof ResizeObserver !== 'undefined') {
      this.resizeObserver = new ResizeObserver(() => {
        this.handleResize();
      });
      this.resizeObserver.observe(this.container);
    }

    this.recomputeBoardLayout();
    this.renderAll();
    this.triggerStageDialogues('pre_battle');
    this.triggerStageDialogues('turn == 1');
    this.emitSnapshot();
  }

  public destroy(): void {
    this.destroyed = true;
    if (this.resizeObserver) {
      this.resizeObserver.disconnect();
      this.resizeObserver = null;
    }
    if (this.app) {
      this.app.destroy({ removeView: true }, { children: true, texture: true });
      this.app = null;
    }
  }

  public restartBattle(): void {
    this.resetInternalState();
    this.recomputeBoardLayout();
    this.renderAll();
    this.triggerStageDialogues('pre_battle');
    this.triggerStageDialogues('turn == 1');
    this.emitSnapshot();
  }

  private handleResize(): void {
    if (!this.app || this.destroyed) {
      return;
    }
    const width = Math.max(360, this.container.clientWidth || 720);
    const height = Math.max(320, this.container.clientHeight || 520);
    this.app.renderer.resize(width, height);
    this.app.stage.hitArea = this.app.screen;
    this.recomputeBoardLayout();
    this.renderAll();
  }

  private recomputeBoardLayout(): void {
    if (!this.app) {
      return;
    }
    const w = this.app.screen.width;
    const h = this.app.screen.height;
    const padX = 28;
    const padY = 28;
    const cellW = Math.floor((w - padX * 2) / Math.max(1, this.grid.width));
    const cellH = Math.floor((h - padY * 2) / Math.max(1, this.grid.height));
    this.tileSize = Math.max(28, Math.min(62, Math.min(cellW, cellH)));

    const totalW = this.tileSize * this.grid.width;
    const totalH = this.tileSize * this.grid.height;
    this.boardOffsetX = Math.floor((w - totalW) * 0.5);
    this.boardOffsetY = Math.floor((h - totalH) * 0.5);

    this.worldRoot.position.set(this.boardOffsetX, this.boardOffsetY);
  }

  private screenToGrid(globalX: number, globalY: number): { x: number; y: number } | null {
    const lx = globalX - this.boardOffsetX;
    const ly = globalY - this.boardOffsetY;
    const gx = Math.floor(lx / this.tileSize);
    const gy = Math.floor(ly / this.tileSize);
    if (gx < 0 || gy < 0 || gx >= this.grid.width || gy >= this.grid.height) {
      return null;
    }
    return { x: gx, y: gy };
  }

  private handlePointerMove(ev: FederatedPointerEvent): void {
    const coord = this.screenToGrid(ev.global.x, ev.global.y);
    const changed =
      (!coord && this.hoveredCoord) ||
      (coord &&
        (!this.hoveredCoord ||
          this.hoveredCoord.x !== coord.x ||
          this.hoveredCoord.y !== coord.y));
    if (changed) {
      this.hoveredCoord = coord;
      this.renderHighlights();
      this.emitSnapshot();
    }
  }

  private handlePointerDown(ev: FederatedPointerEvent): void {
    if (this.phase !== 'player_turn') {
      return;
    }
    const coord = this.screenToGrid(ev.global.x, ev.global.y);
    if (!coord) {
      return;
    }
    this.handleTileClick(coord.x, coord.y);
  }

  private handleTileClick(x: number, y: number): void {
    const clickedUnit = this.units.find((u) => u.alive && u.x === x && u.y === y);
    const selected = this.getSelectedUnit();

    // 1. 点击可攻击的敌方单位
    if (
      selected &&
      !selected.hasActed &&
      clickedUnit &&
      this.attackableUnitUids.has(clickedUnit.uid)
    ) {
      this.executeAttackOnUnit(selected, clickedUnit);
      return;
    }

    // 2. 点击可破坏地形格（如鲸油桶、演武木桩）
    const key = coordKey(x, y);
    if (selected && !selected.hasActed && !clickedUnit && this.attackableTileKeys.has(key)) {
      const tile = getTileAt(this.grid, x, y);
      if (tile) {
        this.executeAttackOnTile(selected, tile);
        return;
      }
    }

    // 3. 点击己方或场上单位以选中并查看属性
    if (clickedUnit) {
      if (clickedUnit.faction === 'player' && !clickedUnit.nonCombatant) {
        this.selectUnitInternal(clickedUnit.uid, true);
        return;
      }
      // 允许选中己方后点击己方自身使用自增益技能或取消选中
      this.addLog(
        'system',
        '侦查 [' +
          clickedUnit.name +
          ']：HP ' +
          String(clickedUnit.hp) +
          '/' +
          String(clickedUnit.maxHp) +
          '，防御 ' +
          String(clickedUnit.def) +
          (clickedUnit.shieldFrontalDrPct > 0 && !clickedUnit.shieldBroken
            ? '，正面持圆盾减伤 ' + String(clickedUnit.shieldFrontalDrPct) + '%'
            : '')
      );
      this.emitSnapshot();
      return;
    }

    // 4. 若当前单位尚未移动，点击蓝色可移动格移动过去
    if (selected && !selected.hasMoved && !selected.hasActed && this.reachableMap.has(key)) {
      if (x === selected.x && y === selected.y) {
        return;
      }
      this.moveBackup = {
        uid: selected.uid,
        x: selected.x,
        y: selected.y,
        facing: selected.facing,
      };
      selected.facing = computeFacingTowards(selected.x, selected.y, x, y, selected.facing);
      selected.x = x;
      selected.y = y;
      selected.hasMoved = true;

      const tile = getTileAt(this.grid, x, y);
      if (tile && tile.onFire) {
        selected.hp = Math.max(1, selected.hp - 10);
        this.spawnFloatingText(x, y, '灼烧 -10', 0xf97316);
        this.addLog('gimmick', selected.name + ' 踏入火酒烈焰，受到 10 点灼烧伤害。');
      }
      if (selected.x >= 7) {
        this.triggerStageDialogues('on_pos_x7');
      }
      if (selected.x >= 11) {
        this.triggerStageDialogues('on_pos_x11');
      }
      if (selected.y <= 9) {
        this.triggerStageDialogues('on_pos_y9');
      }

      this.recomputeSelectedOptions();
      this.renderAll();
      this.emitSnapshot();
    }
  }

  public selectUnit(uid: string): void {
    this.selectUnitInternal(uid, true);
  }

  private selectUnitInternal(uid: string, shouldRender: boolean): void {
    const unit = this.units.find((u) => u.uid === uid && u.alive);
    if (!unit) {
      return;
    }
    this.selectedUnitUid = unit.uid;
    this.selectedSkillId = null;
    this.recomputeSelectedOptions();
    if (shouldRender) {
      this.renderAll();
    }
    this.emitSnapshot();
  }

  public selectSkill(skillId: string | null): void {
    const unit = this.getSelectedUnit();
    if (!unit || unit.faction !== 'player' || unit.nonCombatant) {
      return;
    }

    if (skillId === null) {
      this.selectedSkillId = null;
      this.recomputeSelectedOptions();
      this.renderHighlights();
      this.emitSnapshot();
      return;
    }

    const skill = unit.skills.find((s) => s.skill_id === skillId);
    if (!skill || skill.type === 'passive' || skill.type === 'pre_battle') {
      return;
    }

    if ((unit.cooldowns[skill.skill_id] || 0) > 0) {
      this.addLog(
        'system',
        '技能【' +
          skill.name +
          '】尚在冷却（余 ' +
          String(unit.cooldowns[skill.skill_id]) +
          ' 回合）。'
      );
      this.emitSnapshot();
      return;
    }

    if (
      typeof unit.ammoLeft[skill.skill_id] === 'number' &&
      unit.ammoLeft[skill.skill_id] <= 0
    ) {
      this.addLog('system', '技能【' + skill.name + '】弹药已耗尽。');
      this.emitSnapshot();
      return;
    }

    if (typeof skill.ammo_cost === 'number' && skill.ammo_cost > 0) {
      const availSlugs = gameStore.getState().silverPiercingAmmo - this.ammoSpentThisBattle;
      if (availSlugs < skill.ammo_cost) {
        this.addLog(
          'system',
          '技能【' +
            skill.name +
            '】需要消耗 ' +
            String(skill.ammo_cost) +
            ' 发【缚银破甲弹】，当前弹药不足。'
        );
        this.emitSnapshot();
        return;
      }
    }

    if (skill.skill_id === 'overclock_erosion_90_96') {
      this.overclockSilverErosion(unit.uid);
      return;
    }

    if (
      skill.skill_id === 'narrow_door_100pct_martyrdom' &&
      unit.silverErosionPct < 100
    ) {
      this.addLog(
        'erosion',
        '【百刻银化·锁喉坠渊】需先将老巴德尔银蚀度推升至 100% 临界态。'
      );
      this.emitSnapshot();
      return;
    }

    if (isSelfBuffSkill(skill)) {
      this.overclockSilverErosion(unit.uid);
      return;
    }

    this.selectedSkillId = skill.skill_id;
    this.recomputeSelectedOptions();
    this.renderHighlights();
    this.emitSnapshot();
  }

  public toggleSilverSlugAmmo(): boolean {
    const available = gameStore.getState().silverPiercingAmmo - this.ammoSpentThisBattle;
    if (!this.useSilverSlugAmmo && available <= 0) {
      this.addLog('system', '当前已无可用【缚银破甲弹】，可于幕间工坊熔炼银马克铸造。');
      this.emitSnapshot();
      return false;
    }
    this.useSilverSlugAmmo = !this.useSilverSlugAmmo;
    this.addLog(
      'system',
      this.useSilverSlugAmmo
        ? '已装填 1 发【缚银破甲弹】（下次攻击伤害 +40% 且强效破甲）。'
        : '已卸下【缚银破甲弹】待发状态。'
    );
    this.emitSnapshot();
    return this.useSilverSlugAmmo;
  }

  public overclockSilverErosion(targetUid?: string): boolean {
    if (this.phase !== 'player_turn') {
      return false;
    }
    const unit =
      this.units.find(
        (u) =>
          u.alive &&
          u.faction === 'player' &&
          !u.nonCombatant &&
          (targetUid ? u.uid === targetUid : u.uid === this.selectedUnitUid)
      ) ||
      this.units.find((u) => u.alive && u.faction === 'player' && !u.nonCombatant);

    if (!unit) {
      return false;
    }
    if (unit.id === 'roland_wynne') {
      this.addLog('erosion', '罗兰·维恩系逆银骨髓，银蚀永久锁死 0%，无法也不需要开炉增蚀。');
      this.emitSnapshot();
      return false;
    }

    const prev = unit.silverErosionPct;
    let next = prev;
    if (unit.id === 'old_balder') {
      if (prev < 90) {
        next = 90;
      } else if (prev < 96) {
        next = 96;
      } else {
        next = 100;
      }
    } else {
      next = Math.min(99, prev + 4);
    }

    unit.silverErosionPct = next;
    unit.atk += 4;
    this.spawnFloatingText(unit.x, unit.y, '银蚀 ' + String(next) + '%', 0xcbd5e1);
    this.addLog(
      'erosion',
      unit.name +
        ' 强催银印开炉：银蚀度由 ' +
        String(prev) +
        '% 升至 ' +
        String(next) +
        '%（不可逆），攻击力提升！'
    );

    if (unit.id === 'old_balder' && next >= 90) {
      this.triggerStageDialogues('on_balder_erosion >= 90');
    }
    if (unit.id === 'old_balder' && next >= 100) {
      this.triggerStageDialogues('on_balder_erosion >= 100');
      this.triggerStageDialogues('on_balder_erosion >= 100 OR on_victory');
      // 在窄门锁喉结局下，老巴德尔进入百刻银化即可自动拖入残敌决胜或开放必杀
      const livingEnemies = this.units.filter((u) => u.alive && u.faction === 'enemy');
      if (livingEnemies.length <= 2 || this.stageScript.stage_id === 'B1-04') {
        for (const e of livingEnemies) {
          e.hp = 0;
          e.alive = false;
        }
        this.addLog(
          'result',
          '老巴德尔银化达 100% 临界态，在三尺窄门死箍克劳斯等残敌咽喉坠入两千度火海！'
        );
        this.renderAll();
        this.finishBattle(true, '银蚀 100% 锁喉坠渊：毁灭全部旧档并歼灭克劳斯处刑小队。');
        return true;
      }
    }

    this.renderAll();
    this.emitSnapshot();
    return true;
  }

  public undoMove(): boolean {
    if (this.phase !== 'player_turn' || !this.moveBackup) {
      return false;
    }
    const unit = this.units.find((u) => u.uid === this.moveBackup!.uid);
    if (!unit || unit.hasActed) {
      return false;
    }
    unit.x = this.moveBackup.x;
    unit.y = this.moveBackup.y;
    unit.facing = this.moveBackup.facing;
    unit.hasMoved = false;
    this.moveBackup = null;
    this.recomputeSelectedOptions();
    this.renderAll();
    this.emitSnapshot();
    return true;
  }

  private getSelectedUnit(): ActiveBattleUnit | null {
    if (!this.selectedUnitUid) {
      return null;
    }
    return this.units.find((u) => u.uid === this.selectedUnitUid && u.alive) || null;
  }

  private getSelectedSkill(unit: ActiveBattleUnit): NormalizedCombatSkill | null {
    if (!this.selectedSkillId) {
      return null;
    }
    return unit.skills.find((s) => s.skill_id === this.selectedSkillId) || null;
  }

  private recomputeSelectedOptions(): void {
    this.reachableMap.clear();
    this.attackableUnitUids.clear();
    this.attackableTileKeys.clear();

    const unit = this.getSelectedUnit();
    if (!unit || unit.faction !== 'player' || unit.nonCombatant || this.phase !== 'player_turn') {
      return;
    }

    if (!unit.hasMoved && !unit.hasActed) {
      this.reachableMap = computeReachableTiles(this.grid, this.units, unit);
    }

    if (!unit.hasActed && unit.stunnedTurns <= 0) {
      const skill = this.getSelectedSkill(unit);
      const { unitTargets, tileTargets } = computeAttackableTargets(
        this.grid,
        this.units,
        unit,
        skill
      );
      for (const t of unitTargets) {
        this.attackableUnitUids.add(t.uid);
      }
      for (const tile of tileTargets) {
        this.attackableTileKeys.add(coordKey(tile.x, tile.y));
      }
    }
  }

  private executeAttackOnUnit(attacker: ActiveBattleUnit, defender: ActiveBattleUnit): void {
    const skill = this.getSelectedSkill(attacker);
    const availableSlugs = gameStore.getState().silverPiercingAmmo - this.ammoSpentThisBattle;
    const consumeSlug = this.useSilverSlugAmmo && availableSlugs > 0;

    attacker.facing = computeFacingTowards(
      attacker.x,
      attacker.y,
      defender.x,
      defender.y,
      attacker.facing
    );

    const forecast = calculateCombatDamage({
      grid: this.grid,
      attacker,
      defender,
      skill,
      useSilverSlug: consumeSlug,
      turn: this.turn,
    });

    if (consumeSlug) {
      this.ammoSpentThisBattle += 1;
      this.useSilverSlugAmmo = false;
    }

    if (skill) {
      if (typeof skill.ammo_cost === 'number' && skill.ammo_cost > 0) {
        const spentAlready = consumeSlug ? 1 : 0;
        const extraCost = Math.max(0, skill.ammo_cost - spentAlready);
        const remainingSlugs = Math.max(0, availableSlugs - spentAlready);
        if (extraCost > 0 && remainingSlugs > 0) {
          this.ammoSpentThisBattle += Math.min(remainingSlugs, extraCost);
        }
      }
      if (typeof skill.cooldown_turns === 'number' && skill.cooldown_turns > 0) {
        attacker.cooldowns[skill.skill_id] = skill.cooldown_turns;
      }
      if (typeof attacker.ammoLeft[skill.skill_id] === 'number') {
        attacker.ammoLeft[skill.skill_id] = Math.max(0, attacker.ammoLeft[skill.skill_id] - 1);
      }
      if (forecast.erosionDelta > 0 && attacker.id !== 'roland_wynne') {
        attacker.silverErosionPct = Math.min(100, attacker.silverErosionPct + forecast.erosionDelta);
      }
    }

    defender.hp = Math.max(0, defender.hp - forecast.damage);
    if (forecast.shieldShattered) {
      defender.shieldBroken = true;
    }

    const angleTag =
      forecast.hitAngle === 'back'
        ? '【背刺】'
        : forecast.hitAngle === 'flank'
          ? '【侧袭】'
          : '';
    const skillLabel = skill ? '【' + skill.name + '】' : '常规攻击';
    this.addLog(
      'player',
      attacker.name +
        ' 施展' +
        skillLabel +
        angleTag +
        ' 命中 ' +
        defender.name +
        '，造成 ' +
        String(forecast.damage) +
        ' 点伤害' +
        (forecast.notes.length > 0 ? '（' + forecast.notes.join('；') + '）' : '')
    );

    this.spawnFloatingText(
      defender.x,
      defender.y,
      (forecast.isCrit ? '暴击 -' : '-') + String(forecast.damage),
      forecast.isCrit ? 0xfbbf24 : 0xef4444
    );

    if (forecast.shieldShattered) {
      this.spawnFloatingText(defender.x, defender.y, '圆盾碎裂！', 0xcbd5e1);
      if (!this.firstShieldBrokenTriggered) {
        this.firstShieldBrokenTriggered = true;
        this.triggerStageDialogues('on_first_shield_shattered');
      }
    }

    // 技能特殊效果：袖铳浓烟、挑镰定身、镁粉灯致盲+罗兰觉醒、雷铳/霰弹/底火引爆油桶、松脂闪光
    if (skill) {
      this.applySpecialSkillEffects(attacker, defender, skill);
      this.triggerStageDialogues("on_skill('" + skill.skill_id + "')");
      this.triggerStageDialogues('on_skill_name:' + skill.name);
    }

    if (
      defender.id === 'casso_pirate_bosun' ||
      defender.role.includes('Boss') ||
      defender.role.includes('首领')
    ) {
      this.triggerStageDialogues('on_boss_engaged');
    }

    if (defender.hp <= 0) {
      defender.alive = false;
      this.addLog('player', defender.name + ' 被击溃倒地！');
      if (defender.id === 'scarface_hook') {
        this.triggerStageDialogues('on_scarface_defeated');
      }
    } else if (defender.id === 'crooked_nose_buck' && defender.hp <= defender.maxHp * 0.5) {
      this.triggerStageDialogues('on_barker_hp_below_50');
    } else if (defender.id === 'pablo_eel' && defender.hp <= defender.maxHp * 0.7) {
      this.triggerStageDialogues('on_boss_hp_70');
    } else if (defender.id === 'evelyn_nightcarol' && defender.hp <= defender.maxHp * 0.45) {
      this.triggerStageDialogues('on_boss_hp_45');
    }

    const livingEnemies = this.units.filter((u) => u.alive && u.faction === 'enemy');
    if (livingEnemies.length === 1) {
      this.triggerStageDialogues('on_enemy_remaining == 1');
    }
    if (livingEnemies.length <= 3) {
      this.triggerStageDialogues('on_enemy_remaining <= 3');
    }

    if (attacker.id === 'old_balder' && attacker.silverErosionPct >= 90) {
      this.triggerStageDialogues('on_balder_erosion >= 90');
    }

    attacker.hasActed = true;
    attacker.hasMoved = true;
    this.moveBackup = null;
    this.selectedSkillId = null;

    this.checkBattleOutcome();
    if (this.phase === 'player_turn') {
      const nextReady = this.units.find(
        (u) => u.alive && u.faction === 'player' && !u.nonCombatant && !u.hasActed
      );
      if (nextReady && attacker.hasActed) {
        this.selectedUnitUid = nextReady.uid;
      }
      this.recomputeSelectedOptions();
    } else {
      this.reachableMap.clear();
      this.attackableUnitUids.clear();
      this.attackableTileKeys.clear();
    }

    this.renderAll();
    this.emitSnapshot();
  }

  private applySpecialSkillEffects(
    attacker: ActiveBattleUnit,
    defender: ActiveBattleUnit,
    skill: NormalizedCombatSkill
  ): void {
    const sid = skill.skill_id;
    if (sid === 'sleeve_flintlock_shot') {
      const midX = Math.round((attacker.x + defender.x) * 0.5);
      const midY = Math.round((attacker.y + defender.y) * 0.5);
      const smokeCoords: Array<[number, number]> = [
        [midX, midY],
        [defender.x, defender.y],
        [attacker.x, attacker.y],
      ];
      for (const [sx, sy] of smokeCoords) {
        const tile = getTileAt(this.grid, sx, sy);
        if (tile) {
          tile.smokeTurns = 2;
        }
      }
      this.addLog('gimmick', '黑火药浓烟弥漫在窄巷中段，2 回合内阻断敌方远程弩手瞄准视线！');
    } else if (sid === 'hook_sickle_deflection') {
      defender.stunnedTurns = Math.max(defender.stunnedTurns, 1);
      this.spawnFloatingText(defender.x, defender.y, '卡刀定身', 0xfbbf24);
    } else if (sid === 'magnesium_flash_lamp') {
      defender.blindedTurns = 2;
      defender.shieldBroken = true;
      this.spawnFloatingText(defender.x, defender.y, '强光致盲！', 0xfef08a);
      const roland = this.units.find((u) => u.id === 'roland_wynne' && u.alive);
      if (roland) {
        roland.awakened = true;
        roland.silverSealTier = 2;
        this.spawnFloatingText(roland.x, roland.y, '解构之瞳觉醒', 0xe2e8f0);
        this.addLog(
          'gimmick',
          '数千烛光烈焰刺目！罗兰瞳仁亮起银白几何刻度，【解构之瞳】觉醒！锁定第三颈椎 3mm 断层！'
        );
      }
    } else if (sid === 'waterproof_tar_flash') {
      defender.blindedTurns = Math.max(defender.blindedTurns, 1);
      this.spawnFloatingText(defender.x, defender.y, '松脂致盲！', 0xfef08a);
      this.addLog('gimmick', '防潮松脂闪光爆散，驱散海雾并使 ' + defender.name + ' 致盲 1 回合！');
    } else if (sid === 'deconstruct_eye_awakening' || sid === 'deconstruct_eye') {
      if (attacker.id === 'roland_wynne') {
        attacker.awakened = true;
      }
    } else if (sid === 'double_thunderbuss_whale_oil') {
      for (let oy = -2; oy <= 2; oy++) {
        for (let ox = -2; ox <= 2; ox++) {
          const tile = getTileAt(this.grid, defender.x + ox, defender.y + oy);
          if (tile && tile.category === 'barrel' && !tile.destroyed) {
            this.detonateBarrelTile(tile);
          } else if (tile && tile.symbol === 'J') {
            tile.onFire = true;
          }
        }
      }
    } else if (
      sid === 'death_bell_buckshot' ||
      sid === 'experimental_copper_primer' ||
      sid.includes('buckshot') ||
      sid.includes('primer')
    ) {
      for (let oy = -1; oy <= 1; oy++) {
        for (let ox = -1; ox <= 1; ox++) {
          const tile = getTileAt(this.grid, defender.x + ox, defender.y + oy);
          if (tile && tile.category === 'barrel' && !tile.destroyed) {
            this.detonateBarrelTile(tile);
          }
        }
      }
    }
  }

  private executeAttackOnTile(attacker: ActiveBattleUnit, tile: ParsedTile): void {
    attacker.facing = computeFacingTowards(attacker.x, attacker.y, tile.x, tile.y, attacker.facing);
    tile.hp = Math.max(0, tile.hp - attacker.atk);
    this.spawnFloatingText(tile.x, tile.y, '-' + String(attacker.atk), 0xf97316);
    this.addLog('player', attacker.name + ' 击打 [' + tile.name + ']');

    if (tile.hp <= 0) {
      if (tile.category === 'barrel') {
        this.detonateBarrelTile(tile);
      } else {
        tile.destroyed = true;
        this.addLog('gimmick', tile.name + ' 已被击毁打通！');
        this.triggerStageDialogues('on_barrel_detonated');
      }
    }

    attacker.hasActed = true;
    attacker.hasMoved = true;
    this.moveBackup = null;
    this.selectedSkillId = null;
    this.checkBattleOutcome();
    this.recomputeSelectedOptions();
    this.renderAll();
    this.emitSnapshot();
  }

  private detonateBarrelTile(barrelTile: ParsedTile): void {
    if (barrelTile.destroyed) {
      return;
    }
    barrelTile.destroyed = true;
    barrelTile.hp = 0;
    barrelTile.onFire = true;
    const radius = Math.max(1, barrelTile.explosionRadius || 1);
    const dmg = barrelTile.explosionDamage || 28;
    this.spawnFloatingText(barrelTile.x, barrelTile.y, '燃桶爆燃！', 0xf97316);
    this.addLog(
      'gimmick',
      barrelTile.name + ' 剧烈爆燃（半径 ' + String(radius) + ' 格，造成 ' + String(dmg) + ' 点爆炸伤害）！'
    );

    for (let oy = -radius; oy <= radius; oy++) {
      for (let ox = -radius; ox <= radius; ox++) {
        const adj = getTileAt(this.grid, barrelTile.x + ox, barrelTile.y + oy);
        if (!adj) continue;
        if (adj.passable || adj.destroyed) {
          adj.onFire = true;
        }
        const hitUnit = this.units.find(
          (u) => u.alive && u.x === adj.x && u.y === adj.y && u.faction === 'enemy'
        );
        if (hitUnit) {
          hitUnit.hp = Math.max(0, hitUnit.hp - dmg);
          this.spawnFloatingText(hitUnit.x, hitUnit.y, '爆燃 -' + String(dmg), 0xef4444);
          if (hitUnit.hp <= 0) {
            hitUnit.alive = false;
            this.addLog('gimmick', hitUnit.name + ' 在烈焰爆燃中倒下！');
          }
        }
      }
    }
    this.triggerStageDialogues('on_barrel_detonated');
  }

  public endPlayerTurn(): void {
    if (this.phase !== 'player_turn') {
      return;
    }
    this.phase = 'enemy_turn';
    this.moveBackup = null;
    this.reachableMap.clear();
    this.attackableUnitUids.clear();
    this.attackableTileKeys.clear();
    this.emitSnapshot();

    this.runEnemyPhase();
  }

  private runEnemyPhase(): void {
    const enemies = this.units.filter((u) => u.alive && u.faction === 'enemy');

    for (const enemy of enemies) {
      if (this.phase !== 'enemy_turn') {
        break;
      }
      if (enemy.stunnedTurns > 0) {
        enemy.stunnedTurns -= 1;
        this.addLog('enemy', enemy.name + ' 处于定身硬直状态，本回合无法行动。');
        this.spawnFloatingText(enemy.x, enemy.y, '硬直跳过', 0x94a3b8);
        continue;
      }

      const plan = planEnemyAction(this.grid, this.units, enemy);
      if (plan.destX !== enemy.x || plan.destY !== enemy.y) {
        enemy.facing = computeFacingTowards(
          enemy.x,
          enemy.y,
          plan.destX,
          plan.destY,
          enemy.facing
        );
        enemy.x = plan.destX;
        enemy.y = plan.destY;

        const tile = getTileAt(this.grid, enemy.x, enemy.y);
        if (tile && tile.onFire) {
          enemy.hp = Math.max(0, enemy.hp - 12);
          this.spawnFloatingText(enemy.x, enemy.y, '火海 -12', 0xf97316);
          this.addLog('gimmick', enemy.name + ' 踩过烈焰地面，受到 12 点灼烧伤害。');
          if (enemy.hp <= 0) {
            enemy.alive = false;
            this.addLog('gimmick', enemy.name + ' 被火海吞没！');
            continue;
          }
        }
      }

      if (plan.targetUid) {
        let target = this.units.find((u) => u.uid === plan.targetUid && u.alive);
        if (target) {
          // B1-03 亚瑟狮心壁垒援护托比剧情机制
          if (
            this.stageScript.stage_id === 'B1-03' &&
            enemy.id === 'colin_warr' &&
            target.id === 'toby_watt'
          ) {
            const arthur = this.units.find(
              (u) => u.id === 'arthur_leonhardt' && u.alive
            );
            if (arthur && manhattan(arthur.x, arthur.y, target.x, target.y) <= 3) {
              this.triggerStageDialogues('on_colin_targets_toby');
              this.triggerStageDialogues('on_colin_targets(toby)');
              this.addLog(
                'gimmick',
                '亚瑟发动【狮心壁垒】横身替托比硬挡科林巨爪，左胸 4-6 肋骨骨裂！'
              );
              this.spawnFloatingText(arthur.x, arthur.y, '狮心壁垒援护', 0xb4833e);
              target = arthur;
            }
          }

          enemy.facing = computeFacingTowards(
            enemy.x,
            enemy.y,
            target.x,
            target.y,
            enemy.facing
          );
          const dmgResult = calculateCombatDamage({
            grid: this.grid,
            attacker: enemy,
            defender: target,
            skill: plan.skill,
            useSilverSlug: false,
            turn: this.turn,
          });
          target.hp = Math.max(0, target.hp - dmgResult.damage);
          this.spawnFloatingText(
            target.x,
            target.y,
            '-' + String(dmgResult.damage),
            0xef4444
          );
          this.addLog(
            'enemy',
            enemy.name +
              ' 攻击 ' +
              target.name +
              '，造成 ' +
              String(dmgResult.damage) +
              ' 点伤害。'
          );
          if (target.hp <= 0) {
            target.alive = false;
            this.addLog('enemy', target.name + ' 重伤倒地！');
          }
        }
      } else {
        const nearestPlayer = this.units.find(
          (u) => u.alive && u.faction === 'player' && !u.nonCombatant
        );
        if (nearestPlayer) {
          enemy.facing = computeFacingTowards(
            enemy.x,
            enemy.y,
            nearestPlayer.x,
            nearestPlayer.y,
            enemy.facing
          );
        }
      }
    }

    // 火海与浓烟回合更新
    this.tickTerrainEffects();

    // 护送目标车厢推进（如 Skirmish-01 生铅樟木箱车）
    this.advanceEscortNpcs();

    // 检查是否因敌军行动或护送抵达触发胜负
    this.checkBattleOutcome();
    if (this.phase === 'victory' || this.phase === 'defeat') {
      this.renderAll();
      this.emitSnapshot();
      return;
    }

    // 推进到下一回合
    this.turn += 1;
    const turnLimit = this.stageScript.battle_rules.turn_limit || 8;
    if (this.turn > turnLimit) {
      this.finishBattle(false, '超过 ' + String(turnLimit) + ' 回合时限未能完成战术目标。');
      this.renderAll();
      this.emitSnapshot();
      return;
    }

    for (const u of this.units) {
      if (!u.alive) continue;
      if (u.faction === 'player' && !u.nonCombatant) {
        u.hasMoved = false;
        u.hasActed = false;
      }
      if (u.blindedTurns > 0) {
        u.blindedTurns -= 1;
      }
      if (u.stunnedTurns > 0 && u.faction === 'player') {
        u.stunnedTurns -= 1;
      }
      for (const skId of Object.keys(u.cooldowns)) {
        if (u.cooldowns[skId] > 0) {
          u.cooldowns[skId] -= 1;
        }
      }
    }

    this.phase = 'player_turn';
    this.addLog('system', '第 ' + String(this.turn) + ' 回合开始 — 我方行动阶段。');
    this.triggerStageDialogues('turn == ' + String(this.turn));

    const firstReady = this.units.find(
      (u) => u.alive && u.faction === 'player' && !u.nonCombatant
    );
    if (firstReady) {
      this.selectedUnitUid = firstReady.uid;
    }
    this.recomputeSelectedOptions();
    this.renderAll();
    this.emitSnapshot();
  }

  private tickTerrainEffects(): void {
    for (let y = 0; y < this.grid.height; y++) {
      for (let x = 0; x < this.grid.width; x++) {
        const tile = this.grid.tiles[y][x];
        if (tile.smokeTurns > 0) {
          tile.smokeTurns -= 1;
        }
        if (tile.onFire) {
          const standing = this.units.find((u) => u.alive && u.x === x && u.y === y);
          if (standing && standing.faction === 'enemy') {
            standing.hp = Math.max(0, standing.hp - 12);
            this.spawnFloatingText(standing.x, standing.y, '火灼 -12', 0xf97316);
            if (standing.hp <= 0) {
              standing.alive = false;
              this.addLog('gimmick', standing.name + ' 在烈焰中倒下！');
            }
          }
        }
      }
    }
  }

  private advanceEscortNpcs(): void {
    const chest = this.units.find(
      (u) => u.alive && u.faction === 'npc' && u.id === 'lead_camphor_chest'
    );
    if (!chest) {
      return;
    }
    const zone = this.grid.specialZones.find((z) => z.zone_id === 'cargo_hatch_extraction');
    const goals: Array<[number, number]> =
      zone && zone.coords.length > 0 ? zone.coords : [[12, 3], [12, 4]];

    const steps = Math.max(1, chest.mov || 2);
    let moved = false;
    for (let step = 0; step < steps; step++) {
      let targetGoal = goals[0];
      let bestDist = Infinity;
      for (const g of goals) {
        const d = manhattan(chest.x, chest.y, g[0], g[1]);
        if (d < bestDist) {
          bestDist = d;
          targetGoal = g;
        }
      }
      if (bestDist === 0) {
        break;
      }

      const candidates: Array<[number, number]> = [
        [chest.x + 1, chest.y],
        [chest.x, chest.y + (targetGoal[1] >= chest.y ? 1 : -1)],
        [chest.x, chest.y + (targetGoal[1] >= chest.y ? -1 : 1)],
      ];
      let chosen: [number, number] | null = null;
      let chosenDist = bestDist;
      for (const [cx, cy] of candidates) {
        const tile = getTileAt(this.grid, cx, cy);
        if (!tile || !(tile.passable || tile.destroyed)) {
          continue;
        }
        const occupied = this.units.some((u) => u.alive && u.x === cx && u.y === cy);
        if (occupied) {
          continue;
        }
        const nd = manhattan(cx, cy, targetGoal[0], targetGoal[1]);
        if (nd < chosenDist) {
          chosenDist = nd;
          chosen = [cx, cy];
        }
      }
      if (!chosen) {
        break;
      }
      chest.facing = computeFacingTowards(chest.x, chest.y, chosen[0], chosen[1], chest.facing);
      chest.x = chosen[0];
      chest.y = chosen[1];
      moved = true;
    }

    if (moved) {
      this.spawnFloatingText(chest.x, chest.y, '箱车推进', 0xb4833e);
      this.addLog(
        'gimmick',
        chest.name + ' 沿栈桥向前舱撤离舱口推进至 (' + String(chest.x) + ',' + String(chest.y) + ')。'
      );
    }
  }

  private checkBattleOutcome(): void {
    if (this.phase === 'victory' || this.phase === 'defeat') {
      return;
    }

    const chest = this.units.find(
      (u) => u.faction === 'npc' && u.id === 'lead_camphor_chest'
    );
    if (chest) {
      if (!chest.alive) {
        this.finishBattle(false, '生铅樟木箱车被摧毁，184 银马克与秘密底档沉海，护航失败。');
        return;
      }
      const zone = this.grid.specialZones.find((z) => z.zone_id === 'cargo_hatch_extraction');
      const arrived = zone
        ? zone.coords.some(([zx, zy]) => zx === chest.x && zy === chest.y)
        : chest.x >= 12 && (chest.y === 3 || chest.y === 4);
      if (arrived) {
        this.finishBattle(true, '生铅樟木箱车已安全推入前舱保险舱口撤离区，完成护航胜利！');
        return;
      }
    }

    const livingEnemies = this.units.filter((u) => u.alive && u.faction === 'enemy');
    if (livingEnemies.length === 0) {
      const msg =
        this.stageScript.battle_rules.victory_conditions[0] || '击破全部敌方单位，战术胜利！';
      this.finishBattle(true, msg);
      return;
    }

    const livingCombatPlayers = this.units.filter(
      (u) => u.alive && u.faction === 'player' && !u.nonCombatant
    );
    if (livingCombatPlayers.length === 0) {
      this.finishBattle(false, '我方战斗单位全部倒下。');
      return;
    }

    // B1-03 规定核心 4 人任一不可阵亡，且小伊恩不可死
    if (this.stageScript.stage_id === 'B1-03') {
      const deadPlayer = this.units.find((u) => u.faction === 'player' && !u.alive);
      if (deadPlayer) {
        this.finishBattle(false, deadPlayer.name + ' 在暗渠阵亡，行动失败。');
        return;
      }
    }

    // B1-04 老巴德尔不可在未达成歼灭前阵亡
    if (this.stageScript.stage_id === 'B1-04') {
      const balder = this.units.find((u) => u.id === 'old_balder');
      if (balder && !balder.alive) {
        this.finishBattle(false, '老巴德尔被生擒击倒，维恩底档面临泄露风险。');
      }
    }
  }

  private finishBattle(victory: boolean, reason: string): void {
    if (this.phase === 'victory' || this.phase === 'defeat') {
      return;
    }
    this.phase = victory ? 'victory' : 'defeat';
    this.outcomeReason = reason;
    this.addLog('result', (victory ? '【战斗胜利】' : '【战斗失败】') + reason);

    if (victory) {
      this.triggerStageDialogues('on_victory');
      this.triggerStageDialogues('post_battle_cutscene');
      this.triggerStageDialogues('on_balder_erosion >= 100 OR on_victory');
    }

    const finalErosionByUnit: Record<string, number> = {};
    for (const u of this.units) {
      if (u.faction === 'player') {
        finalErosionByUnit[u.id] = u.silverErosionPct;
      }
    }

    const rewards = this.stageScript.rewards_and_mutations || {};
    const unlockedCards = [
      ...(Array.isArray(rewards.ledger_cards_unlocked) ? rewards.ledger_cards_unlocked : []),
      ...(Array.isArray(rewards.ledger_card_refs) ? rewards.ledger_card_refs : []),
    ];

    gameStore.completeTacticalStage(this.stageScript, {
      finalErosionByUnit,
      ammoSpent: this.ammoSpentThisBattle,
    });

    if (this.callbacks.onBattleEnd) {
      this.callbacks.onBattleEnd({
        victory,
        reason,
        turn: this.turn,
        finalErosionByUnit,
        ammoSpent: this.ammoSpentThisBattle,
        unlockedCards,
      });
    }
  }

  public quickResolveVictory(): void {
    if (this.phase === 'victory') {
      return;
    }
    for (const u of this.units) {
      if (u.faction === 'enemy') {
        u.hp = 0;
        u.alive = false;
        u.shieldBroken = true;
      }
    }
    if (this.stageScript.stage_id === 'B1-04') {
      const balder = this.units.find((u) => u.id === 'old_balder');
      if (balder) {
        balder.silverErosionPct = 100;
      }
    }
    this.addLog('result', '已执行【模拟战果速通】，一键按剧本定稿结算本场战役。');
    this.renderAll();
    this.finishBattle(
      true,
      '速通结算完成：' +
        (this.stageScript.battle_rules.victory_conditions[0] || this.stageScript.title)
    );
    this.emitSnapshot();
  }

  private triggerStageDialogues(conditionKey: string): void {
    const triggers = this.stageScript.mid_battle_dialogue || [];
    for (const trig of triggers) {
      if (this.triggeredDialogueIds.has(trig.trigger_id)) {
        continue;
      }
      if (matchesDialogueCondition(trig.condition, conditionKey)) {
        this.triggeredDialogueIds.add(trig.trigger_id);
        if (this.callbacks.onMidBattleDialogue) {
          this.callbacks.onMidBattleDialogue(trig);
        }
        const cutin = (this.stageScript.veo_cutin_slots || []).find(
          (slot) => slot.trigger_ref === trig.trigger_id
        );
        if (cutin && this.callbacks.onVeoCutin) {
          this.callbacks.onVeoCutin(cutin, trig);
        }
      }
    }
  }

  private addLog(kind: BattleLogEntry['kind'], text: string): void {
    this.logs.unshift({
      id: this.logCounter++,
      turn: this.turn,
      kind,
      text,
    });
    if (this.logs.length > 40) {
      this.logs.length = 40;
    }
  }

  public getSnapshot(): BattleStateSnapshot {
    const hoveredTileObj = this.hoveredCoord
      ? getTileAt(this.grid, this.hoveredCoord.x, this.hoveredCoord.y)
      : null;

    const hoveredTile = hoveredTileObj
      ? {
          x: hoveredTileObj.x,
          y: hoveredTileObj.y,
          name: hoveredTileObj.name,
          coverDef: hoveredTileObj.coverDef,
          elevation: hoveredTileObj.elevation,
          moveCost: hoveredTileObj.moveCost,
          passable: hoveredTileObj.passable || hoveredTileObj.destroyed,
          onFire: hoveredTileObj.onFire,
          smokeTurns: hoveredTileObj.smokeTurns,
          zoneNames: hoveredTileObj.zoneIds.map((zid) => {
            const z = this.grid.specialZones.find((sz) => sz.zone_id === zid);
            return z ? z.name : zid;
          }),
        }
      : null;

    const availableSilverSlugs = Math.max(
      0,
      gameStore.getState().silverPiercingAmmo - this.ammoSpentThisBattle
    );

    return {
      stageId: this.stageScript.stage_id,
      title: this.stageScript.title,
      turn: this.turn,
      turnLimit: this.stageScript.battle_rules.turn_limit || 8,
      phase: this.phase,
      outcomeReason: this.outcomeReason,
      selectedUnitUid: this.selectedUnitUid,
      selectedSkillId: this.selectedSkillId,
      useSilverSlugAmmo: this.useSilverSlugAmmo,
      availableSilverSlugs,
      canUndoMove: Boolean(this.moveBackup && this.phase === 'player_turn'),
      reachableCount: this.reachableMap.size,
      attackableTargetUids: Array.from(this.attackableUnitUids),
      attackableTileKeys: Array.from(this.attackableTileKeys),
      units: this.units.map((u) => ({
        ...u,
        cooldowns: { ...u.cooldowns },
        ammoLeft: { ...u.ammoLeft },
      })),
      logs: [...this.logs],
      hoveredTile,
    };
  }

  private emitSnapshot(): void {
    if (this.callbacks.onSnapshot) {
      this.callbacks.onSnapshot(this.getSnapshot());
    }
  }

  private renderAll(): void {
    if (!this.app || this.destroyed) {
      return;
    }
    this.renderTerrain();
    this.renderSpecialZones();
    this.renderHighlights();
    this.renderUnits();
  }

  private renderTerrain(): void {
    this.terrainLayer.removeChildren();
    const s = this.tileSize;
    const g = new Graphics();

    for (let y = 0; y < this.grid.height; y++) {
      for (let x = 0; x < this.grid.width; x++) {
        const tile = this.grid.tiles[y][x];
        const px = x * s;
        const py = y * s;
        const colors = getTileColors(tile);
        const elevLift = tile.elevation > 0 ? Math.min(8, tile.elevation * 4) : 0;

        // 2.5D 底座立体厚度边
        if (!tile.passable && !tile.destroyed) {
          g.rect(px + 1, py + 4, s - 2, s - 4).fill({ color: colors.side });
        } else if (elevLift > 0) {
          g.rect(px + 1, py + s - elevLift, s - 2, elevLift).fill({ color: colors.side });
        }

        // 主地面块
        g.rect(px + 1, py + 1 - elevLift, s - 2, s - 2)
          .fill({ color: colors.top })
          .stroke({ width: 1, color: colors.border, alpha: 0.85 });

        // 地形纹理细节
        if (tile.category === 'sand' && !tile.destroyed) {
          g.circle(px + s * 0.28, py + s * 0.35, 1.3).fill({ color: colors.accent, alpha: 0.45 });
          g.circle(px + s * 0.68, py + s * 0.65, 1.4).fill({ color: colors.accent, alpha: 0.35 });
        } else if (tile.category === 'water' || tile.category === 'deep_water') {
          g.moveTo(px + 6, py + s * 0.4)
            .lineTo(px + s - 8, py + s * 0.4)
            .stroke({ width: 1.5, color: colors.accent, alpha: 0.55 });
          g.moveTo(px + 10, py + s * 0.66)
            .lineTo(px + s - 6, py + s * 0.66)
            .stroke({ width: 1.2, color: colors.accent, alpha: 0.45 });
        } else if (tile.category === 'gear') {
          g.circle(px + s * 0.5, py + s * 0.5, s * 0.26)
            .stroke({ width: 2, color: colors.accent, alpha: 0.65 });
          g.circle(px + s * 0.5, py + s * 0.5, s * 0.1)
            .fill({ color: colors.accent, alpha: 0.55 });
        } else if (tile.category === 'barrel' && !tile.destroyed) {
          g.roundRect(px + s * 0.22, py + s * 0.18, s * 0.56, s * 0.64, 5)
            .fill({ color: 0x6b2f1f })
            .stroke({ width: 1.5, color: 0xd97706 });
          g.moveTo(px + s * 0.24, py + s * 0.38)
            .lineTo(px + s * 0.76, py + s * 0.38)
            .stroke({ width: 1.5, color: 0xb4833e });
          g.moveTo(px + s * 0.24, py + s * 0.62)
            .lineTo(px + s * 0.76, py + s * 0.62)
            .stroke({ width: 1.5, color: 0xb4833e });
        } else if (tile.category === 'obstacle' && !tile.destroyed) {
          g.roundRect(px + s * 0.2, py + s * 0.2, s * 0.6, s * 0.56, 3)
            .fill({ color: 0x3b3531 })
            .stroke({ width: 1.2, color: 0x78716c });
        } else if (tile.category === 'wall') {
          g.moveTo(px + 4, py + 4)
            .lineTo(px + s - 4, py + s - 4)
            .stroke({ width: 1, color: 0x262c38, alpha: 0.7 });
        }

        if (tile.onFire) {
          g.rect(px + 3, py + 3, s - 6, s - 6).fill({ color: 0xd97706, alpha: 0.35 });
          g.poly([
            px + s * 0.5,
            py + s * 0.22,
            px + s * 0.72,
            py + s * 0.74,
            px + s * 0.28,
            py + s * 0.74,
          ]).fill({ color: 0xef4444, alpha: 0.75 });
        }

        if (tile.smokeTurns > 0) {
          g.rect(px + 2, py + 2, s - 4, s - 4).fill({ color: 0x94a3b8, alpha: 0.42 });
          g.circle(px + s * 0.4, py + s * 0.45, s * 0.22).fill({ color: 0xcbd5e1, alpha: 0.45 });
          g.circle(px + s * 0.62, py + s * 0.55, s * 0.2).fill({ color: 0xe2e8f0, alpha: 0.4 });
        }

        // 高低差或掩体角标文字
        if (tile.elevation > 0 && s >= 34) {
          const elevTxt = new Text({
            text: 'H+' + String(tile.elevation),
            style: { fontFamily: FONT_MONO, fontSize: 9, fill: 0xcbd5e1, fontWeight: '600' },
          });
          elevTxt.position.set(px + 3, py + 2 - elevLift);
          this.terrainLayer.addChild(elevTxt);
        }
        if (tile.coverDef > 0 && !tile.destroyed && s >= 34 && tile.category !== 'wall') {
          const defTxt = new Text({
            text: 'D' + String(tile.coverDef),
            style: { fontFamily: FONT_MONO, fontSize: 9, fill: 0xb4833e, fontWeight: '600' },
          });
          defTxt.position.set(px + s - 17, py + s - 13 - elevLift);
          this.terrainLayer.addChild(defTxt);
        }
      }
    }

    this.terrainLayer.addChildAt(g, 0);
  }

  private renderSpecialZones(): void {
    this.zoneLayer.removeChildren();
    const s = this.tileSize;
    const g = new Graphics();

    for (const zone of this.grid.specialZones) {
      for (const [zx, zy] of zone.coords) {
        const px = zx * s;
        const py = zy * s;
        g.rect(px + 3, py + 3, s - 6, s - 6)
          .fill({ color: 0xb4833e, alpha: 0.08 })
          .stroke({ width: 1.2, color: 0xb4833e, alpha: 0.65 });
      }
    }

    this.zoneLayer.addChild(g);
  }

  private renderHighlights(): void {
    this.highlightLayer.removeChildren();
    const s = this.tileSize;
    const g = new Graphics();

    // 蓝色可移动格
    for (const info of this.reachableMap.values()) {
      const px = info.x * s;
      const py = info.y * s;
      g.rect(px + 2, py + 2, s - 4, s - 4)
        .fill({ color: 0x3b82f6, alpha: 0.22 })
        .stroke({ width: 1.5, color: 0x93c5fd, alpha: 0.72 });
    }

    // 朱砂红可攻击目标格
    for (const uid of this.attackableUnitUids) {
      const target = this.units.find((u) => u.uid === uid && u.alive);
      if (!target) continue;
      const px = target.x * s;
      const py = target.y * s;
      g.rect(px + 2, py + 2, s - 4, s - 4)
        .fill({ color: 0x991b1b, alpha: 0.34 })
        .stroke({ width: 2, color: 0xef4444, alpha: 0.95 });
    }

    for (const key of this.attackableTileKeys) {
      const [xs, ys] = key.split(',');
      const px = Number(xs) * s;
      const py = Number(ys) * s;
      g.rect(px + 2, py + 2, s - 4, s - 4)
        .fill({ color: 0xb45309, alpha: 0.32 })
        .stroke({ width: 2, color: 0xf59e0b, alpha: 0.9 });
    }

    // 当前选中单位高亮
    const sel = this.getSelectedUnit();
    if (sel) {
      const px = sel.x * s;
      const py = sel.y * s;
      g.rect(px + 1, py + 1, s - 2, s - 2).stroke({
        width: 2.5,
        color: 0xf2ece1,
        alpha: 0.95,
      });
    }

    // 鼠标悬停光标
    if (this.hoveredCoord) {
      const px = this.hoveredCoord.x * s;
      const py = this.hoveredCoord.y * s;
      g.rect(px + 1, py + 1, s - 2, s - 2).stroke({
        width: 1.5,
        color: 0xcbd5e1,
        alpha: 0.7,
      });
    }

    this.highlightLayer.addChild(g);
  }

  private renderUnits(): void {
    this.unitLayer.removeChildren();
    const s = this.tileSize;

    for (const unit of this.units) {
      if (!unit.alive) {
        continue;
      }
      const tile = getTileAt(this.grid, unit.x, unit.y);
      const elevLift = tile && tile.elevation > 0 ? Math.min(8, tile.elevation * 4) : 0;
      const cx = unit.x * s + s * 0.5;
      const cy = unit.y * s + s * 0.56 - elevLift;

      const uCont = new Container();
      uCont.position.set(cx, cy);
      if (unit.hasActed && unit.faction === 'player' && !unit.nonCombatant) {
        uCont.alpha = 0.68;
      }

      const baseFill =
        unit.faction === 'player'
          ? 0x264b6e
          : unit.faction === 'enemy'
            ? 0x6f1919
            : 0x684a1e;
      const baseStroke =
        unit.faction === 'player'
          ? 0xcbd5e1
          : unit.faction === 'enemy'
            ? 0xdc2626
            : 0xb4833e;

      const baseRadius = s * 0.34;
      const gfx = new Graphics();

      // 投影
      gfx.ellipse(0, baseRadius * 0.45, baseRadius * 0.95, baseRadius * 0.48).fill({
        color: 0x050608,
        alpha: 0.65,
      });

      // 阵营底盘
      gfx.circle(0, 0, baseRadius)
        .fill({ color: baseFill })
        .stroke({ width: unit.uid === this.selectedUnitUid ? 2.8 : 1.6, color: baseStroke });

      // 朝向三角形
      const dirPts = this.getFacingTriangle(unit.facing, baseRadius + 5);
      gfx.poly(dirPts).fill({ color: baseStroke });

      // 正面圆盾指示弧
      if (!unit.shieldBroken && unit.shieldFrontalDrPct > 0) {
        const shieldOffset =
          unit.facing === 'west'
            ? { x: -baseRadius * 0.8, y: 0, w: 4, h: baseRadius * 1.1 }
            : unit.facing === 'east'
              ? { x: baseRadius * 0.8 - 4, y: 0, w: 4, h: baseRadius * 1.1 }
              : unit.facing === 'north'
                ? { x: -baseRadius * 0.55, y: -baseRadius * 0.85, w: baseRadius * 1.1, h: 4 }
                : { x: -baseRadius * 0.55, y: baseRadius * 0.65, w: baseRadius * 1.1, h: 4 };
        gfx.roundRect(
          shieldOffset.x,
          shieldOffset.y - (unit.facing === 'west' || unit.facing === 'east' ? shieldOffset.h * 0.5 : 0),
          shieldOffset.w,
          shieldOffset.h,
          2
        ).fill({ color: 0xe2e8f0, alpha: 0.9 });
      }

      // 2.5D 立牌卡片主体
      const cardW = s * 0.52;
      const cardH = s * 0.52;
      gfx.roundRect(-cardW * 0.5, -cardH - baseRadius * 0.1, cardW, cardH, 4)
        .fill({ color: unit.faction === 'player' ? 0x16202e : unit.faction === 'enemy' ? 0x261214 : 0x241d12 })
        .stroke({ width: 1.4, color: baseStroke });

      uCont.addChild(gfx);

      // 立牌代号文字
      const glyph = new Text({
        text: getUnitBadgeText(unit.name),
        style: {
          fontFamily: FONT_UI,
          fontSize: Math.max(12, Math.round(s * 0.28)),
          fontWeight: '700',
          fill: 0xf2ece1,
        },
      });
      glyph.anchor.set(0.5);
      glyph.position.set(0, -cardH * 0.5 - baseRadius * 0.1);
      uCont.addChild(glyph);

      // HP 血条
      const barW = s * 0.72;
      const barH = 4;
      const hpRatio = Math.max(0, Math.min(1, unit.hp / Math.max(1, unit.maxHp)));
      const hpBar = new Graphics();
      const barY = -cardH - baseRadius * 0.1 - 8;
      hpBar.rect(-barW * 0.5, barY, barW, barH).fill({ color: 0x090b0e });
      hpBar
        .rect(
          -barW * 0.5,
          barY,
          barW * hpRatio,
          barH
        )
        .fill({
          color:
            unit.faction === 'player'
              ? 0x93c5fd
              : unit.faction === 'enemy'
                ? 0xdc2626
                : 0xd97706,
        });
      uCont.addChild(hpBar);

      // 银蚀度胶囊标签（对高银蚀或我方显示）
      if (unit.faction === 'player' && !unit.nonCombatant) {
        const erColor =
          unit.silverErosionPct >= 85
            ? 0xef4444
            : unit.silverErosionPct >= 50
              ? 0xb4833e
              : 0xcbd5e1;
        const erTag = new Text({
          text: String(unit.silverErosionPct) + '%',
          style: {
            fontFamily: FONT_MONO,
            fontSize: 9,
            fontWeight: '700',
            fill: erColor,
          },
        });
        erTag.anchor.set(0.5, 0);
        erTag.position.set(0, baseRadius * 0.38);
        uCont.addChild(erTag);
      } else if (unit.blindedTurns > 0 || unit.stunnedTurns > 0) {
        const stTag = new Text({
          text: unit.blindedTurns > 0 ? '盲' : '定',
          style: {
            fontFamily: FONT_UI,
            fontSize: 9,
            fontWeight: '700',
            fill: 0xfef08a,
          },
        });
        stTag.anchor.set(0.5, 0);
        stTag.position.set(0, baseRadius * 0.38);
        uCont.addChild(stTag);
      }

      this.unitLayer.addChild(uCont);
    }
  }

  private getFacingTriangle(facing: FacingDirection, dist: number): number[] {
    const tip = dist + 4;
    const base = dist - 2;
    const half = 4.5;
    switch (facing) {
      case 'east':
        return [tip, 0, base, -half, base, half];
      case 'west':
        return [-tip, 0, -base, -half, -base, half];
      case 'north':
        return [0, -tip, -half, -base, half, -base];
      case 'south':
        return [0, tip, -half, base, half, base];
    }
  }

  private spawnFloatingText(gx: number, gy: number, label: string, color: number): void {
    if (!this.app || this.destroyed) {
      return;
    }
    const s = this.tileSize;
    const cont = new Container();
    cont.position.set(gx * s + s * 0.5, gy * s + s * 0.15);

    const txt = new Text({
      text: label,
      style: {
        fontFamily: FONT_UI,
        fontSize: 13,
        fontWeight: '700',
        fill: color,
        stroke: { color: 0x090b0e, width: 3 },
      },
    });
    txt.anchor.set(0.5);
    cont.addChild(txt);
    this.fxLayer.addChild(cont);

    this.floatingFx.push({
      container: cont,
      vy: -24,
      life: 0,
      maxLife: 1.15,
    });
  }

  private updateFloatingFx(dt: number): void {
    if (this.floatingFx.length === 0) {
      return;
    }
    const aliveList: FloatingFxItem[] = [];
    for (const item of this.floatingFx) {
      item.life += dt;
      item.container.y += item.vy * dt;
      const p = Math.min(1, item.life / item.maxLife);
      item.container.alpha = 1 - p * p;
      if (item.life < item.maxLife) {
        aliveList.push(item);
      } else {
        item.container.parent?.removeChild(item.container);
        item.container.destroy({ children: true });
      }
    }
    this.floatingFx = aliveList;
    void this.animTime;
  }
}
