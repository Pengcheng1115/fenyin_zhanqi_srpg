/**
 * 《焚银》战棋 SRPG 核心数据模型与运行时状态类型定义
 * 严格对齐 data/ssot/*.json、data/vol01_grey_tower/* 与 data/vol02_black_sail/*
 */

export interface CurrencyExchangeRates {
  gold_crown_to_silver_mark: number;
  silver_mark_to_copper_pence: number;
  gold_crown_to_copper_pence: number;
  formula_text: string;
}

export interface SilverWeightStandard {
  pure_silver_grams_per_mark: number;
  silver_marks_per_metric_ton: number;
  formula_text: string;
}

export interface SilverErosionThreshold {
  pct: number;
  label: string;
  effect: string;
}

export interface WorldSSOTLedger {
  schema_version: string;
  project_title: string;
  source_basis?: string[];
  story_span: {
    opening_date: string;
    vol01_span: string;
    full_story_span: string;
    total_chapters: number;
    total_volumes: number;
  };
  currency_and_silver_standard: {
    exchange_rates: CurrencyExchangeRates;
    silver_weight_standard: SilverWeightStandard;
    baseline_prices_and_wages_vol01: Record<string, number | number[] | string>;
  };
  canonical_macro_ledger_and_overrides: {
    continent_total_silver_tons: number;
    continent_total_silver_marks: number;
    twelve_binding_towers_silver_need_tons: number;
    twelve_binding_towers_silver_need_marks: number;
    soren_cathedral_virgin_statue_height_chi: number;
    soren_cathedral_virgin_statue_silver_tons: number;
    soren_cathedral_virgin_statue_silver_marks: number;
    holy_see_annual_revenue_silver_marks: number;
    northern_secret_office_annual_deficit_silver_marks: number;
    south_nine_duchies_population: number;
    south_empire_population_ch32_exact: number;
    northern_five_cities_population: number;
    soren_city_population: number;
    sigh_wall_length_km: number;
    sigh_wall_height_meters: number;
    leon_duchy_annual_defense_rebate_silver_marks: number;
    northern_12th_legion_hero_pension: {
      knight_count: number;
      months_audited: number;
      monthly_pension_silver_marks: number;
      pension_per_knight_24m_silver_marks: number;
      burial_allowance_per_knight_silver_marks: number;
      total_per_knight_silver_marks: number;
      total_37_knights_silver_marks: number;
      split_inner_vault_80pct: number;
      split_outer_grey_vulture_20pct: number;
      ordinary_auxiliary_count: number;
      ordinary_auxiliary_lump_sum_silver_marks: number;
      ordinary_auxiliary_total_silver_marks: number;
      marta_override_note?: string;
    };
    [key: string]: unknown;
  };
  vol01_three_tier_cashflow: {
    tier_1_apprentice_copper_ledger: Array<{
      chapter: number | string;
      event: string;
      delta_copper: number;
      balance_copper: number;
      notes?: string;
    }>;
    tier_2_roland_gold_and_travel_silver: Array<{
      chapter: number | string;
      event: string;
      gold_crowns: number;
      silver_marks: number;
      equivalent_silver_marks: number;
      notes?: string;
    }>;
    tier_3_cathedral_244200_black_ledger: {
      item_1_northern_winter_pay_arrears: { amount_silver_marks: number; description: string };
      item_2_grey_vulture_and_subsidy_embezzlement: { amount_silver_marks: number; description: string };
      item_3_south_tribute_medici_laundering: { amount_silver_marks: number; description: string };
      total_black_ledger_silver_marks: number;
      verification_formula: string;
    };
  };
  supernatural_system_silver_seal: {
    power_ceiling_rule: string;
    four_tiers: Array<{
      tier: number;
      title: string;
      physical_multiplier: string;
      traits: string;
    }>;
    silver_erosion_curve: {
      irreversible: boolean;
      routine_use_gain_pct: number;
      boundary_break_gain_pct_range: [number, number];
      thresholds: SilverErosionThreshold[];
    };
    roland_reverse_silver_marrow: {
      erosion_lock_pct: number;
      max_combat_tier: number;
      progression: Array<{
        tier: number;
        stage: string;
        abilities: string;
      }>;
    };
  };
  historical_and_cross_vol_anchors: {
    timeline_milestones: Array<{ year: number; event: string }>;
  };
}

