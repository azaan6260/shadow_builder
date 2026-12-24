import {
  GRID_Z_MAX,
  GRID_Z_MIN,
  LIGHT_POSITION,
  STAGING_Z_MIN,
  WallPiece,
  calculateGravityDrop,
  checkWinCondition,
  deriveBlocksFromPieces,
  doesShapeBlockSun,
  isBalconyShadedByBlocks,
  isPieceInCentralZone,
  isValidPiecePosition,
  rotatePieceByAxis,
  settlePiecesWithGravity,
} from '../types/puzzle';

export interface BlueprintHint {
  pieceId: string;
  pieceName: string;
  targetPos: [number, number, number];
  targetDims: [number, number, number];
  targetRotation: [number, number, number];
  reason: string;
  actionType: 'fix-vip' | 'cool-shade-seeker' | 'place-safe' | 'clear-ditch';
  isBlankBlock?: boolean;
}

export interface HintSolverInput {
  pieces: WallPiece[];
  windowCoordinates: Array<[number, number]>;
  allowedFloorCells: Array<[number, number]>;
  allowedFloorSet: Set<string>;
  maxHeight: number;
  maxAllowedShaded: number;
  vipBalconies: Array<[number, number]>;
  shadeSeekerBalconies: Array<[number, number]>;
  sunPosition?: [number, number, number];
}

interface OrientationVariant {
  dims: [number, number, number];
  rotation: [number, number, number];
  stepsFromCurrent: number;
}

function getUniqueOrientations(piece: WallPiece): OrientationVariant[] {
  const startDims: [number, number, number] = [...piece.dims];
  const startRot: [number, number, number] = [...(piece.rotation ?? [0, 0, 0])];

  const variants: OrientationVariant[] = [
    { dims: startDims, rotation: startRot, stepsFromCurrent: 0 },
  ];
  const seenDims = new Set<string>([startDims.join(',')]);

  const tryAdd = (
    dims: [number, number, number],
    rotation: [number, number, number],
    steps: number
  ) => {
    const key = dims.join(',');
    if (!seenDims.has(key)) {
      seenDims.add(key);
      variants.push({ dims, rotation, stepsFromCurrent: steps });
    }
  };

  // Single-axis 90° rotations around Y, X, Z
  const rotY = rotatePieceByAxis(startDims, startRot, 'y');
  tryAdd(rotY.dims, rotY.rotation, 1);

  const rotX = rotatePieceByAxis(startDims, startRot, 'x');
  tryAdd(rotX.dims, rotX.rotation, 1);

  const rotZ = rotatePieceByAxis(startDims, startRot, 'z');
  tryAdd(rotZ.dims, rotZ.rotation, 1);

  // Two-step rotations to cover all 3 possible longest-axis orientations
  const rotXY = rotatePieceByAxis(rotX.dims, rotX.rotation, 'y');
  tryAdd(rotXY.dims, rotXY.rotation, 2);

  const rotZY = rotatePieceByAxis(rotZ.dims, rotZ.rotation, 'y');
  tryAdd(rotZY.dims, rotZY.rotation, 2);

  return variants;
}

interface CandidateEval {
  piece: WallPiece;
  pos: [number, number, number];
  dims: [number, number, number];
  rotation: [number, number, number];
  vipShaded: number;
  regularShaded: number;
  satisfiedShadeSeekers: number;
  unsatisfiedShadeSeekers: number;
  stepsFromCurrent: number;
  topY: number;
  score: number;
}

