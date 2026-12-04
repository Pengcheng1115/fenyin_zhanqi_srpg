import type { VeoSlot } from '../types';
import { renderIcon } from './icons';

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

interface CutsceneAtmosphere {
  labelZh: string;
  primaryRgb: string;
  accentRgb: string;
  particleType: 'snow' | 'rain' | 'embers' | 'dust';
}

function detectAtmosphere(prompt: string): CutsceneAtmosphere {
  const lower = prompt.toLowerCase();
  if (lower.includes('blaze') || lower.includes('fire') || lower.includes('flame') || lower.includes('burn')) {
    return {
      labelZh: '焚银火场 · 余烬浓烟镜位',
      primaryRgb: '153, 27, 27',
      accentRgb: '214, 164, 86',
      particleType: 'embers',
    };
  }
  if (lower.includes('snow') || lower.includes('blizzard') || lower.includes('winter') || lower.includes('frost')) {
    return {
      labelZh: '寒雪北境 · 暴风雪镜位',
      primaryRgb: '148, 163, 184',
      accentRgb: '226, 232, 240',
      particleType: 'snow',
    };
  }
  if (lower.includes('harbor') || lower.includes('sea') || lower.includes('ship') || lower.includes('rain') || lower.includes('cistern') || lower.includes('flooded')) {
    return {
      labelZh: '海雾暗渠 · 潮湿石壁镜位',
      primaryRgb: '100, 116, 139',
      accentRgb: '203, 213, 225',
      particleType: 'rain',
    };
  }
  return {
    labelZh: '圣城石室 · 烛火羊皮纸镜位',
    primaryRgb: '180, 131, 62',
    accentRgb: '230, 223, 211',
    particleType: 'dust',
  };
}

export interface VeoCutsceneOptions {
  slot: VeoSlot;
  title?: string;
  onComplete?: () => void;
}

export class VeoCutsceneModal {
  private backdropEl: HTMLElement | null = null;
  private rafId: number | null = null;
  private keyHandler: ((ev: KeyboardEvent) => void) | null = null;
  private onCompleteCallback: (() => void) | undefined;
  private paused = false;
  private elapsedMs = 0;
  private lastTickMs = 0;
  private durationMs = 10000;

