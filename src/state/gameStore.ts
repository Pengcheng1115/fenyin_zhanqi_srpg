import { findNodeAcrossVolumes } from '../dataLoader';
import type {
  CurrencyBreakdown,
  ErosionLevelInfo,
  GameDataBundle,
  GameState,
  LedgerCard,
  StoryNodeScript,
  TacticalStageScript,
  VolumeLedgerSummary,
} from '../types';

export const COPPER_PER_SILVER = 12;
export const SILVER_PER_GOLD = 20;
export const COPPER_PER_GOLD = 240;

const STORAGE_KEY = 'fenyin_srpg_save_v1';

export function currencyToCoppers(
  goldCrowns: number,
  silverMarks: number,
  copperPence: number
): number {
  return (
    Math.trunc(goldCrowns) * COPPER_PER_GOLD +
    Math.trunc(silverMarks) * COPPER_PER_SILVER +
    Math.trunc(copperPence)
  );
}

export function breakdownCoppers(coppers: number): CurrencyBreakdown {
  const safeTotal = Math.trunc(coppers);
  const absTotal = Math.abs(safeTotal);
  const goldCrowns = Math.floor(absTotal / COPPER_PER_GOLD);
  const remAfterGold = absTotal % COPPER_PER_GOLD;
  const silverMarks = Math.floor(remAfterGold / COPPER_PER_SILVER);
  const copperPence = remAfterGold % COPPER_PER_SILVER;

  const parts: string[] = [];
  if (goldCrowns > 0) {
    parts.push(String(goldCrowns) + ' 金王冠');
  }
  if (silverMarks > 0 || (goldCrowns > 0 && copperPence > 0)) {
    parts.push(String(silverMarks) + ' 银马克');
  }
  if (copperPence > 0 || (goldCrowns === 0 && silverMarks === 0)) {
    parts.push(String(copperPence) + ' 铜便士');
  }

  const prefix = safeTotal < 0 ? '-' : '';
  return {
    totalCoppers: safeTotal,
    goldCrowns,
    silverMarks,
    copperPence,
    formatted: prefix + parts.join(' '),
  };
}

export function formatCurrencyFromCoppers(coppers: number): string {
  return breakdownCoppers(coppers).formatted;
}

export function evaluateSilverErosion(pct: number): ErosionLevelInfo {
  const clamped = Math.max(0, Math.min(100, Math.round(pct)));
  if (clamped === 0) {
    return {
      pct: 0,
      tier: 'pure',
      label: '零银蚀·无垢',
      badgeColor: '#CBD5E1',
      warningText: '未染母体孢子，无结晶侵蚀风险',
    };
  }
  if (clamped < 50) {
    return {
      pct: clamped,
      tier: 'stable',
      label: '低蚀潜伏期',
      badgeColor: '#64748B',
      warningText: '日常持印不增蚀；越界强催将产生不可逆递增',
    };
  }
  if (clamped < 85) {
    return {
      pct: clamped,
      tier: 'hardening',
      label: '50% 警戒线·躯体局部硬化',
      badgeColor: '#B4833E',
      warningText: '关节与创口出现死灰银鳞结晶，不可逆',
    };
  }
  if (clamped < 100) {
    return {
      pct: clamped,
      tier: 'critical',
      label: '85% 临界失控线',
      badgeColor: '#991B1B',
      warningText: '内脏大面积结晶化，随时触及 100% 燃尽死线',
    };
  }
  return {
    pct: 100,
    tier: 'dead',
    label: '100% 死亡线·彻底银化',
    badgeColor: '#7F1D1D',
    warningText: '完全丧失人性化为灰骸或银雕陨落',
  };
}

function createInitialPartyErosion(): Record<string, number> {
  return {
    roland_wynne: 0,
    calvin_claudius: 18,
    arthur_leonhardt: 12,
    old_balder: 82,
    donald_hawke: 38,
    evelyn_nightcarol: 15,
    cesare_borgia: 78,
    cecilia_borgia: 42,
  };
}

