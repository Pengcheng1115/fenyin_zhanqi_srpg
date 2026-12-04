import { evaluateSilverErosion } from '../state/gameStore';
import type {
  CharacterProfile,
  DialogueLine,
  GameDataBundle,
  GameState,
  StoryNodeScript,
  VeoSlot,
} from '../types';
import { renderIcon, type IconName } from './icons';

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

const PORTRAIT_VARIANT_LABELS: Record<string, string> = {
  cold_glasses: '平光镜 · 冷峻审视',
  flat_glasses: '平静 · 账算神态',
  examining_corpse: '验尸 · 持骨探针',
  examining_clue: '牛角镜 · 细察证物',
  calculating: '心算 · 毫厘不差',
  deadpan_tired: '倦容 · 压抑克制',
  deadpan_cold: '冷漠 · 掩锋',
  cold_analytical: '冷静推演',
  alert_window: '警觉 · 窥窗',
  shocked_still: '屏息凝滞',
  surprised_still: '微怔收敛',
  worried_eyebrow: '焦灼 · 秃半截眉',
  grinning_soot: '沾灰兴奋 · 炫耀器械',
  confused_nerd: '困惑抓耳',
  snoring_asleep: '熟睡 · 裹毯',
  grumpy_prosthetic: '暴躁 · 削假肢垫',
  squinting_cane: '眯眼审视',
  shocked_grim: '骤然阴沉',
  bitter_handout: '苦涩 · 塞铜板',
  fierce_whisper: '低吼威慑',
  serious_noble: '端重 · 军纪立场',
  restrained_nod: '克制颔首',
  gentle_smile: '温厚微哂',
  weary_chalk: '倦怠 · 持粉笔',
  reading_case: '宣读沙盘考题',
  impatient_badge: '不耐 · 拍案',
  warning_glare: '冷眼警告',
  sneer_ledger: '轻蔑翻档',
  whisper_corridor: '压声窃语',
  arrogant_earring: '傲慢 · 晃蓝宝坠',
  annoyed_glare: '恼怒逼视',
};

function translatePortraitVariant(variant?: string): string {
  if (!variant) {
    return '常规立绘态';
  }
  if (PORTRAIT_VARIANT_LABELS[variant]) {
    return PORTRAIT_VARIANT_LABELS[variant];
  }
  return variant.replace(/_/g, ' ');
}

function getCharacterEmblemIcon(speakerId: string): IconName {
  if (speakerId.includes('roland')) return 'eyeDeconstruct';
  if (speakerId.includes('calvin') || speakerId.includes('arthur')) return 'tacticalSwords';
  if (speakerId.includes('toby')) return 'workshopAnvil';
  if (speakerId.includes('balder')) return 'flame';
  if (speakerId.includes('martinez') || speakerId.includes('bishop')) return 'waxSeal';
  if (speakerId.includes('evelyn')) return 'skirmishCompass';
  return 'storyQuill';
}

export interface StoryTheaterCallbacks {
  onPlayVeo: (slot: VeoSlot, title: string, onDone: () => void) => void;
  onOpenEvidence: (cardId: string) => void;
  onUnlockCard: (cardId: string) => void;
  onCompleteNode: (script: StoryNodeScript) => void;
  onExitToBook: () => void;
  isModalOpen: () => boolean;
}

export class StoryTheaterView {
  private container: HTMLElement | null = null;
  private bundle: GameDataBundle | null = null;
  private state: GameState | null = null;
  private script: StoryNodeScript | null = null;
  private callbacks: StoryTheaterCallbacks;

  private lineIndex = 0;
  private leftSpeakerId = 'roland_wynne';
  private rightSpeakerId = '';
  private leftVariant = '';
  private rightVariant = '';
  private showLogDrawer = false;
  private triggeredVeoSlots: Set<string> = new Set();

  private canvasRafId: number | null = null;
  private keyHandler: ((ev: KeyboardEvent) => void) | null = null;

  constructor(callbacks: StoryTheaterCallbacks) {
    this.callbacks = callbacks;
  }

