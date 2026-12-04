import type { LedgerCard } from '../types';
import { renderIcon } from './icons';

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

const KEY_NUMBER_LABELS: Record<string, string> = {
  warhorses_claimed_lost: '虚报阵亡挽马(匹)',
  silver_marks_reimbursed: '核销军费(银马克)',
  forage_stopped_days_prior: '提前停发精料(天)',
  spice_price_silver_marks_per_ounce: '熏香单价(银马克/盎司)',
  myrrh_to_frankincense_ratio: '没药与乳香配比',
  helena_age: '海伦娜年龄',
  actual_24_month_pension_silver_marks: '应领24月抚恤(银马克)',
  monthly_rate_silver_marks: '月抚恤标准(银马克)',
  months: '核算月数',
  fake_settlement_silver_marks: '伪造削减额(银马克)',
  forged_student_id: '冒填学号',
  total_receipts: '假领条总数(张)',
  knights_count: '涉及骑士(名)',
  months_per_knight: '单人期数(月)',
  red_thumbprints_count: '伪造红指印(枚)',
  illiterate_households: '不识字遗属(户)',
  duplicate_dead_thumbs_used: '复用死人拇指(枚)',
  per_knight_total_silver_marks: '单名骑士总计(银马克)',
  total_embezzled_silver_marks: '合计侵吞(银马克)',
  inner_vault_80pct_silver_marks: '内库八成截留(银马克)',
  outer_split_20pct_silver_marks: '外柜二成分润(银马克)',
  coffins_count: '铅棺总口数',
  gross_weight_jin: '重车毛重(斤)',
  empty_wagons_tare_jin: '空车皮重(斤)',
  net_coffins_weight_jin: '铅棺净重(斤)',
  avg_weight_per_coffin_jin: '单棺均重(斤)',
  extra_lead_mortar_per_coffin_jin: '每棺多灌生铅(斤)',
  arthur_birthday_age: '受赠生辰年龄',
  stop_time_later_vol6: '后卷停表时刻',
  coffin_007_claw_marks: '007号内盖抓痕(道)',
  coffin_031_bottom_hole_chi: '031号铅底破洞(尺)',
  severed_thumbs_in_jar: '药酒罐断指(截)',
  promissory_note_silver_marks: '缴获暗票(银马克)',
  monthly_total_split: '月赃款总额(银马克)',
  buck_cut: '巴克抽成(银马克)',
  lucas_cut: '卢卡斯抽成(银马克)',
  ian_saved_copper_pence: '小伊恩积蓄(铜便士)',
  ian_saved_equivalent_marks: '折合银马克',
  ian_saved_remainder_copper: '零余铜便士',
  colin_neck_needle_holes: '科林后颈抽髓孔(处)',
  leon_annual_rebate_silver_marks: '莱昂年防务回扣(银马克)',
  knights_3yr_budget_silver_marks: '37人三年收容预算(银马克)',
  fifty_fifty_share_silver_marks: '双方五五分账(银马克)',
  northern_annual_runaway_knights: '北境年失控骑士(名)',
  silver_needle_holes_thoracic: '胸椎抽髓孔(处)',
  cargo_barrels: '走私原液桶数',
  barrel_length_inches: '枪管长度(寸)',
  silver_slugs_count: '独头弹存量(发)',
  stiletto_length_chi: '放血刺剑长(尺)',
  ancestor_execution_year: '先祖受刑圣历年',
  imprisoned_veterans_count: '囚禁老兵(名)',
  medici_bearer_drafts_count: '美第奇汇票(张)',
  medici_laundered_silver_marks: '美第奇洗钱额(银马克)',
  northern_subsidy_embezzled_silver_marks: '北邦协济吞没(银马克)',
  attic_gold_crowns_paid: '阁楼买路(金王冠)',
  attic_gold_crowns_returned: '退回金王冠',
  northern_winter_pay_arrears: '北境冬饷欠款(银马克)',
  northern_subsidy_and_pensions: '抚恤与协济黑账(银马克)',
  south_medici_laundered: '南五邦洗钱额(银马克)',
  total_black_ledger_silver_marks: '总黑账合拢(银马克)',
  ssot_macro_annual_deficit_silver_marks: '帝国宏观年赤字(银马克)',
  whistle_signal_pattern: '铜哨暗号',
  chest_gold_crowns: '樟木箱金王冠',
  chest_silver_marks: '樟木箱银马克',
  total_equivalent_silver_marks: '折合总银马克',
  target_recovery_silver_marks: '拟追缴目标(银马克)',
  target_recovery_silver_jin: '拟追缴缚银(斤)',
};