function createDefaultState(): GameState {
  return {
    initialized: false,
    currentVolumeNo: 1,
    currentNodeId: 'S1-01',
    sandboxUnlockAll: false,
    purseCoppers: 13,
    silverPiercingAmmo: 6,
    blackPowderCharges: 4,
    partyErosion: createInitialPartyErosion(),
    completedNodes: [],
    unlockedCardIds: [],
    flags: {},
    workshopLog: [
      '圣历 792 年 10 月 16 日：停尸房兼职周薪 6 文 + 补煤剪边 4 文 + 原有 3 文 = 13 铜便士。',
    ],
  };
}

export type GameStateListener = (state: GameState) => void;

export class GameStore {
  private state: GameState = createDefaultState();
  private bundle: GameDataBundle | null = null;
  private listeners: Set<GameStateListener> = new Set();

  constructor() {
    this.restoreFromStorage();
  }

  public initWithBundle(bundle: GameDataBundle): void {
    this.bundle = bundle;

    const mergedErosion: Record<string, number> = {
      ...this.state.partyErosion,
    };
    for (const c of bundle.characters) {
      if (typeof mergedErosion[c.char_id] !== 'number') {
        mergedErosion[c.char_id] = c.initial_silver_erosion_pct;
      }
    }
    mergedErosion.roland_wynne = 0;

    if (!bundle.vol2Manifest && this.state.currentVolumeNo === 2) {
      this.state.currentVolumeNo = 1;
      this.state.currentNodeId = 'S1-01';
    }

    this.state = {
      ...this.state,
      initialized: true,
      partyErosion: mergedErosion,
    };
    this.persistToStorage();
    this.emit();
  }

  public getBundle(): GameDataBundle | null {
    return this.bundle;
  }

  public getState(): GameState {
    return {
      ...this.state,
      partyErosion: { ...this.state.partyErosion },
      completedNodes: [...this.state.completedNodes],
      unlockedCardIds: [...this.state.unlockedCardIds],
      flags: { ...this.state.flags },
      workshopLog: [...this.state.workshopLog],
    };
  }

  public subscribe(listener: GameStateListener): () => void {
    this.listeners.add(listener);
    listener(this.getState());
    return () => {
      this.listeners.delete(listener);
    };
  }

  private emit(): void {
    const snapshot = this.getState();
    for (const listener of this.listeners) {
      listener(snapshot);
    }
  }

  private restoreFromStorage(): void {
    try {
      if (typeof window === 'undefined' || !window.localStorage) {
        return;
      }
      const raw = window.localStorage.getItem(STORAGE_KEY);
      if (!raw) {
        return;
      }
      const parsed = JSON.parse(raw) as Partial<GameState>;
      const defaults = createDefaultState();
      this.state = {
        ...defaults,
        ...parsed,
        initialized: false,
        partyErosion: {
          ...defaults.partyErosion,
          ...(parsed.partyErosion || {}),
          roland_wynne: 0,
        },
        completedNodes: Array.isArray(parsed.completedNodes) ? parsed.completedNodes : [],
        unlockedCardIds: Array.isArray(parsed.unlockedCardIds) ? parsed.unlockedCardIds : [],
        flags: parsed.flags && typeof parsed.flags === 'object' ? parsed.flags : {},
        workshopLog: Array.isArray(parsed.workshopLog) ? parsed.workshopLog : defaults.workshopLog,
      };
    } catch {
      // 忽略本地存储异常
    }
  }