export interface CharacterVisualAnchors {
  height_build?: string;
  hair?: string;
  eyes?: string;
  face_marks?: string;
  outfit?: string;
  signature_props?: string;
  [key: string]: unknown;
}

export interface CharacterProfile {
  char_id: string;
  name_zh: string;
  name_en: string;
  age_vol1?: number;
  age?: number;
  role_vol1?: string;
  role?: string;
  faction?: string;
  silver_seal_tier: string;
  initial_silver_erosion_pct: number;
  erosion_notes?: string;
  weapons_and_gear: string[];
  exclusive_ability?: string;
  visual_anchors_anti_lookalike?: CharacterVisualAnchors;
  flux_veo_prompt_prefix_en: string;
  voice_and_speech_pattern?: string;
  volume_no?: number;
}

export interface CharactersRoster {
  schema_version: string;
  roster_scope?: string;
  art_style_global_anchor_en?: string;
  characters: CharacterProfile[];
}

export type NodeType =
  | 'story_node'
  | 'tactical_stage'
  | 'workshop_intermission'
  | 'optional_skirmish';

export interface ManifestNode {
  node_id: string;
  alias_id?: string;
  node_type: NodeType;
  optional?: boolean;
  title: string;
  source_chapters: number[];
  file_path?: string;
  map_size?: [number, number];
  est_play_minutes: number;
  ledger_card_refs?: string[];
  unlocks_ledger_cards?: string[];
  workshop_actions?: string[];
  purpose?: string;
  next_node_id: string;
}

export interface VolumeManifest {
  schema_version: string;
  volume_id: string;
  volume_no: number;
  title: string;
  timeline: string;
  chapters_covered: [number, number];
  pacing_rules?: Record<string, unknown>;
  file_mapping: Record<string, string>;
  path_sequence: string[];
  nodes: ManifestNode[];
}

export interface VolumeRecord {
  volumeNo: number;
  volumeDir: string;
  manifest: VolumeManifest;
}

export interface LedgerCard {
  card_id: string;
  unlock_node: string;
  source_chapter: number;
  title: string;
  category: string;
  key_numbers: Record<string, number | string | boolean | number[]>;
  summary: string;
  forensic_conclusion: string;
  flux_card_prompt_en?: string;
  volume_no?: number;
}

export interface LedgerCardsFile {
  schema_version: string;
  volume_id: string;
  total_cards: number;
  cards: LedgerCard[];
}

export interface VeoSlot {
  slot_id: string;
  trigger_at_line?: number;
  trigger_ref?: string;
  duration_sec: number;
  format: string;
  visual_prompt_en: string;
  sfx_notes?: string;
}

export interface DialogueLine {
  line_no?: number;
  speaker_id: string;
  speaker_name: string;
  portrait_variant?: string;
  stage_cue?: string;
  sfx?: string;
  text: string;
  ui_event?: string;
}

export interface StoryNodeScript {
  schema_version: string;
  node_id: string;
  node_type: 'story_node';
  title: string;
  source_chapters: number[];
  timeline: string;
  location: string;
  est_play_minutes: number;
  next_node_id: string;
  stage_assets: {
    bg_4k_ids?: string[];
    backgrounds?: string[];
    bgm_id?: string;
    bgm_cue?: string;
    ambient_sfx?: string[];
    lighting_palette?: string;
  };
  veo_slots: VeoSlot[];
  ledger_card_refs: string[];
  state_mutations: Record<string, unknown>;
  dialogue_lines: DialogueLine[];
}

export interface TileLegendSpec {
  name: string;
  passable: boolean;
  cover_def: number;
  destructible?: boolean;
  hp?: number;
  elevation?: number;
  move_cost?: number;
  hazard?: string;
  effect?: string;
  explosion_radius?: number;
  explosion_damage?: number;
  special_zone?: string;
}

export interface SpecialZoneSpec {
  zone_id: string;
  name: string;
  coords: Array<[number, number]>;
  effect: string;
}

export type SpecialZonesInput =
  | SpecialZoneSpec[]
  | Record<string, Array<[number, number]>>;

export interface MapSpec {
  width: number;
  height: number;
  biome: string;
  ascii_rows: string[];
  legend: Record<string, TileLegendSpec>;
  special_zones?: SpecialZonesInput;
}

