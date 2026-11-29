import * as THREE from 'three';
import { GlassThemeId } from '../types/puzzle';

export interface FacadeTextureSet {
  map: THREE.CanvasTexture;
  roughnessMap: THREE.CanvasTexture;
  bumpMap: THREE.CanvasTexture;
}

const textureCache = new Map<string, FacadeTextureSet>();

interface FacadePalette {
  spandrel: string;
  spandrelShadow: string;
  mullion: string;
  glassDark: string;
  glassLight: string;
  warmPane: string;
  glassRoughness: number;
  frameRoughness: number;
  isLockedCore?: boolean;
}

const FACADE_PALETTES: Record<GlassThemeId | 'locked', FacadePalette> = {
  cyan: {
    spandrel: '#cbd5e1',
    spandrelShadow: '#94a3b8',
    mullion: '#334155',
    glassDark: '#64748b',
    glassLight: '#94b8d8',
    warmPane: '#fef3c7',
    glassRoughness: 45,
    frameRoughness: 185,
  },
  quartz: {
    spandrel: '#60a5fa',
    spandrelShadow: '#3b82f6',
    mullion: '#1e3a8a',
    glassDark: '#3b82f6',
    glassLight: '#bae6fd',
    warmPane: '#e0f2fe',
    glassRoughness: 25,
    frameRoughness: 110,
  },
  emerald: {
    spandrel: '#52b788',
    spandrelShadow: '#2d6a4f',
    mullion: '#1b4332',
    glassDark: '#40916c',
    glassLight: '#a7f3d0',
    warmPane: '#fef9c3',
    glassRoughness: 38,
    frameRoughness: 155,
  },
  amber: {
    spandrel: '#d97757',
    spandrelShadow: '#9a3412',
    mullion: '#431407',
    glassDark: '#7c2d12',
    glassLight: '#fdba74',
    warmPane: '#fef08a',
    glassRoughness: 42,
    frameRoughness: 195,
  },
  obsidian: {
    spandrel: '#1e293b',
    spandrelShadow: '#0f172a',
    mullion: '#d97706',
    glassDark: '#0f172a',
    glassLight: '#334155',
    warmPane: '#fde68a',
    glassRoughness: 22,
    frameRoughness: 120,
  },
  locked: {
    spandrel: '#475569',
    spandrelShadow: '#334155',
    mullion: '#1e293b',
    glassDark: '#334155',
    glassLight: '#475569',
    warmPane: '#f59e0b',
    glassRoughness: 210,
    frameRoughness: 230,
    isLockedCore: true,
  },
};