  private persistToStorage(): void {
    try {
      if (typeof window === 'undefined' || !window.localStorage) {
        return;
      }
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(this.state));
    } catch {
      // 忽略本地存储写入异常
    }
  }

  public resetProgress(): void {
    const initialized = this.state.initialized;
    const defaults = createDefaultState();
    this.state = {
      ...defaults,
      initialized,
    };
    if (this.bundle) {
      for (const c of this.bundle.characters) {
        if (typeof this.state.partyErosion[c.char_id] !== 'number') {
          this.state.partyErosion[c.char_id] = c.initial_silver_erosion_pct;
        }
      }
      this.state.partyErosion.roland_wynne = 0;
    }
    this.persistToStorage();
    this.emit();
  }

  public setCurrentVolume(volumeNo: number): void {
    if (volumeNo !== 1 && volumeNo !== 2) {
      return;
    }
    if (volumeNo === 2 && this.bundle && !this.bundle.vol2Manifest) {
      this.state.currentVolumeNo = 2;
      this.emit();
      return;
    }
    this.state.currentVolumeNo = volumeNo;
    if (volumeNo === 2) {
      this.syncVol2BaselineIfNeeded();
    }
    this.persistToStorage();
    this.emit();
  }

  private syncVol2BaselineIfNeeded(): void {
    const vol2MinPurse = currencyToCoppers(8, 32, 0);
    if (this.state.purseCoppers < vol2MinPurse && !this.state.flags.vol2_baseline_synced) {
      this.state.purseCoppers = vol2MinPurse;
      this.state.flags.vol2_baseline_synced = true;
    }
    if ((this.state.partyErosion.calvin_claudius || 0) < 24) {
      this.state.partyErosion.calvin_claudius = 24;
    }
    if (typeof this.state.partyErosion.cesare_borgia !== 'number') {
      this.state.partyErosion.cesare_borgia = 78;
    }
    if (typeof this.state.partyErosion.cecilia_borgia !== 'number') {
      this.state.partyErosion.cecilia_borgia = 42;
    }
  }

  public toggleSandboxUnlockAll(enabled?: boolean): void {
    const next = typeof enabled === 'boolean' ? enabled : !this.state.sandboxUnlockAll;
    this.state.sandboxUnlockAll = next;
    this.persistToStorage();
    this.emit();
  }

  public isNodeCompleted(nodeId: string): boolean {
    return this.state.completedNodes.includes(nodeId);
  }

  public isNodeAccessible(nodeId: string): boolean {
    if (this.state.sandboxUnlockAll) {
      return true;
    }
    if (this.isNodeCompleted(nodeId) || nodeId === 'S1-01' || nodeId === 'S2-01') {
      if (nodeId === 'S2-01' && !this.isNodeCompleted('S1-10')) {
        // 第 2 卷首节始终允许预览或通过切换卷宗开启试玩
        return true;
      }
      return true;
    }
    if (!this.bundle) {
      return false;
    }
    for (const vol of this.bundle.volumes) {
      const seq = vol.manifest.path_sequence;
      const idx = seq.indexOf(nodeId);
      if (idx === 0) {
        return true;
      }
      if (idx > 0) {
        const prevId = seq[idx - 1];
        if (this.isNodeCompleted(prevId)) {
          return true;
        }
        const prevNode = vol.manifest.nodes.find((n) => n.node_id === prevId);
        if (prevNode && prevNode.optional && idx >= 2 && this.isNodeCompleted(seq[idx - 2])) {
          return true;
        }
      }
    }
    return false;
  }

  public enterNode(nodeOrAliasId: string): void {
    if (!this.bundle) {
      this.state.currentNodeId = nodeOrAliasId;
      this.persistToStorage();
      this.emit();
      return;
    }
    const located = findNodeAcrossVolumes(this.bundle, nodeOrAliasId);
    if (located) {
      this.state.currentVolumeNo = located.volume.volumeNo;
      this.state.currentNodeId = located.node.node_id;
      if (located.volume.volumeNo === 2) {
        this.syncVol2BaselineIfNeeded();
      }
    } else {
      this.state.currentNodeId = nodeOrAliasId;
    }
    this.persistToStorage();
    this.emit();
  }

  public unlockCard(cardId: string): void {
    if (!cardId || this.state.unlockedCardIds.includes(cardId)) {
      return;
    }
    this.state.unlockedCardIds.push(cardId);
    this.persistToStorage();
    this.emit();
  }

  public unlockCards(cardIds: string[]): void {
    let changed = false;
    for (const cid of cardIds) {
      if (cid && !this.state.unlockedCardIds.includes(cid)) {
        this.state.unlockedCardIds.push(cid);
        changed = true;
      }
    }
    if (changed) {
      this.persistToStorage();
      this.emit();
    }
  }

  public getUnlockedCards(volumeNo?: number): LedgerCard[] {
    if (!this.bundle) {
      return [];
    }
    const showAll = this.state.sandboxUnlockAll;
    return this.bundle.allCards.filter((card) => {
      if (typeof volumeNo === 'number' && card.volume_no !== volumeNo) {
        return false;
      }
      return showAll || this.state.unlockedCardIds.includes(card.card_id);
    });
  }

  public completeStoryNode(script: StoryNodeScript): void {
    if (!this.state.completedNodes.includes(script.node_id)) {
      this.state.completedNodes.push(script.node_id);
    }

    if (Array.isArray(script.ledger_card_refs)) {
      for (const cid of script.ledger_card_refs) {
        if (cid && !this.state.unlockedCardIds.includes(cid)) {
          this.state.unlockedCardIds.push(cid);
        }
      }
    }

    const mutations = script.state_mutations || {};
    const flagsPlanted = Array.isArray(mutations.flags_planted)
      ? mutations.flags_planted
      : Array.isArray(mutations.flags_set)
        ? mutations.flags_set
        : [];
    for (const f of flagsPlanted) {
      this.state.flags[String(f)] = true;
    }

    if (
      typeof mutations.currency_end_gold_crowns === 'number' ||
      typeof mutations.currency_end_silver_marks === 'number'
    ) {
      const g = Number(mutations.currency_end_gold_crowns || 0);
      const s = Number(mutations.currency_end_silver_marks || 0);
      const c = Number(mutations.currency_end_copper_pence || 0);
      this.state.purseCoppers = currencyToCoppers(g, s, c);
    } else if (script.node_id === 'S1-01') {
      this.state.purseCoppers = 12;
    } else if (script.node_id === 'S1-02') {
      this.state.purseCoppers = 20;
    } else if (script.node_id === 'S1-08') {
      this.state.purseCoppers = currencyToCoppers(9, 12, 0);
    }

    this.addWorkshopLog('[' + script.node_id + '] 完成剧情节：' + script.title);
    this.persistToStorage();
    this.emit();
  }

  public completeTacticalStage(
    script: TacticalStageScript,
    summary?: {
      finalErosionByUnit?: Record<string, number>;
      ammoSpent?: number;
    }
  ): void {
    if (!this.state.completedNodes.includes(script.stage_id)) {
      this.state.completedNodes.push(script.stage_id);
    }

    const rewards = script.rewards_and_mutations || {};
    const cardsToUnlock = [
      ...(Array.isArray(rewards.ledger_cards_unlocked) ? rewards.ledger_cards_unlocked : []),
      ...(Array.isArray(rewards.ledger_card_refs) ? rewards.ledger_card_refs : []),
    ];
    for (const cid of cardsToUnlock) {
      if (cid && !this.state.unlockedCardIds.includes(cid)) {
        this.state.unlockedCardIds.push(cid);
      }
    }

    let cashDelta = 0;
    if (typeof rewards.cash_delta_gold === 'number') {
      cashDelta += rewards.cash_delta_gold * COPPER_PER_GOLD;
    }
    if (typeof rewards.cash_delta_silver === 'number') {
      cashDelta += rewards.cash_delta_silver * COPPER_PER_SILVER;
    }
    if (typeof rewards.silver_marks_loot === 'number') {
      cashDelta += rewards.silver_marks_loot * COPPER_PER_SILVER;
    }
    if (typeof rewards.cash_delta_copper === 'number') {
      cashDelta += rewards.cash_delta_copper;
    }
    if (cashDelta !== 0) {
      this.state.purseCoppers = Math.max(0, this.state.purseCoppers + cashDelta);
    }

    const sm = rewards.state_mutations || {};
    if (typeof sm.roland_purse_copper === 'number' && typeof sm.roland_purse_silver !== 'number') {
      this.state.purseCoppers = Math.max(this.state.purseCoppers, sm.roland_purse_copper);
    }
    if (typeof sm.roland_purse_silver === 'number') {
      const targetCoppers = currencyToCoppers(
        0,
        Number(sm.roland_purse_silver || 0),
        Number(sm.roland_purse_copper || 0)
      );
      this.state.purseCoppers = Math.max(this.state.purseCoppers, targetCoppers);
    }
    if (typeof sm.roland_gold_crowns_inherited === 'number') {
      this.state.purseCoppers += Number(sm.roland_gold_crowns_inherited) * COPPER_PER_GOLD;
    }

    if (typeof sm.calvin_silver_erosion_pct === 'number') {
      this.state.partyErosion.calvin_claudius = Math.max(
        this.state.partyErosion.calvin_claudius || 0,
        Number(sm.calvin_silver_erosion_pct)
      );
    }

    if (summary && summary.finalErosionByUnit) {
      for (const [uid, val] of Object.entries(summary.finalErosionByUnit)) {
        if (uid === 'roland_wynne') {
          this.state.partyErosion.roland_wynne = 0;
        } else if (typeof val === 'number') {
          const prev = this.state.partyErosion[uid] || 0;
          this.state.partyErosion[uid] = Math.max(prev, Math.min(100, Math.round(val)));
        }
      }
    }

    if (summary && typeof summary.ammoSpent === 'number' && summary.ammoSpent > 0) {
      this.state.silverPiercingAmmo = Math.max(
        0,
        this.state.silverPiercingAmmo - summary.ammoSpent
      );
    }

    const flagsPlanted = Array.isArray(sm.flags_planted) ? sm.flags_planted : [];
    for (const f of flagsPlanted) {
      this.state.flags[String(f)] = true;
    }

    this.addWorkshopLog('[' + script.stage_id + '] 战棋胜利结算：' + script.title);
    this.persistToStorage();
    this.emit();
  }

  public completeWorkshop(nodeId: string): void {
    if (!this.state.completedNodes.includes(nodeId)) {
      this.state.completedNodes.push(nodeId);
    }
    this.addWorkshopLog('[' + nodeId + '] 幕间整备完成。');
    this.persistToStorage();
    this.emit();
  }

  public adjustErosion(charId: string, deltaPct: number): number {
    if (charId === 'roland_wynne') {
      this.state.partyErosion.roland_wynne = 0;
      return 0;
    }
    const current = this.state.partyErosion[charId] || 0;
    const next = Math.max(0, Math.min(100, Math.round(current + deltaPct)));
    this.state.partyErosion[charId] = next;
    this.persistToStorage();
    this.emit();
    return next;
  }

  public consumeSilverPiercingAmmo(count = 1): boolean {
    if (this.state.silverPiercingAmmo < count) {
      return false;
    }
    this.state.silverPiercingAmmo -= count;
    this.persistToStorage();
    this.emit();
    return true;
  }

  public forgeSilverAmmo(silverMarksToMelt = 1): { ok: boolean; message: string } {
    const marks = Math.max(1, Math.trunc(silverMarksToMelt));
    const costCoppers = marks * COPPER_PER_SILVER;
    if (this.state.purseCoppers < costCoppers) {
      return {
        ok: false,
        message:
          '银袋不足：熔铸需 ' +
          String(marks) +
          ' 银马克（' +
          String(costCoppers) +
          ' 铜便士），当前仅余 ' +
          formatCurrencyFromCoppers(this.state.purseCoppers) +
          '。',
      };
    }
    const crafted = marks * 2;
    this.state.purseCoppers -= costCoppers;
    this.state.silverPiercingAmmo += crafted;
    const msg =
      '熔炼 ' +
      String(marks) +
      ' 枚纯银马克（' +
      String(marks * 20) +
      ' 克纯银），托比工坊铸出【缚银破甲弹】+' +
      String(crafted) +
      ' 发。';
    this.addWorkshopLog(msg);
    this.persistToStorage();
    this.emit();
    return { ok: true, message: msg };
  }

  public buyBlackPowder(silverMarks = 1): { ok: boolean; message: string } {
    const marks = Math.max(1, Math.trunc(silverMarks));
    const costCoppers = marks * COPPER_PER_SILVER;
    if (this.state.purseCoppers < costCoppers) {
      return {
        ok: false,
        message: '资金不足，需 ' + String(marks) + ' 银马克采购黑火药。',
      };
    }
    this.state.purseCoppers -= costCoppers;
    this.state.blackPowderCharges += marks * 2;
    const msg =
      '支出 ' + String(marks) + ' 银马克调拨防潮黑火药与底火 +' + String(marks * 2) + ' 份。';
    this.addWorkshopLog(msg);
    this.persistToStorage();
    this.emit();
    return { ok: true, message: msg };
  }

  public administerSacredBlood(
    charId: string,
    marksCost = 50
  ): { ok: boolean; message: string; newErosion?: number } {
    if (charId === 'roland_wynne') {
      return {
        ok: false,
        message: '罗兰·维恩系逆银骨髓体质，绝不可也无需饮用三等圣血。',
      };
    }
    const costCoppers = marksCost * COPPER_PER_SILVER;
    if (this.state.purseCoppers < costCoppers) {
      return {
        ok: false,
        message:
          '三等圣血官价 ' +
          String(marksCost) +
          ' 银马克（' +
          String(costCoppers) +
          ' 铜便士），当前余银不足。',
      };
    }
    const prev = this.state.partyErosion[charId] || 0;
    if (prev >= 100) {
      return { ok: false, message: '该角色银蚀已达 100% 死亡线，无法再承受圣血。' };
    }
    this.state.purseCoppers -= costCoppers;
    const next = Math.min(100, prev + 10);
    this.state.partyErosion[charId] = next;
    this.state.flags['sacred_blood_boost_' + charId] = true;
    const msg =
      '为 ' +
      charId +
      ' 调拨 1 支三等圣血（耗 ' +
      String(marksCost) +
      ' 银马克），不可逆银蚀升至 ' +
      String(next) +
      '%。';
    this.addWorkshopLog(msg);
    this.persistToStorage();
    this.emit();
    return { ok: true, message: msg, newErosion: next };
  }

  public grantTestingStipend(silverMarks = 20): void {
    this.state.purseCoppers += silverMarks * COPPER_PER_SILVER;
    this.addWorkshopLog('账房试玩拨付应急差旅银 +' + String(silverMarks) + ' 银马克。');
    this.persistToStorage();
    this.emit();
  }

  private addWorkshopLog(line: string): void {
    this.state.workshopLog = [line, ...this.state.workshopLog].slice(0, 24);
  }

  public getVolumeLedgerSummary(volumeNo: number): VolumeLedgerSummary {
    const ssot = this.bundle?.ssot;
    if (volumeNo === 2) {
      const vol2Title = this.bundle?.vol2Manifest?.title || '第二卷：黑帆新娘';
      const vol2Time =
        this.bundle?.vol2Manifest?.timeline || '圣历 793 年 6 月 — 794 年 11 月';
      const cardsVol2 = this.getUnlockedCards(2).length;
      const totalVol2Cards =
        this.bundle?.allCards.filter((c) => c.volume_no === 2).length || 16;

      return {
        volumeNo: 2,
        title: vol2Title,
        timeline: vol2Time,
        mainStage: '风暴自由海 · 黑帆港（三岛铁索城 / 总督海堡 / 古钟楼）',
        metrics: [
          {
            label: '美第奇银团追缴靶标',
            value: '114,000 银马克 / 2,000 斤缚银契',
            detail: '薇薇安·美第奇 20 天现金流挤兑缺口与两成现银撬动十倍商船信用贴现',
            progressPct: Math.min(100, Math.round((cardsVol2 / Math.max(1, totalVol2Cards)) * 100)),
          },
          {
            label: '红礁走私掺油银锭与战果结算',
            value: '500 斤灰银锭 / 3,000 银马克金票',
            detail: 'B2-01 截获掺灰色油脂古怪银锭；S2-07 四六分成得 3,000 银马克不记名金票（砸 2,500 购火药弹药救加尔文）',
            progressPct: this.isNodeCompleted('S2-07') ? 100 : this.isNodeCompleted('B2-01') ? 45 : 10,
          },
          {
            label: '十二缚银塔全书远景总需',
            value: '3,000 / 3,500 吨纯银 (85.7%)',
            detail: '万米死雾海沟与深海灰琥珀肆号母体神经束映射，对应 150,000,000 银马克铸塔工程',
            progressPct: 86,
          },
        ],
        squadIds: [
          'roland_wynne',
          'calvin_claudius',
          'arthur_leonhardt',
          'evelyn_nightcarol',
          'cesare_borgia',
          'cecilia_borgia',
          'donald_hawke',
        ],
      };
    }

    const totalBlackLedger =
      ssot?.vol01_three_tier_cashflow.tier_3_cathedral_244200_black_ledger
        .total_black_ledger_silver_marks || 244200;
    const annualDeficit =
      ssot?.canonical_macro_ledger_and_overrides
        .northern_secret_office_annual_deficit_silver_marks || 3000000;
    const knights37Total =
      ssot?.canonical_macro_ledger_and_overrides.northern_12th_legion_hero_pension
        .total_37_knights_silver_marks || 4292;
    const mediciLaundering =
      ssot?.vol01_three_tier_cashflow.tier_3_cathedral_244200_black_ledger
        .item_3_south_tribute_medici_laundering.amount_silver_marks || 114000;

    const vol1CardsUnlocked = this.getUnlockedCards(1).length;
    const vol1CardsTotal =
      this.bundle?.allCards.filter((c) => c.volume_no === 1).length || 18;
    const auditPct = Math.min(
      100,
      Math.round((vol1CardsUnlocked / Math.max(1, vol1CardsTotal)) * 100)
    );

    return {
      volumeNo: 1,
      title: this.bundle?.vol1Manifest.title || '第一卷：灰塔与腐骨',
      timeline: this.bundle?.vol1Manifest.timeline || '圣历 792 年 10 月 — 793 年 5 月',
      mainStage: '圣城索伦（圣三一修道院 / 下城区硝皮巷 / 地下三层古暗渠）',
      metrics: [
        {
          label: '北XII-790 封圣骑士贪墨审计',
          value: knights37Total.toLocaleString('en-US') + ' 银马克 (37 人 * 116)',
          detail: '888 张领条与 6 枚断指假印：80% (3,434) 入【内字-IV-04】，20% (858) 归灰鹫外柜',
          progressPct: this.isNodeCompleted('B1-02') || this.isNodeCompleted('S1-03') ? 100 : 25,
        },
        {
          label: '南五邦岁贡与美第奇汇票洗钱',
          value: mediciLaundering.toLocaleString('en-US') + ' 银马克 (7 张汇票)',
          detail: '加上北境冬饷欠款 82,000 + 协济贪墨 48,200，三笔黑账精准合拢 ' + totalBlackLedger.toLocaleString('en-US') + ' 银马克',
          progressPct: auditPct,
        },
        {
          label: '北境军费与暗部宏观年净赤字',
          value: annualDeficit.toLocaleString('en-US') + ' 银马克 / 年',
          detail: '全大陆存银 3,500 吨 (175,000,000 银马克)；圣母银像单座重 500 吨纯银',
          progressPct: this.isNodeCompleted('S1-09') ? 100 : 35,
        },
      ],
      squadIds: [
        'roland_wynne',
        'calvin_claudius',
        'arthur_leonhardt',
        'old_balder',
        'donald_hawke',
      ],
    };
  }
}

export const gameStore = new GameStore();
