export interface LevelProgressRecord {
  bestStars: 1 | 2 | 3;
  bestMoves: number;
  completedAt: number;
}

export type LevelProgressMap = Record<string, LevelProgressRecord>;

export interface DailyChallengeProgress {
  completedDates: string[];
  bestStarsByDate: Record<string, 1 | 2 | 3>;
  bestMovesByDate: Record<string, number>;
  currentStreak: number;
  bestStreak: number;
}

export interface ArchitectRank {
  title: string;
  tier: number;
  nextTitle: string | null;
  starsToNext: number;
}

const STORAGE_KEY = 'prismgrid_level_progress_v1';
const DAILY_STORAGE_KEY = 'prismgrid_daily_progress_v1';

export function loadLevelProgress(): LevelProgressMap {
  if (typeof window === 'undefined') return {};
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return {};
    const parsed = JSON.parse(raw) as unknown;
    if (!parsed || typeof parsed !== 'object') return {};
    return parsed as LevelProgressMap;
  } catch {
    return {};
  }
}

export function saveLevelCompletion(
  levelId: string,
  stars: 1 | 2 | 3,
  movesCount: number
): LevelProgressMap {
  const current = loadLevelProgress();
  const existing = current[levelId];
  const updated: LevelProgressMap = {
    ...current,
    [levelId]: {
      bestStars: existing
        ? (Math.max(existing.bestStars, stars) as 1 | 2 | 3)
        : stars,
      bestMoves: existing
        ? Math.min(existing.bestMoves, movesCount)
        : movesCount,
      completedAt: Date.now(),
    },
  };

  if (typeof window !== 'undefined') {
    try {
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(updated));
    } catch {
      // Ignore storage quota errors
    }
  }
  return updated;
}

export function calculateStarRating(
  movesCount: number,
  parMoves: number,
  shadedRegularCount: number,
  maxAllowedShaded: number
): 1 | 2 | 3 {
  const withinPar = movesCount <= parMoves;
  const withinTwoStar = movesCount <= parMoves + 5;
  const zeroUnnecessaryComplaints =
    maxAllowedShaded === 0
      ? shadedRegularCount === 0
      : shadedRegularCount <= maxAllowedShaded;

  if (withinPar && zeroUnnecessaryComplaints) {
    return 3;
  }
  if (withinTwoStar) {
    return 2;
  }
  return 1;
}

export function getTotalEarnedStars(progress: LevelProgressMap): number {
  return Object.values(progress).reduce((sum, rec) => sum + (rec?.bestStars ?? 0), 0);
}

function parseDateKeyToUtcDays(dateKey: string): number {
  const [y, m, d] = dateKey.split('-').map(Number);
  if (!y || !m || !d) return 0;
  return Math.floor(Date.UTC(y, m - 1, d) / 86400000);
}

function computeStreaks(completedDates: string[], todayKey: string): {
  currentStreak: number;
  bestStreak: number;
} {
  if (completedDates.length === 0) {
    return { currentStreak: 0, bestStreak: 0 };
  }
  const uniqueDays = Array.from(
    new Set(completedDates.map(parseDateKeyToUtcDays).filter((n) => n > 0))
  ).sort((a, b) => a - b);

  let bestStreak = 0;
  let run = 0;
  for (let i = 0; i < uniqueDays.length; i++) {
    if (i === 0 || uniqueDays[i] === uniqueDays[i - 1] + 1) {
      run++;
    } else {
      run = 1;
    }
    if (run > bestStreak) bestStreak = run;
  }

  const todayNum = parseDateKeyToUtcDays(todayKey);
  const lastDay = uniqueDays[uniqueDays.length - 1];
  let currentStreak = 0;
  if (lastDay === todayNum || lastDay === todayNum - 1) {
    currentStreak = 1;
    for (let i = uniqueDays.length - 2; i >= 0; i--) {
      if (uniqueDays[i] === uniqueDays[i + 1] - 1) {
        currentStreak++;
      } else {
        break;
      }
    }
  }

  return { currentStreak, bestStreak };
}

export function loadDailyProgress(todayKey?: string): DailyChallengeProgress {
  const empty: DailyChallengeProgress = {
    completedDates: [],
    bestStarsByDate: {},
    bestMovesByDate: {},
    currentStreak: 0,
    bestStreak: 0,
  };
  if (typeof window === 'undefined') return empty;
  try {
    const raw = window.localStorage.getItem(DAILY_STORAGE_KEY);
    if (!raw) return empty;
    const parsed = JSON.parse(raw) as Partial<DailyChallengeProgress>;
    const completedDates = Array.isArray(parsed.completedDates)
      ? parsed.completedDates
      : [];
    const fallbackToday =
      todayKey ??
      (() => {
        const now = new Date();
        return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
      })();
    const streaks = computeStreaks(completedDates, fallbackToday);
    return {
      completedDates,
      bestStarsByDate: parsed.bestStarsByDate ?? {},
      bestMovesByDate: parsed.bestMovesByDate ?? {},
      currentStreak: streaks.currentStreak,
      bestStreak: Math.max(parsed.bestStreak ?? 0, streaks.bestStreak),
    };
  } catch {
    return empty;
  }
}

export function saveDailyCompletion(
  dateKey: string,
  stars: 1 | 2 | 3,
  movesCount: number
): DailyChallengeProgress {
  const current = loadDailyProgress(dateKey);
  const dateSet = new Set(current.completedDates);
  dateSet.add(dateKey);
  const completedDates = Array.from(dateSet).sort();

  const prevStars = current.bestStarsByDate[dateKey];
  const prevMoves = current.bestMovesByDate[dateKey];
  const bestStarsByDate: Record<string, 1 | 2 | 3> = {
    ...current.bestStarsByDate,
    [dateKey]: prevStars ? (Math.max(prevStars, stars) as 1 | 2 | 3) : stars,
  };
  const bestMovesByDate: Record<string, number> = {
    ...current.bestMovesByDate,
    [dateKey]: prevMoves !== undefined ? Math.min(prevMoves, movesCount) : movesCount,
  };

  const streaks = computeStreaks(completedDates, dateKey);
  const updated: DailyChallengeProgress = {
    completedDates,
    bestStarsByDate,
    bestMovesByDate,
    currentStreak: streaks.currentStreak,
    bestStreak: Math.max(current.bestStreak, streaks.bestStreak),
  };

  if (typeof window !== 'undefined') {
    try {
      window.localStorage.setItem(DAILY_STORAGE_KEY, JSON.stringify(updated));
    } catch {
      // Ignore storage quota errors
    }
  }
  return updated;
}

const ARCHITECT_RANKS = [
  { minStars: 0, title: 'Junior Drafter' },
  { minStars: 10, title: 'Site Engineer' },
  { minStars: 24, title: 'Urban Planner' },
  { minStars: 40, title: 'Lead Architect' },
  { minStars: 54, title: 'Skyline Grandmaster' },
];

export function getArchitectRank(
  campaignStars: number,
  dailyCompletedCount: number
): ArchitectRank {
  const effectiveScore = campaignStars + dailyCompletedCount * 2;
  let tier = 0;
  for (let i = 0; i < ARCHITECT_RANKS.length; i++) {
    if (effectiveScore >= ARCHITECT_RANKS[i].minStars) {
      tier = i;
    }
  }
  const next = ARCHITECT_RANKS[tier + 1] ?? null;
  return {
    title: ARCHITECT_RANKS[tier].title,
    tier: tier + 1,
    nextTitle: next ? next.title : null,
    starsToNext: next ? Math.max(0, next.minStars - effectiveScore) : 0,
  };
}
