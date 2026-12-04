export type IconName =
  | 'ledgerBook'
  | 'goldCrown'
  | 'silverMark'
  | 'copperPence'
  | 'silverBullet'
  | 'erosionGauge'
  | 'portfolio'
  | 'keyUnlock'
  | 'lockSealed'
  | 'storyQuill'
  | 'tacticalSwords'
  | 'workshopAnvil'
  | 'skirmishCompass'
  | 'waxSeal'
  | 'filmReel'
  | 'logScroll'
  | 'arrowLeft'
  | 'arrowRight'
  | 'closeX'
  | 'play'
  | 'fastForward'
  | 'shield'
  | 'eyeDeconstruct'
  | 'flame'
  | 'checkMark'
  | 'refresh';

const ICON_PATHS: Record<IconName, string> = {
  ledgerBook:
    '<path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H12v17H6.5A2.5 2.5 0 0 0 4 22V5.5Z"/><path d="M20 5.5A2.5 2.5 0 0 0 17.5 3H12v17h5.5A2.5 2.5 0 0 1 20 22V5.5Z"/><path d="M7.5 8h2.5M7.5 11.5h2.5M14 8h2.5M14 11.5h2.5"/>',
  goldCrown:
    '<circle cx="12" cy="12" r="8.5"/><path d="M8.5 14.5h7l.8-4.5-2.3 1.8L12 8.5l-2 3.3L7.7 10l.8 4.5Z"/>',
  silverMark:
    '<polygon points="8.5,3.5 15.5,3.5 20.5,8.5 20.5,15.5 15.5,20.5 8.5,20.5 3.5,15.5 3.5,8.5"/><circle cx="12" cy="12" r="3.5"/>',
  copperPence:
    '<circle cx="12" cy="12" r="8"/><rect x="10" y="10" width="4" height="4"/>',
  silverBullet:
    '<path d="M7 17h10v3H7z"/><path d="M8 17V9.5C8 6.5 10.5 3.8 12 3c1.5.8 4 3.5 4 6.5V17"/><path d="M10.5 9.5h3M12 8v3"/>',
  erosionGauge:
    '<path d="M12 3v3M5.6 5.6l2.1 2.1M18.4 5.6l-2.1 2.1"/><path d="M4 13a8 8 0 0 1 16 0"/><path d="M12 13l4-4"/><circle cx="12" cy="14.5" r="2"/>',
  portfolio:
    '<path d="M3.5 7.5A1.5 1.5 0 0 1 5 6h4.2l1.8 2H19a1.5 1.5 0 0 1 1.5 1.5v9A1.5 1.5 0 0 1 19 20H5a1.5 1.5 0 0 1-1.5-1.5v-11Z"/><path d="M12 11.5v4M10 13.5h4"/>',
  keyUnlock:
    '<circle cx="8" cy="12" r="3.5"/><path d="M11.5 12h9v3M17.5 12v2.5"/>',
  lockSealed:
    '<rect x="5" y="10.5" width="14" height="10" rx="1.5"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/><circle cx="12" cy="15.5" r="1.2"/>',
  storyQuill:
    '<path d="M19.5 4.5C15 5 11 8.5 9.5 13.5L7 20l6.5-2.5c5-1.5 8.5-5.5 9-10l-3-3Z"/><path d="M9.5 13.5L14 9"/>',
  tacticalSwords:
    '<path d="M4.5 19.5l11-11M13 5.5l5.5 5.5M5.5 5.5l14 14M4.5 11L10 5.5"/>',
  workshopAnvil:
    '<path d="M4 9h14l2.5 3H16v4h2.5v3H5.5v-3H8v-3.5L4 9Z"/><path d="M8 6h8"/>',
  skirmishCompass:
    '<circle cx="12" cy="12" r="8.5"/><polygon points="15.5,8.5 13.2,13.2 8.5,15.5 10.8,10.8"/>',
  waxSeal:
    '<path d="M12 3.5l2.2 1.4 2.6-.3 1 2.4 2.4 1-.3 2.6L21 12l-1.1 2.4.3 2.6-2.4 1-1 2.4-2.6-.3L12 20.5l-2.2-1.4-2.6.3-1-2.4-2.4-1 .3-2.6L3 12l1.1-2.4-.3-2.6 2.4-1 1-2.4 2.6.3L12 3.5Z"/><circle cx="12" cy="12" r="4"/>',
  filmReel:
    '<rect x="3" y="5" width="18" height="14" rx="1.5"/><path d="M7 5v14M17 5v14M3 9.5h4M3 14.5h4M17 9.5h4M17 14.5h4"/><polygon points="10.5,9.5 14.8,12 10.5,14.5"/>',
  logScroll:
    '<path d="M6 4.5h11a2.5 2.5 0 0 1 2.5 2.5v10.5a2 2 0 0 1-2 2H6.5a2 2 0 0 1-2-2V6.5a2 2 0 0 1 1.5-2Z"/><path d="M8.5 9h7M8.5 12.5h7M8.5 16h4.5"/>',
  arrowLeft:
    '<path d="M15 6l-6 6 6 6"/>',
  arrowRight:
    '<path d="M9 6l6 6-6 6"/>',
  closeX:
    '<path d="M6 6l12 12M18 6l-12 12"/>',
  play:
    '<polygon points="7.5,5.5 18.5,12 7.5,18.5"/>',
  fastForward:
    '<polygon points="4.5,6.5 12,12 4.5,17.5"/><polygon points="12.5,6.5 20,12 12.5,17.5"/>',
  shield:
    '<path d="M12 3.5l7 2.8v5.5c0 4.6-3 7.8-7 9.2-4-1.4-7-4.6-7-9.2V6.3l7-2.8Z"/>',
  eyeDeconstruct:
    '<path d="M2.5 12s3.8-6 9.5-6 9.5 6 9.5 6-3.8 6-9.5 6-9.5-6-9.5-6Z"/><circle cx="12" cy="12" r="3"/><path d="M12 7v2M12 15v2M7 12h2M15 12h2"/>',
  flame:
    '<path d="M12.5 3.5c.8 3.2-1.8 4.8-1.8 7.5 0 1.4 1 2.5 2.3 2.5 1.5 0 2.6-1.4 2.4-3.3 2.1 1.7 3.1 4 3.1 6.3A6.5 6.5 0 0 1 5.5 16.5c0-4.2 3.2-7.5 7-13Z"/>',
  checkMark:
    '<path d="M5 12.5l4.5 4.5L19.5 7"/>',
  refresh:
    '<path d="M19.5 12a7.5 7.5 0 1 1-2.2-5.3L19.5 9"/><path d="M19.5 4.5V9H15"/>',
};

export function renderIcon(name: IconName, size = 16, extraClass = ''): string {
  const cls = extraClass ? ' class="' + extraClass + '"' : '';
  return (
    '<svg' +
    cls +
    ' width="' +
    String(size) +
    '" height="' +
    String(size) +
    '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    ICON_PATHS[name] +
    '</svg>'
  );
}
