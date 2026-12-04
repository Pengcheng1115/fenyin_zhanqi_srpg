import {
  ActiveBattleUnit,
  BattleStateSnapshot,
  DialogueLine,
  FacingDirection,
  GameDataBundle,
  GameState,
  LedgerCard,
  ManifestNode,
  MidBattleDialogueTrigger,
  NormalizedCombatSkill,
  StoryNodeScript,
  TacticalStageScript,
  VeoSlot,
} from '../types';
import {
  findNodeAcrossVolumes,
  loadBundle,
  loadStoryNode,
  loadTacticalStage,
} from '../dataLoader';
import {
  breakdownCoppers,
  evaluateSilverErosion,
  gameStore,
} from '../state/gameStore';
import { TacticalBoardController } from '../tactics/TacticalBoardApp';
import { renderIcon, type IconName } from './icons';
import { EvidenceModal } from './EvidenceModal';
import { VeoCutsceneModal } from './VeoCutsceneModal';
import { LedgerBookView } from './LedgerBookView';
import { StoryTheaterView } from './StoryTheaterView';
import { WorkshopView } from './WorkshopView';

type ActiveMode = 'book' | 'story' | 'tactics' | 'workshop' | 'notice';

interface QueuedBattleBannerLine {
  triggerId: string;
  condition: string;
  speaker: string;
  text: string;
}

interface BattleOutcomeState {
  victory: boolean;
  reason: string;
  turn: number;
  ammoSpent: number;
  unlockedCards: string[];
  finalErosionByUnit: Record<string, number>;
}

const CORE_COMPANION_SLOTS: ReadonlyArray<{
  ids: string[];
  fallbackName: string;
}> = [
  { ids: ['calvin_claudius'], fallbackName: '加尔文' },
  { ids: ['old_balder'], fallbackName: '老巴德尔' },
  { ids: ['borgia', 'cesare_borgia'], fallbackName: '博尔吉亚' },
];