function formatNumberValue(val: number | string | boolean | number[]): string {
  if (typeof val === 'number') {
    return val.toLocaleString('en-US');
  }
  if (Array.isArray(val)) {
    return val.join(' / ');
  }
  if (typeof val === 'boolean') {
    return val ? '是' : '否';
  }
  return String(val);
}

export interface EvidenceModalOptions {
  cards: LedgerCard[];
  unlockedIds: Set<string>;
  sandboxUnlockAll: boolean;
  initialCardId?: string;
  initialVolume?: 0 | 1 | 2;
  onClose?: () => void;
}

export class EvidenceModal {
  private backdropEl: HTMLElement | null = null;
  private keyHandler: ((ev: KeyboardEvent) => void) | null = null;
  private cards: LedgerCard[] = [];
  private unlockedIds: Set<string> = new Set();
  private sandboxUnlockAll = false;
  private selectedCardId = '';
  private filterVolume: 0 | 1 | 2 = 0;
  private onCloseCallback: (() => void) | undefined;

  public open(options: EvidenceModalOptions): void {
    this.close();
    this.cards = options.cards;
    this.unlockedIds = options.unlockedIds;
    this.sandboxUnlockAll = options.sandboxUnlockAll;
    this.onCloseCallback = options.onClose;

    if (options.initialCardId) {
      this.selectedCardId = options.initialCardId;
      const found = this.cards.find((c) => c.card_id === options.initialCardId);
      if (found && (found.volume_no === 1 || found.volume_no === 2)) {
        this.filterVolume = found.volume_no;
      } else {
        this.filterVolume = 0;
      }
    } else {
      this.filterVolume = options.initialVolume ?? 0;
      const pool = this.filterVolume === 0
        ? this.cards
        : this.cards.filter((c) => (c.volume_no || 1) === this.filterVolume);
      const firstUnlocked = pool.find((c) => this.isCardAccessible(c.card_id));
      this.selectedCardId = firstUnlocked
        ? firstUnlocked.card_id
        : pool[0]
          ? pool[0].card_id
          : '';
    }

    const backdrop = document.createElement('div');
    backdrop.className = 'modal-backdrop';
    backdrop.setAttribute('role', 'dialog');
    backdrop.setAttribute('aria-modal', 'true');
    backdrop.setAttribute('aria-label', '圣城审计红字证物档案');
    backdrop.addEventListener('click', (ev) => {
      if (ev.target === backdrop) {
        this.close();
      }
    });

    this.backdropEl = backdrop;
    document.body.appendChild(backdrop);

    this.keyHandler = (ev: KeyboardEvent) => {
      if (ev.key === 'Escape') {
        ev.preventDefault();
        this.close();
      }
    };
    window.addEventListener('keydown', this.keyHandler);

    this.render();
    const closeBtn = backdrop.querySelector<HTMLButtonElement>('[data-evidence-close]');
    if (closeBtn) {
      closeBtn.focus();
    }
  }

  public close(): void {
    if (this.keyHandler) {
      window.removeEventListener('keydown', this.keyHandler);
      this.keyHandler = null;
    }
    if (this.backdropEl) {
      this.backdropEl.remove();
      this.backdropEl = null;
      if (this.onCloseCallback) {
        const cb = this.onCloseCallback;
        this.onCloseCallback = undefined;
        cb();
      }
    }
  }

  private isCardAccessible(cardId: string): boolean {
    return this.sandboxUnlockAll || this.unlockedIds.has(cardId);
  }

