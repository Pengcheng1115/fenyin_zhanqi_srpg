import { resolveNodeFilePath, resolveNodeInManifest } from '../dataLoader';
import { evaluateSilverErosion, gameStore } from '../state/gameStore';
import type { GameDataBundle, GameState, ManifestNode, NodeType, VolumeManifest } from '../types';
import { renderIcon, type IconName } from './icons';

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

const FALLBACK_CHAR_NAMES: Record<string, { name: string; role: string; tier: string }> = {
  roland_wynne: { name: '罗兰·维恩', role: '审计院学徒 / 逆银体质', tier: '二阶·解构之瞳' },
  calvin_claudius: { name: '加尔文·克劳狄乌斯', role: '圣殿骑士院首席 / 寒鸦关斥候', tier: '二阶·持印者' },
  arthur_leonhardt: { name: '亚瑟·莱昂哈特', role: '莱昂公国世子', tier: '二阶巅峰' },
  old_balder: { name: '老巴德尔', role: '慈悲堂验尸官 / 养父', tier: '暮年二阶' },
  donald_hawke: { name: '唐纳德·霍克', role: '西钟楼阁楼 / 前第七军团剑豪', tier: '残废三阶' },
  evelyn_nightcarol: { name: '伊芙琳·夜歌', role: '黑帆港古卷修复师 / 白鸦', tier: '三阶顶·灰瞳宗师' },
  borgia: { name: '博尔吉亚', role: '黑帆港“老鲨鱼”船主', tier: '高蚀持印者' },
};

function getNodeTypeMeta(nodeType: NodeType): {
  label: string;
  icon: IconName;
  iconModifier: string;
  badgeModifier: string;
} {
  switch (nodeType) {
    case 'tactical_stage':
      return {
        label: '[战术关]',
        icon: 'tacticalSwords',
        iconModifier: ' timeline-node-icon--battle',
        badgeModifier: ' node-type-badge--battle',
      };
    case 'workshop_intermission':
      return {
        label: '[幕间工坊]',
        icon: 'workshopAnvil',
        iconModifier: ' timeline-node-icon--workshop',
        badgeModifier: ' node-type-badge--workshop',
      };
    case 'optional_skirmish':
      return {
        label: '[可选遭遇战]',
        icon: 'skirmishCompass',
        iconModifier: ' timeline-node-icon--skirmish',
        badgeModifier: '',
      };
    default:
      return {
        label: '[剧情节]',
        icon: 'storyQuill',
        iconModifier: '',
        badgeModifier: '',
      };
  }
}

export interface LedgerBookCallbacks {
  onSelectVolume: (volumeNo: number) => void;
  onSelectNode: (nodeId: string) => void;
  onOpenArchive: (volumeNo?: number) => void;
  onRefreshBundle: () => void;
}

export class LedgerBookView {
  private container: HTMLElement | null = null;
  private bundle: GameDataBundle | null = null;
  private state: GameState | null = null;
  private callbacks: LedgerBookCallbacks;

  constructor(callbacks: LedgerBookCallbacks) {
    this.callbacks = callbacks;
  }

  public mount(container: HTMLElement, bundle: GameDataBundle, state: GameState): void {
    this.container = container;
    this.bundle = bundle;
    this.state = state;
    this.render();
  }

  public update(bundle: GameDataBundle, state: GameState): void {
    this.bundle = bundle;
    this.state = state;
    this.render();
  }

  public unmount(): void {
    if (this.container) {
      this.container.innerHTML = '';
      this.container = null;
    }
  }

