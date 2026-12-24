/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import confetti from 'canvas-confetti';
import {
  AlertTriangle,
  ArrowDown,
  ArrowLeft,
  ArrowRight,
  ArrowUp,
  Award,
  Box,
  Calendar,
  Camera,
  Check,
  CheckCircle2,
  ChevronLeft,
  ChevronRight,
  Eye,
  Flame,
  Grid,
  HelpCircle,
  Lightbulb,
  Lock,
  Palette,
  Radio,
  Rotate3d,
  RotateCcw,
  Share2,
  Star,
  Sun,
  Trophy,
  Undo2,
  Volume2,
  VolumeX,
  X,
  Zap,
} from 'lucide-react';
import {
  BLOCK_SPACING,
  CameraPresetId,
  GLASS_THEMES,
  GlassThemeId,
  PUZZLE_LEVELS,
  SUN_PRESETS,
  checkWinCondition,
} from './types/puzzle';
import { CubeClusterScene, HoverShadowFeedback } from './components/CubeClusterScene';
import { MobileGameControls } from './components/MobileGameControls';
import { usePuzzleStore } from './store/usePuzzleStore';
import { mobileBridge } from './utils/capacitorBridge';
import {
  ACHIEVEMENTS,
  AchievementDef,
  AchievementId,
  buildShareScorecardText,
  evaluateAndUnlockAchievements,
  loadUnlockedAchievements,
} from './utils/achievements';
import {
  formatDailyDateLabel,
  getDailyChallengeLevel,
  getTodayDateKey,
} from './utils/dailyChallenge';
import {
  AudioMixPrefs,
  CraneSpeedMode,
  DailyChallengeProgress,
  LevelProgressMap,
  calculateStarRating,
  getArchitectRank,
  getTotalEarnedStars,
  loadCraneSpeedMode,
  loadDailyProgress,
  loadLevelProgress,
  loadSelectedTheme,
  saveCraneSpeedMode,
  saveDailyCompletion,
  saveLevelCompletion,
  saveSelectedTheme,
} from './utils/progressStorage';
import { soundFX } from './utils/sound';

const CAMERA_CYCLE_ORDER: Array<{ id: CameraPresetId; shortLabel: string }> = [
  { id: 'iso-ne', shortLabel: 'Iso NE' },
  { id: 'iso-nw', shortLabel: 'Iso NW' },
  { id: 'front', shortLabel: 'Wall' },
  { id: 'top', shortLabel: 'Plan' },
];

const THEME_ORDER: GlassThemeId[] = ['cyan', 'quartz', 'emerald', 'amber', 'obsidian'];

const CRANE_SPEED_OPTIONS: Array<{
  id: CraneSpeedMode;
  label: string;
  multiplier: string;
  hint: string;
}> = [
  { id: 'cinematic', label: 'Cinematic', multiplier: '1×', hint: 'Heavy realistic swing' },
  { id: 'brisk', label: 'Brisk', multiplier: '1.8×', hint: 'Snappy default pace' },
  { id: 'express', label: 'Express', multiplier: '3×', hint: 'Rapid speedrun drops' },
];

