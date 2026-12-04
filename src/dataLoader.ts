import type {
  CharacterProfile,
  CharactersRoster,
  GameDataBundle,
  LedgerCard,
  LedgerCardsFile,
  ManifestNode,
  StoryNodeScript,
  TacticalStageScript,
  VolumeManifest,
  VolumeRecord,
  WorldSSOTLedger,
} from './types';

function normalizeUrlSegment(seg: string): string {
  let out = seg.trim();
  while (out.startsWith('/')) {
    out = out.slice(1);
  }
  while (out.endsWith('/')) {
    out = out.slice(0, -1);
  }
  return out;
}

function buildDataUrl(relativePath: string): string {
  return '/data/' + normalizeUrlSegment(relativePath);
}

async function fetchJsonOptional<T>(relativePath: string): Promise<T | null> {
  const url = buildDataUrl(relativePath);
  try {
    const res = await fetch(url, { cache: 'no-cache' });
    if (!res.ok) {
      return null;
    }
    const contentType = res.headers.get('content-type') || '';
    const text = await res.text();
    const trimmed = text.trim();
    if (!trimmed || trimmed.startsWith('<')) {
      return null;
    }
    if (!contentType.includes('json') && !trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      return null;
    }
    return JSON.parse(trimmed) as T;
  } catch {
    return null;
  }
}

async function fetchJsonRequired<T>(relativePath: string): Promise<T> {
  const url = buildDataUrl(relativePath);
  const res = await fetch(url, { cache: 'no-cache' });
  if (!res.ok) {
    throw new Error('数据加载失败 (' + String(res.status) + '): ' + url);
  }
  const text = await res.text();
  try {
    return JSON.parse(text) as T;
  } catch (err) {
    throw new Error('JSON 解析失败: ' + url + ' -> ' + String(err));
  }
}

function normalizeCharacter(raw: Record<string, unknown>, volumeNo: number): CharacterProfile {
  const charId = String(raw.char_id || raw.id || '');
  const nameZh = String(raw.name_zh || raw.name || charId);
  const nameEn = String(raw.name_en || raw.name || charId);
  const erosionRaw =
    typeof raw.initial_silver_erosion_pct === 'number'
      ? raw.initial_silver_erosion_pct
      : typeof raw.initial_silver_erosion === 'number'
        ? raw.initial_silver_erosion
        : 0;

  const weaponsRaw = Array.isArray(raw.weapons_and_gear)
    ? raw.weapons_and_gear
    : Array.isArray(raw.signature_weapons)
      ? raw.signature_weapons
      : [];

  const visualAnchors =
    (raw.visual_anchors_anti_lookalike as CharacterProfile['visual_anchors_anti_lookalike']) ||
    (raw.visual_anchors as CharacterProfile['visual_anchors_anti_lookalike']) ||
    undefined;

  let exclusiveAbility: string | undefined;
  if (typeof raw.exclusive_ability === 'string') {
    exclusiveAbility = raw.exclusive_ability;
  } else if (raw.exclusive_ability && typeof raw.exclusive_ability === 'object') {
    const ab = raw.exclusive_ability as Record<string, unknown>;
    const abName = String(ab.name_zh || ab.name || '');
    const abDesc = String(ab.effect_desc || ab.effect || '');
    exclusiveAbility = abName && abDesc ? '【' + abName + '】' + abDesc : abName || abDesc;
  }

  return {
    char_id: charId,
    name_zh: nameZh,
    name_en: nameEn,
    age_vol1: typeof raw.age_vol1 === 'number' ? raw.age_vol1 : undefined,
    age:
      typeof raw.age === 'number'
        ? raw.age
        : typeof raw.age_vol2 === 'number'
          ? raw.age_vol2
          : undefined,
    role_vol1: typeof raw.role_vol1 === 'string' ? raw.role_vol1 : undefined,
    role:
      typeof raw.role === 'string'
        ? raw.role
        : typeof raw.role_vol2 === 'string'
          ? raw.role_vol2
          : undefined,
    faction: typeof raw.faction === 'string' ? raw.faction : undefined,
    silver_seal_tier: String(raw.silver_seal_tier || '无超凡'),
    initial_silver_erosion_pct: erosionRaw,
    erosion_notes: typeof raw.erosion_notes === 'string' ? raw.erosion_notes : undefined,
    weapons_and_gear: weaponsRaw.map((w) => String(w)),
    exclusive_ability: exclusiveAbility,
    visual_anchors_anti_lookalike: visualAnchors,
    flux_veo_prompt_prefix_en: String(raw.flux_veo_prompt_prefix_en || ''),
    voice_and_speech_pattern:
      typeof raw.voice_and_speech_pattern === 'string'
        ? raw.voice_and_speech_pattern
        : undefined,
    volume_no: volumeNo,
  };
}

function normalizeCharactersRoster(
  rawRoster: Record<string, unknown> | null,
  volumeNo: number
): CharacterProfile[] {
  if (!rawRoster || !Array.isArray(rawRoster.characters)) {
    return [];
  }
  const out: CharacterProfile[] = [];
  for (const item of rawRoster.characters) {
    if (item && typeof item === 'object') {
      out.push(normalizeCharacter(item as Record<string, unknown>, volumeNo));
    }
  }
  return out;
}

function normalizeCards(cardsFile: LedgerCardsFile | null, volumeNo: number): LedgerCard[] {
  if (!cardsFile || !Array.isArray(cardsFile.cards)) {
    return [];
  }
  return cardsFile.cards.map((card) => ({
    ...card,
    volume_no: volumeNo,
  }));
}