  public mount(
    container: HTMLElement,
    bundle: GameDataBundle,
    state: GameState,
    script: StoryNodeScript
  ): void {
    this.unmount();
    this.container = container;
    this.bundle = bundle;
    this.state = state;
    this.script = script;
    this.lineIndex = 0;
    this.showLogDrawer = false;
    this.triggeredVeoSlots = new Set();

    const firstLine = script.dialogue_lines[0];
    this.leftSpeakerId = 'roland_wynne';
    this.rightSpeakerId =
      firstLine && firstLine.speaker_id !== 'roland_wynne' ? firstLine.speaker_id : 'toby_watt';
    this.leftVariant = '';
    this.rightVariant = firstLine ? firstLine.portrait_variant || '' : '';

    this.syncPortraitSlots();
    this.render();
    this.startBackdropCanvas();
    this.bindKeyboard();

    // Trigger opening Veo slot (trigger_at_line === 0) if present
    const openingVeo = this.findPendingVeoSlot(0);
    if (openingVeo) {
      this.triggerVeoSlot(openingVeo);
    } else {
      this.checkCurrentLineEvents();
    }
  }

  public updateState(state: GameState): void {
    this.state = state;
    this.render();
  }

  public unmount(): void {
    if (this.canvasRafId !== null) {
      cancelAnimationFrame(this.canvasRafId);
      this.canvasRafId = null;
    }
    if (this.keyHandler) {
      window.removeEventListener('keydown', this.keyHandler);
      this.keyHandler = null;
    }
    if (this.container) {
      this.container.innerHTML = '';
      this.container = null;
    }
  }

  private bindKeyboard(): void {
    this.keyHandler = (ev: KeyboardEvent) => {
      if (this.callbacks.isModalOpen()) {
        return;
      }
      if (ev.key === ' ' || ev.key === 'Enter' || ev.key === 'ArrowRight') {
        ev.preventDefault();
        this.advanceLine();
      } else if (ev.key === 'ArrowLeft') {
        ev.preventDefault();
        this.stepBackLine();
      } else if (ev.key === 'e' || ev.key === 'E') {
        const line = this.getCurrentLine();
        const cardId = this.extractCardId(line?.ui_event);
        if (cardId) {
          ev.preventDefault();
          this.callbacks.onOpenEvidence(cardId);
        }
      } else if (ev.key === 'l' || ev.key === 'L') {
        ev.preventDefault();
        this.showLogDrawer = !this.showLogDrawer;
        this.render();
      }
    };
    window.addEventListener('keydown', this.keyHandler);
  }

  private getCurrentLine(): DialogueLine | null {
    if (!this.script || this.script.dialogue_lines.length === 0) {
      return null;
    }
    const idx = Math.max(0, Math.min(this.script.dialogue_lines.length - 1, this.lineIndex));
    return this.script.dialogue_lines[idx] || null;
  }

  private extractCardId(uiEvent?: string): string | null {
    if (!uiEvent) {
      return null;
    }
    const idx = uiEvent.indexOf('show_card:');
    if (idx >= 0) {
      return uiEvent.slice(idx + 'show_card:'.length).trim();
    }
    return null;
  }

  private findPendingVeoSlot(lineNumber: number): VeoSlot | null {
    if (!this.script || !Array.isArray(this.script.veo_slots)) {
      return null;
    }
    for (const slot of this.script.veo_slots) {
      if (
        typeof slot.trigger_at_line === 'number' &&
        slot.trigger_at_line === lineNumber &&
        !this.triggeredVeoSlots.has(slot.slot_id)
      ) {
        return slot;
      }
    }
    return null;
  }

  private triggerVeoSlot(slot: VeoSlot): void {
    this.triggeredVeoSlots.add(slot.slot_id);
    const title = (this.script?.title || '') + ' · ' + slot.slot_id;
    this.callbacks.onPlayVeo(slot, title, () => {
      this.checkCurrentLineEvents();
      this.render();
    });
  }

  private checkCurrentLineEvents(): void {
    const line = this.getCurrentLine();
    if (!line) {
      return;
    }
    const cardId = this.extractCardId(line.ui_event);
    if (cardId) {
      this.callbacks.onUnlockCard(cardId);
    }
  }