function evaluatePieceCandidates(
  piece: WallPiece,
  input: HintSolverInput,
  requireShadeGain: boolean,
  baselineSatisfiedShade: number
): CandidateEval | null {
  const sunPos = input.sunPosition ?? LIGHT_POSITION;
  const otherPieces = input.pieces.filter((p) => p.id !== piece.id);
  const settledOthers = settlePiecesWithGravity(otherPieces);
  const settledOtherBlocks = deriveBlocksFromPieces(settledOthers);

  const orientations = getUniqueOrientations(piece);
  let best: CandidateEval | null = null;

  for (const variant of orientations) {
    const [w, h, d] = variant.dims;
    const testedAnchors = new Set<string>();

    for (const [fx, fz] of input.allowedFloorCells) {
      for (let ox = 0; ox < w; ox++) {
        for (let oz = 0; oz < d; oz++) {
          const cx = fx - ox;
          const cz = fz - oz;
          const anchorKey = `${cx},${cz}`;
          if (testedAnchors.has(anchorKey)) continue;
          testedAnchors.add(anchorKey);

          if (cz < GRID_Z_MIN || cz + d - 1 > GRID_Z_MAX) continue;

          const dropY = calculateGravityDrop(
            cx,
            cz,
            settledOtherBlocks,
            piece.id,
            variant.dims
          );
          if (dropY + h > input.maxHeight) continue;

          // Skip no-op same position & dims
          if (
            cx === piece.position[0] &&
            dropY === piece.position[1] &&
            cz === piece.position[2] &&
            variant.stepsFromCurrent === 0
          ) {
            continue;
          }

          const candPos: [number, number, number] = [cx, dropY, cz];
          const testPieces = input.pieces.map((p) =>
            p.id === piece.id
              ? {
                  ...p,
                  dims: variant.dims,
                  rotation: variant.rotation,
                  position: candPos,
                }
              : settledOthers.find((s) => s.id === p.id) ?? p
          );

          if (
            !isValidPiecePosition(
              testPieces,
              piece.id,
              candPos,
              variant.dims,
              input.allowedFloorSet,
              input.maxHeight
            )
          ) {
            continue;
          }

          const settledAll = settlePiecesWithGravity(testPieces);
          const result = checkWinCondition(
            settledAll,
            input.windowCoordinates,
            input.allowedFloorSet,
            {
              maxHeight: input.maxHeight,
              maxAllowedShaded: input.maxAllowedShaded,
              vipBalconies: input.vipBalconies,
              shadeSeekerBalconies: input.shadeSeekerBalconies,
              sunPosition: sunPos,
            }
          );

          if (!result.isHeightValid) continue;

          const shadeGain = result.satisfiedShadeSeekers.length - baselineSatisfiedShade;
          if (requireShadeGain && shadeGain <= 0) continue;

          const overDitch = Math.max(
            0,
            result.shadedRegularBalconies.length - input.maxAllowedShaded
          );

          // Score strongly rewards:
          // - 0 VIP violations
          // - 0 excess regular balconies shaded
          // - Cooling Shade-Seekers
          // - Keeping stacks low to leave headroom under maxHeight
          // - Fewer rotations needed
          const score =
            -result.shadedVipBalconies.length * 10000 -
            overDitch * 3000 -
            result.shadedRegularBalconies.length * 40 +
            result.satisfiedShadeSeekers.length * 600 -
            (dropY + h) * 18 -
            variant.stepsFromCurrent * 12 +
            (result.isWin ? 50000 : 0);

          if (!best || score > best.score) {
            best = {
              piece,
              pos: candPos,
              dims: variant.dims,
              rotation: variant.rotation,
              vipShaded: result.shadedVipBalconies.length,
              regularShaded: result.shadedRegularBalconies.length,
              satisfiedShadeSeekers: result.satisfiedShadeSeekers.length,
              unsatisfiedShadeSeekers: result.unsatisfiedShadeSeekers.length,
              stepsFromCurrent: variant.stepsFromCurrent,
              topY: dropY + h,
              score,
            };
          }
        }
      }
    }
  }

  return best;
}

/**
 * Real-time 3D Architectural Blueprint Hint Solver.
 * Inspects the current board and recommends the highest-impact valid placement or relocation
 * respecting Zoning Height Cap, Gold VIPs, Cool-Blue Shade-Seekers, Ditch Permit, and Solar Shift.
 */