export default function App() {
  const activeLevelId = usePuzzleStore((s) => s.activeLevelId);
  const activeCustomLevel = usePuzzleStore((s) => s.activeCustomLevel);
  const pieces = usePuzzleStore((s) => s.pieces);
  const blocks = usePuzzleStore((s) => s.blocks);
  const windowCoordinates = usePuzzleStore((s) => s.windowCoordinates);
  const allowedFloorSet = usePuzzleStore((s) => s.allowedFloorSet);
  const maxHeight = usePuzzleStore((s) => s.maxHeight);
  const maxAllowedShaded = usePuzzleStore((s) => s.maxAllowedShaded);
  const vipBalconies = usePuzzleStore((s) => s.vipBalconies);
  const shadeSeekerBalconies = usePuzzleStore((s) => s.shadeSeekerBalconies);
  const parMoves = usePuzzleStore((s) => s.parMoves);
  const maxMoves = usePuzzleStore((s) => s.maxMoves);
  const sunPreset = usePuzzleStore((s) => s.sunPreset);
  const sunPosition = usePuzzleStore((s) => s.sunPosition);
  const isDailyMode = usePuzzleStore((s) => s.isDailyMode);
  const dailyDateKey = usePuzzleStore((s) => s.dailyDateKey);
  const activeHint = usePuzzleStore((s) => s.activeHint);
  const hintsRemaining = usePuzzleStore((s) => s.hintsRemaining);
  const usedUndoThisAttempt = usePuzzleStore((s) => s.usedUndoThisAttempt);
  const usedHintThisAttempt = usePuzzleStore((s) => s.usedHintThisAttempt);
  const hasWon = usePuzzleStore((s) => s.hasWon);
  const setHasWon = usePuzzleStore((s) => s.setHasWon);
  const selectedBlockId = usePuzzleStore((s) => s.selectedBlockId);
  const selectedPieceId = usePuzzleStore((s) => s.selectedPieceId);
  const history = usePuzzleStore((s) => s.history);
  const movesCount = usePuzzleStore((s) => s.movesCount);
  const lastCraneTransfer = usePuzzleStore((s) => s.lastCraneTransfer);
  const isCraneAnimating = usePuzzleStore((s) => s.isCraneAnimating);
  const setCraneAnimating = usePuzzleStore((s) => s.setCraneAnimating);
  const selectPiece = usePuzzleStore((s) => s.selectPiece);
  const deselectPieceIfMatching = usePuzzleStore((s) => s.deselectPieceIfMatching);
  const cycleSelectedPiece = usePuzzleStore((s) => s.cycleSelectedPiece);
  const selectNextBlankBlock = usePuzzleStore((s) => s.selectNextBlankBlock);
  const rotateSelectedPiece = usePuzzleStore((s) => s.rotateSelectedPiece);
  const moveSelectedWithGravity = usePuzzleStore((s) => s.moveSelectedWithGravity);
  const nudgePiece = usePuzzleStore((s) => s.nudgePiece);
  const movePieceTo = usePuzzleStore((s) => s.movePieceTo);
  const resetLevel = usePuzzleStore((s) => s.resetLevel);
  const setLevel = usePuzzleStore((s) => s.setLevel);
  const setCustomLevel = usePuzzleStore((s) => s.setCustomLevel);
  const requestBlueprintHint = usePuzzleStore((s) => s.requestBlueprintHint);
  const clearHint = usePuzzleStore((s) => s.clearHint);
  const undo = usePuzzleStore((s) => s.undo);

  const todayDateKey = useMemo(() => getTodayDateKey(), []);
  const dailyLevel = useMemo(() => getDailyChallengeLevel(todayDateKey), [todayDateKey]);

  const [modalDismissedForView, setModalDismissedForView] = useState<boolean>(false);
  const [levelDrawerOpen, setLevelDrawerOpen] = useState<boolean>(false);
  const [drawerTab, setDrawerTab] = useState<'campaign' | 'daily' | 'studio' | 'trophies'>('campaign');
  const [guideModalOpen, setGuideModalOpen] = useState<boolean>(false);
  const [briefingDismissed, setBriefingDismissed] = useState<boolean>(false);
  const [showSunRays, setShowSunRays] = useState<boolean>(true);
  const [hoverShadowFeedback, setHoverShadowFeedback] = useState<HoverShadowFeedback | null>(null);
  const [levelProgress, setLevelProgress] = useState<LevelProgressMap>(() => loadLevelProgress());
  const [dailyProgress, setDailyProgress] = useState<DailyChallengeProgress>(() =>
    loadDailyProgress(getTodayDateKey())
  );
  const [unlockedAchievements, setUnlockedAchievements] = useState<AchievementId[]>(() =>
    loadUnlockedAchievements()
  );
  const [newlyUnlockedRun, setNewlyUnlockedRun] = useState<AchievementDef[]>([]);
  const [activeToast, setActiveToast] = useState<AchievementDef | null>(null);
  const [shareCopied, setShareCopied] = useState<boolean>(false);
  const [themeId, setThemeId] = useState<GlassThemeId>(() => loadSelectedTheme());
  const [craneSpeedMode, setCraneSpeedMode] = useState<CraneSpeedMode>(() => loadCraneSpeedMode());
  const [audioMix, setAudioMix] = useState<AudioMixPrefs>(() => soundFX.mixPrefs);
  const [dragPlaneMode] = useState<'XY' | 'XZ'>('XY');
  const [activeCameraPreset, setActiveCameraPreset] = useState<CameraPresetId | null>('iso-ne');
  const [isMuted, setIsMuted] = useState<boolean>(soundFX.isMuted);

  const solvedCelebratedRef = useRef<string | null>(null);
  const outOfMovesNotifiedRef = useRef<boolean>(false);
  const prevShadedVipsRef = useRef<number>(0);
  const prevShadedRegularRef = useRef<number>(0);
  const prevUnsatSeekersRef = useRef<number>(0);
  const prevCooledSeekersRef = useRef<number>(0);
  const prevAngryCountRef = useRef<number>(0);
  const prevHeightValidRef = useRef<boolean>(true);

  // Safety fallback timer so isCraneAnimating never stays true if a spring animation is interrupted
  useEffect(() => {
    if (!isCraneAnimating || !lastCraneTransfer) return;
    const timer = window.setTimeout(() => {
      setCraneAnimating(false);
      deselectPieceIfMatching(lastCraneTransfer.pieceId);
    }, 5500);
    return () => window.clearTimeout(timer);
  }, [isCraneAnimating, lastCraneTransfer, setCraneAnimating, deselectPieceIfMatching]);

  // Subscribe to CityAudioManager mute & channel mix state, initialize Capacitor native shell, & unlock ambient audio
  useEffect(() => {
    void mobileBridge.initNativeShell({
      onPauseAudio: () => soundFX.pauseForBackground(),
      onResumeAudio: () => soundFX.resumeFromBackground(),
    });

    const unsub = soundFX.subscribe(setIsMuted);
    const unsubMix = soundFX.subscribeMix(setAudioMix);
    const unlockAudio = () => {
      soundFX.ensureAmbientStarted();
    };
    window.addEventListener('pointerdown', unlockAudio, { passive: true });
    window.addEventListener('keydown', unlockAudio);
    return () => {
      unsub();
      unsubMix();
      window.removeEventListener('pointerdown', unlockAudio);
      window.removeEventListener('keydown', unlockAudio);
    };
  }, []);

  const activeLevel = useMemo(
    () =>
      activeCustomLevel && activeCustomLevel.id === activeLevelId
        ? activeCustomLevel
        : PUZZLE_LEVELS.find((l) => l.id === activeLevelId) ?? PUZZLE_LEVELS[0],
    [activeCustomLevel, activeLevelId]
  );

  const activeSelectedId = selectedBlockId ?? selectedPieceId;
  const sunConfig = SUN_PRESETS[sunPreset];
  const lockedCoreCount = useMemo(() => pieces.filter((p) => p.isLocked).length, [pieces]);

  // Auto-show a sleek 1-line tactical briefing & reset foreman voice / yell delta trackers on level switch
  useEffect(() => {
    setBriefingDismissed(false);
    setHoverShadowFeedback(null);
    prevShadedVipsRef.current = 0;
    prevShadedRegularRef.current = 0;
    prevUnsatSeekersRef.current = 0;
    prevCooledSeekersRef.current = 0;
    prevAngryCountRef.current = 0;
    prevHeightValidRef.current = true;
    const timer = window.setTimeout(() => {
      setBriefingDismissed(true);
    }, 5200);
    return () => window.clearTimeout(timer);
  }, [activeLevelId]);

  // Evaluate Right to Light balcony roles (VIP, Shade-Seeker, Ditch Permit), Zoning Height Cap & Solar Shift shadows
  const winStatus = useMemo(
    () =>
      checkWinCondition(pieces, windowCoordinates, allowedFloorSet, {
        maxHeight,
        maxAllowedShaded,
        vipBalconies,
        shadeSeekerBalconies,
        sunPosition,
      }),
    [
      pieces,
      windowCoordinates,
      allowedFloorSet,
      maxHeight,
      maxAllowedShaded,
      vipBalconies,
      shadeSeekerBalconies,
      sunPosition,
    ]
  );

  // Synchronize store win flag directly with the unified analytical validator
  useEffect(() => {
    setHasWon(winStatus.isWin);
  }, [winStatus.isWin, setHasWon]);

  const earnedStars = useMemo(
    () =>
      calculateStarRating(
        movesCount,
        parMoves,
        winStatus.shadedRegularBalconies.length,
        maxAllowedShaded
      ),
    [movesCount, parMoves, winStatus.shadedRegularBalconies.length, maxAllowedShaded]
  );

  const totalEarnedStars = useMemo(
    () => getTotalEarnedStars(levelProgress),
    [levelProgress]
  );

  const architectRank = useMemo(
    () => getArchitectRank(totalEarnedStars, dailyProgress.completedDates.length),
    [totalEarnedStars, dailyProgress.completedDates.length]
  );

  const movesRemaining = Math.max(0, maxMoves - movesCount);
  const isOutOfMoves = !hasWon && !isCraneAnimating && movesCount >= maxMoves;

  // Fire subtle warning haptic & Foreman radio callout once when the player exhausts the level's crane move budget
  useEffect(() => {
    if (isOutOfMoves && !outOfMovesNotifiedRef.current) {
      outOfMovesNotifiedRef.current = true;
      void mobileBridge.notifyWarning();
      soundFX.playRadioCallout('out-of-moves', 1);
    } else if (!isOutOfMoves) {
      outOfMovesNotifiedRef.current = false;
    }
  }, [isOutOfMoves]);

  // Reactive balcony resident yells, cheers & Foreman walkie-talkie callouts on settled crane drops
  useEffect(() => {
    if (isCraneAnimating) return;

    const shadedVips = winStatus.shadedVipBalconies.length;
    const shadedRegular = winStatus.shadedRegularBalconies.length;
    const unsatSeekers = winStatus.unsatisfiedShadeSeekers.length;
    const cooledSeekers = winStatus.satisfiedShadeSeekers.length;
    const angryCount = winStatus.angryBalconiesCount;
    const heightValid = winStatus.isHeightValid;

    if (movesCount > 0 && !hasWon) {
      if (!heightValid && prevHeightValidRef.current) {
        soundFX.playRadioCallout('height-cap', 1);
      } else if (shadedVips > prevShadedVipsRef.current) {
        soundFX.playBalconyYell('vip', shadedVips - prevShadedVipsRef.current);
        soundFX.playRadioCallout('vip-warning', 1);
      } else if (shadedRegular > prevShadedRegularRef.current) {
        soundFX.playBalconyYell('regular', shadedRegular - prevShadedRegularRef.current);
      } else if (unsatSeekers > prevUnsatSeekersRef.current) {
        soundFX.playBalconyYell('heat', unsatSeekers - prevUnsatSeekersRef.current);
      } else if (cooledSeekers > prevCooledSeekersRef.current) {
        soundFX.playBalconyYell('relieved', 1);
        soundFX.playRadioCallout('shade-cooled', 1);
      } else if (angryCount < prevAngryCountRef.current) {
        soundFX.playBalconyYell('relieved', 1);
      }
    }

    prevShadedVipsRef.current = shadedVips;
    prevShadedRegularRef.current = shadedRegular;
    prevUnsatSeekersRef.current = unsatSeekers;
    prevCooledSeekersRef.current = cooledSeekers;
    prevAngryCountRef.current = angryCount;
    prevHeightValidRef.current = heightValid;
  }, [
    isCraneAnimating,
    movesCount,
    hasWon,
    winStatus.shadedVipBalconies.length,
    winStatus.shadedRegularBalconies.length,
    winStatus.unsatisfiedShadeSeekers.length,
    winStatus.satisfiedShadeSeekers.length,
    winStatus.angryBalconiesCount,
    winStatus.isHeightValid,
  ]);

  const careerStarPoints = totalEarnedStars + dailyProgress.completedDates.length * 2;

  // Auto-dismiss achievement toast after 4.2s
  useEffect(() => {
    if (!activeToast) return;
    const timer = window.setTimeout(() => {
      setActiveToast(null);
    }, 4200);
    return () => window.clearTimeout(timer);
  }, [activeToast]);

  // Trigger celebration, star/streak persistence, achievements, haptics, and score modal ONLY after the final crane drop finishes
  useEffect(() => {
    if (hasWon && !isCraneAnimating && solvedCelebratedRef.current !== activeLevel.id) {
      solvedCelebratedRef.current = activeLevel.id;
      setModalDismissedForView(false);
      setShareCopied(false);

      let nextCampaignStars = totalEarnedStars;
      let nextDailyStreak = dailyProgress.currentStreak;

      if (isDailyMode && dailyDateKey) {
        const updatedDaily = saveDailyCompletion(dailyDateKey, earnedStars, movesCount);
        setDailyProgress(updatedDaily);
        nextDailyStreak = updatedDaily.currentStreak;
      } else {
        const updatedProgress = saveLevelCompletion(activeLevel.id, earnedStars, movesCount);
        setLevelProgress(updatedProgress);
        nextCampaignStars = getTotalEarnedStars(updatedProgress);
      }

      const { unlockedIds, newlyUnlocked } = evaluateAndUnlockAchievements({
        earnedStars,
        usedUndo: usedUndoThisAttempt,
        usedHint: usedHintThisAttempt,
        shadedRegularCount: winStatus.shadedRegularBalconies.length,
        maxAllowedShaded,
        shadeSeekerCount: shadeSeekerBalconies.length,
        sunPreset,
        hasLockedCore: lockedCoreCount > 0,
        isDailyMode,
        dailyStreak: nextDailyStreak,
        totalCampaignStars: nextCampaignStars,
        lightTunnelCount: winStatus.lightTunnelCount,
      });
      setUnlockedAchievements(unlockedIds);
      setNewlyUnlockedRun(newlyUnlocked);
      if (newlyUnlocked.length > 0) {
        setActiveToast(newlyUnlocked[0]);
      }

      soundFX.playPuzzleSolved();
      soundFX.playRadioCallout('level-clear', 1);
      void mobileBridge.notifySuccess();
      try {
        confetti({
          particleCount: 75,
          spread: 70,
          origin: { y: 0.55 },
        });
      } catch {
        // Ignore confetti errors in headless environments
      }
    } else if (!hasWon) {
      solvedCelebratedRef.current = null;
      setModalDismissedForView(false);
      setNewlyUnlockedRun([]);
    }
  }, [
    hasWon,
    isCraneAnimating,
    activeLevel.id,
    isDailyMode,
    dailyDateKey,
    earnedStars,
    movesCount,
    totalEarnedStars,
    dailyProgress.currentStreak,
    usedUndoThisAttempt,
    usedHintThisAttempt,
    winStatus.shadedRegularBalconies.length,
    winStatus.lightTunnelCount,
    maxAllowedShaded,
    shadeSeekerBalconies.length,
    sunPreset,
    lockedCoreCount,
  ]);

  const handleSelectLevel = useCallback(
    (levelId: string) => {
      setLevel(levelId);
      solvedCelebratedRef.current = null;
      outOfMovesNotifiedRef.current = false;
      setModalDismissedForView(false);
      setLevelDrawerOpen(false);
    },
    [setLevel]
  );

  const handleSelectDailyChallenge = useCallback(() => {
    setCustomLevel(dailyLevel);
    solvedCelebratedRef.current = null;
    outOfMovesNotifiedRef.current = false;
    setModalDismissedForView(false);
    setLevelDrawerOpen(false);
    void mobileBridge.impactLight();
  }, [dailyLevel, setCustomLevel]);

  const handlePrevLevel = useCallback(() => {
    if (isDailyMode) {
      handleSelectLevel(PUZZLE_LEVELS[PUZZLE_LEVELS.length - 1].id);
      return;
    }
    const idx = PUZZLE_LEVELS.findIndex((l) => l.id === activeLevelId);
    const prev = PUZZLE_LEVELS[(idx - 1 + PUZZLE_LEVELS.length) % PUZZLE_LEVELS.length];
    handleSelectLevel(prev.id);
  }, [activeLevelId, isDailyMode, handleSelectLevel]);

  const handleNextLevel = useCallback(() => {
    if (isDailyMode) {
      handleSelectLevel(PUZZLE_LEVELS[0].id);
      return;
    }
    const idx = PUZZLE_LEVELS.findIndex((l) => l.id === activeLevelId);
    const next = PUZZLE_LEVELS[(idx + 1) % PUZZLE_LEVELS.length];
    handleSelectLevel(next.id);
  }, [activeLevelId, isDailyMode, handleSelectLevel]);

  const handleNudgeSelected = useCallback(
    (delta: [number, number, number]) => {
      if (!activeSelectedId) return;
      nudgePiece(activeSelectedId, delta);
    },
    [activeSelectedId, nudgePiece]
  );

  const handleRotateAxis = useCallback(
    (axis: 'x' | 'y' | 'z') => {
      if (!activeSelectedId) {
        const firstMovable = pieces.find((p) => !p.isLocked);
        if (firstMovable) {
          selectPiece(firstMovable.id);
        }
      }
      rotateSelectedPiece(axis);
    },
    [activeSelectedId, pieces, selectPiece, rotateSelectedPiece]
  );

  const handleToggleSunRays = useCallback(() => {
    setShowSunRays((prev) => !prev);
    void mobileBridge.impactLight();
  }, []);

  const handleCycleCamera = useCallback(() => {
    setActiveCameraPreset((prev) => {
      const idx = CAMERA_CYCLE_ORDER.findIndex((c) => c.id === prev);
      const next = CAMERA_CYCLE_ORDER[(idx + 1) % CAMERA_CYCLE_ORDER.length];
      return next.id;
    });
    void mobileBridge.impactLight();
  }, []);

  const handleSetCraneSpeed = useCallback((mode: CraneSpeedMode) => {
    setCraneSpeedMode(mode);
    saveCraneSpeedMode(mode);
    void mobileBridge.impactLight();
  }, []);

  const handleCycleCraneSpeed = useCallback(() => {
    setCraneSpeedMode((prev) => {
      const idx = CRANE_SPEED_OPTIONS.findIndex((o) => o.id === prev);
      const next = CRANE_SPEED_OPTIONS[(idx + 1) % CRANE_SPEED_OPTIONS.length].id;
      saveCraneSpeedMode(next);
      return next;
    });
    void mobileBridge.impactLight();
  }, []);

  const handleToggleAudioChannel = useCallback(
    (channel: keyof AudioMixPrefs) => {
      soundFX.setMixPrefs({ [channel]: !audioMix[channel] });
      void mobileBridge.impactLight();
    },
    [audioMix]
  );

  const handleSelectTheme = useCallback(
    (nextTheme: GlassThemeId) => {
      const cfg = GLASS_THEMES[nextTheme];
      if (!cfg || careerStarPoints < cfg.unlockStars) {
        void mobileBridge.notifyWarning();
        return;
      }
      setThemeId(nextTheme);
      saveSelectedTheme(nextTheme);
      void mobileBridge.impactMedium();
    },
    [careerStarPoints]
  );

  const handleShareResult = useCallback(async () => {
    const text = buildShareScorecardText({
      isDailyMode,
      dailyDateLabel: dailyDateKey ? formatDailyDateLabel(dailyDateKey) : undefined,
      levelNumber: activeLevel.number,
      levelTitle: activeLevel.title,
      earnedStars,
      movesCount,
      parMoves,
      maxHeight,
      sunPreset,
      happyBalconies: winStatus.happyBalconiesCount,
      totalBalconies: windowCoordinates.length,
      dailyStreak: dailyProgress.currentStreak,
      rankTitle: architectRank.title,
    });

    try {
      if (typeof navigator !== 'undefined' && navigator.share) {
        await navigator.share({
          title: 'PrismGrid 3D — Architectural Scorecard',
          text,
        });
        setShareCopied(true);
        window.setTimeout(() => setShareCopied(false), 2400);
        return;
      }
    } catch {
      // User dismissed native share sheet or Web Share unsupported; fall through to clipboard
    }

    try {
      if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
        await navigator.clipboard.writeText(text);
        setShareCopied(true);
        void mobileBridge.impactLight();
        window.setTimeout(() => setShareCopied(false), 2400);
      }
    } catch {
      // Clipboard blocked in restricted sandbox
    }
  }, [
    isDailyMode,
    dailyDateKey,
    activeLevel.number,
    activeLevel.title,
    earnedStars,
    movesCount,
    parMoves,
    maxHeight,
    sunPreset,
    winStatus.happyBalconiesCount,
    windowCoordinates.length,
    dailyProgress.currentStreak,
    architectRank.title,
  ]);

  const handleRequestHint = useCallback(() => {
    if (hasWon || isOutOfMoves || hintsRemaining <= 0) return;
    requestBlueprintHint();
  }, [hasWon, isOutOfMoves, hintsRemaining, requestBlueprintHint]);

  // Keyboard shortcuts for desktop users
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.target instanceof HTMLInputElement || e.target instanceof HTMLTextAreaElement) return;

      if (e.key === 'Tab') {
        e.preventDefault();
        cycleSelectedPiece();
        return;
      }

      if (e.key === 'x' || e.key === 'X' || e.key === '1') {
        e.preventDefault();
        handleRotateAxis('x');
      } else if (e.key === 'y' || e.key === 'Y' || e.key === '2') {
        e.preventDefault();
        handleRotateAxis('y');
      } else if (e.key === 'c' || e.key === 'C' || e.key === '3') {
        e.preventDefault();
        handleRotateAxis('z');
      } else if (e.key === 'ArrowLeft' || e.key === 'a' || e.key === 'A') {
        e.preventDefault();
        handleNudgeSelected([-1, 0, 0]);
      } else if (e.key === 'ArrowRight' || e.key === 'd' || e.key === 'D') {
        e.preventDefault();
        handleNudgeSelected([1, 0, 0]);
      } else if (e.key === 'ArrowUp' || e.key === 'w' || e.key === 'W') {
        e.preventDefault();
        handleNudgeSelected([0, 1, 0]);
      } else if (e.key === 'ArrowDown' || e.key === 's' || e.key === 'S') {
        e.preventDefault();
        handleNudgeSelected([0, -1, 0]);
      } else if (e.key === 'q' || e.key === 'Q') {
        e.preventDefault();
        handleNudgeSelected([0, 0, -1]);
      } else if (e.key === 'e' || e.key === 'E') {
        e.preventDefault();
        handleNudgeSelected([0, 0, 1]);
      } else if (e.key === 'z' || e.key === 'Z') {
        undo();
      } else if (e.key === 'r' || e.key === 'R') {
        resetLevel();
      } else if (e.key === 'm' || e.key === 'M') {
        soundFX.toggleMute();
      } else if (e.key === 'v' || e.key === 'V') {
        handleToggleSunRays();
      } else if (e.key === 'g' || e.key === 'G') {
        handleCycleCamera();
      } else if (e.key === 'f' || e.key === 'F') {
        handleCycleCraneSpeed();
      } else if (e.key === 'h' || e.key === 'H') {
        e.preventDefault();
        handleRequestHint();
      } else if (e.key === 'b' || e.key === 'B') {
        e.preventDefault();
        selectNextBlankBlock();
      } else if (e.key === 'Escape') {
        setGuideModalOpen(false);
        setLevelDrawerOpen(false);
        clearHint();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [
    cycleSelectedPiece,
    selectNextBlankBlock,
    handleRotateAxis,
    handleNudgeSelected,
    handleToggleSunRays,
    handleCycleCamera,
    handleCycleCraneSpeed,
    handleRequestHint,
    clearHint,
    undo,
    resetLevel,
  ]);

  const activeLevelRecord = levelProgress[activeLevel.id];
  const todayDailyStars = dailyProgress.bestStarsByDate[todayDateKey] ?? 0;
  const todayDailyBestMoves = dailyProgress.bestMovesByDate[todayDateKey];

  const tacticalBriefingText = useMemo(() => {
    const parts: string[] = [];
    if (isDailyMode) {
      parts.push(`Daily ${formatDailyDateLabel(dailyDateKey ?? todayDateKey)}`);
    }
    if (sunPreset !== 'noon') {
      parts.push(sunConfig.label);
    }
    if (lockedCoreCount > 0) {
      parts.push(`${lockedCoreCount} Anchored Core`);
    }
    if (shadeSeekerBalconies.length > 0) {
      parts.push(
        `Cool ${shadeSeekerBalconies.length} Shade-Seeker${shadeSeekerBalconies.length > 1 ? 's' : ''}`
      );
    }
    if (maxAllowedShaded > 0) {
      parts.push(`${maxAllowedShaded} Ditch Permit`);
    }
    return parts.join(' · ');
  }, [
    isDailyMode,
    dailyDateKey,
    todayDateKey,
    sunPreset,
    sunConfig.label,
    lockedCoreCount,
    shadeSeekerBalconies.length,
    maxAllowedShaded,
  ]);

  // Build concise, high-signal balcony status string & tone for desktop header and mobile status strip
  const balconyRuleStatus = useMemo(() => {
    if (winStatus.shadedVipBalconies.length > 0) {
      return {
        label: `${winStatus.shadedVipBalconies.length} VIP Shaded`,
        shortLabel: `${winStatus.shadedVipBalconies.length} VIP!`,
        className: 'text-rose-400 font-bold',
      };
    }
    if (winStatus.shadedRegularBalconies.length > maxAllowedShaded) {
      const overBy = winStatus.shadedRegularBalconies.length - maxAllowedShaded;
      return {
        label:
          maxAllowedShaded > 0
            ? `Ditch ${winStatus.shadedRegularBalconies.length}/${maxAllowedShaded}`
            : `${overBy} Angry`,
        shortLabel:
          maxAllowedShaded > 0
            ? `Ditch ${winStatus.shadedRegularBalconies.length}/${maxAllowedShaded}`
            : `${overBy} Angry`,
        className: 'text-rose-400 font-bold',
      };
    }
    if (winStatus.unsatisfiedShadeSeekers.length > 0) {
      return {
        label: `Shade ${winStatus.satisfiedShadeSeekers.length}/${shadeSeekerBalconies.length}`,
        shortLabel: `Shade ${winStatus.satisfiedShadeSeekers.length}/${shadeSeekerBalconies.length}`,
        className: 'text-orange-300 font-semibold',
      };
    }
    return {
      label: `${winStatus.happyBalconiesCount}/${windowCoordinates.length} Happy`,
      shortLabel: `${winStatus.happyBalconiesCount}/${windowCoordinates.length} OK`,
      className: 'text-emerald-300 font-semibold',
    };
  }, [
    winStatus.shadedVipBalconies.length,
    winStatus.shadedRegularBalconies.length,
    winStatus.unsatisfiedShadeSeekers.length,
    winStatus.satisfiedShadeSeekers.length,
    winStatus.happyBalconiesCount,
    maxAllowedShaded,
    shadeSeekerBalconies.length,
    windowCoordinates.length,
  ]);

  const movesToneClass =
    movesRemaining === 0
      ? 'text-rose-400 font-bold'
      : movesRemaining <= 5
      ? 'text-amber-300 font-bold'
      : 'text-slate-200 font-semibold';

  const levelClearedSubtitle = useMemo(() => {
    const cleanTitle = activeLevel.title.replace(/^\d+\.\s*/, '');
    const details: string[] = [`under the ${maxHeight}F zoning cap`];
    if (shadeSeekerBalconies.length > 0) {
      details.push(
        `cooled ${shadeSeekerBalconies.length} Shade-Seeker${shadeSeekerBalconies.length > 1 ? 's' : ''}`
      );
    }
    if (vipBalconies.length > 0) {
      details.push(`protected all Gold VIP balconies`);
    }
    if (maxAllowedShaded > 0 && winStatus.shadedRegularBalconies.length > 0) {
      details.push(
        `used ${winStatus.shadedRegularBalconies.length}/${maxAllowedShaded} ditch permit`
      );
    }
    return `${cleanTitle} — Stacked every unit ${details.join(', ')}.`;
  }, [
    activeLevel.title,
    maxHeight,
    shadeSeekerBalconies.length,
    vipBalconies.length,
    maxAllowedShaded,
    winStatus.shadedRegularBalconies.length,
  ]);

  return (
    <div className="relative w-full h-full overflow-hidden bg-[#bae6fd] select-none">
      {/* Top Bar — Large, high-visibility touch buttons on mobile + full controls on desktop */}
      <header className="fixed top-0 left-0 right-0 z-20 flex items-center justify-between gap-2 sm:gap-3 px-2.5 sm:px-5 h-13 sm:h-14 bg-[#090d16]/95 border-b border-slate-800/90 shadow-lg pointer-events-auto">
        {/* Zone 1: Wordmark */}
        <a
          href="#top"
          onClick={(e) => {
            e.preventDefault();
            handleSelectLevel(PUZZLE_LEVELS[0].id);
          }}
          className="font-display text-sm sm:text-base font-bold tracking-tight text-white whitespace-nowrap shrink-0"
        >
          PrismGrid 3D
        </a>

        {/* Zone 2: High-Visibility 20-Level Navigation + Unboxed Right-to-Light Telemetry */}
        <nav className="flex items-center gap-1.5 sm:gap-3 text-xs sm:text-sm font-medium text-slate-300 min-w-0">
          <div className="flex items-center gap-1 rounded-xl bg-slate-900 border border-slate-700 p-1">
            <button
              type="button"
              data-testid="prev-level-button"
              onClick={handlePrevLevel}
              className="p-1.5 rounded-lg bg-slate-800/80 hover:bg-slate-700 active:scale-95 text-slate-200 hover:text-white transition-all cursor-pointer"
              title="Previous Level"
            >
              <ChevronLeft className="w-4 h-4" />
            </button>

            <button
              type="button"
              data-testid="level-selector-button"
              onClick={() => {
                setDrawerTab(isDailyMode ? 'daily' : 'campaign');
                setLevelDrawerOpen((prev) => !prev);
              }}
              className={`flex items-center gap-1.5 px-2.5 sm:px-3 py-1 rounded-lg border font-semibold transition-all cursor-pointer whitespace-nowrap ${
                isDailyMode
                  ? 'bg-amber-500/20 hover:bg-amber-500/30 border-amber-400/50 text-amber-200'
                  : 'bg-sky-500/15 hover:bg-sky-500/25 border-sky-400/30 text-sky-300'
              }`}
              title="Browse Campaign Levels & Daily Architect Challenge"
            >
              {isDailyMode ? (
                <Calendar className="w-4 h-4 text-amber-300 shrink-0" />
              ) : (
                <Grid className="w-4 h-4 text-sky-400 shrink-0" />
              )}
              <span className="font-mono-tabular text-xs sm:text-sm font-bold">
                {isDailyMode ? 'DAILY' : `Lvl ${activeLevel.number}/${PUZZLE_LEVELS.length}`}
              </span>
              <span className="hidden xl:inline text-slate-200 font-normal text-xs max-w-[145px] truncate">
                — {activeLevel.title.replace(/^\d+\.\s*/, '').replace(/^Daily:\s*/, '')}
              </span>
            </button>

            <button
              type="button"
              data-testid="next-level-nav-button"
              onClick={handleNextLevel}
              className="p-1.5 rounded-lg bg-slate-800/80 hover:bg-slate-700 active:scale-95 text-slate-200 hover:text-white transition-all cursor-pointer"
              title="Next Level"
            >
              <ChevronRight className="w-4 h-4" />
            </button>
          </div>

          <div
            data-testid="desktop-hud-telemetry"
            className="hidden md:flex items-center gap-2 font-mono-tabular text-xs whitespace-nowrap shrink-0 text-slate-300"
          >
            <span className="text-slate-100 font-semibold">
              {winStatus.placedPiecesCount}/{winStatus.totalPieces} Blks
            </span>
            <span aria-hidden="true" className="text-slate-600">
              ·
            </span>
            <span className={movesToneClass} title={`Par ${parMoves} moves for 3 stars`}>
              Moves {movesCount}/{maxMoves}
            </span>
            <span aria-hidden="true" className="text-slate-600">
              ·
            </span>
            <span
              className={
                winStatus.isHeightValid ? 'text-cyan-300 font-semibold' : 'text-rose-400 font-bold'
              }
              title={`Zoning height cap: ${maxHeight} half-story levels`}
            >
              Cap {maxHeight}F
            </span>
            <span aria-hidden="true" className="text-slate-600">
              ·
            </span>
            <span className={balconyRuleStatus.className}>{balconyRuleStatus.label}</span>
            {sunPreset !== 'noon' && (
              <>
                <span aria-hidden="true" className="text-slate-600 hidden lg:inline">
                  ·
                </span>
                <span
                  className="hidden lg:inline text-amber-300 font-semibold"
                  title={sunConfig.description}
                >
                  {sunConfig.shortLabel}
                </span>
              </>
            )}
            {maxAllowedShaded > 0 && winStatus.shadedRegularBalconies.length <= maxAllowedShaded && (
              <>
                <span aria-hidden="true" className="text-slate-600 hidden xl:inline">
                  ·
                </span>
                <span
                  className="hidden xl:inline text-amber-300/90 font-medium"
                  title="Permit allows ditching up to 1 regular non-VIP balcony"
                >
                  Ditch {winStatus.shadedRegularBalconies.length}/{maxAllowedShaded}
                </span>
              </>
            )}
          </div>
        </nav>

        {/* Zone 3: Desktop Shift & 3-Axis Rotation + Always-Visible Sun Rays, Audio, Undo & Reset */}
        <div className="flex items-center gap-1.5 sm:gap-2 shrink-0">
          {/* Desktop Left / Right / Back / Forward Shift Controls */}
          <div
            className="hidden sm:flex items-center gap-1 px-1.5 py-1 rounded-xl bg-slate-900 border border-slate-700"
            title="Slide selected block Left (-X), Right (+X), Back (-Z), or Forward (+Z) on top of support blocks"
          >
            <button
              type="button"
              data-testid="nudge-left-button"
              onClick={() => handleNudgeSelected([-1, 0, 0])}
              disabled={!activeSelectedId || isOutOfMoves}
              className={`p-1.5 rounded-lg transition-colors ${
                activeSelectedId && !isOutOfMoves
                  ? 'bg-emerald-500/20 hover:bg-emerald-500/35 text-emerald-300 border border-emerald-400/40 cursor-pointer'
                  : 'bg-slate-800/40 text-slate-600 border border-transparent cursor-not-allowed'
              }`}
              title="Slide selected block Left (-X)"
            >
              <ArrowLeft className="w-4 h-4" />
            </button>
            <button
              type="button"
              data-testid="nudge-right-button"
              onClick={() => handleNudgeSelected([1, 0, 0])}
              disabled={!activeSelectedId || isOutOfMoves}
              className={`p-1.5 rounded-lg transition-colors ${
                activeSelectedId && !isOutOfMoves
                  ? 'bg-emerald-500/20 hover:bg-emerald-500/35 text-emerald-300 border border-emerald-400/40 cursor-pointer'
                  : 'bg-slate-800/40 text-slate-600 border border-transparent cursor-not-allowed'
              }`}
              title="Slide selected block Right (+X)"
            >
              <ArrowRight className="w-4 h-4" />
            </button>
            <button
              type="button"
              data-testid="nudge-back-button"
              onClick={() => handleNudgeSelected([0, 0, -1])}
              disabled={!activeSelectedId || isOutOfMoves}
              className={`p-1.5 rounded-lg transition-colors ${
                activeSelectedId && !isOutOfMoves
                  ? 'bg-emerald-500/20 hover:bg-emerald-500/35 text-emerald-300 border border-emerald-400/40 cursor-pointer'
                  : 'bg-slate-800/40 text-slate-600 border border-transparent cursor-not-allowed'
              }`}
              title="Slide selected block Back (-Z)"
            >
              <ArrowUp className="w-4 h-4" />
            </button>
            <button
              type="button"
              data-testid="nudge-forward-button"
              onClick={() => handleNudgeSelected([0, 0, 1])}
              disabled={!activeSelectedId || isOutOfMoves}
              className={`p-1.5 rounded-lg transition-colors ${
                activeSelectedId && !isOutOfMoves
                  ? 'bg-emerald-500/20 hover:bg-emerald-500/35 text-emerald-300 border border-emerald-400/40 cursor-pointer'
                  : 'bg-slate-800/40 text-slate-600 border border-transparent cursor-not-allowed'
              }`}
              title="Slide selected block Forward (+Z)"
            >
              <ArrowDown className="w-4 h-4" />
            </button>
          </div>

          {/* Desktop 3-Axis Block Rotation Group */}
          <div
            className="hidden sm:flex items-center gap-1 px-1.5 py-1 rounded-xl bg-slate-900 border border-slate-700"
            title="Select a block and rotate it 90° around the X, Y, or Z axis"
          >
            <Rotate3d className="w-4 h-4 text-sky-400 ml-1 mr-0.5" />
            {(['x', 'y', 'z'] as const).map((axis) => (
              <button
                key={`rotate-${axis}`}
                type="button"
                data-testid={`rotate-${axis}-button`}
                onClick={() => handleRotateAxis(axis)}
                disabled={!activeSelectedId || isOutOfMoves}
                className={`px-2 py-1 rounded-lg text-xs font-mono-tabular font-bold transition-colors whitespace-nowrap ${
                  activeSelectedId && !isOutOfMoves
                    ? 'bg-sky-500/25 hover:bg-sky-500/40 text-sky-200 border border-sky-400/50 cursor-pointer'
                    : 'bg-slate-800/50 text-slate-500 border border-transparent cursor-not-allowed'
                }`}
                title={`Rotate selected block 90° around ${axis.toUpperCase()}-axis`}
              >
                Rot {axis.toUpperCase()}
              </button>
            ))}
          </div>

          {/* Smart Blueprint Hint Solver Button (3 free hints per level) */}
          <button
            type="button"
            data-testid="blueprint-hint-button"
            onClick={handleRequestHint}
            disabled={hintsRemaining <= 0 || hasWon || isOutOfMoves}
            aria-label={`Blueprint Hint (${hintsRemaining} remaining)`}
            className={`flex items-center justify-center gap-1 min-w-[38px] min-h-[38px] px-2 sm:px-2.5 py-2 rounded-xl text-xs font-mono-tabular font-semibold border transition-colors whitespace-nowrap shrink-0 ${
              hintsRemaining <= 0 || hasWon || isOutOfMoves
                ? 'bg-slate-900/60 text-slate-600 border-slate-800 cursor-not-allowed'
                : activeHint
                ? 'bg-cyan-500/25 hover:bg-cyan-500/35 text-cyan-200 border-cyan-400/70 cursor-pointer'
                : 'bg-slate-900 hover:bg-slate-800 text-cyan-300 border-cyan-500/40 cursor-pointer'
            }`}
            title="Show live 3D Blueprint Hint for next optimal move (Shortcut: H)"
          >
            <Lightbulb className="w-4 h-4 shrink-0" />
            <span>{hintsRemaining}</span>
          </button>

          {/* Blank Block (Sun-Through Pipe-Frame) Quick-Select Button */}
          {(winStatus.blankBlocksInStaging > 0 || winStatus.blankBlocksPlaced > 0) && (
            <button
              type="button"
              data-testid="select-blank-block-button"
              onClick={selectNextBlankBlock}
              disabled={hasWon || isOutOfMoves}
              aria-label={`Select Blank Sun-Through Block (${winStatus.blankBlocksInStaging} in staging)`}
              className={`flex items-center justify-center gap-1 min-w-[38px] min-h-[38px] px-2 sm:px-2.5 py-2 rounded-xl text-xs font-mono-tabular font-semibold border transition-colors whitespace-nowrap shrink-0 ${
                hasWon || isOutOfMoves
                  ? 'bg-slate-900/60 text-slate-600 border-slate-800 cursor-not-allowed'
                  : winStatus.lightTunnelCount > 0
                  ? 'bg-amber-400/20 hover:bg-amber-400/30 text-amber-200 border-amber-300/70 cursor-pointer'
                  : 'bg-slate-900 hover:bg-slate-800 text-amber-200/90 border-amber-400/40 cursor-pointer'
              }`}
              title={`Select hollow Blank Block — 100% sunlight passes through (${winStatus.blankBlocksInStaging} left in staging, ${winStatus.lightTunnelCount} light tunnels active). Shortcut: B`}
            >
              <Box className="w-4 h-4 shrink-0 text-amber-300" />
              <span>
                {winStatus.blankBlocksInStaging > 0
                  ? winStatus.blankBlocksInStaging
                  : winStatus.lightTunnelCount > 0
                  ? `${winStatus.lightTunnelCount}☀`
                  : '0'}
              </span>
            </button>
          )}

          {/* Quick Camera Preset Cycle (Iso NE / Iso NW / Wall / Plan) */}
          <button
            type="button"
            data-testid="camera-cycle-button"
            onClick={handleCycleCamera}
            aria-label="Cycle Camera Angle"
            className="hidden sm:flex items-center justify-center gap-1 min-w-[38px] min-h-[38px] px-2 py-2 rounded-xl text-xs font-semibold border bg-slate-900 hover:bg-slate-800 text-slate-300 border-slate-700 transition-colors cursor-pointer whitespace-nowrap shrink-0"
            title="Cycle Camera Angle: Iso NE → Iso NW → Balconies → Site Plan (Shortcut: G)"
          >
            <Camera className="w-4 h-4 text-sky-400" />
          </button>

          {/* 40° Sun Rays Vision Toggle */}
          <button
            type="button"
            data-testid="sun-rays-toggle-button"
            onClick={handleToggleSunRays}
            aria-pressed={showSunRays}
            aria-label={showSunRays ? 'Hide 40° Sun Rays' : 'Show 40° Sun Rays'}
            className={`flex items-center justify-center gap-1.5 min-w-[38px] min-h-[38px] px-2.5 py-2 rounded-xl text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap shrink-0 ${
              showSunRays
                ? 'bg-amber-400/20 hover:bg-amber-400/30 text-amber-300 border-amber-400/60'
                : 'bg-slate-900 hover:bg-slate-800 text-slate-300 border-slate-700'
            }`}
            title="Toggle 40° Sun Ray Corridors (Shortcut: V)"
          >
            <Sun className={`w-4 h-4 ${showSunRays ? 'text-amber-300' : 'text-slate-400'}`} />
            <span className="hidden xl:inline">Rays</span>
          </button>

          {/* Architectural Rules Field Manual (?) */}
          <button
            type="button"
            data-testid="rules-guide-button"
            onClick={() => setGuideModalOpen((prev) => !prev)}
            aria-label="Open Architectural Rules Guide"
            className={`flex items-center justify-center min-w-[38px] min-h-[38px] px-2 py-2 rounded-xl text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap shrink-0 ${
              guideModalOpen
                ? 'bg-sky-500/25 text-sky-200 border-sky-400/60'
                : 'bg-slate-900 hover:bg-slate-800 text-slate-300 border-slate-700'
            }`}
            title="Architectural Field Manual & Rules"
          >
            <HelpCircle className="w-4 h-4" />
          </button>

          <button
            type="button"
            data-testid="mute-toggle-button"
            onClick={() => soundFX.toggleMute()}
            aria-label={isMuted ? 'Unmute City & Crane Audio' : 'Mute City & Crane Audio'}
            className={`hidden sm:flex items-center justify-center gap-1.5 min-w-[38px] min-h-[38px] px-2.5 py-2 rounded-xl text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap shrink-0 ${
              isMuted
                ? 'bg-slate-900 hover:bg-slate-800 text-slate-300 border-slate-700'
                : 'bg-emerald-500/20 hover:bg-emerald-500/30 text-emerald-300 border-emerald-500/50'
            }`}
            title={
              isMuted
                ? 'Unmute City Ambience & Crane Audio (Shortcut: M)'
                : 'Mute City Ambience & Crane Audio (Shortcut: M)'
            }
          >
            {isMuted ? (
              <VolumeX className="w-4 h-4 text-rose-400" />
            ) : (
              <Volume2 className="w-4 h-4 text-emerald-400" />
            )}
            <span className="hidden xl:inline">{isMuted ? 'Muted' : 'Audio'}</span>
          </button>

          <button
            type="button"
            data-testid="undo-button"
            onClick={undo}
            disabled={history.length === 0}
            className={`flex items-center justify-center gap-1.5 min-w-[38px] min-h-[38px] px-2.5 py-2 rounded-xl text-xs font-semibold border transition-colors whitespace-nowrap shrink-0 ${
              history.length > 0
                ? 'bg-slate-800 hover:bg-slate-700 text-sky-300 border-slate-600 cursor-pointer'
                : 'bg-slate-900/60 text-slate-600 border-slate-800 cursor-not-allowed'
            }`}
            title="Undo last step (Shortcut: Z)"
          >
            <Undo2 className="w-4 h-4" />
            <span className="hidden xl:inline">Undo</span>
          </button>

          <button
            type="button"
            onClick={resetLevel}
            className="flex items-center justify-center gap-1.5 min-w-[38px] min-h-[38px] px-2.5 sm:px-3 py-2 text-xs font-bold text-slate-950 bg-sky-400 rounded-xl hover:bg-sky-300 active:scale-95 transition-all cursor-pointer whitespace-nowrap shrink-0 shadow-md"
            title="Reset Level (Shortcut: R)"
          >
            <RotateCcw className="w-4 h-4" />
            <span className="hidden xl:inline">Reset</span>
          </button>
        </div>
      </header>

      {/* Mobile Slim Status Strip directly under Header (Clean unboxed status + Next Block action) */}
      <div className="sm:hidden fixed top-13 left-0 right-0 z-10 flex items-center justify-between gap-2 px-3 py-1 bg-[#090d16]/90 border-b border-slate-800/80 text-[11px] font-mono-tabular pointer-events-auto">
        <div className="flex items-center gap-1.5 whitespace-nowrap overflow-x-auto">
          <span className="text-slate-100 font-semibold">
            {winStatus.placedPiecesCount}/{winStatus.totalPieces}
          </span>
          <span className="text-slate-600" aria-hidden="true">
            ·
          </span>
          <span className={movesToneClass}>
            M {movesCount}/{maxMoves}
          </span>
          <span className="text-slate-600" aria-hidden="true">
            ·
          </span>
          <span className={winStatus.isHeightValid ? 'text-cyan-300' : 'text-rose-400 font-bold'}>
            {maxHeight}F
          </span>
          <span className="text-slate-600" aria-hidden="true">
            ·
          </span>
          <span className={balconyRuleStatus.className}>{balconyRuleStatus.shortLabel}</span>
          {sunPreset !== 'noon' && (
            <>
              <span className="text-slate-600" aria-hidden="true">
                ·
              </span>
              <span className="text-amber-300 font-semibold">
                {sunPreset === 'morning' ? 'E-Sun' : 'W-Sun'}
              </span>
            </>
          )}
          {maxAllowedShaded > 0 && winStatus.shadedRegularBalconies.length <= maxAllowedShaded && (
            <>
              <span className="text-slate-600" aria-hidden="true">
                ·
              </span>
              <span className="text-amber-300/90">
                D {winStatus.shadedRegularBalconies.length}/{maxAllowedShaded}
              </span>
            </>
          )}
        </div>
        <button
          type="button"
          onClick={cycleSelectedPiece}
          className="px-2.5 py-0.5 rounded-lg bg-slate-800/90 border border-slate-600 text-sky-300 font-semibold active:scale-95 transition-transform cursor-pointer whitespace-nowrap shrink-0"
        >
          {activeSelectedId ? 'Next Block' : 'Select Block'}
        </button>
      </div>

      {/* Achievement Unlocked Toast */}
      {activeToast && (
        <div
          data-testid="achievement-toast"
          className="fixed bottom-24 sm:bottom-6 right-3 sm:right-5 z-40 max-w-xs rounded-xl bg-[#090d16]/95 border border-amber-400/60 shadow-2xl px-3.5 py-2.5 flex items-center gap-2.5 pointer-events-auto"
        >
          <div className="w-8 h-8 rounded-lg bg-amber-400/15 border border-amber-400/40 flex items-center justify-center shrink-0">
            <Trophy className="w-4 h-4 text-amber-300" />
          </div>
          <div className="min-w-0">
            <div className="text-[10px] font-mono-tabular uppercase tracking-wider text-amber-400 font-semibold">
              Trophy Unlocked
            </div>
            <div className="text-xs font-bold text-white truncate">{activeToast.title}</div>
          </div>
          <button
            type="button"
            onClick={() => setActiveToast(null)}
            aria-label="Dismiss Trophy Toast"
            className="p-0.5 text-slate-400 hover:text-white cursor-pointer shrink-0"
          >
            <X className="w-3.5 h-3.5" />
          </button>
        </div>
      )}

      {/* Non-Obstructive Top-Center Live Shadow-Trace Feedback / Hint / Yell Alert / Briefing */}
      {!hasWon && !isOutOfMoves && !levelDrawerOpen && !guideModalOpen && (
        <div className="fixed top-[86px] sm:top-16 left-0 right-0 z-10 flex justify-center px-3 pointer-events-none">
          {activeHint ? (
            <div
              data-testid="blueprint-hint-banner"
              className="pointer-events-auto flex items-center gap-2 max-w-xl px-3.5 py-1.5 rounded-xl bg-[#090d16]/95 border border-cyan-400/60 shadow-lg text-xs text-cyan-100"
            >
              <Lightbulb className="w-3.5 h-3.5 text-cyan-300 shrink-0" />
              <span className="truncate font-medium">{activeHint.reason}</span>
              <button
                type="button"
                onClick={clearHint}
                aria-label="Dismiss Blueprint Hint"
                className="p-0.5 rounded text-slate-400 hover:text-white cursor-pointer shrink-0"
              >
                <X className="w-3.5 h-3.5" />
              </button>
            </div>
          ) : hoverShadowFeedback ? (
            <div
              data-testid="shadow-trace-feedback-banner"
              className={`flex items-center gap-2 max-w-xl px-3.5 py-1.5 rounded-xl bg-[#090d16]/95 border shadow-lg text-xs font-medium ${
                hoverShadowFeedback.kind === 'danger'
                  ? 'border-rose-400/75 text-rose-200'
                  : hoverShadowFeedback.kind === 'cool'
                  ? 'border-cyan-400/75 text-cyan-200'
                  : hoverShadowFeedback.kind === 'blank'
                  ? 'border-amber-300/75 text-amber-200'
                  : 'border-emerald-400/65 text-emerald-200'
              }`}
            >
              <span>{hoverShadowFeedback.message}</span>
            </div>
          ) : winStatus.angryBalconiesCount > 0 && movesCount > 0 ? (
            <div
              data-testid="balcony-yell-banner"
              className="flex items-center gap-2 max-w-xl px-3.5 py-1.5 rounded-xl bg-[#450a0a]/90 border border-rose-400/70 shadow-lg text-xs font-semibold text-rose-100"
            >
              <AlertTriangle className="w-3.5 h-3.5 text-rose-300 shrink-0" />
              <span>
                {winStatus.angryBalconiesCount}{' '}
                {winStatus.angryBalconiesCount === 1 ? 'balcony is' : 'balconies are'} yelling — clear their sun ray!
              </span>
            </div>
          ) : (
            !briefingDismissed &&
            tacticalBriefingText.length > 0 && (
              <button
                type="button"
                data-testid="tactical-briefing-banner"
                onClick={() => setBriefingDismissed(true)}
                className="pointer-events-auto flex items-center gap-2 max-w-xl px-3.5 py-1.5 rounded-xl bg-[#090d16]/90 border border-slate-700/80 shadow-md text-[11px] sm:text-xs font-mono-tabular text-amber-200 hover:border-slate-500 transition-colors cursor-pointer"
                title="Click to dismiss briefing"
              >
                <span className="truncate">{tacticalBriefingText}</span>
              </button>
            )
          )}
        </div>
      )}

      {/* Mobile Dual-Corner Round Controls: Bottom-Left Move Joystick & Bottom-Right Rotate Wheel */}
      <MobileGameControls
        hasSelectedBlock={Boolean(activeSelectedId) && !isOutOfMoves}
        onMove={handleNudgeSelected}
        onRotate={handleRotateAxis}
      />

      {/* Campaign & Daily Challenge Drawer */}
      {levelDrawerOpen && (
        <div
          data-testid="level-drawer-modal"
          role="dialog"
          aria-modal="true"
          aria-label="Campaign and Daily Architect Challenge"
          className="fixed inset-0 z-30 flex items-center justify-center p-3 sm:p-5 bg-black/75 pointer-events-auto"
          onClick={() => setLevelDrawerOpen(false)}
        >
          <div
            className="w-full max-w-3xl max-h-[86dvh] overflow-y-auto rounded-2xl bg-[#0f172a] border border-slate-700 shadow-2xl p-4 sm:p-6"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="flex items-start justify-between gap-3 pb-3 mb-4 border-b border-slate-800">
              <div>
                <div className="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-[10px] sm:text-xs font-mono-tabular uppercase tracking-wider font-semibold">
                  <span className="text-sky-400">{architectRank.title}</span>
                  <span aria-hidden="true" className="text-slate-600">
                    ·
                  </span>
                  <span className="inline-flex items-center gap-1 text-amber-300">
                    <Star className="w-3.5 h-3.5 fill-amber-400 text-amber-400" />
                    {totalEarnedStars}/{PUZZLE_LEVELS.length * 3}
                  </span>
                  <span aria-hidden="true" className="text-slate-600">
                    ·
                  </span>
                  <span className="inline-flex items-center gap-1 text-orange-300">
                    <Flame className="w-3.5 h-3.5 text-orange-400" />
                    {dailyProgress.currentStreak}d Streak
                  </span>
                </div>
                <h2 className="mt-0.5 font-display text-lg sm:text-xl font-bold text-white">
                  {drawerTab === 'campaign'
                    ? `Architectural Campaign (01 – ${PUZZLE_LEVELS.length})`
                    : drawerTab === 'daily'
                    ? 'Daily Architect Challenge'
                    : drawerTab === 'studio'
                    ? 'Architectural Studio & Crane Settings'
                    : `Architect Trophies (${unlockedAchievements.length}/${ACHIEVEMENTS.length})`}
                </h2>
              </div>
              <button
                type="button"
                onClick={() => setLevelDrawerOpen(false)}
                className="p-2 rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-300 cursor-pointer"
                aria-label="Close Level Selector"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Segmented Mode Tabs */}
            <div className="flex items-center gap-1.5 sm:gap-2 mb-4 overflow-x-auto pb-1">
              <button
                type="button"
                data-testid="drawer-tab-campaign"
                onClick={() => setDrawerTab('campaign')}
                className={`flex items-center gap-1.5 px-3 py-2 rounded-xl text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap shrink-0 ${
                  drawerTab === 'campaign'
                    ? 'bg-sky-500/20 border-sky-400 text-sky-200'
                    : 'bg-slate-900 border-slate-800 text-slate-400 hover:text-slate-200'
                }`}
              >
                <Grid className="w-3.5 h-3.5" />
                <span>Campaign ({PUZZLE_LEVELS.length})</span>
              </button>
              <button
                type="button"
                data-testid="drawer-tab-daily"
                onClick={() => setDrawerTab('daily')}
                className={`flex items-center gap-1.5 px-3 py-2 rounded-xl text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap shrink-0 ${
                  drawerTab === 'daily'
                    ? 'bg-amber-500/20 border-amber-400 text-amber-200'
                    : 'bg-slate-900 border-slate-800 text-slate-400 hover:text-slate-200'
                }`}
              >
                <Calendar className="w-3.5 h-3.5" />
                <span>Daily</span>
                {todayDailyStars > 0 && (
                  <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 ml-0.5" />
                )}
              </button>
              <button
                type="button"
                data-testid="drawer-tab-studio"
                onClick={() => setDrawerTab('studio')}
                className={`flex items-center gap-1.5 px-3 py-2 rounded-xl text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap shrink-0 ${
                  drawerTab === 'studio'
                    ? 'bg-emerald-500/20 border-emerald-400 text-emerald-200'
                    : 'bg-slate-900 border-slate-800 text-slate-400 hover:text-slate-200'
                }`}
              >
                <Palette className="w-3.5 h-3.5" />
                <span>Studio</span>
              </button>
              <button
                type="button"
                data-testid="drawer-tab-trophies"
                onClick={() => setDrawerTab('trophies')}
                className={`flex items-center gap-1.5 px-3 py-2 rounded-xl text-xs font-semibold border transition-colors cursor-pointer whitespace-nowrap shrink-0 ${
                  drawerTab === 'trophies'
                    ? 'bg-amber-500/20 border-amber-400 text-amber-200'
                    : 'bg-slate-900 border-slate-800 text-slate-400 hover:text-slate-200'
                }`}
              >
                <Trophy className="w-3.5 h-3.5" />
                <span>
                  Trophies ({unlockedAchievements.length}/{ACHIEVEMENTS.length})
                </span>
              </button>
            </div>

            {drawerTab === 'campaign' ? (
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
                {PUZZLE_LEVELS.map((lvl) => {
                  const isCurrent = !isDailyMode && lvl.id === activeLevelId;
                  const rec = levelProgress[lvl.id];
                  const bestStars = rec?.bestStars ?? 0;
                  const lvlSun = lvl.sunPreset ?? 'noon';
                  const hasCore = lvl.pieces.some((p) => p.isLocked);
                  const rulesSummary: string[] = [];
                  if (lvlSun !== 'noon') rulesSummary.push(SUN_PRESETS[lvlSun].shortLabel);
                  if (hasCore) rulesSummary.push('Core');
                  if ((lvl.vipBalconies?.length ?? 0) > 0) rulesSummary.push('VIP');
                  if ((lvl.shadeSeekerBalconies?.length ?? 0) > 0) rulesSummary.push('Shade');
                  const ditchQuota = lvl.maxAllowedShaded ?? 0;
                  if (ditchQuota > 0) rulesSummary.push(`${ditchQuota} Ditch`);

                  return (
                    <button
                      key={lvl.id}
                      type="button"
                      data-testid={`select-level-${lvl.number}`}
                      onClick={() => handleSelectLevel(lvl.id)}
                      className={`flex flex-col items-start text-left p-3 rounded-xl border transition-all cursor-pointer ${
                        isCurrent
                          ? 'bg-sky-500/20 border-sky-400 text-white shadow-lg'
                          : 'bg-slate-900/90 hover:bg-slate-800/90 border-slate-800 text-slate-300'
                      }`}
                    >
                      <div className="w-full flex items-center justify-between gap-1 mb-1">
                        <span className="font-mono-tabular text-xs font-bold text-sky-400">
                          LVL {lvl.number}
                        </span>
                        <div className="flex items-center gap-0.5" aria-label={`${bestStars} of 3 stars`}>
                          {[1, 2, 3].map((starIdx) => (
                            <Star
                              key={starIdx}
                              className={`w-3 h-3 ${
                                starIdx <= bestStars
                                  ? 'fill-amber-400 text-amber-400'
                                  : 'text-slate-700'
                              }`}
                            />
                          ))}
                        </div>
                      </div>
                      <div className="font-semibold text-xs text-white line-clamp-1">
                        {lvl.title.replace(/^\d+\.\s*/, '')}
                      </div>
                      <div className="mt-1 font-mono-tabular text-[10px] text-slate-400">
                        Cap {lvl.maxHeight ?? 5}F · Par {lvl.parMoves ?? 20} · {lvl.pieces.length} Blks
                      </div>
                      {rulesSummary.length > 0 && (
                        <div className="mt-0.5 font-mono-tabular text-[10px] text-amber-300/90 line-clamp-1">
                          {rulesSummary.join(' · ')}
                        </div>
                      )}
                    </button>
                  );
                })}
              </div>
            ) : drawerTab === 'daily' ? (
              <div
                data-testid="daily-challenge-panel"
                className="rounded-2xl bg-[#090d16] border border-slate-800 p-4 sm:p-5"
              >
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-4 border-b border-slate-800">
                  <div>
                    <div className="font-mono-tabular text-[11px] uppercase tracking-wider text-amber-400 font-semibold">
                      {formatDailyDateLabel(todayDateKey)} · Seeded Architectural Site
                    </div>
                    <h3 className="mt-0.5 font-display text-lg font-bold text-white">
                      {dailyLevel.title}
                    </h3>
                    <p className="mt-1 text-xs text-slate-400">
                      {SUN_PRESETS[dailyLevel.sunPreset ?? 'noon'].description}
                    </p>
                  </div>
                  <button
                    type="button"
                    data-testid="play-daily-challenge-button"
                    onClick={handleSelectDailyChallenge}
                    className="flex items-center justify-center gap-2 px-5 py-2.5 rounded-xl text-xs font-bold text-slate-950 bg-amber-400 hover:bg-amber-300 active:scale-95 transition-all cursor-pointer whitespace-nowrap shrink-0"
                  >
                    <Calendar className="w-4 h-4" />
                    <span>{todayDailyStars > 0 ? 'Replay Daily' : "Play Today's Challenge"}</span>
                  </button>
                </div>

                {/* Daily Rules & Site Specs */}
                <div className="mt-4 grid grid-cols-2 sm:grid-cols-4 gap-3 font-mono-tabular text-xs">
                  <div className="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
                    <div className="text-[10px] text-slate-400 uppercase">Solar Shift</div>
                    <div className="mt-0.5 font-bold text-amber-300">
                      {SUN_PRESETS[dailyLevel.sunPreset ?? 'noon'].shortLabel}
                    </div>
                  </div>
                  <div className="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
                    <div className="text-[10px] text-slate-400 uppercase">Zoning / Par</div>
                    <div className="mt-0.5 font-bold text-cyan-300">
                      {dailyLevel.maxHeight ?? 5}F · Par {dailyLevel.parMoves ?? 18}
                    </div>
                  </div>
                  <div className="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
                    <div className="text-[10px] text-slate-400 uppercase">Balcony Rules</div>
                    <div className="mt-0.5 font-bold text-white">
                      {dailyLevel.vipBalconies?.length ?? 0} VIP ·{' '}
                      {dailyLevel.shadeSeekerBalconies?.length ?? 0} Shade
                    </div>
                  </div>
                  <div className="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
                    <div className="text-[10px] text-slate-400 uppercase">Site Modifiers</div>
                    <div className="mt-0.5 font-bold text-slate-200">
                      {dailyLevel.pieces.some((p) => p.isLocked) ? 'Anchored Core' : 'Open Lot'}
                      {(dailyLevel.maxAllowedShaded ?? 0) > 0
                        ? ` · ${dailyLevel.maxAllowedShaded} Ditch`
                        : ''}
                    </div>
                  </div>
                </div>

                {/* Streak & Rank Career Progress */}
                <div className="mt-4 pt-4 border-t border-slate-800 flex flex-wrap items-center justify-between gap-3 text-xs font-mono-tabular text-slate-300">
                  <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
                    <span className="inline-flex items-center gap-1 text-orange-300 font-semibold">
                      <Flame className="w-3.5 h-3.5 text-orange-400" />
                      Streak {dailyProgress.currentStreak}d
                    </span>
                    <span className="text-slate-600" aria-hidden="true">
                      ·
                    </span>
                    <span>Best {dailyProgress.bestStreak}d</span>
                    <span className="text-slate-600" aria-hidden="true">
                      ·
                    </span>
                    <span>Cleared {dailyProgress.completedDates.length}</span>
                    {todayDailyStars > 0 && todayDailyBestMoves !== undefined && (
                      <>
                        <span className="text-slate-600" aria-hidden="true">
                          ·
                        </span>
                        <span className="text-emerald-400 font-semibold">
                          Today: {todayDailyStars}★ ({todayDailyBestMoves} moves)
                        </span>
                      </>
                    )}
                  </div>
                  <div className="text-sky-300">
                    Rank: {architectRank.title}
                    {architectRank.nextTitle
                      ? ` (${architectRank.starsToNext} pts to ${architectRank.nextTitle})`
                      : ' (Max Rank)'}
                  </div>
                </div>
              </div>
            ) : drawerTab === 'studio' ? (
              <div data-testid="studio-settings-panel" className="space-y-4">
                {/* Unlockable 3D Building Facade Skins */}
                <div>
                  <div className="flex items-center justify-between gap-2 mb-2.5">
                    <div className="text-xs font-semibold text-white">
                      Tower Facade Materials
                    </div>
                    <div className="font-mono-tabular text-[11px] text-amber-300">
                      Career Score: {careerStarPoints} pts
                    </div>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                    {THEME_ORDER.map((id) => {
                      const cfg = GLASS_THEMES[id];
                      const unlocked = careerStarPoints >= cfg.unlockStars;
                      const selected = themeId === id;
                      return (
                        <button
                          key={id}
                          type="button"
                          data-testid={`studio-theme-${id}`}
                          onClick={() => handleSelectTheme(id)}
                          disabled={!unlocked}
                          className={`flex items-start gap-3 p-3 rounded-xl border text-left transition-all ${
                            selected
                              ? 'bg-sky-500/20 border-sky-400 text-white shadow-md cursor-pointer'
                              : unlocked
                              ? 'bg-[#090d16] hover:bg-slate-800/90 border-slate-800 text-slate-200 cursor-pointer'
                              : 'bg-slate-950/60 border-slate-800/70 text-slate-500 cursor-not-allowed'
                          }`}
                        >
                          <div
                            className={`w-9 h-9 rounded-lg border border-white/20 shrink-0 mt-0.5 flex items-center justify-center ${
                              id === 'cyan'
                                ? 'bg-slate-300'
                                : id === 'quartz'
                                ? 'bg-blue-400'
                                : id === 'emerald'
                                ? 'bg-emerald-400'
                                : id === 'amber'
                                ? 'bg-orange-400'
                                : 'bg-slate-900 border-amber-400/70'
                            }`}
                          >
                            {!unlocked ? (
                              <Lock
                                className={`w-4 h-4 ${
                                  id === 'obsidian' ? 'text-amber-400' : 'text-slate-950/80'
                                }`}
                              />
                            ) : selected ? (
                              <Check
                                className={`w-4 h-4 ${
                                  id === 'obsidian' ? 'text-amber-300' : 'text-slate-950'
                                }`}
                              />
                            ) : null}
                          </div>
                          <div className="min-w-0 flex-1">
                            <div className="flex items-center justify-between gap-2">
                              <span className="text-xs font-bold truncate">{cfg.name}</span>
                              <span
                                className={`font-mono-tabular text-[10px] font-semibold shrink-0 ${
                                  selected
                                    ? 'text-sky-300'
                                    : unlocked
                                    ? 'text-emerald-400'
                                    : 'text-amber-300/80'
                                }`}
                              >
                                {selected
                                  ? 'Equipped'
                                  : unlocked
                                  ? 'Unlocked'
                                  : `${cfg.unlockStars} pts`}
                              </span>
                            </div>
                            <p className="mt-0.5 text-[11px] text-slate-400 leading-snug">
                              {cfg.description}
                            </p>
                          </div>
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* 3-Tier Crane Speed Control */}
                <div className="p-3.5 rounded-xl bg-[#090d16] border border-slate-800 space-y-3">
                  <div className="flex items-center justify-between gap-2">
                    <div className="flex items-center gap-2.5">
                      <div className="w-9 h-9 rounded-lg bg-amber-400/15 border border-amber-400/30 flex items-center justify-center shrink-0">
                        <Zap className="w-4 h-4 text-amber-300" />
                      </div>
                      <div>
                        <div className="text-xs font-bold text-white">Tower Crane Hoist Speed</div>
                        <div className="text-[11px] text-slate-400">
                          Controls slewing, trolley travel &amp; weighted landing pace (Shortcut: F).
                        </div>
                      </div>
                    </div>
                  </div>
                  <div
                    role="radiogroup"
                    aria-label="Tower Crane Hoist Speed"
                    className="grid grid-cols-3 gap-2"
                  >
                    {CRANE_SPEED_OPTIONS.map((opt) => {
                      const active = craneSpeedMode === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          role="radio"
                          aria-checked={active}
                          data-testid={`crane-speed-${opt.id}`}
                          onClick={() => handleSetCraneSpeed(opt.id)}
                          className={`flex flex-col items-start px-3 py-2 rounded-xl border text-left transition-colors cursor-pointer ${
                            active
                              ? 'bg-amber-400/20 border-amber-400 text-amber-200'
                              : 'bg-slate-900/80 border-slate-800 text-slate-300 hover:border-slate-700 hover:bg-slate-800/80'
                          }`}
                        >
                          <div className="flex items-center justify-between w-full gap-1">
                            <span className="text-xs font-bold">{opt.label}</span>
                            <span
                              className={`font-mono-tabular text-[11px] font-bold ${
                                active ? 'text-amber-300' : 'text-slate-500'
                              }`}
                            >
                              {opt.multiplier}
                            </span>
                          </div>
                          <span className="mt-0.5 text-[10px] text-slate-400 leading-tight">
                            {opt.hint}
                          </span>
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Site Audio & Foreman Walkie-Talkie Radio Mixer */}
                <div className="p-3.5 rounded-xl bg-[#090d16] border border-slate-800 space-y-3">
                  <div className="flex items-center justify-between gap-2">
                    <div className="flex items-center gap-2.5">
                      <div className="w-9 h-9 rounded-lg bg-emerald-500/15 border border-emerald-400/30 flex items-center justify-center shrink-0">
                        <Radio className="w-4 h-4 text-emerald-300" />
                      </div>
                      <div>
                        <div className="text-xs font-bold text-white">
                          Site Audio &amp; Foreman Radio
                        </div>
                        <div className="text-[11px] text-slate-400">
                          Mix cityscape ambience, mechanical crane foley, and walkie-talkie callouts.
                        </div>
                      </div>
                    </div>
                    {isMuted && (
                      <button
                        type="button"
                        onClick={() => soundFX.toggleMute()}
                        className="px-2.5 py-1 rounded-lg text-[11px] font-bold bg-rose-500/20 text-rose-300 border border-rose-500/40 hover:bg-rose-500/30 cursor-pointer whitespace-nowrap"
                      >
                        Unmute All
                      </button>
                    )}
                  </div>
                  <div className="grid grid-cols-3 gap-2">
                    {(
                      [
                        {
                          key: 'ambientEnabled' as const,
                          label: 'City Ambience',
                          detail: 'Traffic, wind & birds',
                        },
                        {
                          key: 'craneSfxEnabled' as const,
                          label: 'Crane Foley',
                          detail: 'Latch, winch & thud',
                        },
                        {
                          key: 'voiceEnabled' as const,
                          label: 'Foreman Radio',
                          detail: 'Walkie-talkie callouts',
                        },
                      ] as const
                    ).map((item) => {
                      const enabled = audioMix[item.key];
                      return (
                        <button
                          key={item.key}
                          type="button"
                          data-testid={`audio-mix-${item.key}`}
                          aria-pressed={enabled}
                          onClick={() => handleToggleAudioChannel(item.key)}
                          className={`flex flex-col items-start px-3 py-2 rounded-xl border text-left transition-colors cursor-pointer ${
                            enabled
                              ? 'bg-emerald-500/15 border-emerald-400/50 text-emerald-200'
                              : 'bg-slate-900/80 border-slate-800 text-slate-400 hover:border-slate-700'
                          }`}
                        >
                          <div className="flex items-center justify-between w-full gap-1">
                            <span className="text-[11px] font-bold truncate">{item.label}</span>
                            <span
                              className={`font-mono-tabular text-[10px] font-bold ${
                                enabled ? 'text-emerald-300' : 'text-slate-500'
                              }`}
                            >
                              {enabled ? 'ON' : 'OFF'}
                            </span>
                          </div>
                          <span className="mt-0.5 text-[10px] text-slate-400 leading-tight">
                            {item.detail}
                          </span>
                        </button>
                      );
                    })}
                  </div>
                </div>
              </div>
            ) : (
              <div
                data-testid="trophies-panel"
                className="grid grid-cols-1 sm:grid-cols-2 gap-2.5"
              >
                {ACHIEVEMENTS.map((ach) => {
                  const unlocked = unlockedAchievements.includes(ach.id);
                  return (
                    <div
                      key={ach.id}
                      className={`flex items-start gap-3 p-3 rounded-xl border ${
                        unlocked
                          ? 'bg-amber-500/10 border-amber-400/40'
                          : 'bg-[#090d16] border-slate-800/80 opacity-70'
                      }`}
                    >
                      <div
                        className={`w-9 h-9 rounded-lg flex items-center justify-center shrink-0 border ${
                          unlocked
                            ? 'bg-amber-400/20 border-amber-400/50 text-amber-300'
                            : 'bg-slate-900 border-slate-800 text-slate-600'
                        }`}
                      >
                        {unlocked ? <Trophy className="w-4 h-4" /> : <Lock className="w-4 h-4" />}
                      </div>
                      <div className="min-w-0">
                        <div className="flex items-center gap-2">
                          <span className="text-xs font-bold text-white truncate">
                            {ach.title}
                          </span>
                          <span className="font-mono-tabular text-[10px] uppercase text-slate-400">
                            {ach.category}
                          </span>
                        </div>
                        <p className="mt-0.5 text-[11px] text-slate-400 leading-snug">
                          {ach.description}
                        </p>
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        </div>
      )}

      {/* Architectural Field Manual (?) Rules Modal */}
      {guideModalOpen && (
        <div
          data-testid="rules-guide-modal"
          role="dialog"
          aria-modal="true"
          aria-label="Architectural Field Manual"
          className="fixed inset-0 z-30 flex items-center justify-center p-3 sm:p-5 bg-black/75 pointer-events-auto"
          onClick={() => setGuideModalOpen(false)}
        >
          <div
            className="w-full max-w-2xl max-h-[85dvh] overflow-y-auto rounded-2xl bg-[#0f172a] border border-slate-700 shadow-2xl p-4 sm:p-6"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="flex items-center justify-between gap-3 pb-3 mb-4 border-b border-slate-800">
              <div>
                <div className="text-[10px] sm:text-xs font-mono-tabular uppercase tracking-widest text-sky-400 font-semibold">
                  Right to Light Regulations
                </div>
                <h2 className="font-display text-lg sm:text-xl font-bold text-white">
                  Architectural Field Manual
                </h2>
              </div>
              <button
                type="button"
                onClick={() => setGuideModalOpen(false)}
                className="p-2 rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-300 cursor-pointer"
                aria-label="Close Field Manual"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs text-slate-300">
              <div className="p-3 rounded-xl bg-[#090d16] border border-slate-800">
                <div className="font-semibold text-amber-300 mb-1">Gold VIP Balconies</div>
                <p className="text-slate-400 leading-relaxed">
                  VIP suites with golden awnings have strict solar rights. Never cast a shadow on a
                  Gold VIP balcony.
                </p>
              </div>
              <div className="p-3 rounded-xl bg-[#090d16] border border-slate-800">
                <div className="font-semibold text-cyan-300 mb-1">Cool-Blue Shade-Seekers</div>
                <p className="text-slate-400 leading-relaxed">
                  Overheated balconies that must be deliberately shaded by a solid tower module to
                  cool down.
                </p>
              </div>
              <div className="p-3 rounded-xl bg-[#090d16] border border-slate-800">
                <div className="font-semibold text-orange-300 mb-1">Ditch-a-Balcony Permit</div>
                <p className="text-slate-400 leading-relaxed">
                  On tight lots with a 1 Ditch permit, you may sacrifice 1 regular (non-VIP)
                  balcony to make your tower fit.
                </p>
              </div>
              <div className="p-3 rounded-xl bg-[#090d16] border border-slate-800">
                <div className="font-semibold text-sky-300 mb-1">Zoning Height Cap</div>
                <p className="text-slate-400 leading-relaxed">
                  The glowing cyan ceiling marks the maximum height (4F–6F). No block may stack
                  above the zoning cap.
                </p>
              </div>
              <div className="p-3 rounded-xl bg-[#090d16] border border-slate-800">
                <div className="font-semibold text-amber-200 mb-1">Dynamic Solar Shifts</div>
                <p className="text-slate-400 leading-relaxed">
                  Morning East and Golden West levels angle the sun diagonally. Toggle Sun Rays (V)
                  to trace exact light corridors.
                </p>
              </div>
              <div className="p-3 rounded-xl bg-[#090d16] border border-slate-800">
                <div className="font-semibold text-amber-300 mb-1 flex items-center gap-1.5">
                  <Box className="w-3.5 h-3.5 text-amber-300" />
                  <span>Blank Blocks &amp; Light Tunnels</span>
                </div>
                <p className="text-slate-400 leading-relaxed">
                  Open steel Blank Blocks (B) let 100% of sunlight pass straight through! Use them
                  as stilts in sun corridors to create glowing Light Tunnels. Hazard-striped
                  Concrete Cores are locked to the lot.
                </p>
              </div>
            </div>

            <div className="mt-4 pt-3 border-t border-slate-800 flex flex-wrap items-center justify-between gap-2 text-[11px] font-mono-tabular text-slate-400">
              <span>WASD Move · X/Y/C Rotate · B Blank Block · V Rays · G Camera · H Hint · Z Undo</span>
              <button
                type="button"
                onClick={() => setGuideModalOpen(false)}
                className="px-4 py-1.5 rounded-lg bg-sky-400 hover:bg-sky-300 text-slate-950 font-bold cursor-pointer"
              >
                Got It
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Out of Crane Moves Modal */}
      {isOutOfMoves && !levelDrawerOpen && !guideModalOpen && (
        <div
          data-testid="out-of-moves-modal"
          role="dialog"
          aria-modal="true"
          aria-labelledby="out-of-moves-title"
          className="fixed inset-0 z-30 flex items-center justify-center p-3 sm:p-4 bg-black/75 pointer-events-auto"
        >
          <div className="w-full max-w-md rounded-2xl bg-[#0f172a] border border-rose-500/40 shadow-2xl p-5 sm:p-6 text-center">
            <div className="mx-auto mb-3 w-12 h-12 rounded-xl bg-rose-500/15 border border-rose-500/40 flex items-center justify-center">
              <AlertTriangle className="w-6 h-6 text-rose-400" />
            </div>

            <div className="text-[11px] font-mono-tabular font-semibold uppercase tracking-widest text-rose-400 mb-1">
              Crane Budget Exhausted
            </div>
            <h2
              id="out-of-moves-title"
              className="font-display text-xl sm:text-2xl font-bold text-white tracking-tight"
            >
              Out of Crane Moves
            </h2>
            <p className="mt-1.5 text-xs sm:text-sm text-slate-300">
              You used all {maxMoves} crane moves on{' '}
              {isDailyMode ? "today's Daily Challenge" : `Level ${activeLevel.number}`}. Undo a
              step to re-route your tower or retry cleanly for 3 stars.
            </p>

            <div className="mt-4 flex items-center justify-center gap-3 font-mono-tabular text-xs text-slate-400">
              <span>
                Stacked {winStatus.placedPiecesCount}/{winStatus.totalPieces}
              </span>
              <span aria-hidden="true" className="text-slate-600">
                ·
              </span>
              <span>Cap {maxHeight}F</span>
              <span aria-hidden="true" className="text-slate-600">
                ·
              </span>
              <span className={balconyRuleStatus.className}>{balconyRuleStatus.label}</span>
            </div>

            <div className="mt-5 flex items-center justify-center gap-3">
              <button
                type="button"
                data-testid="out-of-moves-undo-button"
                onClick={undo}
                disabled={history.length === 0}
                className={`flex items-center gap-1.5 px-4 py-2.5 rounded-xl text-xs font-semibold border transition-colors whitespace-nowrap ${
                  history.length > 0
                    ? 'text-sky-200 bg-slate-800 hover:bg-slate-700 border-slate-600 cursor-pointer'
                    : 'text-slate-500 bg-slate-900 border-slate-800 cursor-not-allowed'
                }`}
              >
                <Undo2 className="w-4 h-4" />
                <span>Undo Move</span>
              </button>

              <button
                type="button"
                data-testid="out-of-moves-retry-button"
                onClick={resetLevel}
                className="flex items-center gap-1.5 px-5 py-2.5 rounded-xl text-xs font-bold text-slate-950 bg-sky-400 hover:bg-sky-300 transition-colors cursor-pointer whitespace-nowrap"
              >
                <RotateCcw className="w-4 h-4" />
                <span>Retry Level</span>
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Level Cleared Overlay Modal when Right to Light Validator Passes AND Block Has Finished Moving */}
      {hasWon && !isCraneAnimating && !modalDismissedForView && (
        <div
          data-testid="level-complete-modal"
          role="dialog"
          aria-modal="true"
          aria-labelledby="level-complete-title"
          className="fixed inset-0 z-30 flex items-center justify-center p-3 sm:p-4 bg-black/75 pointer-events-auto"
        >
          <div className="w-full max-w-md max-h-[90dvh] overflow-y-auto rounded-2xl bg-[#0f172a] border border-slate-700 shadow-2xl p-4 sm:p-6 text-center">
            <div className="mx-auto mb-2.5 w-10 h-10 sm:w-12 sm:h-12 rounded-xl bg-emerald-500/15 border border-emerald-500/40 flex items-center justify-center">
              <Award className="w-5 h-5 sm:w-6 sm:h-6 text-emerald-400" />
            </div>

            {/* 3-Star Performance Rating */}
            <div
              data-testid="level-complete-stars"
              className="flex items-center justify-center gap-2 mb-2"
              aria-label={`Earned ${earnedStars} out of 3 stars`}
            >
              {[1, 2, 3].map((starIdx) => {
                const filled = starIdx <= earnedStars;
                return (
                  <Star
                    key={starIdx}
                    className={`w-7 h-7 sm:w-8 sm:h-8 transition-transform ${
                      filled
                        ? 'fill-amber-400 text-amber-400 drop-shadow-[0_0_10px_rgba(251,191,36,0.45)] scale-105'
                        : 'text-slate-700'
                    }`}
                  />
                );
              })}
            </div>

            <div className="text-[10px] sm:text-[11px] font-mono-tabular font-semibold uppercase tracking-widest text-emerald-400 mb-1">
              {isDailyMode
                ? `Daily Challenge Certified · ${dailyProgress.currentStreak}d Streak`
                : 'Right to Light Certified'}
            </div>
            <h2
              id="level-complete-title"
              className="font-display text-xl sm:text-2xl font-bold text-white tracking-tight"
            >
              {isDailyMode ? 'Daily Challenge Cleared' : `Level ${activeLevel.number} Cleared`}
            </h2>
            <p className="mt-1 text-xs sm:text-sm text-slate-300">{levelClearedSubtitle}</p>

            {/* Right to Light Summary Metrics */}
            <div className="mt-4 sm:mt-5 grid grid-cols-3 gap-2 p-2.5 sm:p-3 rounded-xl bg-[#090d16] border border-slate-800 font-mono-tabular">
              <div>
                <div className="text-[10px] sm:text-[11px] text-slate-400">Units / Cap</div>
                <div className="text-xs sm:text-sm font-bold text-emerald-400">
                  {winStatus.placedPiecesCount}/{winStatus.totalPieces} · {maxHeight}F
                </div>
              </div>
              <div className="border-x border-slate-800">
                <div className="text-[10px] sm:text-[11px] text-slate-400">Balconies</div>
                <div className="text-xs sm:text-sm font-bold text-amber-300">
                  {winStatus.happyBalconiesCount}/{windowCoordinates.length} Happy
                </div>
              </div>
              <div>
                <div className="text-[10px] sm:text-[11px] text-slate-400">Moves / Par</div>
                <div className="text-xs sm:text-sm font-bold text-sky-400">
                  {movesCount} / {parMoves}
                </div>
              </div>
            </div>

            {isDailyMode ? (
              <div className="mt-2.5 font-mono-tabular text-[11px] text-amber-300">
                Streak: {dailyProgress.currentStreak}d (Best {dailyProgress.bestStreak}d) · Rank:{' '}
                {architectRank.title}
              </div>
            ) : (
              activeLevelRecord && (
                <div className="mt-2.5 font-mono-tabular text-[11px] text-slate-400">
                  Best: {activeLevelRecord.bestStars}★ · {activeLevelRecord.bestMoves} Moves
                  {earnedStars < 3 ? ` · Beat ${parMoves} moves for 3★` : ' · Master Architect!'}
                </div>
              )
            )}

            {winStatus.lightTunnelCount > 0 && (
              <div className="mt-2.5 px-3 py-1.5 rounded-xl bg-cyan-500/10 border border-cyan-400/40 font-mono-tabular text-[11px] text-cyan-200 flex items-center justify-center gap-1.5">
                <Sun className="w-3.5 h-3.5 text-amber-300 shrink-0" />
                <span>
                  Light Tunnels: {winStatus.lightTunnelCount} sunlit{' '}
                  {winStatus.lightTunnelCount === 1 ? 'balcony' : 'balconies'} via Blank Blocks!
                </span>
              </div>
            )}

            {newlyUnlockedRun.length > 0 && (
              <div className="mt-3 px-3 py-2 rounded-xl bg-amber-500/10 border border-amber-400/40 text-xs text-amber-200 flex items-center justify-center gap-2">
                <Trophy className="w-4 h-4 text-amber-300 shrink-0" />
                <span>
                  Unlocked:{' '}
                  <strong>{newlyUnlockedRun.map((a) => a.title).join(', ')}</strong>
                </span>
              </div>
            )}

            {/* Modal Actions */}
            <div className="mt-4 sm:mt-5 flex flex-wrap items-center justify-center gap-2">
              <button
                type="button"
                onClick={() => setModalDismissedForView(true)}
                className="flex items-center gap-1.5 px-3 py-2.5 rounded-xl text-xs font-medium text-slate-300 bg-slate-800 hover:bg-slate-700 border border-slate-700 transition-colors cursor-pointer whitespace-nowrap"
              >
                <Eye className="w-4 h-4" />
                <span>Inspect</span>
              </button>

              <button
                type="button"
                data-testid="share-result-button"
                onClick={() => void handleShareResult()}
                className="flex items-center gap-1.5 px-3 py-2.5 rounded-xl text-xs font-semibold text-sky-200 bg-slate-800 hover:bg-slate-700 border border-sky-400/40 transition-colors cursor-pointer whitespace-nowrap"
              >
                {shareCopied ? (
                  <Check className="w-4 h-4 text-emerald-400" />
                ) : (
                  <Share2 className="w-4 h-4" />
                )}
                <span>{shareCopied ? 'Copied!' : 'Share'}</span>
              </button>

              {earnedStars < 3 && (
                <button
                  type="button"
                  onClick={resetLevel}
                  className="flex items-center gap-1.5 px-3 py-2.5 rounded-xl text-xs font-semibold text-amber-200 bg-slate-800 hover:bg-slate-700 border border-amber-400/40 transition-colors cursor-pointer whitespace-nowrap"
                >
                  <RotateCcw className="w-4 h-4" />
                  <span>Replay</span>
                </button>
              )}

              <button
                type="button"
                data-testid="next-level-button"
                onClick={handleNextLevel}
                className="flex items-center gap-1.5 px-4 sm:px-5 py-2.5 rounded-xl text-xs font-semibold text-slate-950 bg-emerald-400 hover:bg-emerald-300 transition-colors cursor-pointer whitespace-nowrap"
              >
                <CheckCircle2 className="w-4 h-4" />
                <span>{isDailyMode ? 'Play Campaign' : 'Next Level'}</span>
                <ArrowRight className="w-4 h-4" />
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Unobstructed Full-Viewport 3D Urban Cityscape with Tower Crane, Gardens, Roads, Cars, Clouds & Birds */}
      <main className="w-full h-full pt-13 sm:pt-14">
        <CubeClusterScene
          pieces={pieces}
          blocks={blocks}
          selectedPieceId={activeSelectedId}
          windowCoordinates={windowCoordinates}
          allowedFloorSet={allowedFloorSet}
          blockedWindowSet={winStatus.blockedWindowSet}
          angryBalconySet={winStatus.angryBalconySet}
          vipBalconySet={winStatus.vipBalconySet}
          shadeSeekerSet={winStatus.shadeSeekerSet}
          lightTunnelBalconies={winStatus.lightTunnelBalconies}
          lightTunnelPipeKeys={winStatus.lightTunnelPipeKeys}
          maxHeight={maxHeight}
          showSunRays={showSunRays}
          sunPreset={sunPreset}
          sunPosition={sunPosition}
          activeHint={activeHint}
          wallStencils={winStatus.wallStencils}
          floorStencils={winStatus.floorStencils}
          lastCraneTransfer={lastCraneTransfer}
          spacing={BLOCK_SPACING}
          themeId={themeId}
          craneSpeedMode={craneSpeedMode}
          dragPlaneMode={dragPlaneMode}
          activeCameraPreset={activeCameraPreset}
          onUserOrbitStart={() => setActiveCameraPreset(null)}
          onSelectPiece={selectPiece}
          onNudgePiece={nudgePiece}
          onMovePieceTo={movePieceTo}
          onMoveSelectedWithGravity={moveSelectedWithGravity}
          onCraneTransferComplete={() => setCraneAnimating(false)}
          onCraneRetractComplete={deselectPieceIfMatching}
          onHoverShadowFeedback={setHoverShadowFeedback}
        />
      </main>
    </div>
  );
}