export interface CombatSkillSpec {
  skill_id?: string;
  id?: string;
  name: string;
  type?: string;
  cost_erosion?: number;
  cooldown_turns?: number;
  ammo?: number;
  ammo_cost?: number;
  range?: number;
  damage?: number;
  trigger_condition?: string;
  trigger_erosion_pct?: number;
  effect?: string;
  desc?: string;
}

export interface BattleUnitStats {
  hp: number;
  atk: number;
  def: number;
  mov: number;
  rng?: number;
  facing?: FacingDirection;
  shield_frontal_dr_pct?: number;
  silver_seal_tier?: number;
  post_awakening_tier?: number;
  initial_silver_erosion?: number;
  silver_erosion?: number;
  weapon?: string;
  non_combatant_observer?: boolean;
  status?: string;
  [key: string]: unknown;
}

export interface BattleUnitSpec {
  id: string;
  name: string;
  role: string;
  spawn: [number, number];
  stats: BattleUnitStats;
  skills: CombatSkillSpec[];
}

export interface MidBattleDialogueTrigger {
  trigger_id: string;
  condition: string;
  mode?: string;
  lines: DialogueLine[];
}

export interface TacticalStageScript {
  schema_version: string;
  stage_id: string;
  alias_id?: string;
  node_type: 'tactical_stage' | 'optional_skirmish';
  optional?: boolean;
  title: string;
  source_chapters: number[];
  timeline: string;
  location?: string;
  est_play_minutes: number;
  next_node_id: string;
  stage_assets?: {
    bg_4k_ids?: string[];
    backgrounds?: string[];
    bgm_id?: string;
    bgm_cue?: string;
    ambient_sfx?: string[];
  };
  map_spec: MapSpec;
  units_player: BattleUnitSpec[];
  units_enemy: BattleUnitSpec[];
  units_npc: BattleUnitSpec[];
  battle_rules: {
    phases?: number | string[];
    turn_limit: number;
    victory_conditions: string[];
    defeat_conditions: string[];
    silver_ammo_economy?: Record<string, unknown>;
  };
  map_gimmicks: Array<{
    gimmick_id?: string;
    id?: string;
    name: string;
    trigger?: string;
    tiles?: Array<[number, number]>;
    rule?: string;
    effect?: string;
  }>;
  mid_battle_dialogue: MidBattleDialogueTrigger[];
  veo_cutin_slots: VeoSlot[];
  rewards_and_mutations: {
    ledger_cards_unlocked?: string[];
    ledger_card_refs?: string[];
    cash_delta_copper?: number;
    cash_delta_silver?: number;
    cash_delta_gold?: number;
    silver_marks_loot?: number;
    seized_dirty_notes_silver?: number;
    state_mutations?: Record<string, unknown>;
    [key: string]: unknown;
  };
}

export type UnitFaction = 'player' | 'enemy' | 'npc';
export type FacingDirection = 'north' | 'south' | 'east' | 'west';
export type HitAngle = 'front' | 'flank' | 'back';

export type TileTerrainCategory =
  | 'sand'
  | 'stone'
  | 'water'
  | 'deep_water'
  | 'fire'
  | 'gear'
  | 'wall'
  | 'obstacle'
  | 'barrel'
  | 'elevated';

export interface ParsedTile {
  x: number;
  y: number;
  symbol: string;
  name: string;
  category: TileTerrainCategory;
  passable: boolean;
  coverDef: number;
  elevation: number;
  moveCost: number;
  destructible: boolean;
  hp: number;
  maxHp: number;
  destroyed: boolean;
  onFire: boolean;
  smokeTurns: number;
  explosionRadius: number;
  explosionDamage: number;
  zoneIds: string[];
}

export interface ParsedMapGrid {
  width: number;
  height: number;
  biome: string;
  tiles: ParsedTile[][];
  specialZones: SpecialZoneSpec[];
}

export interface NormalizedCombatSkill {
  skill_id: string;
  name: string;
  type: string;
  cost_erosion?: number;
  cooldown_turns?: number;
  ammo?: number;
  ammo_cost?: number;
  range?: number;
  damage?: number;
  trigger_condition?: string;
  trigger_erosion_pct?: number;
  effect: string;
}