export function computeBlueprintHint(input: HintSolverInput): BlueprintHint | null {
  const sunPos = input.sunPosition ?? LIGHT_POSITION;
  const currentStatus = checkWinCondition(
    input.pieces,
    input.windowCoordinates,
    input.allowedFloorSet,
    {
      maxHeight: input.maxHeight,
      maxAllowedShaded: input.maxAllowedShaded,
      vipBalconies: input.vipBalconies,
      shadeSeekerBalconies: input.shadeSeekerBalconies,
      sunPosition: sunPos,
    }
  );

  if (currentStatus.isWin) return null;

  const movablePieces = input.pieces.filter((p) => !p.isLocked);
  if (movablePieces.length === 0) return null;

  const shortName = (name: string) => name.split(' (')[0];

  // Priority 1: If a placed movable piece is currently shading a Gold VIP or exceeding the Ditch permit, relocate it
  const hasVipViolation = currentStatus.shadedVipBalconies.length > 0;
  const hasExcessDitch =
    currentStatus.shadedRegularBalconies.length > input.maxAllowedShaded;

  if (hasVipViolation || hasExcessDitch) {
    const offendingBalconies = hasVipViolation
      ? currentStatus.shadedVipBalconies
      : currentStatus.shadedRegularBalconies;

    const offenders = movablePieces.filter((p) => {
      if (p.position[2] >= STAGING_Z_MIN || !doesShapeBlockSun(p.shape)) return false;
      const pBlocks = deriveBlocksFromPieces([p]);
      return offendingBalconies.some(([wx, wy]) =>
        isBalconyShadedByBlocks(wx, wy, pBlocks, sunPos)
      );
    });

    let bestFix: CandidateEval | null = null;
    for (const offender of offenders) {
      const cand = evaluatePieceCandidates(
        offender,
        input,
        false,
        currentStatus.satisfiedShadeSeekers.length
      );
      if (cand && (!bestFix || cand.score > bestFix.score)) {
        bestFix = cand;
      }
    }

    if (
      bestFix &&
      (bestFix.vipShaded < currentStatus.shadedVipBalconies.length ||
        bestFix.regularShaded < currentStatus.shadedRegularBalconies.length)
    ) {
      const rotNote = bestFix.stepsFromCurrent > 0 ? ' (rotate to fit)' : '';
      return {
        pieceId: bestFix.piece.id,
        pieceName: shortName(bestFix.piece.name),
        targetPos: bestFix.pos,
        targetDims: bestFix.dims,
        targetRotation: bestFix.rotation,
        actionType: hasVipViolation ? 'fix-vip' : 'clear-ditch',
        reason: hasVipViolation
          ? `Relocate ${shortName(bestFix.piece.name)} to uncover Gold VIP${rotNote}`
          : `Shift ${shortName(bestFix.piece.name)} to stay within balcony permit${rotNote}`,
      };
    }
  }

  const unplacedMovable = movablePieces.filter(
    (p) => !isPieceInCentralZone(p, input.allowedFloorSet)
  );

  // Priority 2: If a Cool-Blue Shade-Seeker is still overheating, recommend a solid block placement that cools it
  if (currentStatus.unsatisfiedShadeSeekers.length > 0) {
    const shadeCandidates = [
      ...unplacedMovable.filter((p) => doesShapeBlockSun(p.shape)),
      ...movablePieces.filter(
        (p) => p.position[2] <= GRID_Z_MAX && doesShapeBlockSun(p.shape)
      ),
    ];

    let bestCool: CandidateEval | null = null;
    for (const piece of shadeCandidates.slice(0, 8)) {
      const cand = evaluatePieceCandidates(
        piece,
        input,
        true,
        currentStatus.satisfiedShadeSeekers.length
      );
      if (
        cand &&
        cand.vipShaded === 0 &&
        cand.regularShaded <= input.maxAllowedShaded &&
        (!bestCool || cand.score > bestCool.score)
      ) {
        bestCool = cand;
      }
    }

    if (bestCool) {
      const rotNote = bestCool.stepsFromCurrent > 0 ? ' & rotate' : '';
      return {
        pieceId: bestCool.piece.id,
        pieceName: shortName(bestCool.piece.name),
        targetPos: bestCool.pos,
        targetDims: bestCool.dims,
        targetRotation: bestCool.rotation,
        actionType: 'cool-shade-seeker',
        reason: `Place ${shortName(bestCool.piece.name)}${rotNote} to cool Shade-Seeker`,
      };
    }
  }

  // Priority 3: Place the largest / trickiest unplaced movable piece into its cleanest valid spot
  const orderedUnplaced = [...unplacedMovable].sort((a, b) => {
    const volA = a.dims[0] * a.dims[1] * a.dims[2];
    const volB = b.dims[0] * b.dims[1] * b.dims[2];
    return volB - volA;
  });

  let bestPlacement: CandidateEval | null = null;
  for (const piece of orderedUnplaced.slice(0, 6)) {
    const cand = evaluatePieceCandidates(
      piece,
      input,
      false,
      currentStatus.satisfiedShadeSeekers.length
    );
    if (cand && (!bestPlacement || cand.score > bestPlacement.score)) {
      bestPlacement = cand;
      if (cand.vipShaded === 0 && cand.regularShaded <= input.maxAllowedShaded) {
        break;
      }
    }
  }

  if (bestPlacement) {
    const rotNote = bestPlacement.stepsFromCurrent > 0 ? ' (rotate to align)' : '';
    const isPipe = !doesShapeBlockSun(bestPlacement.piece.shape);
    return {
      pieceId: bestPlacement.piece.id,
      pieceName: shortName(bestPlacement.piece.name),
      targetPos: bestPlacement.pos,
      targetDims: bestPlacement.dims,
      targetRotation: bestPlacement.rotation,
      actionType: 'place-safe',
      isBlankBlock: isPipe,
      reason: isPipe
        ? `Blank Block: sun passes right through — place at [${bestPlacement.pos.join(',')}]${rotNote}`
        : `Place ${shortName(bestPlacement.piece.name)} on blueprint ghost${rotNote}`,
    };
  }

  return null;
}
