import {
  GRID_Z_MAX,
  GRID_Z_MIN,
  PUZZLE_LEVELS,
  PuzzleLevel,
  STAGING_Z_MIN,
  SunPreset,
  assignBalconyRolesForSun,
  deriveBlocksFromPieces,
  doesShapeBlockSun,
  getSunPosition,
  isBalconyShadedByBlocks,
} from '../types/puzzle';

/**
 * Returns local calendar date key as YYYY-MM-DD for deterministic Daily Challenges.
 */
export function getTodayDateKey(date: Date = new Date()): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function formatDailyDateLabel(dateKey: string): string {
  const parts = dateKey.split('-').map(Number);
  if (parts.length !== 3 || parts.some((n) => Number.isNaN(n))) return dateKey;
  const dt = new Date(parts[0], parts[1] - 1, parts[2]);
  return dt.toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
  });
}

function hashDateSeed(dateKey: string): number {
  let h = 2166136261;
  for (let i = 0; i < dateKey.length; i++) {
    h ^= dateKey.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

function createSeededRng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const DAILY_SUN_POOL: SunPreset[] = ['morning', 'afternoon', 'morning', 'afternoon', 'noon'];

/**
 * Deterministically builds today's Daily Architect Challenge:
 * - Picks a curated mid-to-advanced level site from the 20-level campaign
 * - Assigns a daily Solar Shift (Morning East, Golden West, or Noon South)
 * - Generates fresh, guaranteed-targetable Gold VIP & Cool-Blue Shade-Seeker balcony roles
 * - Sets a tight Zoning Cap, optional Ditch-a-Balcony permit, and optional safe Anchored Core
 */
export function getDailyChallengeLevel(dateKey: string = getTodayDateKey()): PuzzleLevel {
  const seed = hashDateSeed(`prismgrid-daily-${dateKey}`);
  const rng = createSeededRng(seed);

  // Choose from Levels 04..19 (indexes 3..18) for rich architectural variety
  const baseIdx = 3 + Math.floor(rng() * 16);
  const base = PUZZLE_LEVELS[baseIdx] ?? PUZZLE_LEVELS[4];

  const sunPreset = DAILY_SUN_POOL[Math.floor(rng() * DAILY_SUN_POOL.length)];
  const sunPosition = getSunPosition(sunPreset);

  const maxHeight = base.maxHeight ?? 5;
  const maxAllowedShaded = rng() < 0.55 ? 1 : 0;
  const shadeSeekerCount = rng() < 0.5 ? 2 : 1;
  const vipCount = Math.min(5, Math.max(3, Math.floor(base.windowCoordinates.length * 0.28)));
  const seedOffset = 1 + Math.floor(rng() * 11);

  const { vipBalconies, shadeSeekerBalconies } = assignBalconyRolesForSun(
    base.windowCoordinates,
    base.allowedFloorCells,
    maxHeight,
    maxAllowedShaded,
    vipCount,
    shadeSeekerCount,
    sunPosition,
    seedOffset
  );

  const allowedSet = new Set(base.allowedFloorCells.map(([fx, fz]) => `${fx},${fz}`));
  const vipKeySet = new Set(vipBalconies.map(([vx, vy]) => `${vx}-${vy}`));
  const shadeKeySet = new Set(shadeSeekerBalconies.map(([sx, sy]) => `${sx}-${sy}`));

  // Strip any inherited lock from base level and optionally anchor 1 verified-safe central ground core
  const cleanPieces = base.pieces.map((p) => ({
    ...p,
    id: `daily-${dateKey}-${p.id}`,
    isLocked: false,
    name: p.isLocked ? 'Structural Tower Module (1×1×1)' : p.name,
  }));

  let lockedId: string | null = null;
  if (rng() < 0.6) {
    const safeCores = cleanPieces.filter((p) => {
      if (!doesShapeBlockSun(p.shape)) return false;
      if (p.initialPosition[1] !== 0) return false;
      if (
        p.initialPosition[2] < GRID_Z_MIN ||
        p.initialPosition[2] + p.dims[2] - 1 > GRID_Z_MAX
      ) {
        return false;
      }
      if (p.initialPosition[1] + p.dims[1] > maxHeight) return false;
      for (let dx = 0; dx < p.dims[0]; dx++) {
        for (let dz = 0; dz < p.dims[2]; dz++) {
          if (!allowedSet.has(`${p.initialPosition[0] + dx},${p.initialPosition[2] + dz}`)) {
            return false;
          }
        }
      }
      const probeBlocks = deriveBlocksFromPieces([
        { ...p, position: p.initialPosition },
      ]);
      for (const [wx, wy] of base.windowCoordinates) {
        const key = `${wx}-${wy}`;
        if (isBalconyShadedByBlocks(wx, wy, probeBlocks, sunPosition)) {
          if (vipKeySet.has(key) || !shadeKeySet.has(key)) return false;
        }
      }
      return true;
    });

    if (safeCores.length > 0) {
      safeCores.sort((a, b) => a.dims[0] * a.dims[2] - b.dims[0] * b.dims[2]);
      lockedId = safeCores[0].id;
    }
  }

  const finalPieces = cleanPieces.map((p) =>
    p.id === lockedId
      ? {
          ...p,
          name: 'Anchored Concrete Core (Fixed)',
          accentColor: '#94a3b8',
          isLocked: true,
        }
      : p
  );

  const movablePieces = finalPieces.filter((p) => !p.isLocked);
  const stagingCount = movablePieces.filter((p) => p.initialPosition[2] >= STAGING_Z_MIN).length;
  const centralMovable = movablePieces.length - stagingCount;
  const parMoves =
    stagingCount + Math.ceil(centralMovable * 0.75) + 4 + (shadeSeekerBalconies.length > 0 ? 1 : 0);
  const maxMoves = parMoves + 11;

  const baseCleanTitle = base.title.replace(/^\d+\.\s*/, '');

  return {
    ...base,
    id: `daily-${dateKey}`,
    number: 'DAILY',
    title: `Daily: ${baseCleanTitle}`,
    subtitle: `Daily Architect Challenge (${formatDailyDateLabel(dateKey)})`,
    maxHeight,
    maxAllowedShaded,
    vipBalconies,
    shadeSeekerBalconies,
    sunPreset,
    parMoves,
    maxMoves,
    isDailyChallenge: true,
    dailyDateKey: dateKey,
    pieces: finalPieces,
  };
}