  private render(): void {
    if (!this.backdropEl) {
      return;
    }

    const filtered = this.cards.filter((c) => {
      if (this.filterVolume === 0) {
        return true;
      }
      return (c.volume_no || 1) === this.filterVolume;
    });

    const activeCard =
      filtered.find((c) => c.card_id === this.selectedCardId) ||
      this.cards.find((c) => c.card_id === this.selectedCardId) ||
      filtered[0] ||
      null;

    const unlockedCount = this.cards.filter((c) => this.isCardAccessible(c.card_id)).length;
    const hasVol2 = this.cards.some((c) => c.volume_no === 2);

    const listHtml = filtered
      .map((c) => {
        const unlocked = this.isCardAccessible(c.card_id);
        const isActive = activeCard && activeCard.card_id === c.card_id;
        return (
          '<button type="button" data-select-card="' +
          escapeHtml(c.card_id) +
          '" style="width:100%;text-align:left;padding:8px 10px;margin-bottom:6px;background:' +
          (isActive ? '#FFFFFF' : 'rgba(255,255,255,0.45)') +
          ';border:1px solid ' +
          (isActive ? '#991B1B' : 'rgba(28,25,23,0.16)') +
          ';color:#1C1917;display:flex;flex-direction:column;gap:2px;">' +
          '<div style="display:flex;justify-content:space-between;align-items:center;font-size:11px;color:#524B43;">' +
          '<span class="mono-num">' +
          escapeHtml(c.card_id) +
          '</span>' +
          '<span style="color:' +
          (unlocked ? '#881313' : '#524B43') +
          ';font-weight:600;">' +
          (unlocked ? escapeHtml(c.category) : '未拆封') +
          '</span>' +
          '</div>' +
          '<div style="font-size:12px;font-weight:600;line-height:1.35;">' +
          (unlocked ? escapeHtml(c.title) : '待取证卷宗 (' + escapeHtml(c.unlock_node) + ')') +
          '</div>' +
          '</button>'
        );
      })
      .join('');

    let detailHtml = '';
    if (!activeCard) {
      detailHtml =
        '<div style="padding:32px;text-align:center;color:#524B43;">当前卷宗暂无已载入的审计证物。</div>';
    } else if (!this.isCardAccessible(activeCard.card_id)) {
      detailHtml = [
        '<div style="padding:28px 20px;text-align:center;">',
        '<div style="display:inline-flex;align-items:center;justify-content:center;width:48px;height:48px;border-radius:50%;background:rgba(153,27,27,0.1);color:#881313;margin-bottom:12px;">',
        renderIcon('lockSealed', 22),
        '</div>',
        '<h3 class="serif-title" style="font-size:18px;color:#1C1917;margin-bottom:8px;">',
        escapeHtml(activeCard.card_id),
        ' · 卷宗火漆未启</h3>',
        '<p class="prose-measure" style="margin:0 auto;font-size:14px;color:#524B43;">',
        '该物证将于节点 <strong class="mono-num" style="color:#881313;">',
        escapeHtml(activeCard.unlock_node),
        '</strong>（原著第 <span class="mono-num">',
        String(activeCard.source_chapter),
        '</span> 章）取证后拆封。您亦可点击顶栏【全节点试玩解锁】直接核阅全部卷宗。',
        '</p>',
        '</div>',
      ].join('');
    } else {
      const kvEntries = Object.entries(activeCard.key_numbers || {});
      const kvHtml =
        kvEntries.length > 0
          ? '<div class="evidence-kv-grid">' +
            kvEntries
              .map(([k, v]) => {
                const label = KEY_NUMBER_LABELS[k] || k;
                return (
                  '<div class="evidence-kv-item">' +
                  '<div class="evidence-kv-key">' +
                  escapeHtml(label) +
                  '</div>' +
                  '<div class="evidence-kv-val">' +
                  escapeHtml(formatNumberValue(v)) +
                  '</div>' +
                  '</div>'
                );
              })
              .join('') +
            '</div>'
          : '';

      detailHtml = [
        '<h3 class="serif-title" style="font-size:21px;font-weight:700;color:#1C1917;margin-bottom:8px;">',
        escapeHtml(activeCard.title),
        '</h3>',
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap;margin-bottom:12px;">',
        '<span class="wax-stamp-tag">',
        renderIcon('waxSeal', 13),
        '<span>',
        escapeHtml(activeCard.card_id),
        ' · ',
        escapeHtml(activeCard.category),
        '</span></span>',
        '<span class="mono-num" style="font-size:12px;color:#524B43;">',
        '解锁节点: ',
        escapeHtml(activeCard.unlock_node),
        ' · 原著第 ',
        String(activeCard.source_chapter),
        ' 章</span>',
        '</div>',
        '<p class="prose-measure" style="font-size:15px;color:#1C1917;line-height:1.72;">',
        escapeHtml(activeCard.summary),
        '</p>',
        kvHtml,
        '<div class="evidence-forensic-callout">',
        '<div style="font-size:11px;letter-spacing:0.06em;margin-bottom:4px;color:#991B1B;">【红字审计批注 · 法医核验结语】</div>',
        escapeHtml(activeCard.forensic_conclusion),
        '</div>',
      ].join('');
    }

    const filterButtons = [
      { vol: 0 as const, label: '全部卷宗 (' + String(this.cards.length) + ')' },
      { vol: 1 as const, label: '第一卷' },
      ...(hasVol2 ? [{ vol: 2 as const, label: '第二卷' }] : []),
    ]
      .map((btn) => {
        const active = this.filterVolume === btn.vol;
        return (
          '<button type="button" data-filter-vol="' +
          String(btn.vol) +
          '" style="padding:4px 10px;font-size:12px;font-weight:' +
          (active ? '700' : '500') +
          ';background:' +
          (active ? '#1C1917' : 'rgba(255,255,255,0.5)') +
          ';color:' +
          (active ? '#F2ECE1' : '#1C1917') +
          ';border:1px solid rgba(28,25,23,0.22);">' +
          escapeHtml(btn.label) +
          '</button>'
        );
      })
      .join('');

    this.backdropEl.innerHTML = [
      '<div class="evidence-modal-card" style="max-width:940px;">',
      '  <div class="evidence-modal-head">',
      '    <div style="display:flex;align-items:center;gap:10px;">',
      '      <span style="color:#881313;display:inline-flex;">',
      renderIcon('portfolio', 19),
      '</span>',
      '      <div>',
      '        <h2 class="serif-title" style="font-size:17px;color:#1C1917;">圣城审计院 · 证物卷宗档案袋</h2>',
      '        <div class="mono-num" style="font-size:11px;color:#524B43;">已核阅 / 总计: ',
      String(unlockedCount),
      ' / ',
      String(this.cards.length),
      ' 张证物卡</div>',
      '      </div>',
      '    </div>',
      '    <div style="display:flex;align-items:center;gap:8px;">',
      filterButtons,
      '      <button type="button" data-evidence-close aria-label="关闭档案" style="width:32px;height:32px;display:inline-flex;align-items:center;justify-content:center;background:rgba(255,255,255,0.65);color:#1C1917;border:1px solid rgba(28,25,23,0.22);">',
      renderIcon('closeX', 16),
      '      </button>',
      '    </div>',
      '  </div>',
      '  <div style="display:grid;grid-template-columns:270px 1fr;flex:1;min-height:0;overflow:hidden;">',
      '    <div style="border-right:1px solid rgba(28,25,23,0.16);padding:12px;overflow-y:auto;background:rgba(28,25,23,0.03);">',
      listHtml,
      '    </div>',
      '    <div class="evidence-modal-body">',
      detailHtml,
      '    </div>',
      '  </div>',
      '</div>',
    ].join('');

    this.backdropEl
      .querySelector('[data-evidence-close]')
      ?.addEventListener('click', () => this.close());

    this.backdropEl.querySelectorAll<HTMLButtonElement>('[data-select-card]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const id = btn.getAttribute('data-select-card') || '';
        if (id) {
          this.selectedCardId = id;
          this.render();
        }
      });
    });

    this.backdropEl.querySelectorAll<HTMLButtonElement>('[data-filter-vol]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const v = Number(btn.getAttribute('data-filter-vol')) as 0 | 1 | 2;
        this.filterVolume = v;
        this.render();
      });
    });
  }
}