function createFacadeTexturesForKey(key: GlassThemeId | 'locked'): FacadeTextureSet | null {
  if (typeof document === 'undefined') return null;
  const cached = textureCache.get(key);
  if (cached) return cached;

  const palette = FACADE_PALETTES[key] ?? FACADE_PALETTES.cyan;
  const size = 256;

  // 1. Albedo Canvas (Architectural mullions, spandrel slabs & subtle interior lit panes)
  const albedoCanvas = document.createElement('canvas');
  albedoCanvas.width = size;
  albedoCanvas.height = size;
  const aCtx = albedoCanvas.getContext('2d');

  // 2. Roughness Canvas (Dark = glossy glass, Bright = matte concrete/steel spandrel)
  const roughCanvas = document.createElement('canvas');
  roughCanvas.width = size;
  roughCanvas.height = size;
  const rCtx = roughCanvas.getContext('2d');

  // 3. Bump Canvas (Bright = raised mullions & slabs, Dark = recessed glass panes)
  const bumpCanvas = document.createElement('canvas');
  bumpCanvas.width = size;
  bumpCanvas.height = size;
  const bCtx = bumpCanvas.getContext('2d');

  if (!aCtx || !rCtx || !bCtx) return null;

  // Fill base structural frame
  aCtx.fillStyle = palette.spandrel;
  aCtx.fillRect(0, 0, size, size);

  const frameR = palette.frameRoughness;
  rCtx.fillStyle = `rgb(${frameR},${frameR},${frameR})`;
  rCtx.fillRect(0, 0, size, size);

  bCtx.fillStyle = 'rgb(215,215,215)';
  bCtx.fillRect(0, 0, size, size);

  if (palette.isLockedCore) {
    // Ribbed structural concrete core with recessed formwork panels & subtle steel tie bolts
    const panelRows = 4;
    const panelCols = 4;
    const cellW = size / panelCols;
    const cellH = size / panelRows;

    for (let r = 0; r < panelRows; r++) {
      for (let c = 0; c < panelCols; c++) {
        const x = c * cellW;
        const y = r * cellH;
        aCtx.fillStyle = (r + c) % 2 === 0 ? '#475569' : '#3f4d61';
        aCtx.fillRect(x + 3, y + 3, cellW - 6, cellH - 6);

        aCtx.strokeStyle = '#1e293b';
        aCtx.lineWidth = 2;
        aCtx.strokeRect(x + 2, y + 2, cellW - 4, cellH - 4);

        bCtx.fillStyle = 'rgb(165,165,165)';
        bCtx.fillRect(x + 4, y + 4, cellW - 8, cellH - 8);

        // Formwork tie-rod bolts in panel corners
        aCtx.fillStyle = '#0f172a';
        for (const [bx, by] of [
          [x + 11, y + 11],
          [x + cellW - 11, y + 11],
          [x + 11, y + cellH - 11],
          [x + cellW - 11, y + cellH - 11],
        ]) {
          aCtx.beginPath();
          aCtx.arc(bx, by, 2.2, 0, Math.PI * 2);
          aCtx.fill();
        }
      }
    }

    // Subtle hazard caution band along the lower apron
    aCtx.save();
    aCtx.beginPath();
    aCtx.rect(0, size - 24, size, 24);
    aCtx.clip();
    aCtx.fillStyle = '#d97706';
    aCtx.fillRect(0, size - 24, size, 24);
    aCtx.fillStyle = '#1e293b';
    for (let sx = -32; sx < size + 32; sx += 28) {
      aCtx.beginPath();
      aCtx.moveTo(sx, size);
      aCtx.lineTo(sx + 14, size);
      aCtx.lineTo(sx + 28, size - 24);
      aCtx.lineTo(sx + 14, size - 24);
      aCtx.closePath();
      aCtx.fill();
    }
    aCtx.restore();
  } else {
    // Modern modular architectural facade: 2 half-story bands x 4 glazed window bays
    const rows = 2;
    const cols = 4;
    const rowH = size / rows;
    const colW = size / cols;
    const padX = 7;
    const spandrelTop = 18;
    const spandrelBottom = 16;

    for (let r = 0; r < rows; r++) {
      const y0 = r * rowH;

      // Subtle architectural concrete/metal shadow lip under spandrel slab
      aCtx.fillStyle = palette.spandrelShadow;
      aCtx.fillRect(0, y0, size, 6);
      aCtx.fillRect(0, y0 + rowH - 4, size, 4);

      for (let c = 0; c < cols; c++) {
        const x0 = c * colW;
        const wx = x0 + padX;
        const wy = y0 + spandrelTop;
        const ww = colW - padX * 2;
        const wh = rowH - spandrelTop - spandrelBottom;

        // Deterministic interior lighting pattern so towers feel alive
        const hash = (r * 7 + c * 13 + key.length * 5) % 11;
        const isWarmLit = hash === 2 || hash === 7;

        const grad = aCtx.createLinearGradient(wx, wy, wx, wy + wh);
        if (isWarmLit) {
          grad.addColorStop(0, palette.glassLight);
          grad.addColorStop(0.55, palette.warmPane);
          grad.addColorStop(1, palette.glassDark);
        } else {
          grad.addColorStop(0, palette.glassLight);
          grad.addColorStop(0.65, palette.glassDark);
          grad.addColorStop(1, palette.mullion);
        }
        aCtx.fillStyle = grad;
        aCtx.fillRect(wx, wy, ww, wh);

        // Subtle diagonal sky reflection glint across glass pane
        aCtx.fillStyle = 'rgba(255,255,255,0.16)';
        aCtx.beginPath();
        aCtx.moveTo(wx + 2, wy + 2);
        aCtx.lineTo(wx + ww * 0.62, wy + 2);
        aCtx.lineTo(wx + 2, wy + wh * 0.55);
        aCtx.closePath();
        aCtx.fill();

        // Crisp dark window mullion border
        aCtx.strokeStyle = palette.mullion;
        aCtx.lineWidth = 3;
        aCtx.strokeRect(wx, wy, ww, wh);

        // Center horizontal transom bar
        aCtx.fillStyle = palette.mullion;
        aCtx.fillRect(wx, wy + Math.floor(wh * 0.52), ww, 2);

        // Roughness: smooth reflective glass inside pane
        const gR = palette.glassRoughness;
        rCtx.fillStyle = `rgb(${gR},${gR},${gR})`;
        rCtx.fillRect(wx + 2, wy + 2, ww - 4, wh - 4);

        // Bump: recessed window cavity
        bCtx.fillStyle = 'rgb(75,75,75)';
        bCtx.fillRect(wx + 2, wy + 2, ww - 4, wh - 4);
      }
    }

    // Outer subtle seam border for crisp module stacking definition
    aCtx.strokeStyle = palette.mullion;
    aCtx.lineWidth = 4;
    aCtx.strokeRect(2, 2, size - 4, size - 4);
  }

  const map = new THREE.CanvasTexture(albedoCanvas);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = THREE.RepeatWrapping;
  map.wrapT = THREE.RepeatWrapping;
  map.anisotropy = 4;

  const roughnessMap = new THREE.CanvasTexture(roughCanvas);
  roughnessMap.wrapS = THREE.RepeatWrapping;
  roughnessMap.wrapT = THREE.RepeatWrapping;

  const bumpMap = new THREE.CanvasTexture(bumpCanvas);
  bumpMap.wrapS = THREE.RepeatWrapping;
  bumpMap.wrapT = THREE.RepeatWrapping;

  const set: FacadeTextureSet = { map, roughnessMap, bumpMap };
  textureCache.set(key, set);
  return set;
}

export function getFacadeTextureSet(
  themeId: GlassThemeId,
  isLocked: boolean
): FacadeTextureSet | null {
  return createFacadeTexturesForKey(isLocked ? 'locked' : themeId);
}