export async function loadBundle(): Promise<GameDataBundle> {
  const [ssot, rosterV1Raw, vol1Manifest, cardsV1, rosterV2Raw, vol2Manifest, cardsV2] =
    await Promise.all([
      fetchJsonRequired<WorldSSOTLedger>('ssot/world_ssot_ledger.json'),
      fetchJsonRequired<Record<string, unknown>>('ssot/characters_roster_v1.json'),
      fetchJsonRequired<VolumeManifest>('vol01_grey_tower/volume_01_manifest.json'),
      fetchJsonRequired<LedgerCardsFile>('vol01_grey_tower/ledger_cards_v1.json'),
      fetchJsonOptional<Record<string, unknown>>('ssot/characters_roster_v2.json'),
      fetchJsonOptional<VolumeManifest>('vol02_black_sail/volume_02_manifest.json'),
      fetchJsonOptional<LedgerCardsFile>('vol02_black_sail/ledger_cards_v2.json'),
    ]);

  const charactersVol1 = normalizeCharactersRoster(rosterV1Raw, 1);
  const charactersVol2 = normalizeCharactersRoster(rosterV2Raw, 2);

  const characterById: Record<string, CharacterProfile> = {};
  const mergedCharacters: CharacterProfile[] = [];

  for (const c of charactersVol1) {
    characterById[c.char_id] = c;
    mergedCharacters.push(c);
  }
  for (const c2 of charactersVol2) {
    if (!characterById[c2.char_id]) {
      characterById[c2.char_id] = c2;
      mergedCharacters.push(c2);
    } else {
      const existing = characterById[c2.char_id];
      const merged: CharacterProfile = {
        ...existing,
        role: c2.role || existing.role,
        erosion_notes: c2.erosion_notes || existing.erosion_notes,
        weapons_and_gear:
          existing.weapons_and_gear.length >= c2.weapons_and_gear.length
            ? existing.weapons_and_gear
            : c2.weapons_and_gear,
      };
      characterById[c2.char_id] = merged;
      const idx = mergedCharacters.findIndex((item) => item.char_id === c2.char_id);
      if (idx >= 0) {
        mergedCharacters[idx] = merged;
      }
    }
  }

  const volumes: VolumeRecord[] = [
    {
      volumeNo: 1,
      volumeDir: 'vol01_grey_tower',
      manifest: vol1Manifest,
    },
  ];
  if (vol2Manifest) {
    volumes.push({
      volumeNo: 2,
      volumeDir: 'vol02_black_sail',
      manifest: vol2Manifest,
    });
  }

  const normalizedV1Cards = normalizeCards(cardsV1, 1);
  const normalizedV2Cards = normalizeCards(cardsV2, 2);
  const allCards: LedgerCard[] = [...normalizedV1Cards, ...normalizedV2Cards];

  const cardById: Record<string, LedgerCard> = {};
  for (const card of allCards) {
    cardById[card.card_id] = card;
  }

  return {
    ssot,
    characters: mergedCharacters,
    charactersVol1,
    charactersVol2,
    characterById,
    volumes,
    vol1Manifest,
    vol2Manifest,
    allCards,
    cardById,
  };
}

export async function loadStoryNode(
  volumeDir: string,
  filePath: string
): Promise<StoryNodeScript> {
  const cleanDir = normalizeUrlSegment(volumeDir);
  const cleanPath = normalizeUrlSegment(filePath);
  return fetchJsonRequired<StoryNodeScript>(cleanDir + '/' + cleanPath);
}

export async function loadTacticalStage(
  volumeDir: string,
  filePath: string
): Promise<TacticalStageScript> {
  const cleanDir = normalizeUrlSegment(volumeDir);
  const cleanPath = normalizeUrlSegment(filePath);
  return fetchJsonRequired<TacticalStageScript>(cleanDir + '/' + cleanPath);
}

export function resolveNodeInManifest(
  manifest: VolumeManifest,
  nodeOrAliasId: string
): ManifestNode | null {
  for (const node of manifest.nodes) {
    if (node.node_id === nodeOrAliasId || node.alias_id === nodeOrAliasId) {
      return node;
    }
  }
  return null;
}

export function resolveNodeFilePath(
  manifest: VolumeManifest,
  node: ManifestNode
): string | null {
  if (node.file_path && node.file_path.trim().length > 0) {
    return node.file_path;
  }
  if (manifest.file_mapping && manifest.file_mapping[node.node_id]) {
    return manifest.file_mapping[node.node_id];
  }
  if (node.node_id === 'Skirmish-01' || node.alias_id === 'vol02_prelude_skirmish') {
    return 'tactical_stages/Skirmish-01_storm_sea_escort.json';
  }
  if (node.node_id === 'Skirmish-02') {
    return 'tactical_stages/Skirmish-02_north_rail_escort.json';
  }
  return null;
}

export function findNodeAcrossVolumes(
  bundle: GameDataBundle,
  nodeOrAliasId: string
): { volume: VolumeRecord; node: ManifestNode; filePath: string | null } | null {
  for (const volume of bundle.volumes) {
    const node = resolveNodeInManifest(volume.manifest, nodeOrAliasId);
    if (node) {
      return {
        volume,
        node,
        filePath: resolveNodeFilePath(volume.manifest, node),
      };
    }
  }
  return null;
}

export type { CharactersRoster };
