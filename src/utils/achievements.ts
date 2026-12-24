import { SUN_PRESETS, SunPreset } from '../types/puzzle';

export type AchievementId =
  | 'first-permit'
  | 'three-star-par'
  | 'shade-engineer'
  | 'ditch-tactician'
  | 'pure-architect'
  | 'solar-shift-master'
  | 'core-cantilever'
  | 'daily-devotee'
  | 'streak-builder'
  | 'skyline-legend'
  | 'light-tunnel-master';

export interface AchievementDef {
  id: AchievementId;
  title: string;
  description: string;
  category: 'campaign' | 'mastery' | 'daily';
}

export const ACHIEVEMENTS: AchievementDef[] = [
  {
    id: 'first-permit',
    title: 'First Permit Approved',
    description: 'Clear your first Right-to-Light architectural puzzle.',
    category: 'campaign',
  },
  {
    id: 'three-star-par',
    title: 'Under Par Perfectionist',
    description: 'Earn a 3-star efficiency rating on any level.',
    category: 'mastery',
  },
  {
    id: 'shade-engineer',
    title: 'Thermal Shade Engineer',
    description: 'Cool every Cool-Blue Shade-Seeker balcony and clear the site.',
    category: 'campaign',
  },
  {
    id: 'ditch-tactician',
    title: 'Calculated Compromise',
    description: 'Strategically use a Ditch-a-Balcony permit to fit a tight tower.',
    category: 'mastery',
  },
  {
    id: 'pure-architect',
    title: 'Pure Architect',
    description: 'Solve any level without using Undo or Blueprint Hints.',
    category: 'mastery',
  },
  {
    id: 'solar-shift-master',
    title: 'Diagonal Sun Navigator',
    description: 'Clear a Morning East or Golden Afternoon West solar shift level.',
    category: 'campaign',
  },
  {
    id: 'core-cantilever',
    title: 'Core Cantilever',
    description: 'Build around an Anchored Concrete Core and certify the lot.',
    category: 'campaign',
  },
  {
    id: 'daily-devotee',
    title: 'Daily Drafter',
    description: 'Complete a seeded Daily Architect Challenge.',
    category: 'daily',
  },
  {
    id: 'streak-builder',
    title: '3-Day Site Streak',
    description: 'Maintain a 3-day consecutive Daily Architect Challenge streak.',
    category: 'daily',
  },
  {
    id: 'skyline-legend',
    title: 'Skyline Legend',
    description: 'Accumulate 30 or more campaign stars across the skyline.',
    category: 'mastery',
  },
  {
    id: 'light-tunnel-master',
    title: 'Sky-Bridge Architect',
    description: 'Route sunlight straight through a hollow Blank Block into a neighbor balcony.',
    category: 'mastery',
  },
];

const ACHIEVEMENTS_STORAGE_KEY = 'prismgrid_achievements_v1';

export function loadUnlockedAchievements(): AchievementId[] {
  if (typeof window === 'undefined') return [];
  try {
    const raw = window.localStorage.getItem(ACHIEVEMENTS_STORAGE_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw) as unknown;
    if (!Array.isArray(parsed)) return [];
    const validIds = new Set<string>(ACHIEVEMENTS.map((a) => a.id));
    return parsed.filter((id): id is AchievementId => typeof id === 'string' && validIds.has(id));
  } catch {
    return [];
  }
}

export interface AchievementEvalContext {
  earnedStars: 1 | 2 | 3;
  usedUndo: boolean;
  usedHint: boolean;
  shadedRegularCount: number;
  maxAllowedShaded: number;
  shadeSeekerCount: number;
  sunPreset: SunPreset;
  hasLockedCore: boolean;
  isDailyMode: boolean;
  dailyStreak: number;
  totalCampaignStars: number;
  lightTunnelCount?: number;
}

export function evaluateAndUnlockAchievements(ctx: AchievementEvalContext): {
  unlockedIds: AchievementId[];
  newlyUnlocked: AchievementDef[];
} {
  const existing = new Set<AchievementId>(loadUnlockedAchievements());
  const candidates: AchievementId[] = ['first-permit'];

  if (ctx.earnedStars === 3) candidates.push('three-star-par');
  if (ctx.shadeSeekerCount > 0) candidates.push('shade-engineer');
  if (ctx.maxAllowedShaded > 0 && ctx.shadedRegularCount > 0) {
    candidates.push('ditch-tactician');
  }
  if (!ctx.usedUndo && !ctx.usedHint) candidates.push('pure-architect');
  if (ctx.sunPreset !== 'noon') candidates.push('solar-shift-master');
  if (ctx.hasLockedCore) candidates.push('core-cantilever');
  if (ctx.isDailyMode) candidates.push('daily-devotee');
  if (ctx.dailyStreak >= 3) candidates.push('streak-builder');
  if (ctx.totalCampaignStars >= 30) candidates.push('skyline-legend');
  if ((ctx.lightTunnelCount ?? 0) > 0) candidates.push('light-tunnel-master');

  const newlyUnlocked: AchievementDef[] = [];
  for (const id of candidates) {
    if (!existing.has(id)) {
      existing.add(id);
      const def = ACHIEVEMENTS.find((a) => a.id === id);
      if (def) newlyUnlocked.push(def);
    }
  }

  const unlockedIds = Array.from(existing);
  if (newlyUnlocked.length > 0 && typeof window !== 'undefined') {
    try {
      window.localStorage.setItem(ACHIEVEMENTS_STORAGE_KEY, JSON.stringify(unlockedIds));
    } catch {
      // Ignore localStorage quota errors
    }
  }

  return { unlockedIds, newlyUnlocked };
}

export interface ShareScorecardContext {
  isDailyMode: boolean;
  dailyDateLabel?: string;
  levelNumber: string;
  levelTitle: string;
  earnedStars: 1 | 2 | 3;
  movesCount: number;
  parMoves: number;
  maxHeight: number;
  sunPreset: SunPreset;
  happyBalconies: number;
  totalBalconies: number;
  dailyStreak: number;
  rankTitle: string;
}

export function buildShareScorecardText(ctx: ShareScorecardContext): string {
  const starBar = '★'.repeat(ctx.earnedStars) + '☆'.repeat(3 - ctx.earnedStars);
  const cleanTitle = ctx.levelTitle.replace(/^\d+\.\s*/, '').replace(/^Daily:\s*/, '');
  const header = ctx.isDailyMode
    ? `PrismGrid 3D — Daily Architect (${ctx.dailyDateLabel ?? 'Today'})`
    : `PrismGrid 3D — Level ${ctx.levelNumber}: ${cleanTitle}`;
  const sunLabel = SUN_PRESETS[ctx.sunPreset].shortLabel;
  const lines = [
    header,
    `Rating: ${starBar} | Moves: ${ctx.movesCount}/${ctx.parMoves} Par`,
    `Site: ${ctx.maxHeight}F Cap | ${sunLabel} | ${ctx.happyBalconies}/${ctx.totalBalconies} Balconies Happy`,
  ];
  if (ctx.isDailyMode && ctx.dailyStreak > 0) {
    lines.push(`Streak: ${ctx.dailyStreak}d | Rank: ${ctx.rankTitle}`);
  } else {
    lines.push(`Rank: ${ctx.rankTitle}`);
  }
  return lines.join('\n');
}
