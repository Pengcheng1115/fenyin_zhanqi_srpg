import { breakdownCoppers, evaluateSilverErosion, gameStore } from '../state/gameStore';
import type { GameDataBundle, GameState, ManifestNode } from '../types';
import { renderIcon } from './icons';

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export interface WorkshopCallbacks {
  onCompleteWorkshop: (node: ManifestNode) => void;
  onExitToBook: () => void;
  onOpenArchive: () => void;
}

export class WorkshopView {
  private container: HTMLElement | null = null;
  private bundle: GameDataBundle | null = null;
  private state: GameState | null = null;
  private node: ManifestNode | null = null;
  private feedbackMsg = '';
  private feedbackOk = true;
  private callbacks: WorkshopCallbacks;

  constructor(callbacks: WorkshopCallbacks) {
    this.callbacks = callbacks;
  }

  public mount(
    container: HTMLElement,
    bundle: GameDataBundle,
    state: GameState,
    node: ManifestNode
  ): void {
    this.container = container;
    this.bundle = bundle;
    this.state = state;
    this.node = node;
    this.feedbackMsg = '';
    this.render();
  }

  public updateState(state: GameState): void {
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
    if (!this.container || !this.bundle || !this.state || !this.node) {
      return;
    }

    const purse = breakdownCoppers(this.state.purseCoppers);
    const actionsHtml = (this.node.workshop_actions || [])
      .map((act) => {
        return (
          '<li style="margin-bottom:6px;line-height:1.68;color:#CBD5E1;">' +
          escapeHtml(act) +
          '</li>'
        );
      })
      .join('');

    const isVol2 =
      this.node.node_id.indexOf('W2') === 0 || this.state.currentVolumeNo === 2;
    const partyIds = isVol2
      ? ['roland_wynne', 'evelyn_nightcarol', 'calvin_claudius', 'cesare_borgia']
      : ['roland_wynne', 'calvin_claudius', 'arthur_leonhardt', 'old_balder'];
    const partyHtml = partyIds
      .map((cid) => {
        const profile = this.bundle!.characterById[cid];
        const name = profile ? profile.name_zh : cid;
        const pct = this.state!.partyErosion[cid] ?? profile?.initial_silver_erosion_pct ?? 0;
        const evalInfo = evaluateSilverErosion(pct);
        const canDrink = cid !== 'roland_wynne' && pct < 100;
        return [
          '<div style="padding:10px 12px;background:#11141B;border:1px solid rgba(203,213,225,0.14);border-radius:4px;margin-bottom:8px;">',
          '  <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:6px;">',
          '    <div>',
          '      <strong style="color:#E2E8F0;font-size:13px;">' + escapeHtml(name) + '</strong>',
          '      <span style="margin-left:8px;font-size:11px;color:#94A3B8;">' +
            escapeHtml(evalInfo.label) +
            '</span>',
          '    </div>',
          '    <span class="mono-num" style="font-weight:700;color:' +
            (pct >= 85 ? '#EF4444' : pct >= 50 ? '#D6A456' : '#CBD5E1') +
            ';">' +
            String(pct) +
            '%</span>',
          '  </div>',
          '  <div class="erosion-bar-track" style="margin-bottom:8px;">',
          '    <div class="erosion-bar-fill' +
            (pct >= 85 ? ' erosion-bar-fill--crit' : pct >= 50 ? ' erosion-bar-fill--warn' : '') +
            '" style="width:' +
            String(pct) +
            '%;"></div>',
          '  </div>',
          canDrink
            ? '<button type="button" data-blood-char="' +
              escapeHtml(cid) +
              '" class="btn-shell btn-shell--crimson" style="width:100%;justify-content:center;">' +
              renderIcon('flame', 13) +
              '<span>调拨三等圣血强化 (50 银马克 · 不可逆 +10% 银蚀)</span></button>'
            : '<div style="font-size:11px;color:#94A3B8;">' +
              (cid === 'roland_wynne'
                ? '逆银骨髓体质：零孢子免疫，永久锁死 0% 银蚀'
                : '银蚀已达极限，禁止继续注入圣血') +
              '</div>',
          '</div>',
        ].join('');
      })
      .join('');

    const logsHtml = this.state.workshopLog
      .slice(0, 8)
      .map((line) => {
        return (
          '<div style="font-size:12px;color:#94A3B8;padding:6px 8px;border-bottom:1px solid rgba(203,213,225,0.08);">' +
          escapeHtml(line) +
          '</div>'
        );
      })
      .join('');

    this.container.innerHTML = [
      '<div class="workshop-stage">',
      '  <div style="max-width:1120px;margin:0 auto 16px;display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;">',
      '    <div>',
      '      <h1 class="serif-title" style="font-size:22px;color:#F2ECE1;margin:0;">' +
        escapeHtml(this.node.title) +
        '</h1>',
      '      <div style="font-size:12px;color:#D6A456;margin-top:4px;" class="mono-num">' +
        escapeHtml(this.node.node_id) +
        ' · 幕间整备与账房</div>',
      '    </div>',
      '    <div style="display:flex;gap:8px;">',
      '      <button type="button" data-ws-archive class="btn-shell">',
      renderIcon('portfolio', 14),
      '        <span>核阅证物卷宗</span>',
      '      </button>',
      '      <button type="button" data-ws-book class="btn-shell">',
      renderIcon('ledgerBook', 14),
      '        <span>返回书卷</span>',
      '      </button>',
      '      <button type="button" data-ws-complete class="btn-shell btn-shell--primary">',
      renderIcon('arrowRight', 14),
      '        <span>完成整备 -> ' + escapeHtml(this.node.next_node_id) + '</span>',
      '      </button>',
      '    </div>',
      '  </div>',
      this.feedbackMsg
        ? '<div style="max-width:1120px;margin:0 auto 14px;padding:10px 14px;border-radius:4px;border:1px solid ' +
          (this.feedbackOk ? 'rgba(180,131,62,0.5)' : 'rgba(153,27,27,0.6)') +
          ';background:' +
          (this.feedbackOk ? 'rgba(180,131,62,0.12)' : 'rgba(153,27,27,0.16)') +
          ';color:#F2ECE1;font-size:13px;">' +
          escapeHtml(this.feedbackMsg) +
          '</div>'
        : '',
      '  <div class="workshop-container">',
      '    <div class="workshop-card">',
      '      <h2 class="serif-title" style="font-size:16px;color:#F2ECE1;margin-bottom:12px;display:flex;align-items:center;gap:8px;">',
      renderIcon('workshopAnvil', 16),
      '        <span>工坊整备与银弹熔铸台</span>',
      '      </h2>',
      '      <div style="padding:10px 12px;background:#11141B;border:1px solid rgba(203,213,225,0.14);border-radius:4px;margin-bottom:14px;display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:10px;">',
      '        <div>',
      '          <div style="font-size:11px;color:#94A3B8;">可用现金流 (1:20:240 换算)</div>',
      '          <div class="mono-num" style="font-size:15px;font-weight:700;color:#D6A456;">' +
        escapeHtml(purse.formatted) +
        '</div>',
      '        </div>',
      '        <div class="mono-num" style="font-size:13px;color:#E2E8F0;">',
      '          缚银破甲弹: <strong>' +
        String(this.state.silverPiercingAmmo) +
        '</strong> 发 · 火药底火: <strong>' +
        String(this.state.blackPowderCharges) +
        '</strong> 份',
      '        </div>',
      '      </div>',
      '      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-bottom:16px;">',
      '        <button type="button" data-forge-ammo class="btn-shell" style="height:auto;padding:10px 12px;flex-direction:column;align-items:flex-start;">',
      '          <span style="display:inline-flex;align-items:center;gap:6px;font-weight:700;color:#E2E8F0;">' +
        renderIcon('silverBullet', 14) +
        '熔炼 1 银马克 (20g 纯银)</span>',
      '          <span style="font-size:11px;color:#94A3B8;">铸出【缚银破甲弹】+2 发 (-12 铜便士)</span>',
      '        </button>',
      '        <button type="button" data-buy-powder class="btn-shell" style="height:auto;padding:10px 12px;flex-direction:column;align-items:flex-start;">',
      '          <span style="display:inline-flex;align-items:center;gap:6px;font-weight:700;color:#E2E8F0;">' +
        renderIcon('flame', 14) +
        '采购防潮黑火药与底火</span>',
      '          <span style="font-size:11px;color:#94A3B8;">增配底火装药 +2 份 (-1 银马克)</span>',
      '        </button>',
      '      </div>',
      '      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:8px;">',
      '        <span style="font-size:13px;font-weight:600;color:#E2E8F0;">本幕整备事项清单</span>',
      '        <button type="button" data-grant-stipend class="btn-shell" style="height:26px;font-size:11px;">试玩账房临时拨款 +20 银马克</button>',
      '      </div>',
      '      <ul style="margin:0;padding-left:18px;font-size:13px;">' + actionsHtml + '</ul>',
      '    </div>',
      '    <div class="workshop-card">',
      '      <h2 class="serif-title" style="font-size:16px;color:#F2ECE1;margin-bottom:12px;display:flex;align-items:center;gap:8px;">',
      renderIcon('erosionGauge', 16),
      '        <span>银蚀警戒与圣血调拨台账</span>',
      '      </h2>',
      partyHtml,
      '      <h3 style="font-size:13px;font-weight:600;color:#94A3B8;margin:14px 0 6px;">近期收支与军械流水</h3>',
      '      <div style="background:#11141B;border:1px solid rgba(203,213,225,0.12);border-radius:4px;max-height:190px;overflow-y:auto;">',
      logsHtml,
      '      </div>',
      '    </div>',
      '  </div>',
      '</div>',
    ].join('');

    this.container
      .querySelector('[data-ws-archive]')
      ?.addEventListener('click', () => this.callbacks.onOpenArchive());
    this.container
      .querySelector('[data-ws-book]')
      ?.addEventListener('click', () => this.callbacks.onExitToBook());
    this.container
      .querySelector('[data-ws-complete]')
      ?.addEventListener('click', () => {
        if (this.node) {
          this.callbacks.onCompleteWorkshop(this.node);
        }
      });

    this.container
      .querySelector('[data-forge-ammo]')
      ?.addEventListener('click', () => {
        const res = gameStore.forgeSilverAmmo(1);
        this.feedbackOk = res.ok;
        this.feedbackMsg = res.message;
        this.render();
      });

    this.container
      .querySelector('[data-buy-powder]')
      ?.addEventListener('click', () => {
        const res = gameStore.buyBlackPowder(1);
        this.feedbackOk = res.ok;
        this.feedbackMsg = res.message;
        this.render();
      });

    this.container
      .querySelector('[data-grant-stipend]')
      ?.addEventListener('click', () => {
        gameStore.grantTestingStipend(20);
        this.feedbackOk = true;
        this.feedbackMsg = '已拨付试玩差旅银 20 银马克至当前钱袋。';
        this.render();
      });

    this.container.querySelectorAll<HTMLButtonElement>('[data-blood-char]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const cid = btn.getAttribute('data-blood-char') || '';
        const res = gameStore.administerSacredBlood(cid, 50);
        this.feedbackOk = res.ok;
        this.feedbackMsg = res.message;
        this.render();
      });
    });
  }
}