export interface ActiveBattleUnit {
  uid: string;
  id: string;
  name: string;
  role: string;
  faction: UnitFaction;
  x: number;
  y: number;
  facing: FacingDirection;
  hp: number;
  maxHp: number;
  atk: number;
  def: number;
  mov: number;
  rng: number;
  silverSealTier: number;
  silverErosionPct: number;
  shieldFrontalDrPct: number;
  shieldBroken: boolean;
  weapon: string;
  nonCombatant: boolean;
  alive: boolean;
  hasMoved: boolean;
  hasActed: boolean;
  stunnedTurns: number;
  blindedTurns: number;
  awakened: boolean;
  cooldowns: Record<string, number>;
  ammoLeft: Record<string, number>;
  skills: NormalizedCombatSkill[];
  statusLabel: string;
}

export interface ReachableTileInfo {
  x: number;
  y: number;
  cost: number;
  parentKey: string | null;
}

export interface DamageForecast {
  damage: number;
  isCrit: boolean;
  hitAngle: HitAngle;
  ignoredShield: boolean;
  shieldShattered: boolean;
  usedSilverSlug: boolean;
  erosionDelta: number;
  notes: string[];
}

export interface CurrencyBreakdown {
  totalCoppers: number;
  goldCrowns: number;
  silverMarks: number;
  copperPence: number;
  formatted: string;
}

export interface ErosionLevelInfo {
  pct: number;
  tier: 'pure' | 'stable' | 'hardening' | 'critical' | 'dead';
  label: string;
  badgeColor: string;
  warningText: string;
}

export interface VolumeLedgerSummary {
  volumeNo: number;
  title: string;
  timeline: string;
  mainStage: string;
  metrics: Array<{
    label: string;
    value: string;
    detail: string;
    progressPct?: number;
  }>;
  squadIds: string[];
}

export interface GameDataBundle {
  ssot: WorldSSOTLedger;
  characters: CharacterProfile[];
  charactersVol1: CharacterProfile[];
  charactersVol2: CharacterProfile[];
  characterById: Record<string, CharacterProfile>;
  volumes: VolumeRecord[];
  vol1Manifest: VolumeManifest;
  vol2Manifest: VolumeManifest | null;
  allCards: LedgerCard[];
  cardById: Record<string, LedgerCard>;
}

export interface GameState {
  initialized: boolean;
  currentVolumeNo: number;
  currentNodeId: string;
  sandboxUnlockAll: boolean;
  purseCoppers: number;
  silverPiercingAmmo: number;
  blackPowderCharges: number;
  partyErosion: Record<string, number>;
  completedNodes: string[];
  unlockedCardIds: string[];
  flags: Record<string, boolean>;
  workshopLog: string[];
}

export type BattlePhase = 'player_turn' | 'enemy_turn' | 'victory' | 'defeat';

export interface BattleLogEntry {
  id: number;
  turn: number;
  kind: 'system' | 'player' | 'enemy' | 'erosion' | 'gimmick' | 'result';
  text: string;
}

export interface BattleStateSnapshot {
  stageId: string;
  title: string;
  turn: number;
  turnLimit: number;
  phase: BattlePhase;
  outcomeReason: string;
  selectedUnitUid: string | null;
  selectedSkillId: string | null;
  useSilverSlugAmmo: boolean;
  availableSilverSlugs: number;
  canUndoMove: boolean;
  reachableCount: number;
  attackableTargetUids: string[];
  attackableTileKeys: string[];
  units: ActiveBattleUnit[];
  logs: BattleLogEntry[];
  hoveredTile: {
    x: number;
    y: number;
    name: string;
    coverDef: number;
    elevation: number;
    moveCost: number;
    passable: boolean;
    onFire: boolean;
    smokeTurns: number;
    zoneNames: string[];
  } | null;
}

export interface TacticalBoardCallbacks {
  onSnapshot?: (snapshot: BattleStateSnapshot) => void;
  onMidBattleDialogue?: (trigger: MidBattleDialogueTrigger) => void;
  onVeoCutin?: (slot: VeoSlot, trigger?: MidBattleDialogueTrigger) => void;
  onBattleEnd?: (result: {
    victory: boolean;
    reason: string;
    turn: number;
    finalErosionByUnit: Record<string, number>;
    ammoSpent: number;
    unlockedCards: string[];
  }) => void;
}