  private render(): void {
    if (!this.container || !this.bundle || !this.state) {
      return;
    }

    const activeVol = this.state.currentVolumeNo === 2 ? 2 : 1;
    const vol1Manifest = this.bundle.vol1Manifest;
    const vol2Manifest = this.bundle.vol2Manifest;
    const manifest: VolumeManifest | null = activeVol === 2 ? vol2Manifest : vol1Manifest;

    const vol1DoneCount = vol1Manifest.nodes.filter((n) =>
      this.state!.completedNodes.includes(n.node_id)
    ).length;
    const vol2DoneCount = vol2Manifest
      ? vol2Manifest.nodes.filter((n) => this.state!.completedNodes.includes(n.node_id)).length
      : 0;

    const tabsHtml = [
      '<div class="volume-tabs" role="tablist" aria-label="圣城卷宗切换">',
      '  <button type="button" role="tab" aria-selected="' +
        String(activeVol === 1) +
        '" data-vol-tab="1" class="volume-tab' +
        (activeVol === 1 ? ' volume-tab--active' : '') +
        '">',
      renderIcon('ledgerBook', 16),
      '    <span>第一卷：灰塔与腐骨</span>',
      '    <span class="volume-tab-badge mono-num">' +
        String(vol1DoneCount) +
        ' / ' +
        String(vol1Manifest.nodes.length) +
        '</span>',
      '  </button>',
      '  <button type="button" role="tab" aria-selected="' +
        String(activeVol === 2) +
        '" data-vol-tab="2" class="volume-tab' +
        (activeVol === 2 ? ' volume-tab--active' : '') +
        '">',
      renderIcon('skirmishCompass', 16),
      '    <span>第二卷：黑帆新娘</span>',
      '    <span class="volume-tab-badge mono-num">' +
        (vol2Manifest
          ? String(vol2DoneCount) + ' / ' + String(vol2Manifest.nodes.length)
          : '等待装载') +
        '</span>',
      '  </button>',
      '</div>',
    ].join('');

    const rightControlsHtml = [
      '<div style="display:flex;align-items:center;gap:8px;">',
      '  <button type="button" data-book-refresh class="btn-shell">',
      renderIcon('refresh', 14),
      '    <span>刷新卷宗数据</span>',
      '  </button>',
      '  <button type="button" data-book-continue class="btn-shell btn-shell--primary">',
      renderIcon('play', 14),
      '    <span>继续当前节点: <span class="mono-num">' +
        escapeHtml(this.state.currentNodeId) +
        '</span></span>',
      '  </button>',
      '</div>',
    ].join('');

    const summary = gameStore.getVolumeLedgerSummary(activeVol);

    const metricsRowsHtml = summary.metrics
      .map((m) => {
        const pct = typeof m.progressPct === 'number' ? m.progressPct : 0;
        return [
          '<tr>',
          '  <td>',
          '    <div style="font-weight:600;color:#1C1917;">' + escapeHtml(m.label) + '</div>',
          '    <div style="font-size:12px;color:#524B43;line-height:1.5;margin-top:2px;">' +
            escapeHtml(m.detail) +
            '</div>',
          '    <div style="height:3px;background:rgba(28,25,23,0.12);border-radius:2px;margin-top:6px;overflow:hidden;">',
          '      <div style="height:100%;width:' +
            String(pct) +
            '%;background:#991B1B;"></div>',
          '    </div>',
          '  </td>',
          '  <td class="num-cell">' + escapeHtml(m.value) + '</td>',
          '</tr>',
        ].join('');
      })
      .join('');

    const squadCardsHtml = summary.squadIds
      .map((cid) => {
        const profile = this.bundle!.characterById[cid];
        const fallback = FALLBACK_CHAR_NAMES[cid];
        const name = profile ? profile.name_zh : fallback ? fallback.name : cid;
        const role = profile
          ? profile.role || profile.role_vol1 || profile.silver_seal_tier
          : fallback
            ? fallback.role
            : '圣城行动成员';
        const pct =
          typeof this.state!.partyErosion[cid] === 'number'
            ? this.state!.partyErosion[cid]
            : profile
              ? profile.initial_silver_erosion_pct
              : 0;
        const evalInfo = evaluateSilverErosion(pct);
        const fillClass =
          pct >= 85
            ? ' roster-bar-fill--crit'
            : pct >= 50
              ? ' roster-bar-fill--warn'
              : '';
        const valClass = pct >= 50 ? ' roster-card-erosion--high' : '';
        return [
          '<div class="roster-card">',
          '  <div class="roster-card-head">',
          '    <span class="roster-card-name">' + escapeHtml(name) + '</span>',
          '    <span class="roster-card-erosion' +
            valClass +
            '">银蚀 ' +
            String(pct) +
            '%</span>',
          '  </div>',
          '  <div class="roster-card-role">' +
            escapeHtml(role) +
            ' · ' +
            escapeHtml(evalInfo.label) +
            '</div>',
          '  <div class="roster-bar-track"><div class="roster-bar-fill' +
            fillClass +
            '" style="width:' +
            String(pct) +
            '%;"></div></div>',
          '</div>',
        ].join('');
      })
      .join('');

    const volCardsTotal = this.bundle.allCards.filter(
      (c) => (c.volume_no || 1) === activeVol
    ).length;
    const volCardsUnlocked = gameStore.getUnlockedCards(activeVol).length;

    const leftPageHtml = [
      '<section class="book-page" aria-label="卷宗财务黑账与银蚀档案">',
      '  <div class="book-page-header">',
      '    <div>',
      '      <h2 class="book-page-title">' + escapeHtml(summary.title) + '</h2>',
      '      <div class="book-page-sub">' +
        escapeHtml(summary.timeline) +
        ' · ' +
        escapeHtml(summary.mainStage) +
        '</div>',
      '    </div>',
      '    <span class="wax-stamp-tag">',
      renderIcon('waxSeal', 13),
      '      <span>审计司黑账摘要</span>',
      '    </span>',
      '  </div>',
      '  <table class="ledger-summary-table">',
      '    <thead>',
      '      <tr><th>核查科目与流向明细</th><th style="text-align:right;">审定数额</th></tr>',
      '    </thead>',
      '    <tbody>' + metricsRowsHtml + '</tbody>',
      '  </table>',
      '  <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:10px 12px;background:rgba(153,27,27,0.06);border:1px solid rgba(153,27,27,0.24);border-radius:4px;">',
      '    <div>',
      '      <div style="font-size:13px;font-weight:700;color:#881313;">本卷红字证物档案</div>',
      '      <div class="mono-num" style="font-size:12px;color:#524B43;">已拆封核验: ' +
        String(volCardsUnlocked) +
        ' / ' +
        String(volCardsTotal) +
        ' 张</div>',
      '    </div>',
      '    <button type="button" data-open-vol-cards="' +
        String(activeVol) +
        '" class="btn-evidence-trigger">',
      renderIcon('portfolio', 14),
      '      <span>翻阅证物卡</span>',
      '    </button>',
      '  </div>',
      '  <h3 class="ledger-section-title">',
      renderIcon('erosionGauge', 15),
      '    <span>参战核心人物 · 不可逆银蚀监控卡</span>',
      '  </h3>',
      '  <div class="roster-grid">' + squadCardsHtml + '</div>',
      '</section>',
    ].join('');

    let rightPageHtml = '';
    if (!manifest) {
      rightPageHtml = [
        '<section class="book-page" aria-label="第二卷时间轴等待状态">',
        '  <div class="book-page-header">',
        '    <div>',
        '      <h2 class="book-page-title">第二卷：黑帆新娘 · 卷宗装载提示</h2>',
        '      <div class="book-page-sub">圣历 793 年 6 月 — 794 年 11 月 · 第 37–76 章</div>',
        '    </div>',
        '    <span class="wax-stamp-tag">等待台本归档</span>',
        '  </div>',
        '  <div style="padding:36px 24px;border:1px dashed rgba(28,25,23,0.28);border-radius:6px;background:rgba(255,255,255,0.42);">',
        '    <h3 class="serif-title" style="font-size:18px;color:#1C1917;margin-bottom:10px;">第二卷台本数据尚未完成归档加载</h3>',
        '    <p class="prose-measure" style="font-size:14px;color:#524B43;margin-bottom:16px;">',
        '      当前正在检视 <span class="mono-num">data/vol02_black_sail/volume_02_manifest.json</span>。当第 2 卷（S2-01 至 S2-10 与 B2-01 至 B2-04）写入完毕后，点击下方按钮刷新即可直接开卷游玩。',
        '    </p>',
        '    <button type="button" data-book-refresh class="btn-parchment btn-parchment--advance">',
        renderIcon('refresh', 14),
        '      <span>立即重新读取卷宗目录</span>',
        '    </button>',
        '  </div>',
        '</section>',
      ].join('');
    } else {
      const sequenceIds = manifest.path_sequence || manifest.nodes.map((n) => n.node_id);
      const nodeCardsHtml = sequenceIds
        .map((seqId, idx) => {
          const node: ManifestNode | null = resolveNodeInManifest(manifest, seqId);
          if (!node) {
            return '';
          }
          const meta = getNodeTypeMeta(node.node_type);
          const completed = this.state!.completedNodes.includes(node.node_id);
          const isCurrent = this.state!.currentNodeId === node.node_id;
          const accessible = gameStore.isNodeAccessible(node.node_id);
          const filePath = resolveNodeFilePath(manifest, node);
          const playable =
            node.node_type === 'workshop_intermission' || Boolean(filePath);

          const chapsText =
            node.source_chapters && node.source_chapters.length > 0
              ? '第 ' + node.source_chapters.join(', ') + ' 章'
              : node.node_type === 'workshop_intermission'
                ? '幕间账房整备'
                : '玩法缓冲演习';

          let actionHtml = '';
          if (!playable) {
            actionHtml =
              '<span class="timeline-node-action" style="color:#524B43;">' +
              renderIcon('lockSealed', 14) +
              '<span>预告待编</span></span>';
          } else if (!accessible) {
            actionHtml =
              '<span class="timeline-node-action" style="color:#524B43;">' +
              renderIcon('lockSealed', 14) +
              '<span>未解锁</span></span>';
          } else if (completed) {
            actionHtml =
              '<span class="timeline-node-action" style="color:#524B43;">' +
              renderIcon('checkMark', 14) +
              '<span>重温节点</span></span>';
          } else {
            actionHtml =
              '<span class="timeline-node-action">' +
              renderIcon('play', 14) +
              '<span>' +
              (isCurrent ? '继续推进' : '启动节点') +
              '</span></span>';
          }

          return [
            '<button type="button" data-launch-node="' +
              escapeHtml(node.node_id) +
              '" ' +
              (!accessible || !playable ? 'disabled ' : '') +
              'class="timeline-node' +
              (isCurrent ? ' timeline-node--active' : '') +
              (completed ? ' timeline-node--completed' : '') +
              '">',
            '  <div class="timeline-node-icon' +
              meta.iconModifier +
              '">' +
              renderIcon(meta.icon, 16) +
              '</div>',
            '  <div class="timeline-node-body">',
            '    <div class="timeline-node-meta">',
            '      <span class="mono-num" style="font-weight:700;color:#1C1917;">' +
              String(idx + 1).padStart(2, '0') +
              ' · ' +
              escapeHtml(node.node_id) +
              '</span>',
            '      <span class="node-type-badge' +
              meta.badgeModifier +
              '">' +
              meta.label +
              '</span>',
            '      <span>' + escapeHtml(chapsText) + '</span>',
            '      <span class="mono-num">约 ' +
              String(node.est_play_minutes) +
              ' 分钟</span>',
            '    </div>',
            '    <div class="timeline-node-title">' + escapeHtml(node.title) + '</div>',
            '  </div>',
            actionHtml,
            '</button>',
          ].join('');
        })
        .join('');

      rightPageHtml = [
        '<section class="book-page" aria-label="战役与剧情时间轴">',
        '  <div class="book-page-header">',
        '    <div>',
        '      <h2 class="book-page-title">战役推演时间轴</h2>',
        '      <div class="book-page-sub">涵盖原著第 <span class="mono-num">' +
          String(manifest.chapters_covered[0]) +
          ' – ' +
          String(manifest.chapters_covered[1]) +
          '</span> 章 · 共 <span class="mono-num">' +
          String(manifest.nodes.length) +
          '</span> 个节点（任意连续纯剧情不超过 3 节）</div>',
        '    </div>',
        '    <span class="wax-stamp-tag">' +
          (this.state.sandboxUnlockAll ? '全节点试玩开放' : '正统推进序列') +
          '</span>',
        '  </div>',
        '  <div class="timeline-list">' + nodeCardsHtml + '</div>',
        '</section>',
      ].join('');
    }

    this.container.innerHTML = [
      '<div class="ledger-book-stage">',
      '  <div class="book-controls-bar">',
      tabsHtml,
      rightControlsHtml,
      '  </div>',
      '  <div class="book-spread">',
      leftPageHtml,
      '    <div class="book-spine" aria-hidden="true"></div>',
      rightPageHtml,
      '  </div>',
      '</div>',
    ].join('');

    this.container.querySelectorAll<HTMLButtonElement>('[data-vol-tab]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const volNo = Number(btn.getAttribute('data-vol-tab'));
        this.callbacks.onSelectVolume(volNo);
      });
    });

    this.container.querySelectorAll<HTMLButtonElement>('[data-book-refresh]').forEach((btn) => {
      btn.addEventListener('click', () => this.callbacks.onRefreshBundle());
    });

    this.container
      .querySelector('[data-book-continue]')
      ?.addEventListener('click', () => {
        this.callbacks.onSelectNode(this.state!.currentNodeId);
      });

    this.container
      .querySelector('[data-open-vol-cards]')
      ?.addEventListener('click', () => {
        this.callbacks.onOpenArchive(activeVol);
      });

    this.container.querySelectorAll<HTMLButtonElement>('[data-launch-node]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const nid = btn.getAttribute('data-launch-node');
        if (nid) {
          this.callbacks.onSelectNode(nid);
        }
      });
    });
  }
}