  private syncPortraitSlots(): void {
    const line = this.getCurrentLine();
    if (!line) {
      return;
    }
    if (line.speaker_id === 'roland_wynne') {
      this.leftSpeakerId = 'roland_wynne';
      this.leftVariant = line.portrait_variant || this.leftVariant;
    } else if (line.speaker_id === this.leftSpeakerId) {
      this.leftVariant = line.portrait_variant || this.leftVariant;
    } else {
      this.rightSpeakerId = line.speaker_id;
      this.rightVariant = line.portrait_variant || '';
    }
  }

  private advanceLine(): void {
    if (!this.script) {
      return;
    }
    if (this.lineIndex >= this.script.dialogue_lines.length - 1) {
      this.callbacks.onCompleteNode(this.script);
      return;
    }
    this.lineIndex += 1;
    this.syncPortraitSlots();
    this.checkCurrentLineEvents();
    this.render();

    const line = this.getCurrentLine();
    const lineNo = line?.line_no ?? this.lineIndex + 1;
    const pendingVeo = this.findPendingVeoSlot(lineNo);
    if (pendingVeo) {
      this.triggerVeoSlot(pendingVeo);
    }
  }

  private stepBackLine(): void {
    if (this.lineIndex <= 0) {
      return;
    }
    this.lineIndex -= 1;
    this.syncPortraitSlots();
    this.render();
  }

  private renderPortraitCard(speakerId: string, variant: string, isActive: boolean, fallbackName: string): string {
    if (!speakerId) {
      return '<div style="width:248px;"></div>';
    }
    const profile: CharacterProfile | undefined = this.bundle?.characterById[speakerId];
    const name = profile ? profile.name_zh : fallbackName || speakerId;
    const role = profile ? profile.role || profile.role_vol1 || '涉案人物' : '剧情人物';
    const tier = profile ? profile.silver_seal_tier : '凡人';
    const erosionPct =
      this.state && typeof this.state.partyErosion[speakerId] === 'number'
        ? this.state.partyErosion[speakerId]
        : profile
          ? profile.initial_silver_erosion_pct
          : 0;
    const erosionEval = evaluateSilverErosion(erosionPct);

    return [
      '<aside class="portrait-card' + (isActive ? ' portrait-card--active' : '') + '">',
      '  <div class="portrait-crest-header">',
      '    <div style="display:flex;align-items:center;gap:10px;min-width:0;">',
      '      <div class="portrait-svg-frame">' + renderIcon(getCharacterEmblemIcon(speakerId), 20) + '</div>',
      '      <div style="min-width:0;">',
      '        <div class="portrait-name">' + escapeHtml(name) + '</div>',
      '        <div class="portrait-role">' + escapeHtml(tier) + '</div>',
      '      </div>',
      '    </div>',
      '  </div>',
      '  <div style="font-size:11px;color:#94A3B8;line-height:1.45;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' +
        escapeHtml(role) +
        '</div>',
      '  <div class="portrait-variant-tag">' +
        escapeHtml(translatePortraitVariant(variant)) +
        '</div>',
      '  <div class="portrait-erosion-meta">',
      '    <span>银蚀度</span>',
      '    <span class="mono-num" style="color:' +
        (erosionPct >= 50 ? '#FCA5A5' : '#E2E8F0') +
        ';">' +
        String(erosionPct) +
        '% · ' +
        escapeHtml(erosionEval.label.split('·')[0] || erosionEval.label) +
        '</span>',
      '  </div>',
      '</aside>',
    ].join('');
  }