  public play(options: VeoCutsceneOptions): void {
    this.close(false);
    const slot = options.slot;
    this.onCompleteCallback = options.onComplete;
    this.durationMs = Math.max(4, Math.min(20, slot.duration_sec || 10)) * 1000;
    this.elapsedMs = 0;
    this.paused = false;

    const atmo = detectAtmosphere(slot.visual_prompt_en || '');
    const backdrop = document.createElement('div');
    backdrop.className = 'modal-backdrop';
    backdrop.setAttribute('role', 'dialog');
    backdrop.setAttribute('aria-modal', 'true');
    backdrop.setAttribute('aria-label', 'Veo 3.1 电影过场预演');

    const titleText = options.title || 'Veo 3.1 动态电影分镜槽位';
    backdrop.innerHTML = [
      '<div class="veo-modal-card">',
      '  <div class="veo-screen-frame">',
      '    <canvas class="veo-canvas" width="960" height="540"></canvas>',
      '    <div class="veo-overlay-hud">',
      '      <div style="display:flex;align-items:center;justify-content:space-between;gap:12px;">',
      '        <span style="display:inline-flex;align-items:center;gap:7px;padding:4px 10px;background:rgba(9,11,14,0.82);border:1px solid rgba(180,131,62,0.5);border-radius:3px;font-size:12px;color:#D6A456;">',
      renderIcon('filmReel', 14),
      '          <span>',
      escapeHtml(slot.slot_id),
      ' · ',
      escapeHtml(atmo.labelZh),
      '</span>',
      '        </span>',
      '        <span data-veo-timer class="mono-num" style="padding:4px 10px;background:rgba(9,11,14,0.82);border:1px solid rgba(203,213,225,0.2);border-radius:3px;font-size:12px;color:#E2E8F0;">00.0s / ',
      (this.durationMs / 1000).toFixed(1),
      's</span>',
      '      </div>',
      '      <div style="background:linear-gradient(180deg, rgba(9,11,14,0) 0%, rgba(9,11,14,0.92) 40%);padding-top:26px;">',
      '        <div style="font-family:var(--font-serif);font-size:16px;font-weight:700;color:#F2ECE1;margin-bottom:4px;">',
      escapeHtml(titleText),
      '</div>',
      '        <div style="font-size:12px;line-height:1.6;color:#CBD5E1;max-width:68em;">',
      escapeHtml(slot.visual_prompt_en || ''),
      '</div>',
      slot.sfx_notes
        ? '<div style="margin-top:4px;font-size:11px;color:#D6A456;">声效轨设计: ' +
          escapeHtml(slot.sfx_notes) +
          '</div>'
        : '',
      '      </div>',
      '    </div>',
      '  </div>',
      '  <div style="height:3px;background:#11141B;width:100%;">',
      '    <div data-veo-progress style="height:100%;width:0%;background:#B4833E;transition:width 80ms linear;"></div>',
      '  </div>',
      '  <div class="veo-footer-bar">',
      '    <div class="mono-num" style="font-size:12px;color:#94A3B8;">格式: ',
      escapeHtml(slot.format || '1080p24_av1'),
      ' · 过场期间保持无对白全屏沉浸</div>',
      '    <div style="display:flex;align-items:center;gap:8px;">',
      '      <button type="button" data-veo-toggle class="btn-shell">',
      renderIcon('play', 14),
      '        <span data-veo-toggle-label>暂停帧</span>',
      '      </button>',
      '      <button type="button" data-veo-skip class="btn-shell btn-shell--primary">',
      renderIcon('fastForward', 14),
      '        <span>跳过分镜继续 [ESC]</span>',
      '      </button>',
      '    </div>',
      '  </div>',
      '</div>',
    ].join('');

    this.backdropEl = backdrop;
    document.body.appendChild(backdrop);

    const toggleBtn = backdrop.querySelector<HTMLButtonElement>('[data-veo-toggle]');
    const skipBtn = backdrop.querySelector<HTMLButtonElement>('[data-veo-skip]');
    const canvas = backdrop.querySelector<HTMLCanvasElement>('.veo-canvas');

    toggleBtn?.addEventListener('click', () => {
      this.paused = !this.paused;
      const lbl = backdrop.querySelector('[data-veo-toggle-label]');
      if (lbl) {
        lbl.textContent = this.paused ? '继续播放' : '暂停帧';
      }
      if (!this.paused) {
        this.lastTickMs = performance.now();
      }
    });

    skipBtn?.addEventListener('click', () => this.close(true));

    this.keyHandler = (ev: KeyboardEvent) => {
      if (ev.key === 'Escape' || ev.key === ' ') {
        ev.preventDefault();
        this.close(true);
      }
    };
    window.addEventListener('keydown', this.keyHandler);

    if (canvas) {
      this.startCanvasLoop(canvas, atmo);
    }

    skipBtn?.focus();
  }