function escapeHtml(raw: string): string {
  return String(raw)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function phaseLabel(phase: BattleStateSnapshot['phase']): string {
  switch (phase) {
    case 'player_turn':
      return '我方指令回合';
    case 'enemy_turn':
      return '敌方调度中';
    case 'victory':
      return '战术目标达成';
    case 'defeat':
      return '战线防卫失守';
    default:
      return '战局推演中';
  }
}

function facingLabel(facing: FacingDirection): string {
  switch (facing) {
    case 'north':
      return '朝北';
    case 'south':
      return '朝南';
    case 'west':
      return '朝西';
    case 'east':
      return '朝东';
    default:
      return '未知';
  }
}

function factionBadge(faction: ActiveBattleUnit['faction']): string {
  if (faction === 'player') return '我方';
  if (faction === 'npc') return '友军';
  return '敌军';
}

export class AppShell {
  private rootEl: HTMLElement;
  private bundle: GameDataBundle;
  private state: GameState;
  private unsubscribeStore: (() => void) | null = null;

  private topbarEl: HTMLElement;
  private viewportEl: HTMLElement;

  private evidenceModal = new EvidenceModal();
  private veoModal = new VeoCutsceneModal();
  private isEvidenceOpen = false;
  private isVeoOpen = false;

  private bookView: LedgerBookView;
  private storyView: StoryTheaterView;
  private workshopView: WorkshopView;

  private mode: ActiveMode = 'book';
  private activeNodeMeta: ManifestNode | null = null;
  private activeStageScript: TacticalStageScript | null = null;

  private tacticalController: TacticalBoardController | null = null;
  private tacticalSnapshot: BattleStateSnapshot | null = null;
  private tacticalBannerEl: HTMLElement | null = null;
  private tacticalSidebarEl: HTMLElement | null = null;
  private tacticalDialogueOverlayEl: HTMLElement | null = null;
  private tacticalResultOverlayEl: HTMLElement | null = null;
  private battleBannerQueue: QueuedBattleBannerLine[] = [];
  private battleOutcome: BattleOutcomeState | null = null;
  private showBattleLog = false;

  private noticeTitle = '';
  private noticeBody = '';

  constructor(rootEl: HTMLElement, bundle: GameDataBundle) {
    this.rootEl = rootEl;
    this.bundle = bundle;
    this.state = gameStore.getState();

    this.rootEl.innerHTML =
      '<div class="app-shell">' +
      '<header class="ledger-topbar" id="fy-ledger-topbar"></header>' +
      '<main class="app-viewport" id="fy-app-viewport"></main>' +
      '</div>';

    const topbar = this.rootEl.querySelector('#fy-ledger-topbar');
    const viewport = this.rootEl.querySelector('#fy-app-viewport');
    if (!(topbar instanceof HTMLElement) || !(viewport instanceof HTMLElement)) {
      throw new Error('AppShell 挂载容器初始化失败');
    }
    this.topbarEl = topbar;
    this.viewportEl = viewport;

    this.bookView = new LedgerBookView({
      onSelectVolume: (volumeNo: number) => {
        gameStore.setCurrentVolume(volumeNo);
      },
      onSelectNode: (nodeId: string) => {
        void this.launchNode(nodeId);
      },
      onOpenArchive: (volumeNo?: number) => {
        const initVol = volumeNo === 1 || volumeNo === 2 ? volumeNo : undefined;
        this.openEvidenceArchive(undefined, initVol);
      },
      onRefreshBundle: () => {
        void this.refreshBundle();
      },
    });

    this.storyView = new StoryTheaterView({
      onPlayVeo: (slot: VeoSlot, title: string, onDone: () => void) => {
        this.playVeoSlot(slot, title, onDone);
      },
      onOpenEvidence: (cardId: string) => {
        this.openEvidenceArchive(cardId);
      },
      onUnlockCard: (cardId: string) => {
        gameStore.unlockCard(cardId);
      },
      onCompleteNode: (script: StoryNodeScript) => {
        gameStore.completeStoryNode(script);
        this.handleStoryCompleted(script);
      },
      onExitToBook: () => {
        this.returnToBook();
      },
      isModalOpen: () => this.isEvidenceOpen || this.isVeoOpen,
    });

    this.workshopView = new WorkshopView({
      onCompleteWorkshop: (node: ManifestNode) => {
        gameStore.completeWorkshop(node.node_id);
        this.advanceFromNode(node.node_id);
      },
      onExitToBook: () => {
        this.returnToBook();
      },
      onOpenArchive: () => {
        this.openEvidenceArchive();
      },
    });
  }

  public start(): void {
    this.unsubscribeStore = gameStore.subscribe((nextState) => {
      this.state = nextState;
      this.renderTopbar();
      if (this.mode === 'book') {
        this.bookView.update(this.bundle, this.state);
      } else if (this.mode === 'story') {
        this.storyView.updateState(this.state);
      } else if (this.mode === 'workshop') {
        this.workshopView.updateState(this.state);
      }
    });

    this.renderTopbar();
    this.mountBookMode();
  }

  public destroy(): void {
    if (this.unsubscribeStore) {
      this.unsubscribeStore();
      this.unsubscribeStore = null;
    }
    this.teardownActiveMode();
    this.evidenceModal.close();
    this.veoModal.close(false);
  }

  private async refreshBundle(): Promise<void> {
    try {
      const latest = await loadBundle();
      this.bundle = latest;
      const storeBundle = gameStore.getBundle();
      if (!storeBundle || (!storeBundle.vol2Manifest && latest.vol2Manifest)) {
        const preservedVolume = this.state.currentVolumeNo;
        gameStore.initWithBundle(latest);
        if (preservedVolume === 2 && latest.vol2Manifest) {
          gameStore.setCurrentVolume(2);
        }
      }
      this.renderTopbar();
      if (this.mode === 'book') {
        this.bookView.update(this.bundle, this.state);
      }
    } catch (err) {
      this.showNotice(
        '卷宗重读受阻',
        '刷新外部数据文件失败：' + (err instanceof Error ? err.message : String(err))
      );
    }
  }

  private collectAllCards(): LedgerCard[] {
    return this.bundle.allCards;
  }

  private resolveCurrentVolumeTitle(): string {
    if (this.state.currentVolumeNo === 2 && this.bundle.vol2Manifest) {
      const t2 = this.bundle.vol2Manifest.title || '黑帆新娘';
      return t2.indexOf('第二卷') === 0 ? t2 : '第二卷：' + t2;
    }
    if (this.state.currentVolumeNo === 2) {
      return '第二卷：黑帆新娘（待装配）';
    }
    const t1 = this.bundle.vol1Manifest.title || '灰塔与腐骨';
    return t1.indexOf('第一卷') === 0 ? t1 : '第一卷：' + t1;
  }

  private resolveHolyCalendarDate(): string {
    if (this.activeStageScript && this.activeStageScript.timeline) {
      return this.activeStageScript.timeline;
    }
    const manifest =
      this.state.currentVolumeNo === 2 && this.bundle.vol2Manifest
        ? this.bundle.vol2Manifest
        : this.bundle.vol1Manifest;
    if (this.activeNodeMeta) {
      const chText =
        this.activeNodeMeta.source_chapters.length > 0
          ? '第 ' + this.activeNodeMeta.source_chapters.join('-') + ' 章'
          : '';
      return (manifest.timeline || '圣历 1791 年') + (chText ? ' · ' + chText : '');
    }
    if (manifest.timeline) {
      return manifest.timeline;
    }
    return this.bundle.ssot.story_span.vol01_span || '圣历 1791 年';
  }

  private resolveCompanionMetric(slot: {
    ids: string[];
    fallbackName: string;
  }): { name: string; pct: number } {
    for (const id of slot.ids) {
      const profile = this.bundle.characterById[id];
      const hasValue = Object.prototype.hasOwnProperty.call(this.state.partyErosion, id);
      if (profile || hasValue) {
        const displayName = profile && profile.name_zh ? profile.name_zh.split('·')[0] : slot.fallbackName;
        const val = hasValue
          ? this.state.partyErosion[id]
          : profile
            ? profile.initial_silver_erosion_pct
            : 0;
        return { name: displayName, pct: Math.max(0, Math.min(100, Math.round(val))) };
      }
    }
    return { name: slot.fallbackName, pct: 0 };
  }

  private renderTopbar(): void {
    const purse = breakdownCoppers(this.state.purseCoppers);
    const allCards = this.collectAllCards();
    const unlockedSet = new Set(this.state.unlockedCardIds);
    const unlockedCount = this.state.sandboxUnlockAll
      ? allCards.length
      : allCards.filter((card) => unlockedSet.has(card.card_id)).length;

    const companionHtml = CORE_COMPANION_SLOTS.map((slot) => {
      const metric = this.resolveCompanionMetric(slot);
      const info = evaluateSilverErosion(metric.pct);
      const valClass =
        metric.pct >= 50 ? 'erosion-mini-val erosion-mini-val--danger' : 'erosion-mini-val';
      let fillClass = 'erosion-bar-fill';
      if (metric.pct >= 85) {
        fillClass += ' erosion-bar-fill--crit';
      } else if (metric.pct >= 50) {
        fillClass += ' erosion-bar-fill--warn';
      }
      return (
        '<div class="erosion-mini" title="' +
        escapeHtml(metric.name + ' · ' + info.label + '：' + info.warningText) +
        '">' +
        '<div class="erosion-mini-head">' +
        '<span class="erosion-mini-name">' +
        escapeHtml(metric.name) +
        '</span>' +
        '<span class="' +
        valClass +
        ' tabular-nums">' +
        String(metric.pct) +
        '%</span>' +
        '</div>' +
        '<div class="erosion-bar-track">' +
        '<div class="' +
        fillClass +
        '" style="width:' +
        String(metric.pct) +
        '%"></div>' +
        '</div>' +
        '</div>'
      );
    }).join('');

    const volTitle = this.resolveCurrentVolumeTitle();
    const holyDate = this.resolveHolyCalendarDate();
    const nodeSummary = this.activeNodeMeta
      ? ' · 当前：' + this.activeNodeMeta.title
      : '';

    const backBtn =
      this.mode !== 'book'
        ? '<button type="button" class="btn-shell" id="fy-btn-return-book">' +
          renderIcon('ledgerBook', 14) +
          '<span>返回卷宗书卷</span>' +
          '</button>'
        : '';

    const sandboxClass = this.state.sandboxUnlockAll
      ? 'btn-shell btn-shell--active'
      : 'btn-shell';
    const sandboxText = this.state.sandboxUnlockAll
      ? '试玩全开：已启用'
      : '全节点试玩解锁';

    this.topbarEl.innerHTML =
      '<div class="topbar-brand-group">' +
      '<div class="topbar-crest">' +
      renderIcon('ledgerBook', 20) +
      '</div>' +
      '<div class="topbar-title-block">' +
      '<div class="topbar-project-title">圣城全局账簿 · ' +
      escapeHtml(volTitle) +
      '</div>' +
      '<div class="topbar-submeta tabular-nums">' +
      escapeHtml(holyDate + nodeSummary) +
      '</div>' +
      '</div>' +
      '</div>' +
      '<div class="topbar-metrics-group">' +
      '<div class="purse-pill" title="圣城三阶法币折算：1 金王冠 = 20 银马克 = 240 铜便士">' +
      '<span class="coin-chip coin-chip--gold tabular-nums">' +
      renderIcon('goldCrown', 13) +
      '<span>' +
      String(purse.goldCrowns) +
      ' 金王冠</span>' +
      '</span>' +
      '<span class="coin-chip coin-chip--silver tabular-nums">' +
      renderIcon('silverMark', 13) +
      '<span>' +
      String(purse.silverMarks) +
      ' 银马克</span>' +
      '</span>' +
      '<span class="coin-chip coin-chip--copper tabular-nums">' +
      renderIcon('copperPence', 13) +
      '<span>' +
      String(purse.copperPence) +
      ' 铜便士</span>' +
      '</span>' +
      '</div>' +
      '<div class="ammo-pill tabular-nums" title="对铸银重甲与教会造物具有贯穿效应">' +
      renderIcon('silverBullet', 14) +
      '<span>缚银破甲弹 ' +
      String(this.state.silverPiercingAmmo) +
      ' 发</span>' +
      '</div>' +
      '<div class="erosion-strip">' +
      companionHtml +
      '</div>' +
      '</div>' +
      '<div class="topbar-actions-group">' +
      backBtn +
      '<button type="button" class="btn-shell btn-shell--crimson" id="fy-btn-archive">' +
      renderIcon('portfolio', 14) +
      '<span class="tabular-nums">档案袋证物 (' +
      String(unlockedCount) +
      '/' +
      String(allCards.length) +
      ')</span>' +
      '</button>' +
      '<button type="button" class="' +
      sandboxClass +
      '" id="fy-btn-sandbox">' +
      renderIcon(this.state.sandboxUnlockAll ? 'keyUnlock' : 'lockSealed', 14) +
      '<span>' +
      sandboxText +
      '</span>' +
      '</button>' +
      '</div>';

    const returnBtn = this.topbarEl.querySelector('#fy-btn-return-book');
    if (returnBtn) {
      returnBtn.addEventListener('click', () => this.returnToBook());
    }

    const archiveBtn = this.topbarEl.querySelector('#fy-btn-archive');
    if (archiveBtn) {
      archiveBtn.addEventListener('click', () => this.openEvidenceArchive());
    }

    const sandboxBtn = this.topbarEl.querySelector('#fy-btn-sandbox');
    if (sandboxBtn) {
      sandboxBtn.addEventListener('click', () => {
        gameStore.toggleSandboxUnlockAll();
      });
    }
  }

  private openEvidenceArchive(initialCardId?: string, initialVolume?: 0 | 1 | 2): void {
    const cards = this.collectAllCards();
    this.isEvidenceOpen = true;
    this.evidenceModal.open({
      cards,
      unlockedIds: new Set(this.state.unlockedCardIds),
      sandboxUnlockAll: this.state.sandboxUnlockAll,
      initialCardId,
      initialVolume,
      onClose: () => {
        this.isEvidenceOpen = false;
      },
    });
  }

  private playVeoSlot(slot: VeoSlot, title?: string, onDone?: () => void): void {
    this.isVeoOpen = true;
    this.veoModal.play({
      slot,
      title,
      onComplete: () => {
        this.isVeoOpen = false;
        if (onDone) {
          onDone();
        }
      },
    });
  }

  private teardownActiveMode(): void {
    if (this.mode === 'book') {
      this.bookView.unmount();
    } else if (this.mode === 'story') {
      this.storyView.unmount();
    } else if (this.mode === 'workshop') {
      this.workshopView.unmount();
    } else if (this.mode === 'tactics') {
      if (this.tacticalController) {
        this.tacticalController.destroy();
        this.tacticalController = null;
      }
      this.tacticalSnapshot = null;
      this.tacticalBannerEl = null;
      this.tacticalSidebarEl = null;
      this.tacticalDialogueOverlayEl = null;
      this.tacticalResultOverlayEl = null;
      this.battleBannerQueue = [];
      this.battleOutcome = null;
      this.activeStageScript = null;
    }
    this.viewportEl.innerHTML = '';
  }

  private returnToBook(): void {
    this.activeNodeMeta = null;
    this.mountBookMode();
    this.renderTopbar();
  }

  private mountBookMode(): void {
    this.teardownActiveMode();
    this.mode = 'book';
    this.bookView.mount(this.viewportEl, this.bundle, this.state);
    this.renderTopbar();
  }

  private async launchNode(nodeOrAliasId: string): Promise<void> {
    const found = findNodeAcrossVolumes(this.bundle, nodeOrAliasId);
    if (!found) {
      if (nodeOrAliasId === 'vol03_prelude' || nodeOrAliasId.indexOf('vol03') === 0) {
        this.showNotice(
          '第三卷《断剑列车》尚在封存编纂中',
          '黑帆新娘卷终局之后，圣城的铁轨、海岸与北境冬线将在第三卷《断剑列车》展开。您当前可返回双页账簿回顾已存档章节，或在档案袋中复核所有红字证物。'
        );
        return;
      }
      this.showNotice(
        '未定位到卷宗节点',
        '节点索引「' + nodeOrAliasId + '」当前未出现在已装载的卷一或卷二清单中。若第二卷文件仍在同步，可返回书卷刷新后再试。'
      );
      return;
    }

    const { volume, node, filePath } = found;
    this.activeNodeMeta = node;

    if (this.state.currentVolumeNo !== volume.volumeNo) {
      gameStore.setCurrentVolume(volume.volumeNo);
    }
    gameStore.enterNode(node.node_id);

    if (node.node_type === 'workshop_intermission') {
      this.teardownActiveMode();
      this.mode = 'workshop';
      this.workshopView.mount(this.viewportEl, this.bundle, gameStore.getState(), node);
      this.renderTopbar();
      return;
    }

    if (!filePath) {
      this.showNotice(
        '节点剧本文件待补全',
        '节点「' + node.title + '」(' + node.node_id + ') 尚无对应的外部脚本映射，请先在卷宗中游览其他可用节点。'
      );
      return;
    }

    if (node.node_type === 'story_node') {
      try {
        const script = await loadStoryNode(volume.volumeDir, filePath);
        if (!script || !Array.isArray(script.dialogue_lines)) {
          throw new Error('剧情节点数据结构不完整');
        }
        this.teardownActiveMode();
        this.mode = 'story';
        this.storyView.mount(this.viewportEl, this.bundle, gameStore.getState(), script);
        this.renderTopbar();
      } catch (err) {
        this.showNotice(
          '剧情卷轴载入中断',
          '无法读取「' +
            node.title +
            '」(' +
            filePath +
            ')：' +
            (err instanceof Error ? err.message : String(err))
        );
      }
      return;
    }

    if (node.node_type === 'tactical_stage' || node.node_type === 'optional_skirmish') {
      try {
        const stage = await loadTacticalStage(volume.volumeDir, filePath);
        await this.mountTacticsMode(stage);
      } catch (err) {
        this.showNotice(
          '战术推演地图尚未就绪',
          '节点「' +
            node.title +
            '」(' +
            filePath +
            ') 暂未加载到有效战棋关卡数据：' +
            (err instanceof Error ? err.message : String(err))
        );
      }
      return;
    }

    this.showNotice(
      '未知节点类型',
      '节点「' + node.title + '」类型「' + String(node.node_type) + '」暂不支持启动。'
    );
  }

  private handleStoryCompleted(script: StoryNodeScript): void {
    const nextId =
      script.next_node_id || (this.activeNodeMeta ? this.activeNodeMeta.next_node_id : undefined);
    if (nextId) {
      const nextTarget = findNodeAcrossVolumes(this.bundle, nextId);
      if (nextTarget) {
        void this.launchNode(nextTarget.node.node_id);
        return;
      }
      if (nextId === 'vol03_prelude' || nextId.indexOf('vol03') === 0) {
        this.showNotice(
          '卷宗阶段完结',
          '「' +
            script.title +
            '」已审计并封存。下一卷索引「' +
            nextId +
            '」将在第三卷档案启封后开启。'
        );
        return;
      }
    }
    this.returnToBook();
  }

  private advanceFromNode(currentNodeId: string): void {
    const current = findNodeAcrossVolumes(this.bundle, currentNodeId);
    const nextId = current && current.node.next_node_id ? current.node.next_node_id : null;
    if (nextId) {
      const nextFound = findNodeAcrossVolumes(this.bundle, nextId);
      if (nextFound) {
        void this.launchNode(nextFound.node.node_id);
        return;
      }
      if (nextId === 'vol03_prelude' || nextId.indexOf('vol03') === 0) {
        this.showNotice(
          '幕间工坊整备完成',
          '小队军械与银蚀台账已登记归档。后续「' + nextId + '」将在第三卷启封后接入。'
        );
        return;
      }
    }
    this.returnToBook();
  }

  private showNotice(title: string, body: string): void {
    this.teardownActiveMode();
    this.mode = 'notice';
    this.noticeTitle = title;
    this.noticeBody = body;

    this.viewportEl.innerHTML =
      '<div style="max-width:42em;margin:48px auto;padding:28px 32px;background:#161A22;border:1px solid rgba(180,131,62,0.34);border-radius:4px;">' +
      '<div style="display:flex;align-items:center;gap:10px;color:#F2ECE1;font-family:\'Source Han Serif SC\',\'Noto Serif SC\',Georgia,serif;font-size:20px;font-weight:700;line-height:1.3;margin-bottom:14px;">' +
      renderIcon('waxSeal', 20) +
      '<span>' +
      escapeHtml(this.noticeTitle) +
      '</span>' +
      '</div>' +
      '<p style="margin:0 0 22px 0;color:#CBD5E1;font-size:15px;line-height:1.72;">' +
      escapeHtml(this.noticeBody) +
      '</p>' +
      '<div style="display:flex;gap:10px;flex-wrap:wrap;">' +
      '<button type="button" class="btn-shell btn-shell--primary" id="fy-notice-back">' +
      renderIcon('ledgerBook', 14) +
      '<span>返回双页卷宗书卷</span>' +
      '</button>' +
      '<button type="button" class="btn-shell btn-shell--crimson" id="fy-notice-archive">' +
      renderIcon('portfolio', 14) +
      '<span>查看全部证物档案</span>' +
      '</button>' +
      '</div>' +
      '</div>';

    const back = this.viewportEl.querySelector('#fy-notice-back');
    if (back) {
      back.addEventListener('click', () => this.returnToBook());
    }
    const arch = this.viewportEl.querySelector('#fy-notice-archive');
    if (arch) {
      arch.addEventListener('click', () => this.openEvidenceArchive());
    }
    this.renderTopbar();
  }

  private async mountTacticsMode(stage: TacticalStageScript): Promise<void> {
    this.teardownActiveMode();
    this.mode = 'tactics';
    this.activeStageScript = stage;
    this.battleOutcome = null;
    this.battleBannerQueue = [];

    this.viewportEl.innerHTML =
      '<div class="tactical-shell">' +
      '<section class="tactical-canvas-zone">' +
      '<div class="tactical-top-banner" id="fy-tac-top-banner"></div>' +
      '<div class="tactical-pixi-host" id="fy-tac-pixi-host"></div>' +
      '<div id="fy-tac-dialogue-mount"></div>' +
      '<div id="fy-tac-result-mount"></div>' +
      '</section>' +
      '<aside class="tactical-sidebar" id="fy-tac-sidebar"></aside>' +
      '</div>';

    const pixiHost = this.viewportEl.querySelector('#fy-tac-pixi-host');
    const bannerEl = this.viewportEl.querySelector('#fy-tac-top-banner');
    const sidebarEl = this.viewportEl.querySelector('#fy-tac-sidebar');
    const dialogueEl = this.viewportEl.querySelector('#fy-tac-dialogue-mount');
    const resultEl = this.viewportEl.querySelector('#fy-tac-result-mount');

    if (
      !(pixiHost instanceof HTMLElement) ||
      !(bannerEl instanceof HTMLElement) ||
      !(sidebarEl instanceof HTMLElement) ||
      !(dialogueEl instanceof HTMLElement) ||
      !(resultEl instanceof HTMLElement)
    ) {
      throw new Error('战棋战术界面布局节点挂载失败');
    }

    this.tacticalBannerEl = bannerEl;
    this.tacticalSidebarEl = sidebarEl;
    this.tacticalDialogueOverlayEl = dialogueEl;
    this.tacticalResultOverlayEl = resultEl;

    const controller = new TacticalBoardController(pixiHost, stage, {
      onSnapshot: (snap) => {
        this.tacticalSnapshot = snap;
        this.renderTacticalBanner();
        this.renderTacticalSidebar();
      },
      onMidBattleDialogue: (trigger) => {
        this.enqueueMidBattleDialogue(trigger);
      },
      onVeoCutin: (slot) => {
        this.playVeoSlot(slot, stage.title);
      },
      onBattleEnd: (result) => {
        this.battleOutcome = result;
        this.renderBattleOutcomeOverlay();
        this.renderTopbar();
      },
    });

    this.tacticalController = controller;
    await controller.init();
    this.tacticalSnapshot = controller.getSnapshot();
    this.renderTacticalBanner();
    this.renderTacticalSidebar();
    this.renderTacticalDialogueBanner();
    this.renderTopbar();
  }

  private enqueueMidBattleDialogue(trigger: MidBattleDialogueTrigger): void {
    const lines: DialogueLine[] = Array.isArray(trigger.lines) ? trigger.lines : [];
    for (const line of lines) {
      this.battleBannerQueue.push({
        triggerId: trigger.trigger_id,
        condition: trigger.condition,
        speaker: line.speaker_name || line.speaker_id || '战地传令',
        text: line.text || '',
      });
    }
    this.renderTacticalDialogueBanner();
  }

  private renderTacticalDialogueBanner(): void {
    if (!this.tacticalDialogueOverlayEl) return;
    if (this.battleBannerQueue.length === 0) {
      this.tacticalDialogueOverlayEl.innerHTML = '';
      return;
    }

    const head = this.battleBannerQueue[0];
    const remainCount = this.battleBannerQueue.length;

    this.tacticalDialogueOverlayEl.innerHTML =
      '<div class="tactical-dialogue-banner">' +
      '<div style="display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:6px;">' +
      '<div style="display:flex;align-items:center;gap:8px;color:#881313;font-family:\'Source Han Serif SC\',\'Noto Serif SC\',Georgia,serif;font-weight:700;font-size:15px;line-height:1.3;">' +
      renderIcon('tacticalSwords', 14) +
      '<span>战中传令 · ' +
      escapeHtml(head.speaker) +
      '</span>' +
      '</div>' +
      '<span class="tabular-nums" style="font-size:12px;color:#524B43;">待读 ' +
      String(remainCount) +
      ' 条</span>' +
      '</div>' +
      '<div style="color:#1C1917;font-family:\'Source Han Serif SC\',\'Noto Serif SC\',Georgia,serif;font-size:15px;line-height:1.72;max-width:40em;margin-bottom:10px;">' +
      escapeHtml(head.text) +
      '</div>' +
      '<div style="display:flex;justify-content:flex-end;gap:8px;">' +
      (remainCount > 1
        ? '<button type="button" class="btn-parchment" id="fy-tac-dlg-clear"><span>收起全部</span></button>'
        : '') +
      '<button type="button" class="btn-parchment btn-parchment--advance" id="fy-tac-dlg-next">' +
      '<span>' +
      (remainCount > 1 ? '下一条传令' : '知悉') +
      '</span>' +
      '</button>' +
      '</div>' +
      '</div>';

    const nextBtn = this.tacticalDialogueOverlayEl.querySelector('#fy-tac-dlg-next');
    if (nextBtn) {
      nextBtn.addEventListener('click', () => {
        this.battleBannerQueue.shift();
        this.renderTacticalDialogueBanner();
      });
    }
    const clearBtn = this.tacticalDialogueOverlayEl.querySelector('#fy-tac-dlg-clear');
    if (clearBtn) {
      clearBtn.addEventListener('click', () => {
        this.battleBannerQueue = [];
        this.renderTacticalDialogueBanner();
      });
    }
  }

  private renderBattleOutcomeOverlay(): void {
    if (!this.tacticalResultOverlayEl) return;
    if (!this.battleOutcome) {
      this.tacticalResultOverlayEl.innerHTML = '';
      return;
    }

    const out = this.battleOutcome;
    const isWin = out.victory;
    const allCards = this.collectAllCards();
    const cardButtons = out.unlockedCards
      .map((cardId) => {
        const card = allCards.find((c) => c.card_id === cardId);
        const label = card ? card.card_id + ' · ' + card.title : cardId;
        return (
          '<button type="button" class="btn-evidence-trigger" data-ev-card="' +
          escapeHtml(cardId) +
          '">' +
          renderIcon('portfolio', 14) +
          '<span>查阅证物：' +
          escapeHtml(label) +
          '</span>' +
          '</button>'
        );
      })
      .join('');

    const nextId =
      isWin && this.activeStageScript ? this.activeStageScript.next_node_id : '';
    const hasNext = Boolean(nextId);

    const iconName: IconName = isWin ? 'goldCrown' : 'waxSeal';

    this.tacticalResultOverlayEl.innerHTML =
      '<div style="position:absolute;inset:0;z-index:24;background:rgba(10,12,16,0.78);display:flex;align-items:center;justify-content:center;padding:20px;">' +
      '<div style="width:100%;max-width:40em;background:#161A22;border:1px solid ' +
      (isWin ? 'rgba(180,131,62,0.55)' : 'rgba(153,27,27,0.65)') +
      ';border-radius:4px;padding:24px 28px;box-shadow:0 20px 44px rgba(0,0,0,0.65);">' +
      '<div style="display:flex;align-items:center;gap:10px;font-family:\'Source Han Serif SC\',\'Noto Serif SC\',Georgia,serif;font-size:21px;font-weight:700;line-height:1.3;color:' +
      (isWin ? '#D6A456' : '#FCA5A5') +
      ';margin-bottom:10px;">' +
      renderIcon(iconName, 20) +
      '<span>' +
      (isWin ? '战果审计：战术胜利' : '防线溃散：行动中止') +
      '</span>' +
      '</div>' +
      '<p style="margin:0 0 14px 0;color:#E6DFD3;font-size:15px;line-height:1.72;">' +
      escapeHtml(out.reason) +
      '</p>' +
      '<div style="display:flex;flex-wrap:wrap;gap:14px;padding:10px 12px;background:#0E1014;border:1px solid rgba(203,213,225,0.14);border-radius:3px;font-size:13px;color:#CBD5E1;margin-bottom:16px;" class="tabular-nums">' +
      '<span>耗时回合：' +
      String(out.turn) +
      '</span>' +
      '<span>消耗缚银破甲弹：' +
      String(out.ammoSpent) +
      ' 发</span>' +
      '<span>解锁卷宗证物：' +
      String(out.unlockedCards.length) +
      ' 份</span>' +
      '</div>' +
      (cardButtons
        ? '<div style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:16px;">' +
          cardButtons +
          '</div>'
        : '') +
      '<div style="display:flex;flex-wrap:wrap;gap:10px;justify-content:flex-end;">' +
      '<button type="button" class="btn-shell" id="fy-res-book">' +
      renderIcon('ledgerBook', 14) +
      '<span>返回双页卷宗</span>' +
      '</button>' +
      '<button type="button" class="btn-shell" id="fy-res-retry">' +
      renderIcon('refresh', 14) +
      '<span>重新布阵重战</span>' +
      '</button>' +
      (hasNext
        ? '<button type="button" class="btn-shell btn-shell--primary" id="fy-res-next">' +
          renderIcon('arrowRight', 14) +
          '<span>推进至下一节点</span>' +
          '</button>'
        : '') +
      '</div>' +
      '</div>' +
      '</div>';

    this.tacticalResultOverlayEl.querySelectorAll('[data-ev-card]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const cardId = btn.getAttribute('data-ev-card');
        if (cardId) this.openEvidenceArchive(cardId);
      });
    });

    const bookBtn = this.tacticalResultOverlayEl.querySelector('#fy-res-book');
    if (bookBtn) {
      bookBtn.addEventListener('click', () => this.returnToBook());
    }

    const retryBtn = this.tacticalResultOverlayEl.querySelector('#fy-res-retry');
    if (retryBtn) {
      retryBtn.addEventListener('click', () => {
        this.battleOutcome = null;
        this.battleBannerQueue = [];
        this.renderBattleOutcomeOverlay();
        this.renderTacticalDialogueBanner();
        if (this.tacticalController) {
          this.tacticalController.restartBattle();
        }
      });
    }

    const nextBtn = this.tacticalResultOverlayEl.querySelector('#fy-res-next');
    if (nextBtn && nextId) {
      nextBtn.addEventListener('click', () => {
        void this.launchNode(nextId);
      });
    }
  }

  private renderTacticalBanner(): void {
    if (!this.tacticalBannerEl || !this.tacticalSnapshot || !this.activeStageScript) {
      return;
    }
    const snap = this.tacticalSnapshot;
    const stage = this.activeStageScript;

    this.tacticalBannerEl.innerHTML =
      '<div class="tactical-stage-pill">' +
      renderIcon('tacticalSwords', 14) +
      '<span>' +
      escapeHtml(stage.stage_id + ' · ' + snap.title) +
      '</span>' +
      '<span style="color:#94A3B8;font-weight:400;">· ' +
      escapeHtml(stage.map_spec.biome || '灰塔战区') +
      '</span>' +
      '</div>' +
      '<div class="tactical-stage-pill tabular-nums">' +
      '<span>第 ' +
      String(snap.turn) +
      ' / ' +
      String(snap.turnLimit) +
      ' 回合</span>' +
      '<span style="color:#D6A456;">' +
      escapeHtml(phaseLabel(snap.phase)) +
      '</span>' +
      '</div>';
  }

  private findSelectedUnit(snap: BattleStateSnapshot): ActiveBattleUnit | null {
    if (!snap.selectedUnitUid) return null;
    return snap.units.find((u) => u.uid === snap.selectedUnitUid) || null;
  }

  private renderUnitInspector(unit: ActiveBattleUnit | null, snap: BattleStateSnapshot): string {
    if (!unit) {
      return (
        '<div class="panel-block">' +
        '<div class="panel-block-title">' +
        renderIcon('eyeDeconstruct', 13) +
        '<span>当前选中单位</span>' +
        '</div>' +
        '<div style="font-size:13px;color:#94A3B8;line-height:1.65;">点击左盘任意我方或敌方棋子，检视生命、护甲、朝向、银蚀警戒与可用战技。</div>' +
        '</div>'
      );
    }

    const hpPct =
      unit.maxHp > 0 ? Math.max(0, Math.min(100, Math.round((unit.hp / unit.maxHp) * 100))) : 0;
    const erosionPct = Math.max(0, Math.min(100, Math.round(unit.silverErosionPct)));
    const erosionInfo = evaluateSilverErosion(erosionPct);
    const isPlayerControl = unit.faction === 'player' && unit.alive && !unit.nonCombatant;
    const isTurnActive = snap.phase === 'player_turn';

    const ammoBtn =
      isPlayerControl && isTurnActive
        ? '<button type="button" class="btn-shell' +
          (snap.useSilverSlugAmmo ? ' btn-shell--active' : '') +
          '" id="fy-tac-toggle-ammo" style="width:100%;justify-content:space-between;margin-top:8px;"' +
          (snap.availableSilverSlugs <= 0 && !snap.useSilverSlugAmmo ? ' disabled' : '') +
          '>' +
          '<span style="display:inline-flex;align-items:center;gap:6px;">' +
          renderIcon('silverBullet', 14) +
          '<span>缚银破甲弹</span>' +
          '</span>' +
          '<span class="tabular-nums">' +
          (snap.useSilverSlugAmmo ? '已上膛' : '未装填') +
          ' (' +
          String(snap.availableSilverSlugs) +
          ')</span>' +
          '</button>'
        : '';

    const overclockDisabled =
      !isPlayerControl || !isTurnActive || unit.hasActed || unit.awakened || erosionPct >= 100;
    const overclockBtn = isPlayerControl
      ? '<button type="button" class="btn-shell btn-shell--crimson" id="fy-tac-overclock" style="width:100%;justify-content:space-between;margin-top:6px;"' +
        (overclockDisabled ? ' disabled' : '') +
        ' title="强催体表银印开炉：提升攻击与破甲，但不可逆地推高银蚀并逼近失智/灰塔化阈值">' +
        '<span style="display:inline-flex;align-items:center;gap:6px;">' +
        renderIcon('flame', 14) +
        '<span>强催银印开炉</span>' +
        '</span>' +
        '<span class="tabular-nums">' +
        (unit.awakened ? '本战已开炉' : '不可逆推高银蚀') +
        '</span>' +
        '</button>'
      : '';

    const skillsHtml =
      unit.skills.length > 0
        ? unit.skills
            .map((sk: NormalizedCombatSkill) => {
              const selected = snap.selectedSkillId === sk.skill_id;
              const isRisk = (sk.cost_erosion ?? 0) > 0;
              const cooldown = unit.cooldowns[sk.skill_id] ?? 0;
              let cls = 'skill-btn';
              if (selected) cls += ' skill-btn--selected';
              else if (isRisk) cls += ' skill-btn--risk';

              const costParts: string[] = [];
              if (sk.range) costParts.push('射程 ' + String(sk.range));
              if (sk.damage && sk.damage > 0) costParts.push('威力 ' + String(sk.damage));
              if (sk.cost_erosion && sk.cost_erosion > 0) {
                costParts.push('银蚀 +' + String(sk.cost_erosion) + '%');
              }
              if (sk.ammo_cost && sk.ammo_cost > 0) {
                costParts.push('银弹 -' + String(sk.ammo_cost));
              }
              if (cooldown > 0) {
                costParts.push('冷却 ' + String(cooldown) + 'T');
              }

              const disabledAttr =
                !isPlayerControl || !isTurnActive || unit.hasActed || cooldown > 0 ? ' disabled' : '';

              return (
                '<button type="button" class="' +
                cls +
                '" data-skill-id="' +
                escapeHtml(sk.skill_id) +
                '"' +
                disabledAttr +
                '>' +
                '<div class="skill-btn-head">' +
                '<span>' +
                escapeHtml(sk.name) +
                '</span>' +
                '<span class="tabular-nums" style="font-size:11px;color:' +
                (isRisk ? '#FCA5A5' : '#D6A456') +
                ';">' +
                escapeHtml(costParts.join(' · ') || sk.type) +
                '</span>' +
                '</div>' +
                '<div class="skill-btn-desc">' +
                escapeHtml(sk.effect || '常规战技动作') +
                '</div>' +
                '</button>'
              );
            })
            .join('')
        : '<div style="font-size:12px;color:#94A3B8;">无附加战技。</div>';

    const statusTags: string[] = [];
    if (!unit.alive) statusTags.push('阵亡');
    if (unit.nonCombatant) statusTags.push('非战斗随行');
    if (unit.hasMoved) statusTags.push('已机动');
    if (unit.hasActed) statusTags.push('已行动');
    if (unit.shieldFrontalDrPct > 0 && !unit.shieldBroken) {
      statusTags.push('正盾减伤 ' + String(unit.shieldFrontalDrPct) + '%');
    }
    if (unit.shieldBroken) statusTags.push('重盾破损');
    if (unit.awakened) statusTags.push('银印已开炉');
    if (unit.stunnedTurns > 0) statusTags.push('震慑 ' + String(unit.stunnedTurns) + 'T');
    if (unit.blindedTurns > 0) statusTags.push('致盲 ' + String(unit.blindedTurns) + 'T');

    return (
      '<div class="panel-block">' +
      '<div class="panel-block-title" style="justify-content:space-between;">' +
      '<span style="display:flex;align-items:center;gap:6px;">' +
      renderIcon('eyeDeconstruct', 13) +
      escapeHtml(factionBadge(unit.faction) + ' · ' + unit.name) +
      '</span>' +
      '<span class="tabular-nums" style="color:#94A3B8;">(' +
      String(unit.x) +
      ',' +
      String(unit.y) +
      ') ' +
      escapeHtml(facingLabel(unit.facing)) +
      '</span>' +
      '</div>' +
      '<div style="font-size:12px;color:#CBD5E1;display:flex;justify-content:space-between;margin-bottom:4px;" class="tabular-nums">' +
      '<span>生命 HP ' +
      String(unit.hp) +
      ' / ' +
      String(unit.maxHp) +
      '</span>' +
      '<span>防 ' +
      String(unit.def) +
      ' · 攻 ' +
      String(unit.atk) +
      ' · 移 ' +
      String(unit.mov) +
      '</span>' +
      '</div>' +
      '<div class="erosion-bar-track" style="height:5px;margin-bottom:8px;">' +
      '<div style="height:100%;width:' +
      String(hpPct) +
      '%;background:' +
      (unit.faction === 'enemy' ? '#991B1B' : '#10B981') +
      ';"></div>' +
      '</div>' +
      '<div style="font-size:12px;color:' +
      (erosionPct >= 50 ? '#FCA5A5' : '#94A3B8') +
      ';display:flex;justify-content:space-between;margin-bottom:4px;" class="tabular-nums">' +
      '<span>银蚀警戒 · ' +
      escapeHtml(erosionInfo.label) +
      '</span>' +
      '<span>' +
      String(erosionPct) +
      '%</span>' +
      '</div>' +
      '<div class="erosion-bar-track" style="height:4px;margin-bottom:8px;">' +
      '<div class="erosion-bar-fill' +
      (erosionPct >= 85
        ? ' erosion-bar-fill--crit'
        : erosionPct >= 50
          ? ' erosion-bar-fill--warn'
          : '') +
      '" style="width:' +
      String(erosionPct) +
      '%"></div>' +
      '</div>' +
      (statusTags.length > 0
        ? '<div style="display:flex;flex-wrap:wrap;gap:6px;margin-bottom:8px;">' +
          statusTags
            .map(
              (t) =>
                '<span style="font-size:11px;padding:2px 6px;border:1px solid rgba(203,213,225,0.18);border-radius:3px;color:#CBD5E1;">' +
                escapeHtml(t) +
                '</span>'
            )
            .join('') +
          '</div>'
        : '') +
      ammoBtn +
      overclockBtn +
      (isPlayerControl
        ? '<div style="margin-top:10px;display:flex;flex-direction:column;gap:6px;">' +
          '<div style="font-size:11px;color:#94A3B8;font-weight:600;">战技与银印指令</div>' +
          skillsHtml +
          '</div>'
        : '') +
      '</div>'
    );
  }

  private renderTacticalSidebar(): void {
    if (!this.tacticalSidebarEl || !this.tacticalSnapshot || !this.activeStageScript) {
      return;
    }
    const snap = this.tacticalSnapshot;
    const stage = this.activeStageScript;
    const selectedUnit = this.findSelectedUnit(snap);

    const playerUnits = snap.units.filter(
      (u) => (u.faction === 'player' || u.faction === 'npc') && u.alive
    );
    const rosterHtml = playerUnits
      .map((u) => {
        const isSel = u.uid === snap.selectedUnitUid;
        return (
          '<button type="button" data-select-uid="' +
          escapeHtml(u.uid) +
          '" style="display:flex;align-items:center;justify-content:space-between;width:100%;padding:6px 8px;border:1px solid ' +
          (isSel ? 'rgba(180,131,62,0.75)' : 'rgba(203,213,225,0.12)') +
          ';background:' +
          (isSel ? 'rgba(180,131,62,0.12)' : '#0E1014') +
          ';border-radius:3px;color:#E6DFD3;font-size:12px;cursor:pointer;text-align:left;">' +
          '<span>' +
          escapeHtml(u.name) +
          (u.hasActed ? ' · 完' : '') +
          '</span>' +
          '<span class="tabular-nums" style="color:#94A3B8;">HP ' +
          String(u.hp) +
          '/' +
          String(u.maxHp) +
          ' · ' +
          String(Math.round(u.silverErosionPct)) +
          '%</span>' +
          '</button>'
        );
      })
      .join('');

    const hoverHtml = snap.hoveredTile
      ? '<div class="tabular-nums" style="font-size:12px;color:#CBD5E1;line-height:1.6;">' +
        '<div>坐标 (' +
        String(snap.hoveredTile.x) +
        ', ' +
        String(snap.hoveredTile.y) +
        ') · ' +
        escapeHtml(snap.hoveredTile.name) +
        (snap.hoveredTile.onFire ? ' · 燃火' : '') +
        (snap.hoveredTile.smokeTurns > 0 ? ' · 烟幕' : '') +
        '</div>' +
        '<div style="color:#94A3B8;">地形高度 ' +
        String(snap.hoveredTile.elevation) +
        ' · 移动消耗 ' +
        String(snap.hoveredTile.moveCost) +
        ' · 掩体防 +' +
        String(snap.hoveredTile.coverDef) +
        '</div>' +
        '</div>'
      : '<div style="font-size:12px;color:#94A3B8;">将指针移至棋盘格上查看地形与高度掩体。</div>';

    const recentLogs = snap.logs.slice(-8).reverse();
    const logsHtml =
      recentLogs.length > 0
        ? recentLogs
            .map(
              (entry) =>
                '<div style="font-size:12px;line-height:1.55;color:#CBD5E1;padding:4px 0;border-bottom:1px solid rgba(203,213,225,0.08);">' +
                '<span class="tabular-nums" style="color:#B4833E;margin-right:6px;">[T' +
                String(entry.turn) +
                ']</span>' +
                '<span>' +
                escapeHtml(entry.text) +
                '</span>' +
                '</div>'
            )
            .join('')
        : '<div style="font-size:12px;color:#94A3B8;">尚无战局记录。</div>';

    const playerTurn = snap.phase === 'player_turn';
    const victoryText = stage.battle_rules.victory_conditions.join('；');
    const defeatText = stage.battle_rules.defeat_conditions.join('；');

    this.tacticalSidebarEl.innerHTML =
      '<div class="panel-block">' +
      '<div class="panel-block-title">' +
      renderIcon('checkMark', 13) +
      '<span>战局指挥 · 目标与调度</span>' +
      '</div>' +
      '<div style="font-size:12px;line-height:1.6;color:#CBD5E1;margin-bottom:8px;">' +
      '<div><strong style="color:#D6A456;">胜利条件：</strong>' +
      escapeHtml(victoryText) +
      '</div>' +
      '<div><strong style="color:#FCA5A5;">失败条件：</strong>' +
      escapeHtml(defeatText) +
      '</div>' +
      '</div>' +
      '<div style="display:grid;grid-template-columns:1fr 1fr;gap:6px;">' +
      '<button type="button" class="btn-shell" id="fy-tac-undo"' +
      (!playerTurn || !snap.canUndoMove ? ' disabled' : '') +
      '>' +
      renderIcon('arrowLeft', 13) +
      '<span>撤回移动</span>' +
      '</button>' +
      '<button type="button" class="btn-shell btn-shell--primary" id="fy-tac-end-turn"' +
      (!playerTurn ? ' disabled' : '') +
      '>' +
      renderIcon('arrowRight', 13) +
      '<span>结束回合</span>' +
      '</button>' +
      '<button type="button" class="btn-shell" id="fy-tac-restart">' +
      renderIcon('refresh', 13) +
      '<span>重新布阵</span>' +
      '</button>' +
      '<button type="button" class="btn-shell btn-shell--crimson" id="fy-tac-quick-win"' +
      (snap.phase === 'victory' || snap.phase === 'defeat' ? ' disabled' : '') +
      '>' +
      renderIcon('fastForward', 13) +
      '<span>速通结算</span>' +
      '</button>' +
      '</div>' +
      '</div>' +
      this.renderUnitInspector(selectedUnit, snap) +
      '<div class="panel-block">' +
      '<div class="panel-block-title">' +
      renderIcon('shield', 13) +
      '<span>出阵小队点名 (' +
      String(playerUnits.length) +
      ')</span>' +
      '</div>' +
      '<div style="display:flex;flex-direction:column;gap:5px;">' +
      rosterHtml +
      '</div>' +
      '</div>' +
      '<div class="panel-block">' +
      '<div class="panel-block-title">' +
      renderIcon('skirmishCompass', 13) +
      '<span>地形高程探针</span>' +
      '</div>' +
      hoverHtml +
      '</div>' +
      '<div class="panel-block">' +
      '<div class="panel-block-title" style="justify-content:space-between;">' +
      '<span style="display:flex;align-items:center;gap:6px;">' +
      renderIcon('logScroll', 13) +
      '战局审计流水</span>' +
      '<button type="button" class="btn-shell" id="fy-tac-log-toggle" style="padding:2px 8px;font-size:11px;">' +
      (this.showBattleLog ? '精简' : '展开') +
      '</button>' +
      '</div>' +
      '<div style="max-height:' +
      (this.showBattleLog ? '240px' : '118px') +
      ';overflow-y:auto;">' +
      logsHtml +
      '</div>' +
      '</div>';

    const undoBtn = this.tacticalSidebarEl.querySelector('#fy-tac-undo');
    if (undoBtn) {
      undoBtn.addEventListener('click', () => {
        if (this.tacticalController) this.tacticalController.undoMove();
      });
    }

    const endTurnBtn = this.tacticalSidebarEl.querySelector('#fy-tac-end-turn');
    if (endTurnBtn) {
      endTurnBtn.addEventListener('click', () => {
        if (this.tacticalController) this.tacticalController.endPlayerTurn();
      });
    }

    const restartBtn = this.tacticalSidebarEl.querySelector('#fy-tac-restart');
    if (restartBtn) {
      restartBtn.addEventListener('click', () => {
        this.battleOutcome = null;
        this.battleBannerQueue = [];
        this.renderBattleOutcomeOverlay();
        this.renderTacticalDialogueBanner();
        if (this.tacticalController) this.tacticalController.restartBattle();
      });
    }

    const quickWinBtn = this.tacticalSidebarEl.querySelector('#fy-tac-quick-win');
    if (quickWinBtn) {
      quickWinBtn.addEventListener('click', () => {
        if (this.tacticalController) this.tacticalController.quickResolveVictory();
      });
    }

    const ammoBtn = this.tacticalSidebarEl.querySelector('#fy-tac-toggle-ammo');
    if (ammoBtn) {
      ammoBtn.addEventListener('click', () => {
        if (this.tacticalController) this.tacticalController.toggleSilverSlugAmmo();
      });
    }

    const overclockBtn = this.tacticalSidebarEl.querySelector('#fy-tac-overclock');
    if (overclockBtn && selectedUnit) {
      overclockBtn.addEventListener('click', () => {
        if (this.tacticalController) {
          this.tacticalController.overclockSilverErosion(selectedUnit.uid);
        }
      });
    }

    this.tacticalSidebarEl.querySelectorAll('[data-skill-id]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const skillId = btn.getAttribute('data-skill-id');
        if (this.tacticalController && skillId) {
          const current = this.tacticalSnapshot ? this.tacticalSnapshot.selectedSkillId : null;
          this.tacticalController.selectSkill(current === skillId ? null : skillId);
        }
      });
    });

    this.tacticalSidebarEl.querySelectorAll('[data-select-uid]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const uid = btn.getAttribute('data-select-uid');
        if (this.tacticalController && uid) {
          this.tacticalController.selectUnit(uid);
        }
      });
    });

    const logToggle = this.tacticalSidebarEl.querySelector('#fy-tac-log-toggle');
    if (logToggle) {
      logToggle.addEventListener('click', () => {
        this.showBattleLog = !this.showBattleLog;
        this.renderTacticalSidebar();
      });
    }
  }
}