  private render(): void {
    if (!this.container || !this.script) {
      return;
    }

    const total = this.script.dialogue_lines.length;
    const line = this.getCurrentLine();
    const isLast = this.lineIndex >= total - 1;
    const cardId = this.extractCardId(line?.ui_event);

    const leftActive = line ? line.speaker_id === this.leftSpeakerId : false;
    const rightActive = line ? line.speaker_id === this.rightSpeakerId : false;

    const leftCardHtml = this.renderPortraitCard(
      this.leftSpeakerId,
      this.leftVariant,
      leftActive,
      leftActive && line ? line.speaker_name : '罗兰·维恩'
    );
    const rightCardHtml = this.renderPortraitCard(
      this.rightSpeakerId,
      this.rightVariant,
      rightActive,
      rightActive && line ? line.speaker_name : ''
    );

    const veoButtonsHtml = (this.script.veo_slots || [])
      .map((slot) => {
        return (
          '<button type="button" data-replay-veo="' +
          escapeHtml(slot.slot_id) +
          '" class="btn-veo-trigger">' +
          renderIcon('filmReel', 13) +
          '<span>预演 ' +
          escapeHtml(slot.slot_id) +
          ' (' +
          String(slot.duration_sec) +
          's)</span></button>'
        );
      })
      .join('');

    const logDrawerHtml = this.showLogDrawer
      ? [
          '<aside class="theater-log-drawer" aria-label="对白回溯记录">',
          '  <div class="drawer-header">',
          '    <span>对白回溯记录 (点击跳转对应句)</span>',
          '    <button type="button" data-toggle-log style="padding:3px 7px;">' +
            renderIcon('closeX', 14) +
            '</button>',
          '  </div>',
          '  <div class="drawer-body">',
          this.script.dialogue_lines
            .slice(0, this.lineIndex + 1)
            .map((dl, idx) => {
              return [
                '<button type="button" data-jump-line="' +
                  String(idx) +
                  '" class="log-entry" style="text-align:left;width:100%;">',
                '  <div class="log-entry-head">',
                '    <span>' + escapeHtml(dl.speaker_name) + '</span>',
                '    <span class="mono-num">#' + String(dl.line_no ?? idx + 1) + '</span>',
                '  </div>',
                '  <div class="log-entry-text">' + escapeHtml(dl.text) + '</div>',
                '</button>',
              ].join('');
            })
            .join(''),
          '  </div>',
          '</aside>',
        ].join('')
      : '';

    this.container.innerHTML = [
      '<div class="theater-stage">',
      '  <canvas class="theater-backdrop-canvas" width="1280" height="720" aria-hidden="true"></canvas>',
      '  <div class="theater-vignette" aria-hidden="true"></div>',
      '  <div class="theater-hud-bar">',
      '    <div class="theater-location-chip">',
      renderIcon('storyQuill', 15),
      '      <div>',
      '        <span class="mono-num" style="color:#D6A456;font-weight:700;">' +
        escapeHtml(this.script.node_id) +
        '</span>',
      '        <strong style="margin:0 6px;color:#F2ECE1;">' +
        escapeHtml(this.script.title) +
        '</strong>',
      '        <span style="color:#94A3B8;">' +
        escapeHtml(this.script.location) +
        ' · ' +
        escapeHtml(this.script.timeline) +
        '</span>',
      '      </div>',
      '    </div>',
      '    <div class="theater-controls-right">',
      '      <button type="button" data-toggle-log class="btn-shell' +
        (this.showLogDrawer ? ' btn-shell--active' : '') +
        '">',
      renderIcon('logScroll', 14),
      '        <span>回溯对白 Log</span>',
      '      </button>',
      '      <button type="button" data-exit-book class="btn-shell">',
      renderIcon('ledgerBook', 14),
      '        <span>返回书卷</span>',
      '      </button>',
      '      <button type="button" data-skip-node class="btn-shell btn-shell--primary">',
      renderIcon('fastForward', 14),
      '        <span>完结本节 -> ' + escapeHtml(this.script.next_node_id) + '</span>',
      '      </button>',
      '    </div>',
      '  </div>',
      '  <div class="theater-portraits-row">',
      leftCardHtml,
      rightCardHtml,
      '  </div>',
      logDrawerHtml,
      '  <div class="theater-dialogue-dock">',
      '    <div class="dialogue-parchment-box" data-dialogue-advance-area>',
      '      <div class="dialogue-box-header">',
      '        <div class="dialogue-speaker-group">',
      '          <span class="dialogue-speaker-name">' +
        escapeHtml(line ? line.speaker_name : '') +
        '</span>',
      line && line.stage_cue
        ? '<span class="dialogue-stage-cue">[' + escapeHtml(line.stage_cue) + ']</span>'
        : '',
      '        </div>',
      '        <span class="dialogue-line-counter">第 ' +
        String(this.lineIndex + 1) +
        ' / ' +
        String(total) +
        ' 句</span>',
      '      </div>',
      '      <p class="dialogue-text-body">' + escapeHtml(line ? line.text : '') + '</p>',
      '      <div class="dialogue-box-footer">',
      '        <div class="dialogue-event-slot">',
      cardId
        ? '<button type="button" data-open-card="' +
          escapeHtml(cardId) +
          '" class="btn-evidence-trigger">' +
          renderIcon('waxSeal', 14) +
          '<span>触发红字证物卡: ' +
          escapeHtml(cardId) +
          ' [E]</span></button>'
        : veoButtonsHtml,
      '        </div>',
      '        <div class="dialogue-nav-actions">',
      '          <button type="button" data-prev-line class="btn-parchment"' +
        (this.lineIndex <= 0 ? ' disabled' : '') +
        '>',
      renderIcon('arrowLeft', 14),
      '            <span>上一句</span>',
      '          </button>',
      '          <button type="button" data-next-line class="btn-parchment btn-parchment--advance">',
      '            <span>' +
        (isLast
          ? '完结并赴 ' + escapeHtml(this.script.next_node_id)
          : '下一句 [空格]') +
        '</span>',
      renderIcon('arrowRight', 14),
      '          </button>',
      '        </div>',
      '      </div>',
      '    </div>',
      '  </div>',
      '</div>',
    ].join('');

    this.container.querySelectorAll<HTMLButtonElement>('[data-toggle-log]').forEach((btn) => {
      btn.addEventListener('click', (ev) => {
        ev.stopPropagation();
        this.showLogDrawer = !this.showLogDrawer;
        this.render();
      });
    });

    this.container.querySelectorAll<HTMLButtonElement>('[data-jump-line]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const idx = Number(btn.getAttribute('data-jump-line'));
        if (!Number.isNaN(idx)) {
          this.lineIndex = idx;
          this.syncPortraitSlots();
          this.showLogDrawer = false;
          this.render();
        }
      });
    });

    this.container
      .querySelector('[data-exit-book]')
      ?.addEventListener('click', () => this.callbacks.onExitToBook());

    this.container
      .querySelector('[data-skip-node]')
      ?.addEventListener('click', () => {
        if (this.script) {
          this.callbacks.onCompleteNode(this.script);
        }
      });

    this.container
      .querySelector('[data-prev-line]')
      ?.addEventListener('click', (ev) => {
        ev.stopPropagation();
        this.stepBackLine();
      });

    this.container
      .querySelector('[data-next-line]')
      ?.addEventListener('click', (ev) => {
        ev.stopPropagation();
        this.advanceLine();
      });

    this.container
      .querySelector('[data-dialogue-advance-area]')
      ?.addEventListener('click', (ev) => {
        const target = ev.target as HTMLElement;
        if (target.closest('button')) {
          return;
        }
        this.advanceLine();
      });

    this.container.querySelectorAll<HTMLButtonElement>('[data-open-card]').forEach((btn) => {
      btn.addEventListener('click', (ev) => {
        ev.stopPropagation();
        const cid = btn.getAttribute('data-open-card');
        if (cid) {
          this.callbacks.onOpenEvidence(cid);
        }
      });
    });

    this.container.querySelectorAll<HTMLButtonElement>('[data-replay-veo]').forEach((btn) => {
      btn.addEventListener('click', (ev) => {
        ev.stopPropagation();
        const sid = btn.getAttribute('data-replay-veo');
        const slot = this.script?.veo_slots.find((v) => v.slot_id === sid);
        if (slot) {
          this.triggerVeoSlot(slot);
        }
      });
    });
  }

  private startBackdropCanvas(): void {
    if (!this.container || !this.script) {
      return;
    }
    const canvas = this.container.querySelector<HTMLCanvasElement>('.theater-backdrop-canvas');
    if (!canvas) {
      return;
    }
    const ctx = canvas.getContext('2d');
    if (!ctx) {
      return;
    }

    const hint = (
      (this.script.location || '') +
      ' ' +
      (this.script.stage_assets?.lighting_palette || '') +
      ' ' +
      (this.script.stage_assets?.bg_4k_ids || []).join(' ') +
      ' ' +
      (this.script.stage_assets?.backgrounds || []).join(' ')
    ).toLowerCase();

    const isMaritime =
      hint.includes('sail') ||
      hint.includes('harbor') ||
      hint.includes('port') ||
      hint.includes('sea') ||
      hint.includes('黑帆');
    const isBlizzard =
      hint.includes('snow') || hint.includes('blizzard') || hint.includes('雪') || hint.includes('rail');
    const isDungeon =
      hint.includes('dungeon') || hint.includes('prison') || hint.includes('黑牢') || hint.includes('mortuary');

    const motes = Array.from({ length: 52 }, (_, i) => ({
      x: (i * 151) % 1280,
      y: (i * 89) % 720,
      r: 1 + (i % 3) * 0.8,
      vx: isBlizzard ? -0.9 : 0.14,
      vy: isBlizzard ? 1.1 + (i % 3) * 0.4 : -0.18,
      a: 0.14 + (i % 4) * 0.08,
    }));

    const drawFrame = (now: number) => {
      if (!this.container) {
        return;
      }
      const w = canvas.width;
      const h = canvas.height;
      const t = now * 0.0004;

      const grad = ctx.createLinearGradient(0, 0, 0, h);
      if (isMaritime) {
        grad.addColorStop(0, '#0D131A');
        grad.addColorStop(0.55, '#151E28');
        grad.addColorStop(1, '#090B0E');
      } else if (isDungeon) {
        grad.addColorStop(0, '#0B0C0F');
        grad.addColorStop(0.55, '#171315');
        grad.addColorStop(1, '#08090B');
      } else {
        grad.addColorStop(0, '#0E1014');
        grad.addColorStop(0.55, '#171A21');
        grad.addColorStop(1, '#0A0C10');
      }
      ctx.fillStyle = grad;
      ctx.fillRect(0, 0, w, h);

      // Architectural cathedral pillars & pointed arches
      ctx.strokeStyle = 'rgba(203, 213, 225, 0.06)';
      ctx.lineWidth = 1.5;
      for (let i = 0; i < 7; i++) {
        const x = 90 + i * 185;
        ctx.beginPath();
        ctx.moveTo(x - 65, h);
        ctx.lineTo(x - 65, 210);
        ctx.quadraticCurveTo(x, 70, x + 65, 210);
        ctx.lineTo(x + 65, h);
        ctx.stroke();
      }

      // Warm candlelight / lantern center glow
      const flicker = Math.sin(t * 7) * 14;
      const lamp = ctx.createRadialGradient(w * 0.5, h * 0.42, 16, w * 0.5, h * 0.44, 420 + flicker);
      lamp.addColorStop(0, isDungeon ? 'rgba(153, 27, 27, 0.18)' : 'rgba(180, 131, 62, 0.16)');
      lamp.addColorStop(1, 'rgba(0, 0, 0, 0)');
      ctx.fillStyle = lamp;
      ctx.fillRect(0, 0, w, h);

      for (const m of motes) {
        m.x += m.vx;
        m.y += m.vy;
        if (m.y < 0) m.y = h;
        if (m.y > h) m.y = 0;
        if (m.x < 0) m.x = w;
        if (m.x > w) m.x = 0;

        ctx.fillStyle = isBlizzard
          ? 'rgba(226, 232, 240, ' + String(m.a) + ')'
          : 'rgba(214, 164, 86, ' + String(m.a) + ')';
        ctx.beginPath();
        ctx.arc(m.x, m.y, m.r, 0, Math.PI * 2);
        ctx.fill();
      }

      this.canvasRafId = requestAnimationFrame(drawFrame);
    };

    this.canvasRafId = requestAnimationFrame(drawFrame);
  }
}