  private startCanvasLoop(canvas: HTMLCanvasElement, atmo: CutsceneAtmosphere): void {
    const ctx = canvas.getContext('2d');
    if (!ctx) {
      return;
    }

    const particles = Array.from({ length: 68 }, (_, i) => ({
      x: ((i * 137) % 960),
      y: ((i * 73) % 540),
      speed: 0.4 + (i % 5) * 0.35,
      size: 1.2 + (i % 3) * 0.9,
      alpha: 0.22 + (i % 4) * 0.14,
    }));

    this.lastTickMs = performance.now();

    const frame = (now: number) => {
      if (!this.backdropEl) {
        return;
      }
      const dt = Math.min(100, now - this.lastTickMs);
      this.lastTickMs = now;

      if (!this.paused) {
        this.elapsedMs += dt;
      }

      const progress = Math.min(1, this.elapsedMs / this.durationMs);
      const timerEl = this.backdropEl.querySelector('[data-veo-timer]');
      const barEl = this.backdropEl.querySelector<HTMLElement>('[data-veo-progress]');
      if (timerEl) {
        timerEl.textContent =
          (this.elapsedMs / 1000).toFixed(1) + 's / ' + (this.durationMs / 1000).toFixed(1) + 's';
      }
      if (barEl) {
        barEl.style.width = (progress * 100).toFixed(1) + '%';
      }

      const w = canvas.width;
      const h = canvas.height;
      ctx.fillStyle = '#07090C';
      ctx.fillRect(0, 0, w, h);

      // Slow dramatic camera pan + gothic arch silhouettes
      const driftX = Math.sin(progress * Math.PI) * 26 - 13;
      const bgGrad = ctx.createLinearGradient(0, 0, 0, h);
      bgGrad.addColorStop(0, '#0D1016');
      bgGrad.addColorStop(0.55, 'rgba(' + atmo.primaryRgb + ', 0.24)');
      bgGrad.addColorStop(1, '#060709');
      ctx.fillStyle = bgGrad;
      ctx.fillRect(0, 0, w, h);

      // Procedural cathedral / structural ribs
      ctx.strokeStyle = 'rgba(' + atmo.accentRgb + ', 0.14)';
      ctx.lineWidth = 1.5;
      for (let i = 0; i < 6; i++) {
        const archX = 110 + i * 155 + driftX * (0.4 + i * 0.08);
        ctx.beginPath();
        ctx.moveTo(archX - 52, h);
        ctx.lineTo(archX - 52, 165);
        ctx.quadraticCurveTo(archX, 62, archX + 52, 165);
        ctx.lineTo(archX + 52, h);
        ctx.stroke();
      }

      // Dramatic light shaft
      const shaftGrad = ctx.createRadialGradient(
        w * 0.5 + driftX * 1.4,
        h * 0.34,
        24,
        w * 0.5 + driftX * 1.4,
        h * 0.42,
        360
      );
      shaftGrad.addColorStop(0, 'rgba(' + atmo.accentRgb + ', 0.26)');
      shaftGrad.addColorStop(1, 'rgba(0, 0, 0, 0)');
      ctx.fillStyle = shaftGrad;
      ctx.fillRect(0, 0, w, h);

      // Atmospheric particles
      for (const p of particles) {
        if (!this.paused) {
          if (atmo.particleType === 'embers') {
            p.y -= p.speed * 1.3;
            p.x += Math.sin(now * 0.002 + p.y * 0.02) * 0.45;
            if (p.y < 0) p.y = h;
          } else if (atmo.particleType === 'rain') {
            p.y += p.speed * 5.2;
            p.x -= p.speed * 1.1;
            if (p.y > h) {
              p.y = 0;
              p.x = (p.x + w) % w;
            }
          } else if (atmo.particleType === 'snow') {
            p.y += p.speed * 1.6;
            p.x += Math.sin(now * 0.0015 + p.y * 0.01) * 0.65;
            if (p.y > h) p.y = 0;
          } else {
            p.y += Math.sin(now * 0.001 + p.x) * 0.15;
            p.x += p.speed * 0.18;
            if (p.x > w) p.x = 0;
          }
        }

        ctx.fillStyle = 'rgba(' + atmo.accentRgb + ', ' + String(p.alpha) + ')';
        if (atmo.particleType === 'rain') {
          ctx.fillRect(p.x, p.y, 1.2, 12);
        } else {
          ctx.beginPath();
          ctx.arc(p.x, p.y, p.size, 0, Math.PI * 2);
          ctx.fill();
        }
      }

      // 2.39:1 cinema letterbox matte bars
      ctx.fillStyle = 'rgba(4, 5, 7, 0.92)';
      ctx.fillRect(0, 0, w, 46);
      ctx.fillRect(0, h - 46, w, 46);

      if (progress >= 1) {
        this.close(true);
        return;
      }

      this.rafId = requestAnimationFrame(frame);
    };

    this.rafId = requestAnimationFrame(frame);
  }

  public close(triggerCallback = true): void {
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
    if (this.keyHandler) {
      window.removeEventListener('keydown', this.keyHandler);
      this.keyHandler = null;
    }
    if (this.backdropEl) {
      this.backdropEl.remove();
      this.backdropEl = null;
      if (triggerCallback && this.onCompleteCallback) {
        const cb = this.onCompleteCallback;
        this.onCompleteCallback = undefined;
        cb();
      }
    }
  }
}
