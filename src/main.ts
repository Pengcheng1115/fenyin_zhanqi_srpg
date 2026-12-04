/// <reference types="vite/client" />
import './styles/theme.css';
import { loadBundle } from './dataLoader';
import { gameStore } from './state/gameStore';
import { AppShell } from './ui/AppShell';
import { renderIcon } from './ui/icons';

function renderBootLoading(root: HTMLElement): void {
  root.innerHTML =
    '<div style="min-height:100vh;background:#0E1014;color:#E6DFD3;display:flex;align-items:center;justify-content:center;padding:24px;">' +
    '<div style="max-width:36em;width:100%;padding:28px 32px;background:#161A22;border:1px solid rgba(203,213,225,0.16);border-radius:4px;">' +
    '<div style="display:flex;align-items:center;gap:10px;font-family:\'Source Han Serif SC\',\'Noto Serif SC\',Georgia,serif;font-size:20px;font-weight:700;line-height:1.3;color:#F2ECE1;margin-bottom:10px;">' +
    renderIcon('ledgerBook', 20) +
    '<span>正在拆封《圣城审计卷宗》……</span>' +
    '</div>' +
    '<div style="font-size:14px;line-height:1.72;color:#94A3B8;">正在读取圣城总账 SSOT、参战名册、战棋沙盘剧本与红字证物档案。</div>' +
    '</div>' +
    '</div>';
}

function renderBootError(root: HTMLElement, message: string): void {
  const safeMsg = String(message)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
  root.innerHTML =
    '<div style="min-height:100vh;background:#0E1014;color:#E6DFD3;display:flex;align-items:center;justify-content:center;padding:24px;">' +
    '<div style="max-width:38em;width:100%;padding:28px 32px;background:#161A22;border:1px solid rgba(153,27,27,0.55);border-radius:4px;">' +
    '<div style="display:flex;align-items:center;gap:10px;font-family:\'Source Han Serif SC\',\'Noto Serif SC\',Georgia,serif;font-size:20px;font-weight:700;line-height:1.3;color:#FCA5A5;margin-bottom:10px;">' +
    renderIcon('waxSeal', 20) +
    '<span>卷宗初始化受阻</span>' +
    '</div>' +
    '<p style="margin:0 0 18px 0;font-size:14px;line-height:1.72;color:#CBD5E1;">' +
    safeMsg +
    '</p>' +
    '<button type="button" id="fy-boot-retry" class="btn-shell btn-shell--primary">' +
    renderIcon('refresh', 14) +
    '<span>重新装载卷宗数据</span>' +
    '</button>' +
    '</div>' +
    '</div>';
  const retry = root.querySelector('#fy-boot-retry');
  if (retry) {
    retry.addEventListener('click', () => {
      void bootstrap();
    });
  }
}

async function bootstrap(): Promise<void> {
  const root = document.getElementById('app');
  if (!root) {
    throw new Error('找不到根挂载节点 #app');
  }
  renderBootLoading(root);
  try {
    const bundle = await loadBundle();
    gameStore.initWithBundle(bundle);
    const shell = new AppShell(root, bundle);
    shell.start();
  } catch (err) {
    renderBootError(root, err instanceof Error ? err.message : String(err));
  }
}

void bootstrap();
