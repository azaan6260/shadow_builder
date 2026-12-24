import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Canvas, ThreeEvent, useFrame, useThree } from '@react-three/fiber';
import { Edges, OrbitControls, SoftShadows } from '@react-three/drei';
import { a } from '@react-spring/three';
import { SpringValue, to, useSpring } from '@react-spring/core';
import * as THREE from 'three';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import type { OrbitControls as OrbitControlsImpl } from 'three-stdlib';
import {
  BALCONY_BASE_BLOCK_Y,
  BALCONY_GRID_Z,
  BLOCK_HEIGHT_SCALE,
  BLOCK_SPACING,
  BUILDING_FLOOR_BLOCK_RATIO,
  BalconyRole,
  BlockState,
  CAMERA_PRESETS,
  CameraPresetId,
  FLOOR_WORLD_Y,
  GLASS_THEMES,
  GlassTheme,
  GlassThemeId,
  GRID_COORDS,
  GRID_Z_COORDS,
  GRID_Z_MAX,
  GRID_Z_MIN,
  LIGHT_POSITION,
  STAGING_Z_COORDS,
  SUN_PRESETS,
  ShapeKind,
  StencilElement,
  SunPreset,
  WallPiece,
  deriveBlocksFromPieces,
  doesShapeBlockSun,
  getBalconyOffset,
  getPieceWorldCenter,
  isBalconyShadedByBlocks,
  resolveBestPlacementAnchor,
} from '../types/puzzle';
import type { CraneTransferOp } from '../store/usePuzzleStore';
import type { BlueprintHint } from '../utils/hintSolver';
import { getFacadeTextureSet } from '../utils/facadeTextures';
import type { CraneSpeedMode } from '../utils/progressStorage';
import { soundFX } from '../utils/sound';
import { mobileBridge } from '../utils/capacitorBridge';

// Detect software WebGL once
export const isSoftwareGl = (() => {
  if (typeof document === 'undefined') return false;
  try {
    const canvas = document.createElement('canvas');
    const gl = canvas.getContext('webgl2') || canvas.getContext('webgl');
    if (!gl) return true;
    const ext = gl.getExtension('WEBGL_debug_renderer_info');
    const param = ext ? ext.UNMASKED_RENDERER_WEBGL : gl.RENDERER;
    const gpu = String(gl.getParameter(param));
    gl.getExtension('WEBGL_lose_context')?.loseContext();
    return /SwiftShader|llvmpipe|softpipe|Software|Basic Render/i.test(gpu);
  } catch {
    return false;
  }
})();

// World coordinates calibrated for isotropic half-floor cubic blocks (BLOCK_SPACING = 0.56)
// across a 7-column (-3..+3) urban plot, where 2 stacked cubic blocks equal 1 Neighboring Building floor (1.12).
const WALL_Z = -3.22 * BLOCK_SPACING;
const BALCONY_Z = BALCONY_GRID_Z * BLOCK_SPACING;
const FLOOR_Y = FLOOR_WORLD_Y;
const CRANE_JIB_Y = 5.45;
const CRANE_REST_Y = 4.45;
const CRANE_PIVOT_X = -2.75;
const CRANE_PIVOT_Z = 0.25;

// Custom depth material so skyscraper modules cast solid real-time shadows onto Neighboring Buildings and Ground
const SHARED_CUSTOM_DEPTH_MAT = new THREE.MeshDepthMaterial({
  depthPacking: THREE.RGBADepthPacking,
});

// Pre-built 3D Shape Geometries & their Edge Geometries
const SHAPE_GEOMETRIES: Record<
  ShapeKind,
  { geo: THREE.BufferGeometry; edges: THREE.EdgesGeometry }
> = (() => {
  const build = (geo: THREE.BufferGeometry, thresholdAngle = 15) => ({
    geo,
    edges: new THREE.EdgesGeometry(geo, thresholdAngle),
  });

  // 'cube': standard <boxGeometry args={[1, 1, 1]}>
  const cube = new THREE.BoxGeometry(1, 1, 1);

  // 'prism': triangular prism <cylinderGeometry args={[0.7, 0.7, 1, 3]} /> rotated 90 degrees on the X-axis so it sits flat
  const prism = new THREE.CylinderGeometry(0.7, 0.7, 1, 3);
  prism.rotateX(Math.PI / 2);

  // 'pyramid': <cylinderGeometry args={[0, 0.7, 1, 4]} />
  const pyramid = new THREE.CylinderGeometry(0, 0.7, 1, 4);
  pyramid.rotateY(Math.PI / 4);

  // 1x1x1 Small Cube
  const cubeSmall = new THREE.BoxGeometry(0.92, 0.92, 0.92);
  // 2x2x1 Large Block
  const cubeLarge = new THREE.BoxGeometry(1.92, 1.92, 0.92);
  // 2x1x1 Wide Horizontal Beam
  const beamWide = new THREE.BoxGeometry(1.92, 0.92, 0.92);
  // 1x2x1 Tall Vertical Pillar
  const pillarTall = new THREE.BoxGeometry(0.92, 1.92, 0.92);
  // 1x1x2 Deep Beam
  const beamDeep = new THREE.BoxGeometry(0.92, 0.92, 1.92);
  // 1x2x1 Cylinder Column
  const cylinder = new THREE.CylinderGeometry(0.45, 0.45, 1.92, 28);
  // 1x1x1 Right-Triangle Wedge
  const wedgeShape = new THREE.Shape();
  wedgeShape.moveTo(-0.45, -0.45);
  wedgeShape.lineTo(0.45, -0.45);
  wedgeShape.lineTo(-0.45, 0.45);
  wedgeShape.closePath();
  const wedge = new THREE.ExtrudeGeometry(wedgeShape, {
    depth: 0.92,
    bevelEnabled: false,
  });
  wedge.center();
  // 1x1x1 Sphere
  const sphere = new THREE.SphereGeometry(0.46, 28, 28);
  // 1x1x1 Octahedron
  const octahedron = new THREE.OctahedronGeometry(0.48, 0);

  return {
    cube: build(cube),
    prism: build(prism, 10),
    pyramid: build(pyramid, 10),
    'cube-small': build(cubeSmall),
    'cube-large': build(cubeLarge),
    'beam-wide': build(beamWide),
    'pillar-tall': build(pillarTall),
    'beam-deep': build(beamDeep),
    cylinder: build(cylinder, 25),
    wedge: build(wedge, 10),
    sphere: build(sphere, 35),
    octahedron: build(octahedron, 10),
    'pipe-frame': build(cubeSmall, 15),
  };
})();

const PIPE_EDGE_OFFSETS: Array<[number, number]> = [
  [-0.42, -0.42],
  [0.42, -0.42],
  [-0.42, 0.42],
  [0.42, 0.42],
];

const PIPE_CORNER_OFFSETS: Array<[number, number, number]> = [
  [-0.42, -0.42, -0.42],
  [0.42, -0.42, -0.42],
  [-0.42, 0.42, -0.42],
  [0.42, 0.42, -0.42],
  [-0.42, -0.42, 0.42],
  [0.42, -0.42, 0.42],
  [-0.42, 0.42, 0.42],
  [0.42, 0.42, 0.42],
];

const SHARED_CORE_NODE_GEO = new THREE.OctahedronGeometry(0.14, 0);
const SHARED_CELL_GUIDE_GEO = new THREE.PlaneGeometry(0.96, 0.96);
const SHARED_CELL_GUIDE_EDGES = new THREE.EdgesGeometry(SHARED_CELL_GUIDE_GEO);
const SHARED_UNIT_PLANE_GEO = new THREE.PlaneGeometry(1, 1);

/**
 * Builds a reusable unit [1x1] subdivided XZ wireframe grid geometry centered at [0, 0, 0]
 * for rendering projected shadow mesh grids ('target zones') on the floor area.
 */
function buildSubdividedGridLines(cols: number, rows: number): THREE.BufferGeometry {
  const positions: number[] = [];
  for (let i = 0; i <= cols; i++) {
    const x = -0.5 + i / cols;
    positions.push(x, 0, -0.5, x, 0, 0.5);
  }
  for (let j = 0; j <= rows; j++) {
    const z = -0.5 + j / rows;
    positions.push(-0.5, 0, z, 0.5, 0, z);
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  return geo;
}

const SHARED_PROJECTED_MESH_GRID_GEO = buildSubdividedGridLines(4, 6);
const SHARED_SUBCELL_GRID_GEO = buildSubdividedGridLines(3, 3);

function StudioEnvironment() {
  const { gl, scene } = useThree();

  useEffect(() => {
    const pmremGenerator = new THREE.PMREMGenerator(gl);
    pmremGenerator.compileEquirectangularShader();
    const envTexture = pmremGenerator.fromScene(new RoomEnvironment(), 0.04).texture;
    scene.environment = envTexture;
    pmremGenerator.dispose();

    return () => {
      envTexture.dispose();
    };
  }, [gl, scene]);

  return null;
}

const SHARED_DUST_SPHERE_GEO = new THREE.SphereGeometry(0.11, 8, 8);
const SHARED_IMPACT_RING_GEO = new THREE.RingGeometry(0.42, 0.56, 28);
const DUST_ANGLES = [0, 0.785, 1.57, 2.356, 3.141, 3.927, 4.712, 5.498];

/**
 * Visible Glowing Sun Orb + Soft Atmospheric Corona positioned far along the active
 * Morning East, Noon South, or Golden West light vector so players read shadow angles intuitively.
 */
function SolarSkyBeacon({
  sunPosition,
  sunPreset,
}: {
  sunPosition: [number, number, number];
  sunPreset: SunPreset;
}) {
  const haloRef = useRef<THREE.Mesh>(null);
  const beaconPos = useMemo<[number, number, number]>(() => {
    const v = new THREE.Vector3(...sunPosition).normalize().multiplyScalar(28);
    return [v.x, Math.max(7.5, v.y), v.z];
  }, [sunPosition]);

  const colors =
    sunPreset === 'morning'
      ? { core: '#fff7ed', halo: '#fed7aa' }
      : sunPreset === 'afternoon'
      ? { core: '#fef3c7', halo: '#fb923c' }
      : { core: '#ffffff', halo: '#fef08a' };

  useFrame((state) => {
    if (haloRef.current) {
      const pulse = 1 + Math.sin(state.clock.elapsedTime * 1.6) * 0.06;
      haloRef.current.scale.set(pulse, pulse, pulse);
    }
  });

  return (
    <group position={beaconPos} raycast={() => null}>
      <mesh raycast={() => null}>
        <sphereGeometry args={[1.35, 20, 20]} />
        <meshBasicMaterial color={colors.core} fog={false} />
      </mesh>
      <mesh ref={haloRef} raycast={() => null}>
        <sphereGeometry args={[2.35, 20, 20]} />
        <meshBasicMaterial
          color={colors.halo}
          transparent
          opacity={0.28}
          depthWrite={false}
          fog={false}
        />
      </mesh>
    </group>
  );
}

interface LandingFxData {
  id: number;
  position: [number, number, number];
  radiusX: number;
  radiusZ: number;
}

/**
 * Concrete dust puff burst + expanding impact ring played when the Tower Crane lands a block.
 */
function LandingImpactFX({ fx }: { fx: LandingFxData | null }) {
  const groupRef = useRef<THREE.Group>(null);
  const ringRef = useRef<THREE.Mesh>(null);
  const dustRefs = useRef<Array<THREE.Mesh | null>>([]);
  const startTimeRef = useRef<number>(-1);
  const activeIdRef = useRef<number | null>(null);

  useFrame((state) => {
    if (!fx || !groupRef.current) return;
    if (activeIdRef.current !== fx.id) {
      activeIdRef.current = fx.id;
      startTimeRef.current = state.clock.elapsedTime;
      groupRef.current.visible = true;
    }

    const elapsed = state.clock.elapsedTime - startTimeRef.current;
    const duration = 0.56;
    if (elapsed >= duration) {
      groupRef.current.visible = false;
      return;
    }

    const t = elapsed / duration;
    const easeOut = 1 - Math.pow(1 - t, 3);
    const fade = 1 - t;

    if (ringRef.current) {
      const s = 0.75 + easeOut * 1.45;
      ringRef.current.scale.set(s * fx.radiusX, s * fx.radiusZ, 1);
      const mat = ringRef.current.material as THREE.MeshBasicMaterial;
      mat.opacity = fade * 0.42;
    }

    for (let i = 0; i < DUST_ANGLES.length; i++) {
      const mesh = dustRefs.current[i];
      if (!mesh) continue;
      const angle = DUST_ANGLES[i];
      const dist = (0.34 + easeOut * 0.62) * Math.max(fx.radiusX, fx.radiusZ);
      mesh.position.set(
        Math.cos(angle) * dist,
        0.04 + easeOut * 0.24,
        Math.sin(angle) * dist
      );
      const puffScale = 0.55 + easeOut * 1.05;
      mesh.scale.setScalar(puffScale);
      const mat = mesh.material as THREE.MeshBasicMaterial;
      mat.opacity = fade * 0.46;
    }
  });

  if (!fx) return null;

  return (
    <group ref={groupRef} position={fx.position} visible={false} raycast={() => null}>
      <mesh
        ref={ringRef}
        rotation={[-Math.PI / 2, 0, 0]}
        position={[0, 0.015, 0]}
        geometry={SHARED_IMPACT_RING_GEO}
        raycast={() => null}
      >
        <meshBasicMaterial
          color="#e2e8f0"
          transparent
          opacity={0.4}
          depthWrite={false}
          side={THREE.DoubleSide}
        />
      </mesh>
      {DUST_ANGLES.map((_, idx) => (
        <mesh
          key={`dust-${idx}`}
          ref={(el) => {
            dustRefs.current[idx] = el;
          }}
          geometry={SHARED_DUST_SPHERE_GEO}
          raycast={() => null}
        >
          <meshBasicMaterial color="#e2e8f0" transparent opacity={0.4} depthWrite={false} />
        </mesh>
      ))}
    </group>
  );
}

interface CameraControllerProps {
  activePreset: CameraPresetId | null;
  onUserOrbitStart: () => void;
  controlsRef: React.RefObject<OrbitControlsImpl | null>;
}

/**
 * Computes an aspect- and orientation-aware orthographic zoom so the 3D cityscape
 * fills the viewport prominently across desktop, tablet, and mobile screens.
 */
function computeResponsiveZoom(
  baseZoom: number,
  width: number,
  height: number
): number {
  const safeW = Math.max(240, width - 16);
  const safeH = Math.max(200, height - 48);
  const maxZoomByWidth = safeW / 9.8;
  const maxZoomByHeight = safeH / 8.8;
  const scale = Math.min(1.28, maxZoomByWidth / 60, maxZoomByHeight / 60);
  return Math.max(20, baseZoom * scale);
}

function CameraController({
  activePreset,
  onUserOrbitStart,
  controlsRef,
}: CameraControllerProps) {
  const { camera, size } = useThree();
  const isTransitioningPosRef = useRef(true);
  const isTransitioningZoomRef = useRef(true);
  const baseZoomRef = useRef(60);
  const targetPosRef = useRef(new THREE.Vector3(12, 10.5, 13));
  const targetZoomRef = useRef(
    computeResponsiveZoom(60, size.width, size.height)
  );

  // When a camera preset is selected, transition both camera position and zoom
  useEffect(() => {
    if (!activePreset) return;
    const found = CAMERA_PRESETS.find((p) => p.id === activePreset);
    if (found) {
      baseZoomRef.current = found.zoom;
      targetPosRef.current.set(...found.position);
      targetZoomRef.current = computeResponsiveZoom(
        found.zoom,
        size.width,
        size.height
      );
      isTransitioningPosRef.current = true;
      isTransitioningZoomRef.current = true;
    }
  }, [activePreset, size.width, size.height]);

  // When viewport size or device orientation (portrait <-> landscape) changes,
  // smoothly re-fit the orthographic zoom even if the user has custom-orbited
  useEffect(() => {
    targetZoomRef.current = computeResponsiveZoom(
      baseZoomRef.current,
      size.width,
      size.height
    );
    isTransitioningZoomRef.current = true;
  }, [size.width, size.height]);

  useFrame((_, delta) => {
    if (!isTransitioningPosRef.current && !isTransitioningZoomRef.current) {
      return;
    }
    const dt = Math.min(delta, 0.1);

    if (isTransitioningPosRef.current) {
      camera.position.x = THREE.MathUtils.damp(
        camera.position.x,
        targetPosRef.current.x,
        7,
        dt
      );
      camera.position.y = THREE.MathUtils.damp(
        camera.position.y,
        targetPosRef.current.y,
        7,
        dt
      );
      camera.position.z = THREE.MathUtils.damp(
        camera.position.z,
        targetPosRef.current.z,
        7,
        dt
      );

      if (controlsRef.current) {
        controlsRef.current.target.x = THREE.MathUtils.damp(
          controlsRef.current.target.x,
          0,
          8,
          dt
        );
        controlsRef.current.target.y = THREE.MathUtils.damp(
          controlsRef.current.target.y,
          0.3,
          8,
          dt
        );
        controlsRef.current.target.z = THREE.MathUtils.damp(
          controlsRef.current.target.z,
          0.3,
          8,
          dt
        );
        controlsRef.current.update();
      }

      if (camera.position.distanceTo(targetPosRef.current) < 0.04) {
        isTransitioningPosRef.current = false;
      }
    }

    if (
      isTransitioningZoomRef.current &&
      camera instanceof THREE.OrthographicCamera
    ) {
      camera.zoom = THREE.MathUtils.damp(
        camera.zoom,
        targetZoomRef.current,
        8,
        dt
      );
      camera.updateProjectionMatrix();

      if (Math.abs(camera.zoom - targetZoomRef.current) < 0.2) {
        isTransitioningZoomRef.current = false;
      }
    }
  });

  useEffect(() => {
    const controls = controlsRef.current;
    if (!controls) return;
    const handleStart = () => {
      isTransitioningPosRef.current = false;
      isTransitioningZoomRef.current = false;
      onUserOrbitStart();
    };
    controls.addEventListener('start', handleStart);
    return () => {
      controls.removeEventListener('start', handleStart);
    };
  }, [controlsRef, onUserOrbitStart]);

  return null;
}

/**
 * Phase 17: Unified Tower Crane + Block Lockstep Animation Controller
 * Drives BOTH the rotating Tower Crane (slewing jib + radial trolley + hoist hook)
 * AND the moved block from a SINGLE shared `useSpring` instance so:
 * - Step A: The block stays 100% stationary at `fromCenter` while the Tower Crane slews & trolleys to hover over it.
 * - Step B: The block stays 100% stationary at `fromCenter` while the crane hook lowers onto the block's top surface.
 * - Step C: The crane hook and the block lift UP together in the exact same spring step.
 * - Step D: The Tower Crane slews its jib and moves its trolley horizontally WITH the block suspended directly below the hook.
 * - Step E: The crane hook lowers the block into its gravity-settled position (`{ mass: 2, tension: 300, friction: 20 }`),
 *           detaches, and retracts back up to `CRANE_REST_Y`.
 */
interface CraneBlockSpringValues {
  hookX: SpringValue<number>;
  hookZ: SpringValue<number>;
  hookY: SpringValue<number>;
  blockPos: SpringValue<[number, number, number]>;
}

/**
 * Physical 3D Hammerhead Tower Crane (Under-Construction Skyscraper Crane)
 * - Anchored beside the central building core at `[CRANE_PIVOT_X, FLOOR_Y, CRANE_PIVOT_Z]`.
 * - Features a reinforced concrete foundation pier, yellow steel lattice mast with X-bracing tiers,
 *   slewing ring, operator cab with panoramic glass, A-frame cathead apex with pendant suspension cables,
 *   counter-jib with stacked concrete counterweights, rotating horizontal lattice jib boom,
 *   radially sliding trolley carriage, twin hoist cables, and hazard-striped hook block.
 */
interface TowerCraneProps {
  craneSpring: CraneBlockSpringValues;
}

function TowerCrane({ craneSpring }: TowerCraneProps) {
  const mastHeight = CRANE_JIB_Y - FLOOR_Y;
  const mastCenterY = (CRANE_JIB_Y + FLOOR_Y) * 0.5;
  const jibLength = 8.8;
  const counterJibLength = 2.6;
  const apexHeight = 1.45;
  const mastTiers = 12;

  // Derive the slewing Y-rotation angle of the upper crane assembly so local +X points directly at (hookX, hookZ)
  const slewingRotation = to(
    [craneSpring.hookX, craneSpring.hookZ],
    (hx, hz) => [
      0,
      Math.atan2(-(hz - CRANE_PIVOT_Z), hx - CRANE_PIVOT_X),
      0,
    ]
  );

  // Derive the radial trolley distance along the rotating jib boom's local +X axis
  const trolleyPosition = to(
    [craneSpring.hookX, craneSpring.hookZ],
    (hx, hz) => [
      Math.hypot(hx - CRANE_PIVOT_X, hz - CRANE_PIVOT_Z),
      0,
      0,
    ]
  );

  return (
    <group name="tower-crane-system">
      {/* =================================================================== */}
      {/* 1. FIXED VERTICAL TOWER CRANE MAST & CONCRETE FOUNDATION            */}
      {/* =================================================================== */}
      <group position={[CRANE_PIVOT_X, 0, CRANE_PIVOT_Z]}>
        {/* Heavy Concrete Crane Footing Pad */}
        <mesh
          position={[0, FLOOR_Y + 0.14, 0]}
          castShadow={false}
          receiveShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[1.15, 0.28, 1.15]} />
          <meshStandardMaterial color="#64748b" roughness={0.85} metalness={0.1} />
          <Edges scale={1.0} threshold={15} color="#1e293b" />
        </mesh>

        {/* 4 Corner Vertical Yellow Lattice Mast Chords */}
        {[
          [-0.26, -0.26],
          [0.26, -0.26],
          [-0.26, 0.26],
          [0.26, 0.26],
        ].map(([cx, cz], idx) => (
          <mesh
            key={`mast-chord-${idx}`}
            position={[cx, mastCenterY, cz]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[0.08, mastHeight, 0.08]} />
            <meshStandardMaterial color="#eab308" roughness={0.45} metalness={0.35} />
          </mesh>
        ))}

        {/* Horizontal & Diagonal Lattice Mast Bracing Tiers */}
        {Array.from({ length: mastTiers }).map((_, i) => {
          const tierY = FLOOR_Y + 0.45 + (i * (mastHeight - 0.6)) / mastTiers;
          return (
            <group key={`mast-tier-${i}`} position={[0, tierY, 0]}>
              <mesh castShadow={false} receiveShadow={false} raycast={() => null}>
                <boxGeometry args={[0.58, 0.05, 0.58]} />
                <meshStandardMaterial color="#ca8a04" roughness={0.5} metalness={0.35} />
              </mesh>
              <mesh
                position={[0, 0.32, 0]}
                rotation={[0, (i * Math.PI) / 2, Math.PI / 4]}
                castShadow={false}
                receiveShadow={false}
                raycast={() => null}
              >
                <boxGeometry args={[0.72, 0.04, 0.04]} />
                <meshStandardMaterial color="#a16207" roughness={0.5} metalness={0.4} />
              </mesh>
            </group>
          );
        })}

        {/* Slewing Ring Turntable Bearing at Top of Mast */}
        <mesh
          position={[0, CRANE_JIB_Y - 0.14, 0]}
          castShadow={false}
          receiveShadow={false}
          raycast={() => null}
        >
          <cylinderGeometry args={[0.42, 0.42, 0.22, 20]} />
          <meshStandardMaterial color="#1e293b" roughness={0.4} metalness={0.75} />
        </mesh>

        {/* ================================================================= */}
        {/* 2. ROTATING UPPER SLEWING ASSEMBLY (Jib, Counter-Jib, Cab, Trolley)*/}
        {/* ================================================================= */}
        <a.group
          position={[0, CRANE_JIB_Y, 0]}
          rotation={slewingRotation as unknown as [number, number, number]}
        >
          {/* Operator Cab (Mounted on side of slewing mast head) */}
          <group position={[0.25, -0.05, 0.48]}>
            <mesh castShadow={false} receiveShadow={false} raycast={() => null}>
              <boxGeometry args={[0.62, 0.56, 0.46]} />
              <meshStandardMaterial color="#f8fafc" roughness={0.3} metalness={0.2} />
              <Edges scale={1.0} threshold={15} color="#0f172a" />
            </mesh>
            {/* Cab Panoramic Tinted Windshield */}
            <mesh
              position={[0.08, 0.02, 0.02]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry args={[0.5, 0.36, 0.48]} />
              <meshStandardMaterial color="#0284c7" roughness={0.15} metalness={0.6} />
            </mesh>
          </group>

          {/* A-Frame Tower Peak (Cathead Apex) */}
          <mesh
            position={[0, apexHeight * 0.5, 0]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[0.48, apexHeight, 0.48]} />
            <meshStandardMaterial color="#eab308" roughness={0.45} metalness={0.35} />
            <Edges scale={1.0} threshold={15} color="#1e293b" />
          </mesh>

          {/* Rear Counter-Jib Boom (-X direction) */}
          <mesh
            position={[-counterJibLength * 0.5, 0.08, 0]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[counterJibLength, 0.22, 0.46]} />
            <meshStandardMaterial color="#eab308" roughness={0.45} metalness={0.35} />
            <Edges scale={1.0} threshold={15} color="#1e293b" />
          </mesh>

          {/* Stacked Concrete Counterweight Slabs at Rear of Counter-Jib */}
          {[-2.25, -1.9, -1.55].map((cwX, idx) => (
            <mesh
              key={`counterweight-${idx}`}
              position={[cwX, 0.28, 0]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry args={[0.28, 0.58, 0.62]} />
              <meshStandardMaterial color="#475569" roughness={0.85} metalness={0.15} />
              <Edges scale={1.0} threshold={15} color="#0f172a" />
            </mesh>
          ))}

          {/* Main Forward Horizontal Lattice Jib Boom (+X direction) */}
          <group position={[jibLength * 0.5, 0.14, 0]}>
            {/* Lower Twin Jib Chords */}
            {[-0.2, 0.2].map((jz, idx) => (
              <mesh
                key={`jib-lower-chord-${idx}`}
                position={[0, -0.1, jz]}
                castShadow={false}
                receiveShadow={false}
                raycast={() => null}
              >
                <boxGeometry args={[jibLength, 0.07, 0.07]} />
                <meshStandardMaterial color="#eab308" roughness={0.45} metalness={0.35} />
              </mesh>
            ))}
            {/* Upper Central Triangular Jib Chord */}
            <mesh
              position={[0, 0.22, 0]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry args={[jibLength, 0.08, 0.08]} />
              <meshStandardMaterial color="#facc15" roughness={0.4} metalness={0.35} />
            </mesh>
            {/* Jib Cross-Webbing Struts */}
            {Array.from({ length: 14 }).map((_, i) => {
              const strutX = -jibLength * 0.46 + (i * jibLength * 0.92) / 13;
              return (
                <mesh
                  key={`jib-strut-${i}`}
                  position={[strutX, 0.06, 0]}
                  castShadow={false}
                  receiveShadow={false}
                  raycast={() => null}
                >
                  <boxGeometry args={[0.05, 0.32, 0.42]} />
                  <meshStandardMaterial color="#ca8a04" roughness={0.5} metalness={0.35} />
                </mesh>
              );
            })}
          </group>

          {/* Steel Pendant Suspension Cables from Cathead Apex to Jib & Counter-Jib */}
          <mesh
            position={[2.6, apexHeight * 0.55, 0]}
            rotation={[0, 0, -0.44]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <cylinderGeometry args={[0.02, 0.02, 5.7, 8]} />
            <meshStandardMaterial color="#334155" roughness={0.3} metalness={0.85} />
          </mesh>
          <mesh
            position={[-1.1, apexHeight * 0.52, 0]}
            rotation={[0, 0, 0.72]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <cylinderGeometry args={[0.02, 0.02, 2.8, 8]} />
            <meshStandardMaterial color="#334155" roughness={0.3} metalness={0.85} />
          </mesh>

          {/* =============================================================== */}
          {/* 3. RADIALLY SLIDING TROLLEY CARRIAGE & VERTICAL HOIST HOOK      */}
          {/* =============================================================== */}
          <a.group
            position={trolleyPosition as unknown as [number, number, number]}
          >
            {/* Trolley Carriage Rolling Under Jib Chords */}
            <mesh
              position={[0, -0.06, 0]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry args={[0.58, 0.16, 0.52]} />
              <meshStandardMaterial color="#0f172a" roughness={0.4} metalness={0.75} />
              <Edges scale={1.0} threshold={15} color="#38bdf8" />
            </mesh>

            {/* Twin Vertical Steel Hoist Cables (Stretch from CRANE_JIB_Y down to hookY) */}
            {[-0.1, 0.1].map((cableOffset, idx) => (
              <a.mesh
                key={`hoist-cable-${idx}`}
                position={
                  craneSpring.hookY.to((hy) => [
                    cableOffset,
                    (hy - CRANE_JIB_Y) * 0.5,
                    0,
                  ]) as unknown as [number, number, number]
                }
                scale={
                  craneSpring.hookY.to((hy) => [
                    1,
                    Math.max(0.08, CRANE_JIB_Y - hy),
                    1,
                  ]) as unknown as [number, number, number]
                }
                castShadow={false}
                receiveShadow={false}
                raycast={() => null}
              >
                <cylinderGeometry args={[0.018, 0.018, 1, 10]} />
                <meshStandardMaterial color="#1e293b" roughness={0.3} metalness={0.85} />
              </a.mesh>
            ))}

            {/* Animated Spreader Bar & Grapple Hook Assembly at (hookY - CRANE_JIB_Y) */}
            <a.group
              position-y={
                craneSpring.hookY.to((hy) => hy - CRANE_JIB_Y) as unknown as number
              }
            >
              {/* Yellow Industrial Sheave Hook Block */}
              <mesh
                position={[0, 0.1, 0]}
                castShadow={false}
                receiveShadow={false}
                raycast={() => null}
              >
                <boxGeometry args={[0.52, 0.18, 0.52]} />
                <meshStandardMaterial color="#eab308" roughness={0.4} metalness={0.4} />
                <Edges scale={1.0} threshold={15} color="#0f172a" />
              </mesh>
              {/* Heavy Steel Grapple Spreader Frame */}
              <mesh
                position={[0, -0.03, 0]}
                castShadow={false}
                receiveShadow={false}
                raycast={() => null}
              >
                <boxGeometry args={[0.74, 0.07, 0.74]} />
                <meshStandardMaterial color="#334155" roughness={0.4} metalness={0.75} />
              </mesh>
            </a.group>
          </a.group>
        </a.group>
      </group>
    </group>
  );
}

/**
 * 3D Balcony with a Standing Person on the Neighboring Buildings
 * - When Sunlit (`!isBlocked`): Resident wears bright cheerful clothes, stands calmly enjoying the 60° sun.
 * - When Shaded (`isBlocked`): Resident turns visibly ANGRY — bright crimson outfit, slanted angry eyebrows,
 *   open shouting mouth, arms raised high waving/shaking their fists at the construction site, stomping up and down,
 *   with a glowing red `!` anger indicator above their head!
 */
interface BalconyWithPersonProps {
  wx: number;
  wy: number;
  role: BalconyRole;
  isShaded: boolean;
  isAngry: boolean;
  hasLightTunnel?: boolean;
  isPreviewHit?: 'danger' | 'cool' | null;
  spacing: number;
}

const HAPPY_SHIRT_COLORS = [
  '#0ea5e9',
  '#10b981',
  '#f59e0b',
  '#8b5cf6',
  '#ec4899',
  '#14b8a6',
];

const REGULAR_YELL_LINES = [
  'HEY! MY SUN!',
  'MOVE IT!',
  'TOO DARK!',
  'NO SHADE!',
  'WHOA! SHADOW!',
];

const VIP_YELL_LINES = [
  'VIP! MOVE IT!',
  'MY GOLDEN VIEW!',
  'SUING YOU!',
];

const HEAT_YELL_LINES = [
  'SO HOT!',
  'NEED SHADE!',
  'MELTING!',
];

const yellBubbleTextureCache = new Map<string, THREE.CanvasTexture>();

function getYellBubbleTexture(
  text: string,
  variant: 'regular' | 'vip' | 'heat' | 'tunnel'
): THREE.CanvasTexture | null {
  if (typeof document === 'undefined') return null;
  const key = `${variant}:${text}`;
  const cached = yellBubbleTextureCache.get(key);
  if (cached) return cached;

  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 96;
  const ctx = canvas.getContext('2d');
  if (!ctx) return null;

  ctx.clearRect(0, 0, canvas.width, canvas.height);

  const borderColor =
    variant === 'vip'
      ? '#f59e0b'
      : variant === 'heat'
      ? '#f97316'
      : variant === 'tunnel'
      ? '#06b6d4'
      : '#ef4444';
  const fillColor =
    variant === 'vip'
      ? '#450a0a'
      : variant === 'tunnel'
      ? '#083344'
      : '#ffffff';
  const textColor =
    variant === 'vip'
      ? '#fde047'
      : variant === 'heat'
      ? '#9a3412'
      : variant === 'tunnel'
      ? '#67e8f9'
      : '#991b1b';

  // Comic rounded speech bubble body + downward tail
  const x = 10;
  const y = 8;
  const w = 236;
  const h = 62;
  const r = 18;
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.lineTo(x + w - r, y);
  ctx.quadraticCurveTo(x + w, y, x + w, y + r);
  ctx.lineTo(x + w, y + h - r);
  ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  ctx.lineTo(146, y + h);
  ctx.lineTo(128, y + h + 20);
  ctx.lineTo(110, y + h);
  ctx.lineTo(x + r, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - r);
  ctx.lineTo(x, y + r);
  ctx.quadraticCurveTo(x, y, x + r, y);
  ctx.closePath();

  ctx.shadowColor = 'rgba(15, 23, 42, 0.42)';
  ctx.shadowBlur = 8;
  ctx.shadowOffsetY = 3;
  ctx.fillStyle = fillColor;
  ctx.fill();
  ctx.shadowColor = 'transparent';
  ctx.lineWidth = 6;
  ctx.strokeStyle = borderColor;
  ctx.stroke();

  ctx.fillStyle = textColor;
  ctx.font = '800 28px "Plus Jakarta Sans", system-ui, sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(text, 128, y + h * 0.5 + 1);

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.needsUpdate = true;
  yellBubbleTextureCache.set(key, tex);
  return tex;
}

const SHARED_SOUND_RING_GEO = new THREE.RingGeometry(0.18, 0.225, 24);

interface BalconyResidentFigureProps {
  localX: number;
  localZ: number;
  baseRotY: number;
  scale: number;
  shirtColor: string;
  phaseSeed: number;
  isBlocked: boolean;
}

/**
 * Individual 3D resident standing on a Neighboring Building balcony.
 * Calm and smiling when in the 40° sunlight; stomping, scowling, and waving fists in anger when shaded!
 */
function BalconyResidentFigure({
  localX,
  localZ,
  baseRotY,
  scale,
  shirtColor,
  phaseSeed,
  isBlocked,
}: BalconyResidentFigureProps) {
  const personGroupRef = useRef<THREE.Group>(null);
  const leftArmRef = useRef<THREE.Group>(null);
  const rightArmRef = useRef<THREE.Group>(null);
  const angerBadgeRef = useRef<THREE.Group>(null);

  useFrame((state) => {
    const t = state.clock.elapsedTime;
    if (personGroupRef.current) {
      if (isBlocked) {
        // Angry stomping / jumping up and down and shaking side to side
        personGroupRef.current.position.y =
          -0.25 + Math.abs(Math.sin(t * 13 + phaseSeed)) * 0.075;
        personGroupRef.current.rotation.y =
          baseRotY + Math.sin(t * 11 + phaseSeed) * 0.32;
      } else {
        // Calm gentle breathing / chatting in the sunshine
        personGroupRef.current.position.y =
          -0.25 + Math.sin(t * 2.2 + phaseSeed) * 0.012;
        personGroupRef.current.rotation.y =
          baseRotY + Math.sin(t * 1.4 + phaseSeed) * 0.1;
      }
    }

    if (leftArmRef.current && rightArmRef.current) {
      if (isBlocked) {
        // Arms raised high shaking fists in anger!
        leftArmRef.current.rotation.z =
          2.55 + Math.sin(t * 17 + phaseSeed) * 0.38;
        rightArmRef.current.rotation.z =
          -2.55 - Math.cos(t * 17 + phaseSeed) * 0.38;
      } else {
        // Arms resting / gesturing calmly
        leftArmRef.current.rotation.z =
          0.22 + Math.sin(t * 2.1 + phaseSeed) * 0.06;
        rightArmRef.current.rotation.z =
          -0.22 - Math.sin(t * 2.1 + phaseSeed) * 0.06;
      }
    }

    if (angerBadgeRef.current && isBlocked) {
      angerBadgeRef.current.position.y =
        0.74 + Math.sin(t * 11 + phaseSeed) * 0.045;
      angerBadgeRef.current.rotation.y = Math.sin(t * 6 + phaseSeed) * 0.25;
    }
  });

  return (
    <group
      ref={personGroupRef}
      position={[localX, -0.25, localZ]}
      rotation={[0, baseRotY, 0]}
      scale={[scale, scale, scale]}
    >
      {/* Left & Right Legs */}
      {[-0.06, 0.06].map((lx, idx) => (
        <mesh
          key={`leg-${idx}`}
          position={[lx, 0.1, 0]}
          castShadow={true}
          receiveShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[0.07, 0.2, 0.07]} />
          <meshStandardMaterial color="#1e293b" roughness={0.8} />
        </mesh>
      ))}

      {/* Torso / Jacket (Cheerful color when sunlit, bright angry crimson when shaded) */}
      <mesh
        position={[0, 0.29, 0]}
        castShadow={true}
        receiveShadow={true}
        raycast={() => null}
      >
        <boxGeometry args={[0.2, 0.22, 0.12]} />
        <meshStandardMaterial
          color={isBlocked ? '#dc2626' : shirtColor}
          emissive={isBlocked ? '#991b1b' : '#000000'}
          emissiveIntensity={isBlocked ? 0.4 : 0}
          roughness={0.55}
        />
      </mesh>

      {/* Left Arm (Pivoted at shoulder) */}
      <group ref={leftArmRef} position={[-0.125, 0.38, 0]}>
        <mesh
          position={[-0.015, -0.09, 0]}
          castShadow={false}
          receiveShadow={false}
          raycast={() => null}
        >
          <boxGeometry args={[0.058, 0.18, 0.058]} />
          <meshStandardMaterial
            color={isBlocked ? '#ef4444' : shirtColor}
            roughness={0.5}
          />
        </mesh>
      </group>

      {/* Right Arm (Pivoted at shoulder) */}
      <group ref={rightArmRef} position={[0.125, 0.38, 0]}>
        <mesh
          position={[0.015, -0.09, 0]}
          castShadow={false}
          receiveShadow={false}
          raycast={() => null}
        >
          <boxGeometry args={[0.058, 0.18, 0.058]} />
          <meshStandardMaterial
            color={isBlocked ? '#ef4444' : shirtColor}
            roughness={0.5}
          />
        </mesh>
      </group>

      {/* Head (Flushed red when angry in shadow, warm skin tone when sunlit) */}
      <group position={[0, 0.49, 0]}>
        <mesh castShadow={true} receiveShadow={true} raycast={() => null}>
          <sphereGeometry args={[0.105, 14, 14]} />
          <meshStandardMaterial
            color={isBlocked ? '#fca5a5' : '#fde68a'}
            roughness={0.45}
          />
        </mesh>

        {/* Eyes */}
        {[-0.038, 0.038].map((ex, idx) => (
          <mesh
            key={`eye-${idx}`}
            position={[ex, 0.014, 0.096]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <sphereGeometry args={[0.016, 8, 8]} />
            <meshBasicMaterial color="#0f172a" />
          </mesh>
        ))}

        {/* Facial Expression: Angry Slanted Eyebrows & Shouting Mouth vs Happy Smile */}
        {isBlocked ? (
          <>
            {/* Left Angry Slanted Eyebrow (\) */}
            <mesh
              position={[-0.04, 0.044, 0.1]}
              rotation={[0, 0, -0.5]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry args={[0.05, 0.015, 0.014]} />
              <meshBasicMaterial color="#7f1d1d" />
            </mesh>
            {/* Right Angry Slanted Eyebrow (/) */}
            <mesh
              position={[0.04, 0.044, 0.1]}
              rotation={[0, 0, 0.5]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry args={[0.05, 0.015, 0.014]} />
              <meshBasicMaterial color="#7f1d1d" />
            </mesh>
            {/* Angry Shouting Mouth */}
            <mesh
              position={[0, -0.034, 0.098]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry args={[0.05, 0.034, 0.014]} />
              <meshBasicMaterial color="#7f1d1d" />
            </mesh>
          </>
        ) : (
          /* Calm Happy Smile */
          <mesh
            position={[0, -0.032, 0.098]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[0.045, 0.013, 0.012]} />
            <meshBasicMaterial color="#0f172a" />
          </mesh>
        )}
      </group>

      {/* Floating Red "!" Anger Exclamation Indicator Above Each Angry Resident */}
      {isBlocked && (
        <group ref={angerBadgeRef} position={[0, 0.74, 0]}>
          <mesh
            position={[0, 0.075, 0]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[0.05, 0.135, 0.05]} />
            <meshBasicMaterial color="#ef4444" />
          </mesh>
          <mesh
            position={[0, -0.035, 0]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[0.05, 0.05, 0.05]} />
            <meshBasicMaterial color="#ef4444" />
          </mesh>
        </group>
      )}
    </group>
  );
}

/**
 * Irregularly positioned 3D Balcony with multiple standing residents (2 or 3 people on most balconies):
 * - Regular Sun-Lover: enjoys warm sun; gets angry when shaded.
 * - Gold VIP Balcony: gilded brass railing & floating golden crown; must NEVER be shaded.
 * - Cool-Blue Shade-Seeker Balcony: cyan pergola awning; overheats in direct sun and chills happily when shaded!
 */
function BalconyWithPerson({
  wx,
  wy,
  role,
  isShaded,
  isAngry,
  hasLightTunnel = false,
  isPreviewHit = null,
  spacing,
}: BalconyWithPersonProps) {
  const [offX, offY, offZ] = useMemo(() => getBalconyOffset(wx, wy), [wx, wy]);
  const badgeRef = useRef<THREE.Mesh>(null);
  const yellSpriteRef = useRef<THREE.Sprite>(null);
  const soundRingRef = useRef<THREE.Mesh>(null);
  const soundRing2Ref = useRef<THREE.Mesh>(null);
  const previewRingRef = useRef<THREE.Mesh>(null);

  const yellSeed = Math.abs(wx * 13 + wy * 7);
  const bubbleConfig = useMemo(() => {
    if (isAngry) {
      if (role === 'vip') {
        const text = VIP_YELL_LINES[yellSeed % VIP_YELL_LINES.length];
        return { text, tex: getYellBubbleTexture(text, 'vip') };
      }
      if (role === 'shade-seeker') {
        const text = HEAT_YELL_LINES[yellSeed % HEAT_YELL_LINES.length];
        return { text, tex: getYellBubbleTexture(text, 'heat') };
      }
      const text = REGULAR_YELL_LINES[yellSeed % REGULAR_YELL_LINES.length];
      return { text, tex: getYellBubbleTexture(text, 'regular') };
    }
    if (hasLightTunnel) {
      return { text: 'SUN THRU!', tex: getYellBubbleTexture('SUN THRU!', 'tunnel') };
    }
    return null;
  }, [isAngry, role, hasLightTunnel, yellSeed]);

  useFrame((state) => {
    const t = state.clock.elapsedTime;
    if (badgeRef.current) {
      badgeRef.current.rotation.y = t * 1.4;
      badgeRef.current.position.y =
        0.52 + Math.sin(t * 2.8 + wx + wy) * 0.03;
    }
    if (yellSpriteRef.current) {
      if (isAngry) {
        yellSpriteRef.current.position.y = 0.8 + Math.abs(Math.sin(t * 8.5 + yellSeed)) * 0.06;
        const pop = 1 + Math.sin(t * 14 + yellSeed) * 0.055;
        yellSpriteRef.current.scale.set(0.92 * pop, 0.345 * pop, 1);
      } else {
        yellSpriteRef.current.position.y = 0.72 + Math.sin(t * 3.0 + yellSeed) * 0.025;
        yellSpriteRef.current.scale.set(0.76, 0.285, 1);
      }
    }
    if (soundRingRef.current && isAngry) {
      const p1 = (t * 1.65 + yellSeed * 0.19) % 1;
      soundRingRef.current.scale.setScalar(0.6 + p1 * 2.2);
      const mat = soundRingRef.current.material as THREE.MeshBasicMaterial;
      mat.opacity = (1 - p1) * 0.72;
    }
    if (soundRing2Ref.current && isAngry) {
      const p2 = (t * 1.65 + yellSeed * 0.19 + 0.5) % 1;
      soundRing2Ref.current.scale.setScalar(0.6 + p2 * 2.2);
      const mat = soundRing2Ref.current.material as THREE.MeshBasicMaterial;
      mat.opacity = (1 - p2) * 0.58;
    }
    if (previewRingRef.current && isPreviewHit) {
      const s = 1 + Math.sin(t * 10) * 0.12;
      previewRingRef.current.scale.set(s, s, 1);
    }
  });

  const worldX = (wx + offX) * spacing;
  const worldY =
    FLOOR_Y +
    (BALCONY_BASE_BLOCK_Y + (wy + offY) * BUILDING_FLOOR_BLOCK_RATIO) * spacing;
  const worldZ = BALCONY_Z + offZ * spacing;

  const seed = Math.abs(wx * 17 + wy * 31);
  // Vary balcony width and number of people cleanly scaled to the 0.56 column width so adjacent balconies never overlap
  const peopleCount = seed % 4 === 0 ? 3 : seed % 4 === 3 ? 1 : 2;
  const slabWidth =
    (peopleCount === 3 ? 0.9 : peopleCount === 2 ? 0.82 : 0.72) * spacing;
  const slabDepth = 0.76 * spacing;

  const isVip = role === 'vip';
  const isShadeSeeker = role === 'shade-seeker';

  const doorColor = isAngry
    ? isShadeSeeker
      ? '#ea580c'
      : '#450a0a'
    : isShadeSeeker
    ? '#0e7490'
    : isVip
    ? '#fde047'
    : '#fef08a';
  const doorEmissive = isAngry
    ? isShadeSeeker
      ? '#f97316'
      : '#991b1b'
    : isShadeSeeker
    ? '#22d3ee'
    : isVip
    ? '#f59e0b'
    : '#fde047';
  const slabColor = isAngry
    ? isShadeSeeker
      ? '#9a3412'
      : '#7f1d1d'
    : isShadeSeeker && isShaded
    ? '#164e63'
    : isVip
    ? '#fef3c7'
    : '#cbd5e1';
  const slabEdgeColor = isAngry
    ? isShadeSeeker
      ? '#fb923c'
      : '#ef4444'
    : isShadeSeeker
    ? '#22d3ee'
    : isVip
    ? '#f59e0b'
    : '#334155';
  const railColor = isAngry
    ? isShadeSeeker
      ? '#f97316'
      : '#ef4444'
    : isVip
    ? '#f59e0b'
    : isShadeSeeker
    ? '#06b6d4'
    : '#0f172a';

  const residents = useMemo(() => {
    if (peopleCount === 3) {
      return [
        {
          localX: -0.145,
          localZ: 0.03,
          baseRotY: 0.22,
          scale: 0.68,
          shirtColor: HAPPY_SHIRT_COLORS[seed % HAPPY_SHIRT_COLORS.length],
          phaseSeed: seed * 1.1,
        },
        {
          localX: 0,
          localZ: -0.02,
          baseRotY: 0,
          scale: 0.72,
          shirtColor:
            HAPPY_SHIRT_COLORS[(seed + 2) % HAPPY_SHIRT_COLORS.length],
          phaseSeed: seed * 2.3 + 1.7,
        },
        {
          localX: 0.145,
          localZ: 0.035,
          baseRotY: -0.22,
          scale: 0.66,
          shirtColor:
            HAPPY_SHIRT_COLORS[(seed + 4) % HAPPY_SHIRT_COLORS.length],
          phaseSeed: seed * 3.1 + 3.4,
        },
      ];
    }
    if (peopleCount === 2) {
      return [
        {
          localX: -0.105,
          localZ: 0.025,
          baseRotY: 0.18,
          scale: 0.72,
          shirtColor: HAPPY_SHIRT_COLORS[seed % HAPPY_SHIRT_COLORS.length],
          phaseSeed: seed * 1.3,
        },
        {
          localX: 0.105,
          localZ: 0.02,
          baseRotY: -0.18,
          scale: 0.68,
          shirtColor:
            HAPPY_SHIRT_COLORS[(seed + 3) % HAPPY_SHIRT_COLORS.length],
          phaseSeed: seed * 2.7 + 2.1,
        },
      ];
    }
    return [
      {
        localX: 0,
        localZ: 0.03,
        baseRotY: 0,
        scale: 0.74,
        shirtColor: HAPPY_SHIRT_COLORS[seed % HAPPY_SHIRT_COLORS.length],
        phaseSeed: seed * 1.5,
      },
    ];
  }, [peopleCount, seed]);

  return (
    <group position={[worldX, worldY, worldZ]}>
      {/* 1. Recessed Apartment Balcony Glass Doorway on Facade */}
      <mesh
        position={[0, 0.04, WALL_Z - worldZ + 0.02]}
        castShadow={false}
        receiveShadow={true}
        raycast={() => null}
      >
        <planeGeometry args={[slabWidth * 0.78, 0.58]} />
        <meshStandardMaterial
          color={doorColor}
          emissive={doorEmissive}
          emissiveIntensity={isAngry ? 0.58 : 0.82}
          roughness={0.3}
        />
      </mesh>

      {/* VIP Gold Crown Emblem or Cool-Blue Shade-Seeker Diamond Emblem above Balcony */}
      {(isVip || isShadeSeeker) && (
        <mesh
          ref={badgeRef}
          position={[0, 0.52, slabDepth * 0.12]}
          castShadow={false}
          receiveShadow={false}
          raycast={() => null}
        >
          <octahedronGeometry args={[0.085, 0]} />
          <meshStandardMaterial
            color={isVip ? '#fbbf24' : isShaded ? '#22d3ee' : '#fb923c'}
            emissive={isVip ? '#f59e0b' : isShaded ? '#06b6d4' : '#ea580c'}
            emissiveIntensity={0.85}
            metalness={0.5}
            roughness={0.2}
          />
        </mesh>
      )}

      {/* Cool-Blue Shade-Seeker Top Pergola Frame Accent */}
      {isShadeSeeker && (
        <mesh
          position={[0, 0.34, 0]}
          castShadow={false}
          receiveShadow={false}
          raycast={() => null}
        >
          <boxGeometry args={[slabWidth * 0.96, 0.032, slabDepth * 0.9]} />
          <meshStandardMaterial
            color={isShaded ? '#06b6d4' : '#f97316'}
            emissive={isShaded ? '#0891b2' : '#ea580c'}
            emissiveIntensity={0.45}
            transparent
            opacity={0.78}
            roughness={0.3}
          />
        </mesh>
      )}

      {/* 2. Cantilevered Concrete Balcony Floor Slab */}
      <mesh
        position={[0, -0.28, 0]}
        castShadow={true}
        receiveShadow={true}
        raycast={() => null}
      >
        <boxGeometry args={[slabWidth, 0.07, slabDepth]} />
        <meshStandardMaterial
          color={slabColor}
          roughness={0.8}
          metalness={isVip ? 0.25 : 0.1}
        />
        <Edges scale={1.0} threshold={15} color={slabEdgeColor} />
      </mesh>

      {/* 3. Balcony Front & Side Safety Railing + Glass/Steel Guard */}
      <group position={[0, -0.13, 0]}>
        {/* Front Top Handrail */}
        <mesh
          position={[0, 0.12, slabDepth * 0.5 - 0.02]}
          castShadow={true}
          receiveShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[slabWidth, 0.038, 0.038]} />
          <meshStandardMaterial
            color={railColor}
            emissive={isVip && !isAngry ? '#b45309' : '#000000'}
            emissiveIntensity={isVip && !isAngry ? 0.35 : 0}
            roughness={0.35}
            metalness={0.75}
          />
        </mesh>
        {/* Side Top Handrails */}
        {[-slabWidth * 0.5 + 0.02, slabWidth * 0.5 - 0.02].map((rx, idx) => (
          <mesh
            key={`side-rail-${idx}`}
            position={[rx, 0.12, 0]}
            castShadow={true}
            receiveShadow={true}
            raycast={() => null}
          >
            <boxGeometry args={[0.038, 0.038, slabDepth]} />
            <meshStandardMaterial
              color={railColor}
              emissive={isVip && !isAngry ? '#b45309' : '#000000'}
              emissiveIntensity={isVip && !isAngry ? 0.35 : 0}
              roughness={0.35}
              metalness={0.75}
            />
          </mesh>
        ))}
        {/* Vertical Railing Balusters */}
        {[-0.36, -0.18, 0, 0.18, 0.36].map((frac, idx) => (
          <mesh
            key={`baluster-${idx}`}
            position={[frac * slabWidth, 0, slabDepth * 0.5 - 0.02]}
            castShadow={true}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[0.022, 0.24, 0.022]} />
            <meshStandardMaterial
              color={isVip ? '#d97706' : isShadeSeeker ? '#0284c7' : '#334155'}
              roughness={0.45}
              metalness={0.65}
            />
          </mesh>
        ))}
      </group>

      {/* 4. Multiple 3D Residents Standing on the Balcony */}
      {residents.map((res, idx) => (
        <BalconyResidentFigure
          key={`resident-${idx}`}
          localX={res.localX}
          localZ={res.localZ}
          baseRotY={res.baseRotY}
          scale={res.scale}
          shirtColor={res.shirtColor}
          phaseSeed={res.phaseSeed}
          isBlocked={isAngry}
        />
      ))}

      {/* 5. Expanding Sound-Wave Rings radiating when balcony residents yell */}
      {isAngry && (
        <group position={[0, 0.22, slabDepth * 0.42]} raycast={() => null}>
          <mesh
            ref={soundRingRef}
            geometry={SHARED_SOUND_RING_GEO}
            raycast={() => null}
          >
            <meshBasicMaterial
              color={isShadeSeeker ? '#fb923c' : isVip ? '#fbbf24' : '#ef4444'}
              transparent
              opacity={0.6}
              depthWrite={false}
              side={THREE.DoubleSide}
            />
          </mesh>
          <mesh
            ref={soundRing2Ref}
            geometry={SHARED_SOUND_RING_GEO}
            raycast={() => null}
          >
            <meshBasicMaterial
              color={isShadeSeeker ? '#fdba74' : isVip ? '#fde047' : '#fca5a5'}
              transparent
              opacity={0.45}
              depthWrite={false}
              side={THREE.DoubleSide}
            />
          </mesh>
        </group>
      )}

      {/* 6. Live Comic Speech Bubble Sprite when residents are yelling OR fed by a Blank Block light tunnel */}
      {bubbleConfig?.tex && (
        <sprite
          ref={yellSpriteRef}
          position={[0, isAngry ? 0.8 : 0.72, slabDepth * 0.22]}
          scale={isAngry ? [0.92, 0.345, 1] : [0.76, 0.285, 1]}
          raycast={() => null}
        >
          <spriteMaterial
            map={bubbleConfig.tex}
            transparent
            depthTest={false}
            fog={false}
          />
        </sprite>
      )}

      {/* 7. Live Shadow-Trace Preview Target Ring when a hovered block would hit this balcony */}
      {isPreviewHit && (
        <mesh
          ref={previewRingRef}
          position={[0, 0.08, slabDepth * 0.56]}
          raycast={() => null}
        >
          <ringGeometry args={[slabWidth * 0.48, slabWidth * 0.62, 24]} />
          <meshBasicMaterial
            color={isPreviewHit === 'cool' ? '#22d3ee' : '#ef4444'}
            transparent
            opacity={0.92}
            depthTest={false}
            side={THREE.DoubleSide}
          />
        </mesh>
      )}
    </group>
  );
}

export interface ShapeMeshProps {
  shape: ShapeKind;
  animatedPosition: SpringValue<[number, number, number]> | [number, number, number];
  rotation?: [number, number, number];
  spacing: number;
  isSelected: boolean;
  isHovered: boolean;
  isLocked?: boolean;
  isSuspended?: boolean;
  isLightTunnelActive?: boolean;
  theme: GlassTheme;
  outerEdgeColor: string;
  onClick: (e: ThreeEvent<MouseEvent>) => void;
  onPointerOver: (e: ThreeEvent<PointerEvent>) => void;
  onPointerMove?: (e: ThreeEvent<PointerEvent>) => void;
  onPointerOut: (e: ThreeEvent<PointerEvent>) => void;
}

export function ShapeMesh({
  shape,
  animatedPosition,
  rotation = [0, 0, 0],
  spacing,
  isSelected,
  isHovered,
  isLocked = false,
  isSuspended = false,
  isLightTunnelActive = false,
  theme,
  outerEdgeColor,
  onClick,
  onPointerOver,
  onPointerMove,
  onPointerOut,
}: ShapeMeshProps) {
  const { geo, edges } = SHAPE_GEOMETRIES[shape];
  const swayGroupRef = useRef<THREE.Group>(null);
  const prevWorldPosRef = useRef<[number, number, number] | null>(null);
  const facadeTextures = useMemo(
    () => getFacadeTextureSet(theme.id, isLocked),
    [theme.id, isLocked]
  );

  useFrame((_, delta) => {
    const grp = swayGroupRef.current;
    if (!grp) return;
    if (isSuspended && animatedPosition && typeof animatedPosition === 'object' && 'get' in animatedPosition) {
      const curr = (animatedPosition as SpringValue<[number, number, number]>).get();
      if (prevWorldPosRef.current && delta > 0.0001) {
        const vx = (curr[0] - prevWorldPosRef.current[0]) / delta;
        const vz = (curr[2] - prevWorldPosRef.current[2]) / delta;
        const targetRotZ = Math.max(-0.085, Math.min(0.085, -vx * 0.016));
        const targetRotX = Math.max(-0.085, Math.min(0.085, vz * 0.016));
        const lerpAlpha = Math.min(1, delta * 10);
        grp.rotation.z += (targetRotZ - grp.rotation.z) * lerpAlpha;
        grp.rotation.x += (targetRotX - grp.rotation.x) * lerpAlpha;
      }
      prevWorldPosRef.current = [curr[0], curr[1], curr[2]];
    } else {
      prevWorldPosRef.current = null;
      const settleAlpha = Math.min(1, delta * 14);
      grp.rotation.x *= 1 - settleAlpha;
      grp.rotation.z *= 1 - settleAlpha;
    }
  });

  const meshRotation: [number, number, number] =
    shape === 'prism'
      ? [Math.PI / 2, 0, 0]
      : shape === 'pyramid'
      ? [0, Math.PI / 4, 0]
      : [0, 0, 0];

  const useDeclarativeGeometry =
    shape === 'cube' || shape === 'prism' || shape === 'pyramid';
  const isPipeFrame = shape === 'pipe-frame';

  // Smoothly animate 3-axis (X, Y, Z) block rotation when the player rotates the block
  const rotSpring = useSpring({
    rot: rotation,
    config: { mass: 1.0, tension: 360, friction: 26 },
  });

  const pipeColor = isSelected
    ? '#38bdf8'
    : isLightTunnelActive
    ? '#22d3ee'
    : isHovered
    ? '#0ea5e9'
    : '#cbd5e1';
  const pipeEmissive = isLightTunnelActive
    ? '#0891b2'
    : isSelected
    ? '#0284c7'
    : '#000000';
  const pipeEmissiveIntensity = isLightTunnelActive ? 0.55 : isSelected ? 0.3 : 0;
  const jointColor = isLightTunnelActive
    ? '#fde047'
    : isSelected
    ? '#0284c7'
    : '#38bdf8';

  const unitY = spacing * BLOCK_HEIGHT_SCALE;

  return (
    <a.group
      position={animatedPosition as unknown as [number, number, number]}
      scale={[spacing, unitY, spacing]}
    >
      <a.group rotation={rotSpring.rot as unknown as [number, number, number]}>
        {isPipeFrame ? (
          <group>
          {/* Invisible Touch/Mouse Hit-Box for Easy Selection & Stacking (Does NOT Cast Shadow) */}
          <mesh
            geometry={geo}
            castShadow={false}
            receiveShadow={false}
            onClick={onClick}
            onPointerOver={onPointerOver}
            onPointerMove={onPointerMove}
            onPointerOut={onPointerOut}
          >
            <meshBasicMaterial
              transparent
              opacity={0.01}
              depthWrite={false}
            />
          </mesh>

          {/* 4 Vertical Steel Pipes along Y */}
          {PIPE_EDGE_OFFSETS.map(([px, pz], idx) => (
            <mesh
              key={`pipe-y-${idx}`}
              position={[px, 0, pz]}
              castShadow={false}
              receiveShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.048, 0.048, 0.86, 10]} />
              <meshStandardMaterial
                color={pipeColor}
                emissive={pipeEmissive}
                emissiveIntensity={pipeEmissiveIntensity}
                metalness={0.75}
                roughness={0.25}
              />
            </mesh>
          ))}

          {/* 4 Horizontal Steel Pipes along X */}
          {PIPE_EDGE_OFFSETS.map(([py, pz], idx) => (
            <mesh
              key={`pipe-x-${idx}`}
              position={[0, py, pz]}
              rotation={[0, 0, Math.PI / 2]}
              castShadow={false}
              receiveShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.048, 0.048, 0.86, 10]} />
              <meshStandardMaterial
                color={pipeColor}
                emissive={pipeEmissive}
                emissiveIntensity={pipeEmissiveIntensity}
                metalness={0.75}
                roughness={0.25}
              />
            </mesh>
          ))}

          {/* 4 Horizontal Steel Pipes along Z */}
          {PIPE_EDGE_OFFSETS.map(([px, py], idx) => (
            <mesh
              key={`pipe-z-${idx}`}
              position={[px, py, 0]}
              rotation={[Math.PI / 2, 0, 0]}
              castShadow={false}
              receiveShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.048, 0.048, 0.86, 10]} />
              <meshStandardMaterial
                color={pipeColor}
                emissive={pipeEmissive}
                emissiveIntensity={pipeEmissiveIntensity}
                metalness={0.75}
                roughness={0.25}
              />
            </mesh>
          ))}

          {/* 8 Corner Pipe Couplings / Welded Joints */}
          {PIPE_CORNER_OFFSETS.map(([cx, cy, cz], idx) => (
            <mesh
              key={`pipe-joint-${idx}`}
              position={[cx, cy, cz]}
              castShadow={false}
              receiveShadow={true}
              raycast={() => null}
            >
              <sphereGeometry args={[0.068, 10, 10]} />
              <meshStandardMaterial
                color={jointColor}
                emissive={isLightTunnelActive ? '#facc15' : '#000000'}
                emissiveIntensity={isLightTunnelActive ? 0.7 : 0}
                metalness={0.65}
                roughness={0.3}
              />
            </mesh>
          ))}

          {/* Radiant Hollow Sun-Through Core Shimmer (shows zero shadow passes straight through!) */}
          {(isLightTunnelActive || isSelected || isHovered) && (
            <mesh raycast={() => null} castShadow={false} receiveShadow={false}>
              <boxGeometry args={[0.76, 0.76, 0.76]} />
              <meshBasicMaterial
                color={isLightTunnelActive ? '#fef08a' : '#7dd3fc'}
                transparent
                opacity={isLightTunnelActive ? 0.22 : 0.12}
                depthWrite={false}
              />
            </mesh>
          )}
        </group>
      ) : (
        <group ref={swayGroupRef}>
          <mesh
            geometry={useDeclarativeGeometry ? undefined : geo}
            rotation={useDeclarativeGeometry ? meshRotation : [0, 0, 0]}
            customDepthMaterial={SHARED_CUSTOM_DEPTH_MAT}
            castShadow={true}
            receiveShadow={true}
            onClick={onClick}
            onPointerOver={onPointerOver}
            onPointerMove={onPointerMove}
            onPointerOut={onPointerOut}
          >
            {shape === 'cube' && <boxGeometry args={[1, 1, 1]} />}
            {shape === 'prism' && <cylinderGeometry args={[0.7, 0.7, 1, 3]} />}
            {shape === 'pyramid' && <cylinderGeometry args={[0, 0.7, 1, 4]} />}

            {/* Modular Skyscraper Unit Material with Procedural Architectural Facade PBR Maps */}
            <meshPhysicalMaterial
              color={
                isLocked
                  ? '#ffffff'
                  : isSelected
                  ? '#bae6fd'
                  : '#ffffff'
              }
              map={facadeTextures?.map ?? null}
              roughnessMap={facadeTextures?.roughnessMap ?? null}
              bumpMap={facadeTextures?.bumpMap ?? null}
              bumpScale={isLocked ? 0.055 : 0.042}
              roughness={isLocked ? 0.92 : Math.max(0.45, theme.roughness + 0.25)}
              clearcoat={isLocked ? 0.06 : theme.clearcoat}
              clearcoatRoughness={0.18}
              metalness={isLocked ? 0.34 : theme.metalness}
              reflectivity={isLocked ? 0.25 : 0.65}
              emissive={
                isLocked
                  ? '#78350f'
                  : isSelected
                  ? '#0284c7'
                  : '#000000'
              }
              emissiveIntensity={isLocked ? 0.1 : isSelected ? 0.22 : 0}
            />

            {/* Steel Framing Structural Edges */}
            <lineSegments
              geometry={edges}
              rotation={
                shape === 'prism'
                  ? [-Math.PI / 2, 0, 0]
                  : shape === 'pyramid'
                  ? [0, -Math.PI / 4, 0]
                  : [0, 0, 0]
              }
              raycast={() => null}
            >
              <lineBasicMaterial
                color={isLocked ? '#f59e0b' : outerEdgeColor}
                transparent={true}
                opacity={isLocked ? 0.95 : isSelected || isHovered ? 1.0 : 0.78}
              />
            </lineSegments>
          </mesh>
        </group>
      )}
      </a.group>
    </a.group>
  );
}

type HoveredColumnTarget = [
  colX: number,
  colZ: number,
  preferLeftX?: boolean,
  preferBackZ?: boolean,
];

interface MovableShapeMeshProps {
  piece: WallPiece;
  animatedPosition: SpringValue<[number, number, number]> | [number, number, number];
  isSuspended?: boolean;
  isLightTunnelActive?: boolean;
  selectedPieceId: string | null;
  isSelected: boolean;
  isHovered: boolean;
  spacing: number;
  theme: GlassTheme;
  onSelect: (id: string | null) => void;
  onHover: (id: string | null) => void;
  onHoverColumn: (col: HoveredColumnTarget | null) => void;
  onMoveSelectedWithGravity: (
    targetX: number,
    targetZ: number,
    preferLeftX?: boolean,
    preferBackZ?: boolean
  ) => boolean;
}

function MovableShapeMesh({
  piece,
  animatedPosition,
  isSuspended = false,
  isLightTunnelActive = false,
  selectedPieceId,
  isSelected,
  isHovered,
  spacing,
  theme,
  onSelect,
  onHover,
  onHoverColumn,
  onMoveSelectedWithGravity,
}: MovableShapeMeshProps) {
  const coreRef = useRef<THREE.Mesh>(null);
  const isPlacedInCentral = piece.position[2] <= GRID_Z_MAX;
  const isBlankBlock = !doesShapeBlockSun(piece.shape);

  useFrame((state) => {
    if (coreRef.current) {
      coreRef.current.rotation.y = state.clock.elapsedTime * 0.8;
    }
  });

  const outerEdgeColor = useMemo(() => {
    if (isSelected) return '#0284c7';
    if (isHovered) return theme.hoverEdgeColor;
    if (isPlacedInCentral) return '#0f172a';
    return '#334155';
  }, [isSelected, isHovered, isPlacedInCentral, theme]);

  const resolveClickedColumn = (
    point: THREE.Vector3
  ): [number, number, boolean, boolean] => {
    const exactX = point.x / spacing;
    const exactZ = point.z / spacing;
    const rawX = Math.round(exactX);
    const rawZ = Math.round(exactZ);
    const colX = Math.max(
      piece.position[0],
      Math.min(piece.position[0] + piece.dims[0] - 1, rawX)
    );
    const colZ = Math.max(
      piece.position[2],
      Math.min(piece.position[2] + piece.dims[2] - 1, rawZ)
    );
    // Sub-cell aiming: if pointer is on the left half of cell colX, prefer extending the block to the LEFT!
    const preferLeftX = exactX - colX < 0;
    const preferBackZ = exactZ - colZ < 0;
    return [colX, colZ, preferLeftX, preferBackZ];
  };

  const handleClick = (e: ThreeEvent<MouseEvent>) => {
    // Ignore camera orbit drags on touch or mouse
    if (e.delta > 10) return;
    e.stopPropagation();

    if (selectedPieceId && selectedPieceId !== piece.id) {
      const [colX, colZ, preferLeftX, preferBackZ] = resolveClickedColumn(e.point);
      const moved = onMoveSelectedWithGravity(
        colX,
        colZ,
        preferLeftX,
        preferBackZ
      );
      if (moved) {
        onHoverColumn(null);
        return;
      }
    }

    if (isSelected) {
      onSelect(null);
    } else {
      onSelect(piece.id);
    }
  };

  return (
    <group name={piece.id}>
      {/* Render Compact Modular Skyscraper Unit synchronized with the Tower Crane & 3-Axis Rotation */}
      <ShapeMesh
        shape={piece.shape}
        animatedPosition={animatedPosition}
        rotation={piece.rotation ?? [0, 0, 0]}
        spacing={spacing}
        isSelected={isSelected}
        isHovered={isHovered}
        isLocked={Boolean(piece.isLocked)}
        isSuspended={isSuspended}
        isLightTunnelActive={isLightTunnelActive}
        theme={theme}
        outerEdgeColor={piece.isLocked ? '#f59e0b' : outerEdgeColor}
        onClick={handleClick}
        onPointerOver={(e) => {
          e.stopPropagation();
          onHover(piece.id);
          if (selectedPieceId && selectedPieceId !== piece.id) {
            onHoverColumn(resolveClickedColumn(e.point));
          }
        }}
        onPointerMove={(e) => {
          if (selectedPieceId && selectedPieceId !== piece.id) {
            e.stopPropagation();
            onHoverColumn(resolveClickedColumn(e.point));
          }
        }}
        onPointerOut={(e) => {
          e.stopPropagation();
          onHover(null);
          onHoverColumn(null);
        }}
      />

      {/* Animated Accessory Group (Selection Wireframe, Anchored Core Collar & Internal Core) */}
      <a.group position={animatedPosition as unknown as [number, number, number]}>
        {/* Anchored Concrete Core Hazard Steel Base & Top Trim Bands */}
        {piece.isLocked && (
          <group raycast={() => null}>
            <mesh
              position={[0, -piece.dims[1] * spacing * BLOCK_HEIGHT_SCALE * 0.44, 0]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry
                args={[
                  piece.dims[0] * spacing * 0.99,
                  spacing * 0.08,
                  piece.dims[2] * spacing * 0.99,
                ]}
              />
              <meshStandardMaterial
                color="#f59e0b"
                roughness={0.4}
                metalness={0.55}
                emissive="#b45309"
                emissiveIntensity={0.28}
              />
            </mesh>
            <mesh
              position={[0, piece.dims[1] * spacing * BLOCK_HEIGHT_SCALE * 0.44, 0]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <boxGeometry
                args={[
                  piece.dims[0] * spacing * 0.99,
                  spacing * 0.06,
                  piece.dims[2] * spacing * 0.99,
                ]}
              />
              <meshStandardMaterial
                color="#d97706"
                roughness={0.42}
                metalness={0.6}
              />
            </mesh>
          </group>
        )}

        {/* Transparent Glowing Wireframe Box (using Edges) around the Currently Selected Block */}
        {isSelected && (
          <mesh
            scale={[
              piece.dims[0] * spacing + 0.05,
              piece.dims[1] * spacing * BLOCK_HEIGHT_SCALE + 0.05,
              piece.dims[2] * spacing + 0.05,
            ]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <boxGeometry args={[1, 1, 1]} />
            <meshBasicMaterial
              color={isBlankBlock ? '#fde047' : '#38bdf8'}
              transparent
              opacity={isBlankBlock ? 0.16 : 0.22}
              depthWrite={false}
            />
            <Edges
              scale={1.0}
              threshold={15}
              color={isBlankBlock ? '#eab308' : '#0284c7'}
            />
          </mesh>
        )}

        {/* Architectural Elevator Core Indicator (hidden on hollow blank pipe-frame blocks so they read as sun-through!) */}
        {!isBlankBlock && (
          <mesh
            ref={coreRef}
            geometry={SHARED_CORE_NODE_GEO}
            scale={[spacing * 0.75, spacing * BLOCK_HEIGHT_SCALE * 0.85, spacing * 0.75]}
            castShadow={false}
            receiveShadow={false}
            raycast={() => null}
          >
            <meshStandardMaterial
              color={piece.accentColor}
              roughness={0.4}
              metalness={0.35}
            />
          </mesh>
        )}
      </a.group>
    </group>
  );
}

/**
 * Restricted Courtyard Garden Cell inside the Central Building Zone (Non-Buildable Ground Setback Cell)
 * - Uses a low, flush sunlit grass turf (`height: 0.006`, top at `FLOOR_Y + 0.008`) so real-time WebGL shadows
 *   and projected shadow silhouettes sit cleanly ON TOP of the grass and are never hidden!
 * - Clicking or hovering a garden cell while holding a multi-unit block supports cantilever placement
 *   when the block rests on an adjacent supporting block (`y > 0`, not touching the ground).
 */
function CourtyardGardenCell({
  x,
  z,
  spacing,
  isHoveredInvalid,
  isHoveredValidCantilever,
  hasSelectedBlock,
  onHover,
  onClickFloorCell,
}: {
  x: number;
  z: number;
  spacing: number;
  isHoveredInvalid: boolean;
  isHoveredValidCantilever: boolean;
  hasSelectedBlock: boolean;
  onHover: (col: [number, number] | null) => void;
  onClickFloorCell: (targetX: number, targetZ: number) => void;
}) {
  const seed = Math.abs(x * 19 + z * 37);
  const flowerColor =
    seed % 3 === 0 ? '#f43f5e' : seed % 3 === 1 ? '#fbbf24' : '#c084fc';

  const turfColor = isHoveredValidCantilever
    ? '#34d399'
    : isHoveredInvalid
    ? '#ef4444'
    : '#4ade80';

  const borderColor = isHoveredValidCantilever
    ? '#059669'
    : isHoveredInvalid
    ? '#b91c1c'
    : '#15803d';

  return (
    <group
      position={[x * spacing, 0.002, z * spacing]}
      scale={[spacing, 1, spacing]}
    >
      {/* Low Flush Sunlit Grass Lawn Turf (Shadows render directly on top of this surface) */}
      <mesh
        position={[0, 0.003, 0]}
        receiveShadow={true}
        castShadow={false}
        onClick={(e) => {
          if (!hasSelectedBlock || e.delta > 10) return;
          e.stopPropagation();
          onClickFloorCell(x, z);
        }}
        onPointerOver={(e) => {
          if (!hasSelectedBlock) return;
          e.stopPropagation();
          onHover([x, z]);
        }}
        onPointerOut={(e) => {
          if (!hasSelectedBlock) return;
          e.stopPropagation();
          onHover(null);
        }}
      >
        <boxGeometry args={[0.92, 0.006, 0.92]} />
        <meshStandardMaterial color={turfColor} roughness={0.92} />
        <Edges scale={1.0} threshold={15} color={borderColor} />
      </mesh>

      {/* Low Corner Boxwood Shrubs (kept at outer corners so the grass center clearly shows cast shadows) */}
      <mesh
        position={[-0.33, 0.028, -0.32]}
        castShadow={false}
        receiveShadow={true}
        raycast={() => null}
      >
        <sphereGeometry args={[0.075, 8, 8]} />
        <meshStandardMaterial color="#16a34a" roughness={0.85} />
      </mesh>
      <mesh
        position={[0.33, 0.025, 0.32]}
        castShadow={false}
        receiveShadow={true}
        raycast={() => null}
      >
        <sphereGeometry args={[0.068, 8, 8]} />
        <meshStandardMaterial color="#22c55e" roughness={0.85} />
      </mesh>

      {/* Corner Flower Accent */}
      <mesh
        position={[0.32, 0.024, -0.32]}
        castShadow={false}
        receiveShadow={false}
        raycast={() => null}
      >
        <sphereGeometry args={[0.045, 8, 8]} />
        <meshStandardMaterial color={flowerColor} roughness={0.6} />
      </mesh>
    </group>
  );
}

/**
 * Realistic Surrounding Urban Environment:
 * - Sky backdrop & 8 animated drifting 3D volumetric clouds
 * - Flock of 12 animated 3D flying birds with flapping wings
 * - Asphalt perimeter avenues with lane markings, zebra crosswalks, sidewalks & streetlamps
 * - 8 animated 3D cars/taxis/vans driving smoothly along the roads
 * - West Botanical Park & East Civic Garden Plaza with lawns, trees, flower beds, benches & fountain
 * - 8 tall surrounding high-rise and mid-rise city skyline buildings
 */
function RealisticCityEnvironment() {
  const cloudsRef = useRef<THREE.Group>(null);
  const birdsRef = useRef<THREE.Group>(null);
  const carsRef = useRef<THREE.Group>(null);

  const cloudConfigs = useMemo(
    () => [
      { x: -11, y: 9.8, z: -8.5, scale: 1.15, speed: 0.28 },
      { x: -4.5, y: 10.7, z: -10.2, scale: 1.35, speed: 0.22 },
      { x: 3.5, y: 10.1, z: -9.0, scale: 1.05, speed: 0.31 },
      { x: 10.5, y: 11.0, z: -7.8, scale: 1.25, speed: 0.25 },
      { x: -9.5, y: 10.3, z: -2.2, scale: 0.95, speed: 0.34 },
      { x: 9.8, y: 9.9, z: -1.5, scale: 1.1, speed: 0.29 },
      { x: -7.2, y: 11.2, z: 5.5, scale: 1.2, speed: 0.24 },
      { x: 6.8, y: 10.4, z: 6.2, scale: 1.0, speed: 0.32 },
    ],
    []
  );

  const birdConfigs = useMemo(
    () =>
      Array.from({ length: 12 }).map((_, i) => ({
        radiusX: 5.5 + (i % 4) * 1.4,
        radiusZ: 4.2 + (i % 3) * 1.3,
        baseY: 6.8 + (i % 5) * 0.45,
        speed: 0.42 + (i % 4) * 0.07,
        phase: (i * Math.PI) / 6,
        flapSpeed: 10 + (i % 3) * 2.5,
      })),
    []
  );

  const carConfigs = useMemo(
    () => [
      // South Boulevard (+X and -X lanes at z = 5.02 and z = 5.68)
      { axis: 'x' as const, laneZ: 5.02, dir: 1, speed: 2.2, offset: -11, color: '#dc2626', kind: 'sedan' as const },
      { axis: 'x' as const, laneZ: 5.02, dir: 1, speed: 2.2, offset: -2, color: '#eab308', kind: 'taxi' as const },
      { axis: 'x' as const, laneZ: 5.02, dir: 1, speed: 2.2, offset: 6.5, color: '#0284c7', kind: 'bus' as const },
      { axis: 'x' as const, laneZ: 5.68, dir: -1, speed: 2.05, offset: -6, color: '#2563eb', kind: 'suv' as const },
      { axis: 'x' as const, laneZ: 5.68, dir: -1, speed: 2.05, offset: 4, color: '#059669', kind: 'sedan' as const },
      { axis: 'x' as const, laneZ: 5.68, dir: -1, speed: 2.05, offset: 11, color: '#eab308', kind: 'taxi' as const },
      // North Cross Street (+X and -X lanes at z = -4.52 and z = -5.12)
      { axis: 'x' as const, laneZ: -4.52, dir: 1, speed: 1.85, offset: -7, color: '#ea580c', kind: 'suv' as const },
      { axis: 'x' as const, laneZ: -4.52, dir: 1, speed: 1.85, offset: 5, color: '#475569', kind: 'sedan' as const },
      { axis: 'x' as const, laneZ: -5.12, dir: -1, speed: 1.95, offset: 3, color: '#eab308', kind: 'taxi' as const },
      { axis: 'x' as const, laneZ: -5.12, dir: -1, speed: 1.95, offset: -8, color: '#0f172a', kind: 'suv' as const },
      // West Avenue (x = -4.55, moving along +Z and -Z lanes)
      { axis: 'z' as const, laneX: -4.3, dir: 1, speed: 1.8, offset: -7, color: '#7c3aed', kind: 'sedan' as const },
      { axis: 'z' as const, laneX: -4.8, dir: -1, speed: 1.9, offset: 4, color: '#eab308', kind: 'taxi' as const },
      // East Avenue (x = 4.55, moving along +Z and -Z lanes)
      { axis: 'z' as const, laneX: 4.3, dir: 1, speed: 1.85, offset: -3, color: '#0284c7', kind: 'suv' as const },
      { axis: 'z' as const, laneX: 4.8, dir: -1, speed: 1.95, offset: 6, color: '#f8fafc', kind: 'sedan' as const },
    ],
    []
  );

  const outerBuildings = useMemo(
    () => [
      // Northwest High-Rise Glass Skyscraper
      { x: -7.6, z: -7.1, w: 2.6, h: 11.4, d: 2.3, color: '#334155', accent: '#38bdf8' },
      // North-Central Civic Towers (Behind North Cross Street)
      { x: -3.2, z: -7.2, w: 2.4, h: 10.2, d: 2.1, color: '#1e293b', accent: '#60a5fa' },
      { x: 0.0, z: -7.4, w: 2.2, h: 8.8, d: 2.0, color: '#334155', accent: '#93c5fd' },
      { x: 3.2, z: -7.2, w: 2.4, h: 10.6, d: 2.1, color: '#334155', accent: '#38bdf8' },
      // Northeast Signature Skyscraper
      { x: 7.6, z: -7.1, w: 2.7, h: 11.8, d: 2.3, color: '#1e293b', accent: '#7dd3fc' },
      // Far West High-Rise & Mid-Rise Towers (Cast 40° shadows across West Park & West Ave)
      { x: -10.4, z: -2.2, w: 2.4, h: 9.4, d: 2.6, color: '#475569', accent: '#93c5fd' },
      { x: -10.2, z: 2.4, w: 2.3, h: 7.6, d: 2.4, color: '#334155', accent: '#38bdf8' },
      // Far East High-Rise & Mid-Rise Office Towers (Cast 40° shadows across East Park & East Ave)
      { x: 10.4, z: -2.2, w: 2.4, h: 9.6, d: 2.6, color: '#475569', accent: '#38bdf8' },
      { x: 10.2, z: 2.4, w: 2.3, h: 7.8, d: 2.4, color: '#334155', accent: '#60a5fa' },
      // Southwest & South Boulevard Mid-Rise Towers (Cast visible 40° shadows across South Boulevard)
      { x: -8.6, z: 7.6, w: 2.6, h: 8.2, d: 2.2, color: '#334155', accent: '#fbbf24' },
      { x: -5.4, z: 7.8, w: 2.2, h: 6.4, d: 2.0, color: '#1e293b', accent: '#38bdf8' },
      { x: 5.4, z: 7.8, w: 2.2, h: 6.6, d: 2.0, color: '#1e293b', accent: '#34d399' },
      { x: 8.6, z: 7.6, w: 2.6, h: 8.4, d: 2.2, color: '#334155', accent: '#34d399' },
    ],
    []
  );

  const parkTrees = useMemo(
    () => [
      // West Botanical Park Mature Trees
      { x: -6.1, z: -2.4, scale: 1.12, pine: true },
      { x: -7.5, z: -2.7, scale: 1.22, pine: false },
      { x: -8.5, z: -1.3, scale: 1.04, pine: true },
      { x: -6.2, z: 0.4, scale: 1.18, pine: false },
      { x: -8.3, z: 1.5, scale: 1.25, pine: false },
      { x: -6.1, z: 2.8, scale: 1.05, pine: true },
      { x: -7.8, z: 3.3, scale: 1.15, pine: false },
      // East Civic Garden Plaza Mature Trees
      { x: 6.1, z: -2.4, scale: 1.18, pine: false },
      { x: 7.6, z: -2.6, scale: 1.08, pine: true },
      { x: 8.5, z: -1.0, scale: 1.22, pine: false },
      { x: 6.2, z: 0.6, scale: 1.06, pine: true },
      { x: 8.2, z: 1.6, scale: 1.18, pine: false },
      { x: 6.2, z: 2.9, scale: 1.12, pine: false },
      { x: 7.7, z: 3.3, scale: 1.05, pine: true },
      // South Boulevard Sidewalk Tree Planters
      { x: -3.1, z: 4.3, scale: 0.88, pine: false, hasPlanter: true },
      { x: -1.05, z: 4.3, scale: 0.85, pine: false, hasPlanter: true },
      { x: 1.05, z: 4.3, scale: 0.85, pine: false, hasPlanter: true },
      { x: 3.1, z: 4.3, scale: 0.88, pine: false, hasPlanter: true },
      // North Cross Street Sidewalk Trees
      { x: -6.1, z: -3.85, scale: 0.86, pine: false, hasPlanter: true },
      { x: 6.1, z: -3.85, scale: 0.86, pine: false, hasPlanter: true },
    ],
    []
  );

  useFrame((state) => {
    const t = state.clock.elapsedTime;

    // 1. Animate drifting volumetric clouds
    if (cloudsRef.current) {
      cloudsRef.current.children.forEach((cloud, idx) => {
        const cfg = cloudConfigs[idx];
        if (!cfg) return;
        const span = 28;
        cloud.position.x =
          ((cfg.x + t * cfg.speed + span * 0.5) % span) - span * 0.5;
      });
    }

    // 2. Animate flying birds with flapping wings
    if (birdsRef.current) {
      birdsRef.current.children.forEach((bird, idx) => {
        const cfg = birdConfigs[idx];
        if (!cfg) return;
        const angle = t * cfg.speed + cfg.phase;
        const bx = Math.cos(angle) * cfg.radiusX;
        const bz = Math.sin(angle * 1.2) * cfg.radiusZ - 0.8;
        const by = cfg.baseY + Math.sin(t * 1.8 + cfg.phase) * 0.22;

        const dx = -Math.sin(angle) * cfg.radiusX * cfg.speed;
        const dz = Math.cos(angle * 1.2) * cfg.radiusZ * cfg.speed * 1.2;

        bird.position.set(bx, by, bz);
        bird.rotation.y = Math.atan2(dx, dz);

        const leftWing = bird.children[1];
        const rightWing = bird.children[2];
        const flap = Math.sin(t * cfg.flapSpeed + cfg.phase) * 0.55;
        if (leftWing) leftWing.rotation.z = flap;
        if (rightWing) rightWing.rotation.z = -flap;
      });
    }

    // 3. Animate 3D road vehicles
    if (carsRef.current) {
      carsRef.current.children.forEach((car, idx) => {
        const cfg = carConfigs[idx];
        if (!cfg) return;
        const range = 26;
        const posAlong =
          (((cfg.offset + t * cfg.speed * cfg.dir) % range) + range) % range -
          range * 0.5;

        if (cfg.axis === 'x') {
          car.position.set(posAlong, FLOOR_Y, cfg.laneZ!);
          car.rotation.y = cfg.dir > 0 ? 0 : Math.PI;
        } else {
          car.position.set(cfg.laneX!, FLOOR_Y, posAlong);
          car.rotation.y = cfg.dir > 0 ? -Math.PI / 2 : Math.PI / 2;
        }
      });
    }
  });

  return (
    <group name="realistic-city-environment">
      {/* ================================================================= */}
      {/* 1. DRIFTING 3D VOLUMETRIC CLOUDS IN THE SKY                       */}
      {/* ================================================================= */}
      <group ref={cloudsRef}>
        {cloudConfigs.map((cfg, idx) => (
          <group
            key={`cloud-${idx}`}
            position={[cfg.x, cfg.y, cfg.z]}
            scale={[cfg.scale, cfg.scale, cfg.scale]}
          >
            <mesh position={[0, 0, 0]} castShadow={false} receiveShadow={false} raycast={() => null}>
              <sphereGeometry args={[0.62, 12, 12]} />
              <meshStandardMaterial color="#ffffff" roughness={0.95} />
            </mesh>
            <mesh position={[-0.52, -0.08, 0.12]} castShadow={false} receiveShadow={false} raycast={() => null}>
              <sphereGeometry args={[0.46, 10, 10]} />
              <meshStandardMaterial color="#f8fafc" roughness={0.95} />
            </mesh>
            <mesh position={[0.54, -0.06, -0.08]} castShadow={false} receiveShadow={false} raycast={() => null}>
              <sphereGeometry args={[0.48, 10, 10]} />
              <meshStandardMaterial color="#f8fafc" roughness={0.95} />
            </mesh>
            <mesh position={[0.18, 0.22, 0.18]} castShadow={false} receiveShadow={false} raycast={() => null}>
              <sphereGeometry args={[0.42, 10, 10]} />
              <meshStandardMaterial color="#ffffff" roughness={0.95} />
            </mesh>
          </group>
        ))}
      </group>

      {/* ================================================================= */}
      {/* 2. ANIMATED FLOCK OF 3D FLYING BIRDS WITH FLAPPING WINGS          */}
      {/* ================================================================= */}
      <group ref={birdsRef}>
        {birdConfigs.map((_, idx) => (
          <group key={`bird-${idx}`}>
            {/* Bird Body */}
            <mesh castShadow={false} receiveShadow={false} raycast={() => null}>
              <boxGeometry args={[0.06, 0.045, 0.18]} />
              <meshStandardMaterial color="#1e293b" roughness={0.6} />
            </mesh>
            {/* Left Flapping Wing */}
            <group position={[-0.03, 0.01, 0]}>
              <mesh position={[-0.09, 0, 0]} castShadow={false} receiveShadow={false} raycast={() => null}>
                <boxGeometry args={[0.18, 0.015, 0.08]} />
                <meshStandardMaterial color="#334155" roughness={0.6} />
              </mesh>
            </group>
            {/* Right Flapping Wing */}
            <group position={[0.03, 0.01, 0]}>
              <mesh position={[0.09, 0, 0]} castShadow={false} receiveShadow={false} raycast={() => null}>
                <boxGeometry args={[0.18, 0.015, 0.08]} />
                <meshStandardMaterial color="#334155" roughness={0.6} />
              </mesh>
            </group>
          </group>
        ))}
      </group>

      {/* ================================================================= */}
      {/* 3. REALISTIC ASPHALT ROADS, CURBS, SIDEWALKS, MARKINGS & SIGNALS  */}
      {/* ================================================================= */}
      <group position={[0, FLOOR_Y, 0]}>
        {/* South Boulevard Asphalt Surface (z = 5.35) */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[0, -0.008, 5.35]}
          receiveShadow={true}
          raycast={() => null}
        >
          <planeGeometry args={[30, 1.48]} />
          <meshStandardMaterial color="#1e293b" roughness={0.9} metalness={0.05} />
        </mesh>
        {/* South Boulevard Raised Concrete Sidewalks & Curbs */}
        {[4.46, 6.24].map((sz, sIdx) => (
          <mesh
            key={`south-sidewalk-${sIdx}`}
            position={[0, 0.012, sz]}
            receiveShadow={true}
            castShadow={true}
            raycast={() => null}
          >
            <boxGeometry args={[30, 0.036, 0.32]} />
            <meshStandardMaterial color="#94a3b8" roughness={0.85} />
          </mesh>
        ))}

        {/* North Cross Street Asphalt Surface (z = -4.82) */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[0, -0.008, -4.82]}
          receiveShadow={true}
          raycast={() => null}
        >
          <planeGeometry args={[30, 1.42]} />
          <meshStandardMaterial color="#1e293b" roughness={0.9} metalness={0.05} />
        </mesh>
        {/* North Cross Street Raised Concrete Sidewalks & Curbs */}
        {[-3.96, -5.68].map((nz, nIdx) => (
          <mesh
            key={`north-sidewalk-${nIdx}`}
            position={[0, 0.012, nz]}
            receiveShadow={true}
            castShadow={true}
            raycast={() => null}
          >
            <boxGeometry args={[30, 0.036, 0.3]} />
            <meshStandardMaterial color="#94a3b8" roughness={0.85} />
          </mesh>
        ))}

        {/* West Avenue Asphalt Surface (x = -4.55) */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[-4.55, -0.006, 0.3]}
          receiveShadow={true}
          raycast={() => null}
        >
          <planeGeometry args={[1.36, 24]} />
          <meshStandardMaterial color="#1e293b" roughness={0.9} metalness={0.05} />
        </mesh>
        {/* East Avenue Asphalt Surface (x = 4.55) */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[4.55, -0.006, 0.3]}
          receiveShadow={true}
          raycast={() => null}
        >
          <planeGeometry args={[1.36, 24]} />
          <meshStandardMaterial color="#1e293b" roughness={0.9} metalness={0.05} />
        </mesh>

        {/* West & East Avenue Raised Concrete Curbs along the Central Plaza & Parks */}
        {[-5.32, -3.78, 3.78, 5.32].map((cx, cIdx) => (
          <mesh
            key={`ave-curb-${cIdx}`}
            position={[cx, 0.012, 0.25]}
            receiveShadow={true}
            castShadow={true}
            raycast={() => null}
          >
            <boxGeometry args={[0.18, 0.036, 8.1]} />
            <meshStandardMaterial color="#94a3b8" roughness={0.85} />
          </mesh>
        ))}

        {/* Double-Yellow Center Divider & White Edge Lines on South Boulevard */}
        {[-0.035, 0.035].map((dz, yIdx) => (
          <mesh
            key={`south-yellow-${yIdx}`}
            rotation={[-Math.PI / 2, 0, 0]}
            position={[0, 0.002, 5.35 + dz]}
            raycast={() => null}
          >
            <planeGeometry args={[28, 0.03]} />
            <meshBasicMaterial color="#eab308" />
          </mesh>
        ))}
        {/* Double-Yellow Center Divider on North Cross Street */}
        {[-0.035, 0.035].map((dz, yIdx) => (
          <mesh
            key={`north-yellow-${yIdx}`}
            rotation={[-Math.PI / 2, 0, 0]}
            position={[0, 0.002, -4.82 + dz]}
            raycast={() => null}
          >
            <planeGeometry args={[28, 0.03]} />
            <meshBasicMaterial color="#eab308" />
          </mesh>
        ))}

        {/* Dashed White Lane Dividers on South Boulevard & North Cross Street */}
        {Array.from({ length: 16 }).map((_, i) => (
          <React.Fragment key={`ew-dash-${i}`}>
            <mesh
              rotation={[-Math.PI / 2, 0, 0]}
              position={[-12 + i * 1.6, 0.002, 5.02]}
              raycast={() => null}
            >
              <planeGeometry args={[0.65, 0.035]} />
              <meshBasicMaterial color="#e2e8f0" />
            </mesh>
            <mesh
              rotation={[-Math.PI / 2, 0, 0]}
              position={[-12 + i * 1.6, 0.002, 5.68]}
              raycast={() => null}
            >
              <planeGeometry args={[0.65, 0.035]} />
              <meshBasicMaterial color="#e2e8f0" />
            </mesh>
          </React.Fragment>
        ))}

        {/* Double-Yellow Center Dividers on West & East Avenues */}
        {[-4.55, 4.55].map((ax, aIdx) => (
          <React.Fragment key={`ave-center-${aIdx}`}>
            <mesh
              rotation={[-Math.PI / 2, 0, 0]}
              position={[ax - 0.03, 0.002, 0.25]}
              raycast={() => null}
            >
              <planeGeometry args={[0.028, 8.2]} />
              <meshBasicMaterial color="#eab308" />
            </mesh>
            <mesh
              rotation={[-Math.PI / 2, 0, 0]}
              position={[ax + 0.03, 0.002, 0.25]}
              raycast={() => null}
            >
              <planeGeometry args={[0.028, 8.2]} />
              <meshBasicMaterial color="#eab308" />
            </mesh>
          </React.Fragment>
        ))}

        {/* Detailed Zebra Crosswalks & White Stop Lines at All 4 Avenue Intersections */}
        {[
          [-3.55, 5.35],
          [3.55, 5.35],
          [-3.55, -4.82],
          [3.55, -4.82],
        ].map(([cx, cz], cIdx) => (
          <group key={`crosswalk-${cIdx}`} position={[cx, 0.003, cz]}>
            {[-0.52, -0.31, -0.1, 0.1, 0.31, 0.52].map((dz, sIdx) => (
              <mesh
                key={`stripe-${sIdx}`}
                rotation={[-Math.PI / 2, 0, 0]}
                position={[0, 0, dz]}
                raycast={() => null}
              >
                <planeGeometry args={[0.48, 0.11]} />
                <meshBasicMaterial color="#f8fafc" />
              </mesh>
            ))}
            {/* Stop Bar Line */}
            <mesh
              rotation={[-Math.PI / 2, 0, 0]}
              position={[cx < 0 ? 0.36 : -0.36, 0, 0]}
              raycast={() => null}
            >
              <planeGeometry args={[0.07, 1.32]} />
              <meshBasicMaterial color="#f8fafc" />
            </mesh>
          </group>
        ))}

        {/* Realistic Cantilevered Streetlamps & Traffic Signal Poles at Intersections */}
        {[
          [-3.68, 4.38, true],
          [-1.3, 4.38, false],
          [1.3, 4.38, false],
          [3.68, 4.38, true],
          [-5.42, -1.8, false],
          [-5.42, 1.8, false],
          [5.42, -1.8, false],
          [5.42, 1.8, false],
          [-3.68, -3.92, true],
          [3.68, -3.92, true],
        ].map(([lx, lz, hasSignal], idx) => (
          <group key={`streetlamp-${idx}`} position={[lx as number, 0, lz as number]}>
            {/* Cast-Iron Base Pedestal */}
            <mesh position={[0, 0.08, 0]} castShadow={true} raycast={() => null}>
              <cylinderGeometry args={[0.045, 0.06, 0.16, 10]} />
              <meshStandardMaterial color="#1e293b" metalness={0.75} roughness={0.35} />
            </mesh>
            {/* Vertical Lamp Pole */}
            <mesh position={[0, 0.54, 0]} castShadow={true} raycast={() => null}>
              <cylinderGeometry args={[0.022, 0.032, 0.96, 10]} />
              <meshStandardMaterial color="#334155" metalness={0.75} roughness={0.35} />
            </mesh>
            {/* Curved / Cantilevered Luminaire Arm */}
            <mesh
              position={[0, 1.0, (lz as number) > 0 ? 0.14 : -0.14]}
              rotation={[Math.PI / 2, 0, 0]}
              castShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.015, 0.018, 0.3, 8]} />
              <meshStandardMaterial color="#334155" metalness={0.75} roughness={0.35} />
            </mesh>
            {/* LED Cobra-Head Streetlight Fixture */}
            <mesh
              position={[0, 0.99, (lz as number) > 0 ? 0.27 : -0.27]}
              castShadow={true}
              raycast={() => null}
            >
              <boxGeometry args={[0.1, 0.035, 0.16]} />
              <meshStandardMaterial
                color="#fef08a"
                emissive="#facc15"
                emissiveIntensity={0.95}
              />
            </mesh>
            {/* Traffic Signal Housing at Corners */}
            {Boolean(hasSignal) && (
              <group position={[(lx as number) < 0 ? -0.09 : 0.09, 0.68, 0]}>
                <mesh castShadow={true} raycast={() => null}>
                  <boxGeometry args={[0.07, 0.22, 0.07]} />
                  <meshStandardMaterial color="#0f172a" roughness={0.5} />
                </mesh>
                <mesh position={[0, 0.06, 0.038]} raycast={() => null}>
                  <sphereGeometry args={[0.02, 8, 8]} />
                  <meshBasicMaterial color="#ef4444" />
                </mesh>
                <mesh position={[0, 0, 0.038]} raycast={() => null}>
                  <sphereGeometry args={[0.02, 8, 8]} />
                  <meshBasicMaterial color="#f59e0b" />
                </mesh>
                <mesh position={[0, -0.06, 0.038]} raycast={() => null}>
                  <sphereGeometry args={[0.02, 8, 8]} />
                  <meshBasicMaterial color="#22c55e" />
                </mesh>
              </group>
            )}
          </group>
        ))}
      </group>

      {/* ================================================================= */}
      {/* 4. PROPORTIONAL 3D VEHICLES (SEDANS, SUVS, TAXIS & CITY BUS)      */}
      {/* ================================================================= */}
      <group ref={carsRef}>
        {carConfigs.map((cfg, idx) => {
          const isBus = cfg.kind === 'bus';
          const isSuv = cfg.kind === 'suv';
          const isTaxi = cfg.kind === 'taxi';
          const bodyLength = isBus ? 1.12 : isSuv ? 0.66 : 0.62;
          const bodyHeight = isBus ? 0.28 : isSuv ? 0.14 : 0.12;
          const bodyWidth = isBus ? 0.34 : 0.29;
          const wheelOffsets: Array<[number, number, number]> = isBus
            ? [
                [-0.36, 0.065, 0.165],
                [0.36, 0.065, 0.165],
                [-0.36, 0.065, -0.165],
                [0.36, 0.065, -0.165],
              ]
            : [
                [-0.19, 0.062, 0.145],
                [0.19, 0.062, 0.145],
                [-0.19, 0.062, -0.145],
                [0.19, 0.062, -0.145],
              ];

          return (
            <group key={`car-${idx}`}>
              {/* Sculpted Lower Vehicle Body & Bumpers */}
              <mesh
                position={[0, 0.06 + bodyHeight * 0.5, 0]}
                castShadow={true}
                receiveShadow={true}
                raycast={() => null}
              >
                <boxGeometry args={[bodyLength, bodyHeight, bodyWidth]} />
                <meshStandardMaterial
                  color={cfg.color}
                  roughness={0.28}
                  metalness={0.38}
                />
              </mesh>

              {/* Front & Rear Metallic Bumpers / Grille */}
              <mesh
                position={[0, 0.075, 0]}
                castShadow={true}
                raycast={() => null}
              >
                <boxGeometry args={[bodyLength + 0.03, 0.045, bodyWidth - 0.02]} />
                <meshStandardMaterial color="#1e293b" roughness={0.5} metalness={0.6} />
              </mesh>

              {/* Upper Passenger Cabin & Tinted Windows */}
              {isBus ? (
                /* City Transit Bus Upper Window Band & Roof */
                <group position={[0, 0.26, 0]}>
                  <mesh castShadow={true} receiveShadow={true} raycast={() => null}>
                    <boxGeometry args={[1.08, 0.14, 0.32]} />
                    <meshStandardMaterial color="#0f172a" roughness={0.15} metalness={0.75} />
                  </mesh>
                  <mesh position={[0, 0.08, 0]} castShadow={true} raycast={() => null}>
                    <boxGeometry args={[1.04, 0.03, 0.31]} />
                    <meshStandardMaterial color="#f8fafc" roughness={0.4} />
                  </mesh>
                </group>
              ) : (
                /* Sedan / SUV / Taxi Greenhouse Cabin + Tinted Windshield */
                <group position={[isSuv ? -0.03 : -0.02, 0.175, 0]}>
                  {/* Tinted Glass Cabin Block */}
                  <mesh castShadow={true} receiveShadow={true} raycast={() => null}>
                    <boxGeometry
                      args={[
                        isSuv ? 0.42 : 0.34,
                        isSuv ? 0.115 : 0.105,
                        bodyWidth - 0.035,
                      ]}
                    />
                    <meshStandardMaterial
                      color="#0f172a"
                      roughness={0.14}
                      metalness={0.8}
                    />
                  </mesh>
                  {/* Painted Metal Roof Panel */}
                  <mesh
                    position={[0, isSuv ? 0.058 : 0.052, 0]}
                    castShadow={true}
                    raycast={() => null}
                  >
                    <boxGeometry
                      args={[
                        isSuv ? 0.38 : 0.28,
                        0.018,
                        bodyWidth - 0.045,
                      ]}
                    />
                    <meshStandardMaterial
                      color={cfg.color}
                      roughness={0.28}
                      metalness={0.38}
                    />
                  </mesh>
                </group>
              )}

              {/* Illuminated Taxi Roof Beacon */}
              {isTaxi && (
                <mesh position={[-0.02, 0.255, 0]} castShadow={true} raycast={() => null}>
                  <boxGeometry args={[0.11, 0.038, 0.075]} />
                  <meshStandardMaterial
                    color="#fef08a"
                    emissive="#facc15"
                    emissiveIntensity={0.9}
                  />
                </mesh>
              )}

              {/* Glowing Front Headlights (+X forward direction) */}
              {[-0.095, 0.095].map((hz, hIdx) => (
                <mesh
                  key={`headlight-${hIdx}`}
                  position={[bodyLength * 0.5 + 0.008, 0.11, hz]}
                  raycast={() => null}
                >
                  <boxGeometry args={[0.018, 0.032, 0.052]} />
                  <meshBasicMaterial color="#fef08a" />
                </mesh>
              ))}

              {/* Glowing Red Rear Taillights (-X rear direction) */}
              {[-0.095, 0.095].map((tz, tIdx) => (
                <mesh
                  key={`taillight-${tIdx}`}
                  position={[-bodyLength * 0.5 - 0.008, 0.115, tz]}
                  raycast={() => null}
                >
                  <boxGeometry args={[0.018, 0.032, 0.058]} />
                  <meshBasicMaterial color="#ef4444" />
                </mesh>
              ))}

              {/* 4 Proportional Rubber Tires with Silver Alloy Rims */}
              {wheelOffsets.map(([wx, wy, wz], wIdx) => (
                <group
                  key={`wheel-${wIdx}`}
                  position={[wx, wy, wz]}
                  rotation={[Math.PI / 2, 0, 0]}
                >
                  <mesh castShadow={true} raycast={() => null}>
                    <cylinderGeometry args={[0.062, 0.062, 0.045, 14]} />
                    <meshStandardMaterial color="#090d16" roughness={0.88} />
                  </mesh>
                  <mesh position={[0, wz > 0 ? 0.024 : -0.024, 0]} raycast={() => null}>
                    <cylinderGeometry args={[0.036, 0.036, 0.006, 10]} />
                    <meshStandardMaterial color="#cbd5e1" metalness={0.8} roughness={0.25} />
                  </mesh>
                </group>
              ))}
            </group>
          );
        })}
      </group>

      {/* ================================================================= */}
      {/* 5. URBAN GARDENS, BOTANICAL PARKS, FOUNTAIN & REALISTIC 3D TREES  */}
      {/* ================================================================= */}
      <group position={[0, FLOOR_Y, 0]}>
        {/* West Botanical Park Lawn (x = -7.3, z = 0.3) */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[-7.3, 0.002, 0.3]}
          receiveShadow={true}
          raycast={() => null}
        >
          <planeGeometry args={[3.9, 8.2]} />
          <meshStandardMaterial color="#22c55e" roughness={0.92} />
        </mesh>

        {/* East Civic Garden Plaza Lawn (x = 7.3, z = 0.3) */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[7.3, 0.002, 0.3]}
          receiveShadow={true}
          raycast={() => null}
        >
          <planeGeometry args={[3.9, 8.2]} />
          <meshStandardMaterial color="#22c55e" roughness={0.92} />
        </mesh>

        {/* Circular Park Fountain & Reflecting Pond in West Park */}
        <group position={[-7.2, 0.02, 0.2]}>
          <mesh receiveShadow={true} castShadow={true} raycast={() => null}>
            <cylinderGeometry args={[0.85, 0.92, 0.12, 24]} />
            <meshStandardMaterial color="#cbd5e1" roughness={0.7} />
          </mesh>
          <mesh position={[0, 0.05, 0]} receiveShadow={true} raycast={() => null}>
            <cylinderGeometry args={[0.74, 0.74, 0.04, 24]} />
            <meshStandardMaterial color="#0284c7" roughness={0.15} metalness={0.3} />
          </mesh>
          <mesh position={[0, 0.18, 0]} castShadow={true} raycast={() => null}>
            <cylinderGeometry args={[0.12, 0.18, 0.28, 16]} />
            <meshStandardMaterial color="#94a3b8" roughness={0.5} />
          </mesh>
        </group>

        {/* Circular Rose Garden Pavilion in East Park */}
        <group position={[7.2, 0.02, 0.2]}>
          <mesh receiveShadow={true} castShadow={true} raycast={() => null}>
            <cylinderGeometry args={[0.82, 0.88, 0.08, 24]} />
            <meshStandardMaterial color="#e2e8f0" roughness={0.8} />
          </mesh>
          <mesh position={[0, 0.06, 0]} castShadow={true} receiveShadow={true} raycast={() => null}>
            <cylinderGeometry args={[0.55, 0.6, 0.06, 20]} />
            <meshStandardMaterial color="#16a34a" roughness={0.85} />
          </mesh>
          <mesh position={[0, 0.12, 0]} castShadow={true} raycast={() => null}>
            <sphereGeometry args={[0.22, 12, 12]} />
            <meshStandardMaterial color="#f43f5e" roughness={0.7} />
          </mesh>
        </group>

        {/* Realistic Multi-Branched Deciduous & Layered Conifer Trees with Cast Shadows */}
        {parkTrees.map((tree, idx) => (
          <group
            key={`park-tree-${idx}`}
            position={[tree.x, 0, tree.z]}
            scale={[tree.scale, tree.scale, tree.scale]}
            rotation={[0, (idx * 1.7) % (Math.PI * 2), 0]}
          >
            {/* Stone Tree-Pit Curb Planter & Soil Ring */}
            <mesh
              position={[0, 0.022, 0]}
              castShadow={true}
              receiveShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.24, 0.27, 0.044, 14]} />
              <meshStandardMaterial
                color={tree.hasPlanter ? '#94a3b8' : '#57534e'}
                roughness={0.88}
              />
            </mesh>
            <mesh
              position={[0, 0.046, 0]}
              receiveShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.2, 0.2, 0.01, 12]} />
              <meshStandardMaterial color="#422006" roughness={0.95} />
            </mesh>

            {/* Flared Root Base & Tapered Wooden Bark Trunk */}
            <mesh
              position={[0, 0.14, 0]}
              castShadow={true}
              receiveShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.072, 0.115, 0.24, 10]} />
              <meshStandardMaterial color="#5c4033" roughness={0.92} />
            </mesh>
            <mesh
              position={[0, 0.36, 0]}
              castShadow={true}
              receiveShadow={true}
              raycast={() => null}
            >
              <cylinderGeometry args={[0.052, 0.074, 0.32, 10]} />
              <meshStandardMaterial color="#5c4033" roughness={0.92} />
            </mesh>

            {tree.pine ? (
              /* Realistic 4-Tier Layered Conifer / Spruce Pine with Natural Taper */
              <>
                <mesh
                  position={[0, 0.48, 0]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <coneGeometry args={[0.42, 0.42, 12]} />
                  <meshStandardMaterial color="#14532d" roughness={0.86} />
                </mesh>
                <mesh
                  position={[0, 0.72, 0]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <coneGeometry args={[0.34, 0.38, 12]} />
                  <meshStandardMaterial color="#166534" roughness={0.85} />
                </mesh>
                <mesh
                  position={[0, 0.94, 0]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <coneGeometry args={[0.25, 0.34, 12]} />
                  <meshStandardMaterial color="#15803d" roughness={0.84} />
                </mesh>
                <mesh
                  position={[0, 1.14, 0]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <coneGeometry args={[0.15, 0.28, 10]} />
                  <meshStandardMaterial color="#16a34a" roughness={0.82} />
                </mesh>
              </>
            ) : (
              /* Realistic Multi-Branched Deciduous Shade Tree with Organic Faceted Foliage Clusters */
              <>
                {/* 3 Angled Primary Wooden Limbs Forking Outward from Trunk */}
                <mesh
                  position={[0.09, 0.52, 0.06]}
                  rotation={[0.25, 0, -0.48]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <cylinderGeometry args={[0.028, 0.044, 0.26, 8]} />
                  <meshStandardMaterial color="#5c4033" roughness={0.9} />
                </mesh>
                <mesh
                  position={[-0.09, 0.5, 0.05]}
                  rotation={[0.22, 0, 0.46]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <cylinderGeometry args={[0.026, 0.042, 0.25, 8]} />
                  <meshStandardMaterial color="#5c4033" roughness={0.9} />
                </mesh>
                <mesh
                  position={[0, 0.51, -0.09]}
                  rotation={[-0.45, 0, 0]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <cylinderGeometry args={[0.026, 0.04, 0.24, 8]} />
                  <meshStandardMaterial color="#5c4033" roughness={0.9} />
                </mesh>

                {/* Multi-Clustered Organic Canopy (6 overlapping faceted leaf boughs) */}
                <mesh
                  position={[0, 0.82, 0]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <dodecahedronGeometry args={[0.32, 1]} />
                  <meshStandardMaterial color="#16a34a" roughness={0.82} />
                </mesh>
                <mesh
                  position={[0.21, 0.7, 0.14]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <dodecahedronGeometry args={[0.25, 1]} />
                  <meshStandardMaterial color="#22c55e" roughness={0.82} />
                </mesh>
                <mesh
                  position={[-0.22, 0.68, 0.12]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <dodecahedronGeometry args={[0.24, 1]} />
                  <meshStandardMaterial color="#15803d" roughness={0.84} />
                </mesh>
                <mesh
                  position={[0.14, 0.66, -0.19]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <dodecahedronGeometry args={[0.24, 1]} />
                  <meshStandardMaterial color="#166534" roughness={0.85} />
                </mesh>
                <mesh
                  position={[-0.15, 0.67, -0.18]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <dodecahedronGeometry args={[0.23, 1]} />
                  <meshStandardMaterial color="#16a34a" roughness={0.82} />
                </mesh>
                <mesh
                  position={[0.04, 0.98, 0.03]}
                  castShadow={true}
                  receiveShadow={true}
                  raycast={() => null}
                >
                  <dodecahedronGeometry args={[0.22, 1]} />
                  <meshStandardMaterial color="#22c55e" roughness={0.8} />
                </mesh>
              </>
            )}
          </group>
        ))}
      </group>

      {/* ================================================================= */}
      {/* 6. SURROUNDING OUTER SKYLINE BUILDINGS (WITH REAL CAST SHADOWS)   */}
      {/* ================================================================= */}
      <group position={[0, FLOOR_Y, 0]}>
        {outerBuildings.map((b, idx) => (
          <group key={`outer-bldg-${idx}`} position={[b.x, b.h * 0.5, b.z]}>
            <mesh castShadow={true} receiveShadow={true} raycast={() => null}>
              <boxGeometry args={[b.w, b.h, b.d]} />
              <meshStandardMaterial color={b.color} roughness={0.75} metalness={0.18} />
              <Edges scale={1.0} threshold={15} color="#0f172a" />
            </mesh>
            {/* Horizontal Illuminated Glass Curtain Bands */}
            {Array.from({ length: Math.floor(b.h * 1.2) }).map((_, fIdx) => {
              const fy = -b.h * 0.4 + fIdx * 0.72;
              if (fy > b.h * 0.42) return null;
              return (
                <mesh
                  key={`band-${fIdx}`}
                  position={[0, fy, 0]}
                  raycast={() => null}
                >
                  <boxGeometry args={[b.w + 0.03, 0.14, b.d + 0.03]} />
                  <meshStandardMaterial
                    color={b.accent}
                    emissive={b.accent}
                    emissiveIntensity={0.18}
                    roughness={0.25}
                    metalness={0.6}
                  />
                </mesh>
              );
            })}
            {/* Rooftop Mechanical Penthouse */}
            <mesh
              position={[0, b.h * 0.5 + 0.22, 0]}
              castShadow={true}
              receiveShadow={true}
              raycast={() => null}
            >
              <boxGeometry args={[b.w * 0.55, 0.44, b.d * 0.55]} />
              <meshStandardMaterial color="#475569" roughness={0.8} />
              <Edges scale={1.0} threshold={15} color="#1e293b" />
            </mesh>
          </group>
        ))}
      </group>
    </group>
  );
}

/**
 * Urban Cityscape Stage with Asymmetric Neighboring Buildings, Irregular 3D Balconies with People,
 * 7x5 Central Building Zone with Limited Buildable Concrete Pads & Restricted Courtyard Gardens,
 * and 7x2 Foreground Staging Area (x: -3..3, z: 3..4).
 */
interface DualShadowStageProps {
  windowCoordinates: Array<[number, number]>;
  allowedFloorSet: Set<string>;
  blockedWindowSet: Set<string>;
  angryBalconySet: Set<string>;
  vipBalconySet: Set<string>;
  shadeSeekerSet: Set<string>;
  lightTunnelBalconySet?: Set<string>;
  previewHitMap?: Map<string, 'danger' | 'cool'>;
  maxHeight: number;
  isExceedingCapPreview: boolean;
  showSunRays: boolean;
  sunPosition: [number, number, number];
  wallStencils: StencilElement[];
  floorStencils: StencilElement[];
  spacing: number;
  hasSelectedBlock: boolean;
  occupiedGroundSet: Set<string>;
  hoveredColumn: HoveredColumnTarget | null;
  isCandidateValidCantilever: boolean;
  onHoverColumn: (col: HoveredColumnTarget | null) => void;
  onClickFloorCell: (targetX: number, targetZ: number) => void;
}

function DualShadowStage({
  windowCoordinates,
  allowedFloorSet,
  blockedWindowSet,
  angryBalconySet,
  vipBalconySet,
  shadeSeekerSet,
  lightTunnelBalconySet,
  previewHitMap,
  maxHeight,
  isExceedingCapPreview,
  showSunRays,
  sunPosition,
  spacing,
  hasSelectedBlock,
  occupiedGroundSet,
  hoveredColumn,
  isCandidateValidCantilever,
  onHoverColumn,
  onClickFloorCell,
}: DualShadowStageProps) {
  const zoningCapY = FLOOR_Y + maxHeight * spacing * BLOCK_HEIGHT_SCALE;
  const sunRayVectors = useMemo(() => {
    if (!showSunRays) return [];
    const sunDir = new THREE.Vector3(
      sunPosition[0],
      sunPosition[1],
      sunPosition[2]
    ).normalize();
    const upAxis = new THREE.Vector3(0, 1, 0);
    const quat = new THREE.Quaternion().setFromUnitVectors(upAxis, sunDir);
    const euler = new THREE.Euler().setFromQuaternion(quat);
    const rayLength = 6.4;

    return windowCoordinates.map(([wx, wy]) => {
      const key = `${wx}-${wy}`;
      const [offX, offY, offZ] = getBalconyOffset(wx, wy);
      const bx = (wx + offX) * spacing;
      const by =
        FLOOR_Y +
        (BALCONY_BASE_BLOCK_Y + (wy + offY) * BUILDING_FLOOR_BLOCK_RATIO) *
          spacing;
      const bz = BALCONY_Z + offZ * spacing;

      const midX = bx + sunDir.x * (rayLength * 0.5);
      const midY = by + sunDir.y * (rayLength * 0.5);
      const midZ = bz + sunDir.z * (rayLength * 0.5);

      const role: BalconyRole = vipBalconySet.has(key)
        ? 'vip'
        : shadeSeekerSet.has(key)
        ? 'shade-seeker'
        : 'regular';
      const isShaded = blockedWindowSet.has(key);
      const isAngry = angryBalconySet.has(key);

      return {
        key,
        pos: [midX, midY, midZ] as [number, number, number],
        rot: [euler.x, euler.y, euler.z] as [number, number, number],
        length: rayLength,
        role,
        isShaded,
        isAngry,
      };
    });
  }, [
    showSunRays,
    sunPosition,
    windowCoordinates,
    spacing,
    vipBalconySet,
    shadeSeekerSet,
    blockedWindowSet,
    angryBalconySet,
  ]);
  return (
    <group>
      {/* Expansive Urban Ground Receiver Plane */}
      <mesh
        rotation={[-Math.PI / 2, 0, 0]}
        position={[0, FLOOR_Y - 0.04, 0]}
        receiveShadow={true}
        castShadow={false}
        raycast={() => null}
      >
        <planeGeometry args={[64, 64]} />
        <meshStandardMaterial color="#cbd5e1" roughness={0.94} metalness={0.02} />
      </mesh>

      {/* ===================================================================== */}
      {/* 1. TALL ASYMMETRIC NEIGHBORING BUILDINGS (Dark Slate) + BALCONIES     */}
      {/* ===================================================================== */}
      <group>
        {/* West Residential High-Rise Tower (Covers X = -3, -2, -1; 7 full building stories tall) */}
        <mesh
          position={[-2.02 * spacing, FLOOR_Y + 3.9, WALL_Z - 0.75]}
          receiveShadow={true}
          castShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[3.24 * spacing, 7.8, 1.5]} />
          <meshStandardMaterial color="#334155" roughness={0.86} metalness={0.08} />
          <Edges scale={1.0} threshold={15} color="#0f172a" />
        </mesh>

        {/* West Tower Upper Penthouse Crown */}
        <mesh
          position={[-2.02 * spacing, FLOOR_Y + 8.05, WALL_Z - 0.75]}
          receiveShadow={true}
          castShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[2.45 * spacing, 0.5, 1.15]} />
          <meshStandardMaterial color="#1e293b" roughness={0.8} metalness={0.15} />
          <Edges scale={1.0} threshold={15} color="#0f172a" />
        </mesh>

        {/* Central Stepped Loft High-Rise (Covers X = 0) */}
        <mesh
          position={[0, FLOOR_Y + 3.55, WALL_Z - 0.78]}
          receiveShadow={true}
          castShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[1.14 * spacing, 7.1, 1.56]} />
          <meshStandardMaterial color="#273244" roughness={0.88} metalness={0.06} />
          <Edges scale={1.0} threshold={15} color="#0f172a" />
        </mesh>

        {/* Central Tower Crown */}
        <mesh
          position={[0, FLOOR_Y + 7.32, WALL_Z - 0.78]}
          receiveShadow={true}
          castShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[0.85 * spacing, 0.44, 1.2]} />
          <meshStandardMaterial color="#1e293b" roughness={0.8} metalness={0.15} />
          <Edges scale={1.0} threshold={15} color="#0f172a" />
        </mesh>

        {/* East Terrace High-Rise Tower (Covers X = 1, 2, 3) */}
        <mesh
          position={[2.02 * spacing, FLOOR_Y + 3.75, WALL_Z - 0.75]}
          receiveShadow={true}
          castShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[3.24 * spacing, 7.5, 1.5]} />
          <meshStandardMaterial color="#334155" roughness={0.86} metalness={0.08} />
          <Edges scale={1.0} threshold={15} color="#0f172a" />
        </mesh>

        {/* East Tower Upper Penthouse Crown */}
        <mesh
          position={[2.02 * spacing, FLOOR_Y + 7.75, WALL_Z - 0.75]}
          receiveShadow={true}
          castShadow={true}
          raycast={() => null}
        >
          <boxGeometry args={[2.45 * spacing, 0.5, 1.15]} />
          <meshStandardMaterial color="#1e293b" roughness={0.8} metalness={0.15} />
          <Edges scale={1.0} threshold={15} color="#0f172a" />
        </mesh>

        {/* Upper-Story Architectural Glass Clerestory Bands Above Floor 4 Balconies */}
        {[5.85, 6.55, 7.25].map((offsetY, bIdx) => (
          <React.Fragment key={`upper-band-${bIdx}`}>
            <mesh
              position={[-2.02 * spacing, FLOOR_Y + offsetY, WALL_Z + 0.008]}
              raycast={() => null}
            >
              <planeGeometry args={[2.85 * spacing, 0.2]} />
              <meshStandardMaterial
                color="#38bdf8"
                emissive="#0284c7"
                emissiveIntensity={0.28}
                roughness={0.2}
                metalness={0.7}
              />
            </mesh>
            {offsetY < 7.0 && (
              <mesh
                position={[2.02 * spacing, FLOOR_Y + offsetY - 0.12, WALL_Z + 0.008]}
                raycast={() => null}
              >
                <planeGeometry args={[2.85 * spacing, 0.2]} />
                <meshStandardMaterial
                  color="#38bdf8"
                  emissive="#0284c7"
                  emissiveIntensity={0.28}
                  roughness={0.2}
                  metalness={0.7}
                />
              </mesh>
            )}
          </React.Fragment>
        ))}

        {/* Irregularly Arranged 3D Balconies with Multiple Standing Residents */}
        {windowCoordinates.map(([wx, wy]) => {
          const key = `${wx}-${wy}`;
          const isShaded = blockedWindowSet.has(key);
          const isAngry = angryBalconySet.has(key);
          const role: BalconyRole = vipBalconySet.has(key)
            ? 'vip'
            : shadeSeekerSet.has(key)
            ? 'shade-seeker'
            : 'regular';
          return (
            <BalconyWithPerson
              key={`neighbor-balcony-${key}`}
              wx={wx}
              wy={wy}
              role={role}
              isShaded={isShaded}
              isAngry={isAngry}
              hasLightTunnel={Boolean(lightTunnelBalconySet?.has(key))}
              isPreviewHit={previewHitMap?.get(key) ?? null}
              spacing={spacing}
            />
          );
        })}

        {/* Batch 1: Zoning Height Cap Architectural Laser Perimeter Plane */}
        <group position={[0, zoningCapY, 0]}>
          {/* Translucent Sky-Cap Boundary Rim */}
          <mesh castShadow={false} receiveShadow={false} raycast={() => null}>
            <boxGeometry args={[7.12 * spacing, 0.018, 5.12 * spacing]} />
            <meshBasicMaterial
              color={isExceedingCapPreview ? '#ef4444' : '#38bdf8'}
              transparent
              opacity={isExceedingCapPreview ? 0.18 : 0.06}
              depthWrite={false}
            />
            <Edges
              scale={1.0}
              threshold={15}
              color={isExceedingCapPreview ? '#f87171' : '#38bdf8'}
            />
          </mesh>
          {/* 4 Corner Height-Limit Surveying Beacons */}
          {[
            [-3.56 * spacing, -2.56 * spacing],
            [3.56 * spacing, -2.56 * spacing],
            [-3.56 * spacing, 2.56 * spacing],
            [3.56 * spacing, 2.56 * spacing],
          ].map(([px, pz], idx) => (
            <mesh
              key={`zoning-post-${idx}`}
              position={[px, -(zoningCapY - FLOOR_Y) * 0.5, pz]}
              castShadow={false}
              receiveShadow={false}
              raycast={() => null}
            >
              <cylinderGeometry
                args={[0.014, 0.014, Math.max(0.2, zoningCapY - FLOOR_Y), 6]}
              />
              <meshBasicMaterial
                color={isExceedingCapPreview ? '#f87171' : '#38bdf8'}
                transparent
                opacity={0.32}
                depthWrite={false}
              />
            </mesh>
          ))}
        </group>

        {/* Batch 1: Toggleable 40-Degree Volumetric Sun-Ray Corridors to Every Balcony */}
        {showSunRays &&
          sunRayVectors.map((ray) => {
            const rayColor = ray.isAngry
              ? ray.role === 'shade-seeker'
                ? '#f97316'
                : '#ef4444'
              : ray.role === 'shade-seeker'
              ? '#22d3ee'
              : ray.role === 'vip'
              ? '#fbbf24'
              : '#fde047';
            const rayOpacity = ray.isAngry
              ? 0.28
              : ray.role === 'vip' || ray.role === 'shade-seeker'
              ? 0.2
              : 0.11;
            return (
              <mesh
                key={`sun-ray-${ray.key}`}
                position={ray.pos}
                rotation={ray.rot}
                castShadow={false}
                receiveShadow={false}
                raycast={() => null}
              >
                <cylinderGeometry args={[0.045, 0.13, ray.length, 8, 1, true]} />
                <meshBasicMaterial
                  color={rayColor}
                  transparent
                  opacity={rayOpacity}
                  side={THREE.DoubleSide}
                  depthWrite={false}
                />
              </mesh>
            );
          })}

        {/* Prominent Shadow Overlay Receiver Plane across the Full Height of the Neighboring Building Facades */}
        <mesh
          position={[0, FLOOR_Y + 3.9, WALL_Z + 0.015]}
          receiveShadow={true}
          castShadow={false}
          raycast={() => null}
        >
          <planeGeometry args={[7.8 * spacing, 7.8]} />
          <shadowMaterial color="#020617" transparent opacity={0.82} />
        </mesh>
      </group>

      {/* ===================================================================== */}
      {/* 2. CENTRAL BUILDING ZONE (Limited Buildable Pads vs Courtyard Gardens)*/}
      {/* ===================================================================== */}
      <group position={[0, FLOOR_Y, 0]}>
        {/* Central Building Zone Base Sub-Slab */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[0, 0, 0]}
          receiveShadow={true}
          castShadow={false}
          raycast={() => null}
        >
          <planeGeometry args={[7.45 * spacing, 5.45 * spacing]} />
          <meshStandardMaterial color="#94a3b8" roughness={0.9} metalness={0.04} />
        </mesh>

        {/* 7x5 Central Building Zone Cells: Buildable Concrete Pads vs Restricted Courtyard Gardens */}
        {GRID_COORDS.map((x) =>
          GRID_Z_COORDS.map((z) => {
            const isAllowedPad =
              allowedFloorSet.size === 0 || allowedFloorSet.has(`${x},${z}`);
            const isHoveredCell =
              hoveredColumn !== null &&
              hoveredColumn[0] === x &&
              hoveredColumn[1] === z;

            if (!isAllowedPad) {
              return (
                <CourtyardGardenCell
                  key={`garden-cell-${x}-${z}`}
                  x={x}
                  z={z}
                  spacing={spacing}
                  isHoveredInvalid={
                    isHoveredCell &&
                    hasSelectedBlock &&
                    !isCandidateValidCantilever
                  }
                  isHoveredValidCantilever={
                    isHoveredCell &&
                    hasSelectedBlock &&
                    isCandidateValidCantilever
                  }
                  hasSelectedBlock={hasSelectedBlock}
                  onHover={onHoverColumn}
                  onClickFloorCell={onClickFloorCell}
                />
              );
            }

            const isOccupiedGround = occupiedGroundSet.has(`${x},${z}`);
            const isAvailableSlot = !isOccupiedGround;

            return (
              <group
                key={`floor-cell-${x}-${z}`}
                position={[x * spacing, 0.006, z * spacing]}
                scale={[spacing, 1, spacing]}
              >
                {/* Raised Reinforced Concrete Foundation Pad — Available slots are highlighted in a distinct vibrant color */}
                <mesh
                  rotation={[-Math.PI / 2, 0, 0]}
                  geometry={SHARED_CELL_GUIDE_GEO}
                  castShadow={false}
                  receiveShadow={true}
                  onClick={(e) => {
                    if (!hasSelectedBlock || e.delta > 10) return;
                    e.stopPropagation();
                    onClickFloorCell(x, z);
                  }}
                  onPointerOver={(e) => {
                    if (!hasSelectedBlock) return;
                    e.stopPropagation();
                    onHoverColumn([x, z]);
                  }}
                  onPointerOut={(e) => {
                    if (!hasSelectedBlock) return;
                    e.stopPropagation();
                    onHoverColumn(null);
                  }}
                >
                  <meshBasicMaterial
                    color={
                      isHoveredCell
                        ? '#38bdf8'
                        : isAvailableSlot
                        ? hasSelectedBlock
                          ? '#10b981'
                          : '#fde047'
                        : hasSelectedBlock
                        ? '#93c5fd'
                        : '#cbd5e1'
                    }
                    transparent
                    opacity={
                      isHoveredCell && hasSelectedBlock
                        ? 0.85
                        : isAvailableSlot
                        ? hasSelectedBlock
                          ? 0.72
                          : 0.78
                        : hasSelectedBlock
                        ? 0.42
                        : 0.55
                    }
                    depthWrite={false}
                  />
                </mesh>

                {/* Distinct Outer Border for Available Buildable Slots */}
                <lineSegments
                  geometry={SHARED_CELL_GUIDE_EDGES}
                  rotation={[-Math.PI / 2, 0, 0]}
                  raycast={() => null}
                >
                  <lineBasicMaterial
                    color={
                      isHoveredCell && hasSelectedBlock
                        ? '#0284c7'
                        : isAvailableSlot
                        ? hasSelectedBlock
                          ? '#047857'
                          : '#d97706'
                        : hasSelectedBlock
                        ? '#0369a1'
                        : '#475569'
                    }
                    transparent
                    opacity={1.0}
                  />
                </lineSegments>

                {/* Inner Target Frame Indicator on Available Slots */}
                {isAvailableSlot && (
                  <lineSegments
                    geometry={SHARED_CELL_GUIDE_EDGES}
                    rotation={[-Math.PI / 2, 0, 0]}
                    position={[0, 0.002, 0]}
                    scale={[0.72, 0.72, 1]}
                    raycast={() => null}
                  >
                    <lineBasicMaterial
                      color={
                        isHoveredCell
                          ? '#0369a1'
                          : hasSelectedBlock
                          ? '#065f46'
                          : '#b45309'
                      }
                      transparent
                      opacity={0.85}
                    />
                  </lineSegments>
                )}
              </group>
            );
          })
        )}

        {/* =================================================================== */}
        {/* 3. FOREGROUND STAGING AREA (Unplaced Skyscraper Modules, z: 3..4)   */}
        {/* =================================================================== */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[0, 0.002, 3.5 * spacing]}
          receiveShadow={true}
          castShadow={false}
          raycast={() => null}
        >
          <planeGeometry args={[7.45 * spacing, 2.35 * spacing]} />
          <meshStandardMaterial color="#94a3b8" roughness={0.9} metalness={0.08} />
        </mesh>

        {/* Staging Area Safety Border Trim */}
        <mesh
          position={[0, 0.01, 3.5 * spacing]}
          castShadow={false}
          receiveShadow={false}
          raycast={() => null}
        >
          <boxGeometry args={[7.48 * spacing, 0.02, 2.37 * spacing]} />
          <meshBasicMaterial color="#eab308" wireframe />
        </mesh>

        {/* Interactive Staging Area Cells (x: -3..3, z: 3..4) */}
        {GRID_COORDS.map((x) =>
          STAGING_Z_COORDS.map((z) => {
            const isHoveredCell =
              hoveredColumn !== null &&
              hoveredColumn[0] === x &&
              hoveredColumn[1] === z;
            return (
              <group
                key={`staging-cell-${x}-${z}`}
                position={[x * spacing, 0.008, z * spacing]}
                scale={[spacing, 1, spacing]}
              >
                <mesh
                  rotation={[-Math.PI / 2, 0, 0]}
                  geometry={SHARED_CELL_GUIDE_GEO}
                  castShadow={false}
                  receiveShadow={false}
                  onClick={(e) => {
                    if (!hasSelectedBlock || e.delta > 10) return;
                    e.stopPropagation();
                    onClickFloorCell(x, z);
                  }}
                  onPointerOver={(e) => {
                    if (!hasSelectedBlock) return;
                    e.stopPropagation();
                    onHoverColumn([x, z]);
                  }}
                  onPointerOut={(e) => {
                    if (!hasSelectedBlock) return;
                    e.stopPropagation();
                    onHoverColumn(null);
                  }}
                >
                  <meshBasicMaterial
                    color={isHoveredCell ? '#fde047' : '#94a3b8'}
                    transparent
                    opacity={isHoveredCell && hasSelectedBlock ? 0.34 : 0.01}
                    depthWrite={false}
                  />
                </mesh>
                <lineSegments
                  geometry={SHARED_CELL_GUIDE_EDGES}
                  rotation={[-Math.PI / 2, 0, 0]}
                  raycast={() => null}
                >
                  <lineBasicMaterial
                    color={
                      isHoveredCell && hasSelectedBlock ? '#eab308' : '#475569'
                    }
                    transparent
                    opacity={isHoveredCell && hasSelectedBlock ? 0.95 : 0.65}
                  />
                </lineSegments>
              </group>
            );
          })
        )}

        {/* Prominent Real-Time Shadow Receiver Plane Across the Entire City Ground, Roads, Parks & Plazas */}
        <mesh
          rotation={[-Math.PI / 2, 0, 0]}
          position={[0, 0.019, 0]}
          receiveShadow={true}
          castShadow={false}
          raycast={() => null}
        >
          <planeGeometry args={[60, 60]} />
          <shadowMaterial color="#020617" transparent opacity={0.78} />
        </mesh>
      </group>
    </group>
  );
}

/**
 * Smoothly updates scene sky background & horizon fog to match active Solar Shift preset
 */
function DynamicAtmosphere({ skyColor, fogColor }: { skyColor: string; fogColor: string }) {
  const { scene } = useThree();
  useEffect(() => {
    scene.background = new THREE.Color(skyColor);
    scene.fog = new THREE.FogExp2(fogColor, 0.0045);
  }, [scene, skyColor, fogColor]);
  return null;
}

/**
 * Batch 2: 3D Holographic Blueprint Hint Ghost at the recommended architectural target coordinates
 */
function BlueprintHintGhost({
  hint,
  spacing,
}: {
  hint: BlueprintHint;
  spacing: number;
}) {
  const beaconRef = useRef<THREE.Mesh>(null);
  const pulseMatRef = useRef<THREE.MeshBasicMaterial>(null);

  const worldCenter = useMemo(
    () => getPieceWorldCenter(hint.targetPos, hint.targetDims, spacing),
    [hint.targetPos, hint.targetDims, spacing]
  );

  useFrame((state) => {
    const t = state.clock.elapsedTime;
    if (beaconRef.current) {
      beaconRef.current.rotation.y = t * 2.1;
      beaconRef.current.position.y =
        hint.targetDims[1] * spacing * BLOCK_HEIGHT_SCALE * 0.5 +
        0.26 +
        Math.sin(t * 3.4) * 0.05;
    }
    if (pulseMatRef.current) {
      pulseMatRef.current.opacity = 0.22 + Math.sin(t * 3.6) * 0.08;
    }
  });

  const ghostColor = hint.isBlankBlock
    ? '#fde047'
    : hint.actionType === 'cool-shade-seeker'
    ? '#22d3ee'
    : hint.actionType === 'fix-vip'
    ? '#fbbf24'
    : '#38bdf8';

  return (
    <group position={worldCenter} raycast={() => null}>
      <mesh
        scale={[
          hint.targetDims[0] * spacing * 0.98,
          hint.targetDims[1] * spacing * BLOCK_HEIGHT_SCALE * 0.98,
          hint.targetDims[2] * spacing * 0.98,
        ]}
        castShadow={false}
        receiveShadow={false}
        raycast={() => null}
      >
        <boxGeometry args={[1, 1, 1]} />
        <meshBasicMaterial
          ref={pulseMatRef}
          color={ghostColor}
          transparent
          opacity={hint.isBlankBlock ? 0.14 : 0.24}
          depthWrite={false}
        />
        <Edges
          scale={1.01}
          threshold={15}
          color={hint.isBlankBlock ? '#eab308' : '#ffffff'}
        />
      </mesh>
      <mesh
        ref={beaconRef}
        position={[0, hint.targetDims[1] * spacing * BLOCK_HEIGHT_SCALE * 0.5 + 0.26, 0]}
        castShadow={false}
        receiveShadow={false}
        raycast={() => null}
      >
        <octahedronGeometry args={[0.11, 0]} />
        <meshStandardMaterial
          color={ghostColor}
          emissive={ghostColor}
          emissiveIntensity={0.85}
          roughness={0.2}
          metalness={0.4}
        />
      </mesh>
    </group>
  );
}

export interface HoverShadowFeedback {
  kind: 'danger' | 'cool' | 'blank' | 'safe';
  message: string;
}

export interface CubeClusterSceneProps {
  pieces: WallPiece[];
  blocks: BlockState[];
  windowCoordinates: Array<[number, number]>;
  allowedFloorSet: Set<string>;
  blockedWindowSet: Set<string>;
  angryBalconySet: Set<string>;
  vipBalconySet: Set<string>;
  shadeSeekerSet: Set<string>;
  lightTunnelBalconies?: Array<[number, number]>;
  lightTunnelPipeKeys?: Set<string>;
  maxHeight: number;
  showSunRays: boolean;
  sunPreset: SunPreset;
  sunPosition: [number, number, number];
  activeHint: BlueprintHint | null;
  lastCraneTransfer: CraneTransferOp | null;
  selectedPieceId: string | null;
  wallStencils: StencilElement[];
  floorStencils: StencilElement[];
  spacing: number;
  themeId: GlassThemeId;
  craneSpeedMode?: CraneSpeedMode;
  dragPlaneMode: 'XY' | 'XZ';
  activeCameraPreset: CameraPresetId | null;
  onUserOrbitStart: () => void;
  onSelectPiece: (id: string | null) => void;
  onNudgePiece: (id: string, delta: [number, number, number]) => void;
  onMovePieceTo: (id: string, newPos: [number, number, number]) => void;
  onMoveSelectedWithGravity: (
    targetX: number,
    targetZ: number,
    preferLeftX?: boolean,
    preferBackZ?: boolean
  ) => boolean;
  onCraneTransferComplete?: () => void;
  onCraneRetractComplete?: (pieceId: string) => void;
  onHoverShadowFeedback?: (feedback: HoverShadowFeedback | null) => void;
}

export const CubeClusterScene: React.FC<CubeClusterSceneProps> = ({
  pieces,
  blocks,
  windowCoordinates,
  allowedFloorSet,
  blockedWindowSet,
  angryBalconySet,
  vipBalconySet,
  shadeSeekerSet,
  lightTunnelBalconies,
  lightTunnelPipeKeys,
  maxHeight,
  showSunRays,
  sunPreset,
  sunPosition,
  activeHint,
  lastCraneTransfer,
  selectedPieceId,
  wallStencils,
  floorStencils,
  spacing,
  themeId,
  craneSpeedMode = 'brisk',
  activeCameraPreset,
  onUserOrbitStart,
  onSelectPiece,
  onMoveSelectedWithGravity,
  onCraneTransferComplete,
  onCraneRetractComplete,
  onHoverShadowFeedback,
}) => {
  const controlsRef = useRef<OrbitControlsImpl | null>(null);
  const [hoveredPieceId, setHoveredPieceId] = useState<string | null>(null);
  const [hoveredColumn, setHoveredColumn] = useState<HoveredColumnTarget | null>(null);
  const [releasedTransferOpId, setReleasedTransferOpId] = useState<number | null>(null);
  const [landingFx, setLandingFx] = useState<LandingFxData | null>(null);
  const latestOpIdRef = useRef<number | null>(null);
  const craneSpeedRef = useRef<CraneSpeedMode>(craneSpeedMode);
  craneSpeedRef.current = craneSpeedMode;

  const theme = GLASS_THEMES[themeId] ?? GLASS_THEMES.cyan;
  const selectedPiece = useMemo(
    () => pieces.find((p) => p.id === selectedPieceId) ?? null,
    [pieces, selectedPieceId]
  );

  // Compute which Central Building Zone foundation cells (y = 0) are currently occupied by blocks
  const occupiedGroundSet = useMemo(() => {
    const set = new Set<string>();
    for (const b of blocks) {
      if (b.visible && b.y === 0 && b.z >= GRID_Z_MIN && b.z <= GRID_Z_MAX) {
        set.add(`${b.x},${b.z}`);
      }
    }
    return set;
  }, [blocks]);

  // Track the crane hook's resting world coordinates between moves
  const prevHookRef = useRef<{ x: number; z: number }>({
    x: 0,
    z: 1.5,
  });

  // Compute the active transfer centers if a crane move was triggered
  const activeTransferCenters = useMemo(() => {
    if (!lastCraneTransfer) return null;
    const fromCenter = getPieceWorldCenter(
      lastCraneTransfer.fromPos,
      lastCraneTransfer.dims,
      spacing
    );
    const toCenter = getPieceWorldCenter(
      lastCraneTransfer.toPos,
      lastCraneTransfer.dims,
      spacing
    );
    return {
      opId: lastCraneTransfer.seq,
      pieceId: lastCraneTransfer.pieceId,
      dims: lastCraneTransfer.dims,
      fromCenter,
      toCenter,
    };
  }, [lastCraneTransfer, spacing]);

  latestOpIdRef.current = activeTransferCenters?.opId ?? null;

  // Single Unified Spring Controller driving BOTH the Tower Crane and the active moving block
  const [craneSpring, craneApi] = useSpring(
    () => {
      const startX = prevHookRef.current.x;
      const startZ = prevHookRef.current.z;
      const initialBlockPos: [number, number, number] = activeTransferCenters
        ? activeTransferCenters.fromCenter
        : [0, 0, 0];

      return {
        from: {
          hookX: startX,
          hookZ: startZ,
          hookY: CRANE_REST_Y,
          blockPos: initialBlockPos,
        },
        to: async (next) => {
          if (!activeTransferCenters) return;
          const { opId, fromCenter, toCenter, dims } = activeTransferCenters;
          const halfH = dims[1] * spacing * BLOCK_HEIGHT_SCALE * 0.5;
          const mode = craneSpeedRef.current;
          const liftClearance = mode === 'express' ? 0.95 : mode === 'brisk' ? 1.3 : 1.75;
          const liftY = Math.max(fromCenter[1], toCenter[1]) + liftClearance;
          const movedHorizontally =
            fromCenter[0] !== toCenter[0] || fromCenter[2] !== toCenter[2];

          const springCfg = (mass: number, tension: number, friction: number) => {
            if (mode === 'express') {
              return {
                mass: mass * 0.5,
                tension: tension * 3.4,
                friction: friction * 1.65,
                clamp: true,
              };
            }
            if (mode === 'brisk') {
              return {
                mass: mass * 0.72,
                tension: tension * 2.0,
                friction: friction * 1.28,
                clamp: true,
              };
            }
            return { mass, tension, friction, clamp: true };
          };
          const sfxScale = mode === 'express' ? 0.45 : mode === 'brisk' ? 0.68 : 1;

          // Pin block at fromCenter while crane travels to pick it up
          await next({
            hookX: prevHookRef.current.x,
            hookZ: prevHookRef.current.z,
            hookY: CRANE_REST_Y,
            blockPos: fromCenter,
            immediate: true,
          });
          if (latestOpIdRef.current !== opId) return;

          if (movedHorizontally) {
            // Step A: Slew jib & trolley to hover over the block at `fromCenter`
            soundFX.playCraneSlew(0.28 * sfxScale);
            await next({
              hookX: fromCenter[0],
              hookZ: fromCenter[2],
              hookY: CRANE_REST_Y,
              blockPos: fromCenter,
              config: springCfg(1.0, 380, 34),
            });
            if (latestOpIdRef.current !== opId) return;

            // Step B: Lower hook to latch onto the top of the block at `fromCenter`
            soundFX.playCraneWinch('down', 0.22 * sfxScale);
            await next({
              hookX: fromCenter[0],
              hookZ: fromCenter[2],
              hookY: fromCenter[1] + halfH + 0.12,
              blockPos: fromCenter,
              config: springCfg(0.9, 440, 34),
            });
            if (latestOpIdRef.current !== opId) return;

            // Steel grapple clamp latch sound + occasional foreman radio confirmation
            soundFX.playCraneLatch();
            soundFX.playRadioCallout('pickup', 0.28);

            // Step C: Attach block and hoist BOTH the hook and block UP together in lockstep
            soundFX.playCraneWinch('up', 0.24 * sfxScale);
            await next({
              hookX: fromCenter[0],
              hookZ: fromCenter[2],
              hookY: liftY + halfH + 0.12,
              blockPos: [fromCenter[0], liftY, fromCenter[2]],
              config: springCfg(1.05, 400, 35),
            });
            if (latestOpIdRef.current !== opId) return;

            // Step D: Slew & trolley horizontally WITH the attached block in 100% lockstep
            soundFX.playCraneSlew(0.32 * sfxScale);
            await next({
              hookX: toCenter[0],
              hookZ: toCenter[2],
              hookY: liftY + halfH + 0.12,
              blockPos: [toCenter[0], liftY, toCenter[2]],
              config: springCfg(1.15, 360, 35),
            });
            if (latestOpIdRef.current !== opId) return;
          } else {
            // Vertical-only nudge: lower hook to grab block cleanly
            soundFX.playCraneWinch('down', 0.2 * sfxScale);
            await next({
              hookX: fromCenter[0],
              hookZ: fromCenter[2],
              hookY: fromCenter[1] + halfH + 0.12,
              blockPos: fromCenter,
              config: springCfg(0.85, 440, 34),
            });
            if (latestOpIdRef.current !== opId) return;
            soundFX.playCraneLatch();
          }

          // Step E (Part 1): Lower hook + attached block together in lockstep to gravity-settled `toCenter`
          soundFX.playCraneWinch('down', 0.26 * sfxScale);
          await next({
            hookX: toCenter[0],
            hookZ: toCenter[2],
            hookY: toCenter[1] + halfH + 0.12,
            blockPos: toCenter,
            config: springCfg(1.25, 360, 36),
          });
          if (latestOpIdRef.current !== opId) return;

          // Heavy concrete landing thud, dust puff VFX & grapple unlatch
          soundFX.playCraneDropThud();
          setLandingFx({
            id: opId,
            position: [toCenter[0], toCenter[1] - halfH, toCenter[2]],
            radiusX: dims[0] * spacing * 0.72,
            radiusZ: dims[2] * spacing * 0.72,
          });

          // Sync hook resting coordinates immediately on landing so subsequent moves start seamlessly
          prevHookRef.current = {
            x: toCenter[0],
            z: toCenter[2],
          };

          // Release block ONLY now that both the hook and block have physically landed at `toCenter`
          setReleasedTransferOpId(opId);
          onCraneTransferCompleteRef.current?.();

          // Step E (Part 2): Detach block at `toCenter` and retract empty hook up to CRANE_REST_Y
          soundFX.playCraneWinch('up', 0.22 * sfxScale);
          await next({
            hookX: toCenter[0],
            hookZ: toCenter[2],
            hookY: CRANE_REST_Y,
            blockPos: toCenter,
            config: springCfg(0.85, 440, 34),
          });
          if (latestOpIdRef.current !== opId) return;

          // Once the block is placed and the crane hook has moved back up, auto-deselect it
          // so the player is immediately ready to select and move another block.
          onCraneRetractCompleteRef.current?.(activeTransferCenters.pieceId);
        },
      };
    },
    [activeTransferCenters?.opId]
  );

  const onCraneTransferCompleteRef = useRef(onCraneTransferComplete);
  onCraneTransferCompleteRef.current = onCraneTransferComplete;
  const onCraneRetractCompleteRef = useRef(onCraneRetractComplete);
  onCraneRetractCompleteRef.current = onCraneRetractComplete;

  // When the user selects a block (or rotates it), smoothly slew the Tower Crane to hover above it
  // without ever interrupting an active crane transfer for that same block (e.g. keyboard nudge).
  useEffect(() => {
    if (!selectedPiece) return;
    const activeTransfer = activeTransferCenters;
    // Never interrupt an active crane transfer for this same piece, and avoid redundant slew
    // right as Step E Part 2 retracts the hook above the piece that just landed
    if (activeTransfer !== null && activeTransfer.pieceId === selectedPiece.id) {
      return;
    }

    // If the player fast-selects a different block while an earlier transfer is mid-flight, release that earlier block cleanly
    if (
      activeTransfer !== null &&
      releasedTransferOpId !== activeTransfer.opId
    ) {
      setReleasedTransferOpId(activeTransfer.opId);
      onCraneTransferCompleteRef.current?.();
    }

    const center = getPieceWorldCenter(
      selectedPiece.position,
      selectedPiece.dims,
      spacing
    );
    soundFX.playCraneSlew(0.24);
    craneApi.start({
      hookX: center[0],
      hookZ: center[2],
      hookY: CRANE_REST_Y,
      config: { mass: 1.15, tension: 300, friction: 26 },
      onRest: () => {
        prevHookRef.current = { x: center[0], z: center[2] };
      },
    });
  }, [selectedPiece, spacing, craneApi, activeTransferCenters, releasedTransferOpId]);

  // Calculate live ghost landing position, validity on allowedFloorSet (including left/right cantilever support at y > 0), & grid anchor
  const candidatePlacement = useMemo(() => {
    if (!selectedPiece) return null;
    const rawCol: HoveredColumnTarget = hoveredColumn ?? [
      selectedPiece.position[0],
      selectedPiece.position[2],
      false,
      false,
    ];

    const { gridPos, isValid: isValidPad } =
      resolveBestPlacementAnchor(
        selectedPiece,
        rawCol[0],
        rawCol[1],
        pieces,
        allowedFloorSet,
        Boolean(rawCol[2]),
        Boolean(rawCol[3]),
        hoveredColumn !== null,
        maxHeight
      );

    const worldCenter = getPieceWorldCenter(gridPos, selectedPiece.dims, spacing);
    const exceedsCap =
      gridPos[2] + selectedPiece.dims[2] - 1 <= GRID_Z_MAX &&
      gridPos[1] + selectedPiece.dims[1] > maxHeight;

    return {
      gridPos,
      worldCenter,
      isValidPad,
      exceedsCap,
      isCantilevered: isValidPad && gridPos[1] > 0,
      isHoveringNewColumn: hoveredColumn !== null,
    };
  }, [selectedPiece, hoveredColumn, pieces, allowedFloorSet, spacing, maxHeight]);

  // Compute projected floor shadow mesh grids for all placed blocks + pre-lock solar ray trajectory preview
  const sunConfig = SUN_PRESETS[sunPreset] ?? SUN_PRESETS.noon;
  const activeSunPos = sunPosition ?? LIGHT_POSITION;

  const lightTunnelBalconySet = useMemo(() => {
    const set = new Set<string>();
    (lightTunnelBalconies ?? []).forEach(([wx, wy]) => set.add(`${wx}-${wy}`));
    return set;
  }, [lightTunnelBalconies]);

  const projectedShadowData = useMemo(() => {
    const cotSunZ = activeSunPos[2] / activeSunPos[1];
    const cotSunX = activeSunPos[0] / activeSunPos[1];

    const projectFloorCorner = (wx: number, wy: number, wz: number): [number, number, number] => {
      const dy = Math.max(0, wy - FLOOR_Y);
      const rawZ = wz - dy * cotSunZ;
      const t = rawZ < WALL_Z + 0.04 && cotSunZ > 0.001
        ? Math.max(0, (wz - (WALL_Z + 0.04)) / Math.max(0.001, dy * cotSunZ))
        : 1;
      const px = wx - dy * cotSunX * t;
      const pz = Math.max(WALL_Z + 0.04, wz - dy * cotSunZ * t);
      return [px, FLOOR_Y + 0.022, pz];
    };

    const computePieceShadowFootprint = (
      pos: [number, number, number],
      dims: [number, number, number],
      pieceId: string,
      shape: ShapeKind
    ) => {
      const [px, py, pz] = pos;
      const [w, h, d] = dims;
      const unitH = spacing * BLOCK_HEIGHT_SCALE;
      const minWorldX = (px - 0.46) * spacing;
      const maxWorldX = (px + w - 0.54) * spacing;
      const minWorldZ = (pz - 0.46) * spacing;
      const maxWorldZ = (pz + d - 0.54) * spacing;
      const bottomWorldY = Math.max(FLOOR_Y, FLOOR_Y + py * unitH);
      const topWorldY = FLOOR_Y + (py + h) * unitH;

      const deltaTopY = Math.max(0.1, topWorldY - FLOOR_Y);
      const rawTipZ = minWorldZ - deltaTopY * cotSunZ;
      const clampedTipZ = Math.max(WALL_Z + 0.04, rawTipZ);
      const tFactor =
        rawTipZ < WALL_Z + 0.04 && cotSunZ > 0.001
          ? Math.max(0, (minWorldZ - (WALL_Z + 0.04)) / (deltaTopY * cotSunZ))
          : 1;
      const shiftTipX = -deltaTopY * cotSunX * tFactor;

      // Exact 4-corner angled parallelogram projected onto the ground (handles diagonal Morning/Afternoon suns!)
      const fl = projectFloorCorner(minWorldX, bottomWorldY, maxWorldZ);
      const fr = projectFloorCorner(maxWorldX, bottomWorldY, maxWorldZ);
      const bl = projectFloorCorner(minWorldX, topWorldY, minWorldZ);
      const br = projectFloorCorner(maxWorldX, topWorldY, minWorldZ);

      const quadPositions = new Float32Array([
        fl[0], fl[1], fl[2],
        fr[0], fr[1], fr[2],
        br[0], br[1], br[2],
        fl[0], fl[1], fl[2],
        br[0], br[1], br[2],
        bl[0], bl[1], bl[2],
      ]);
      const quadGeo = new THREE.BufferGeometry();
      quadGeo.setAttribute('position', new THREE.BufferAttribute(quadPositions, 3));

      const edgePositions = new Float32Array([
        fl[0], fl[1] + 0.003, fl[2], fr[0], fr[1] + 0.003, fr[2],
        fr[0], fr[1] + 0.003, fr[2], br[0], br[1] + 0.003, br[2],
        br[0], br[1] + 0.003, br[2], bl[0], bl[1] + 0.003, bl[2],
        bl[0], bl[1] + 0.003, bl[2], fl[0], fl[1] + 0.003, fl[2],
        // Center cross-hair tracing diagonal line
        (fl[0] + bl[0]) * 0.5, fl[1] + 0.003, (fl[2] + bl[2]) * 0.5,
        (fr[0] + br[0]) * 0.5, fr[1] + 0.003, (fr[2] + br[2]) * 0.5,
      ]);
      const edgeGeo = new THREE.BufferGeometry();
      edgeGeo.setAttribute('position', new THREE.BufferAttribute(edgePositions, 3));

      // Check if this piece alone shades any Neighboring Building balcony resident under active Sun
      const pieceBlocks = deriveBlocksFromPieces([
        {
          id: pieceId,
          name: pieceId,
          shape,
          dims,
          position: pos,
          targetPosition: pos,
          initialPosition: pos,
          accentColor: '#38bdf8',
          wallSilhouette: 'rect',
          floorSilhouette: 'rect',
        },
      ]).filter((b) => b.z >= GRID_Z_MIN && b.z <= GRID_Z_MAX);

      const shadedBalconies: Array<[number, number]> = [];
      const shadedVips: Array<[number, number]> = [];
      const shadedRegulars: Array<[number, number]> = [];
      const cooledShadeSeekers: Array<[number, number]> = [];
      let shadesProtectedBalcony = false;

      for (const [wx, wy] of windowCoordinates) {
        if (isBalconyShadedByBlocks(wx, wy, pieceBlocks, activeSunPos)) {
          const bKey = `${wx}-${wy}`;
          shadedBalconies.push([wx, wy]);
          if (shadeSeekerSet.has(bKey)) {
            cooledShadeSeekers.push([wx, wy]);
          } else {
            shadesProtectedBalcony = true;
            if (vipBalconySet.has(bKey)) {
              shadedVips.push([wx, wy]);
            } else {
              shadedRegulars.push([wx, wy]);
            }
          }
        }
      }

      const rayEndY =
        rawTipZ < WALL_Z + 0.04
          ? Math.max(
              FLOOR_Y,
              topWorldY - (minWorldZ - (WALL_Z + 0.04)) / cotSunZ
            )
          : FLOOR_Y + 0.02;

      const blockCenterX = (minWorldX + maxWorldX) * 0.5;
      const rearRayZ = Math.max(WALL_Z + 0.06, maxWorldZ - deltaTopY * cotSunZ);
      const rearT =
        maxWorldZ - deltaTopY * cotSunZ < WALL_Z + 0.06 && cotSunZ > 0.001
          ? Math.max(0, (maxWorldZ - (WALL_Z + 0.06)) / (deltaTopY * cotSunZ))
          : 1;
      const rearShiftX = -deltaTopY * cotSunX * rearT;

      const rayPositions = new Float32Array([
        // Left top-back ray to shadow tip
        minWorldX,
        topWorldY,
        minWorldZ,
        minWorldX + shiftTipX,
        rayEndY,
        clampedTipZ,
        // Right top-back ray to shadow tip
        maxWorldX,
        topWorldY,
        minWorldZ,
        maxWorldX + shiftTipX,
        rayEndY,
        clampedTipZ,
        // Center solar trajectory spine
        blockCenterX,
        topWorldY,
        minWorldZ,
        blockCenterX + shiftTipX,
        rayEndY,
        clampedTipZ,
        // Front top edge to shadow rear boundary
        minWorldX,
        topWorldY,
        maxWorldZ,
        minWorldX + rearShiftX,
        FLOOR_Y + 0.02,
        rearRayZ,
        maxWorldX,
        topWorldY,
        maxWorldZ,
        maxWorldX + rearShiftX,
        FLOOR_Y + 0.02,
        rearRayZ,
      ]);
      const rayGeo = new THREE.BufferGeometry();
      rayGeo.setAttribute('position', new THREE.BufferAttribute(rayPositions, 3));

      return {
        pieceId,
        quadGeo,
        edgeGeo,
        rayGeo,
        shadedBalconies,
        shadedVips,
        shadedRegulars,
        cooledShadeSeekers,
        shadesBalcony: shadesProtectedBalcony,
        coolsOnlyShadeSeekers: !shadesProtectedBalcony && cooledShadeSeekers.length > 0,
      };
    };

    // Only opaque blocks cast shadows; 'pipe-frame' blank blocks let 100% of sunlight pass through!
    const activePieceShadows = pieces
      .filter((p) => doesShapeBlockSun(p.shape))
      .map((p) =>
        computePieceShadowFootprint(p.position, p.dims, p.id, p.shape)
      );

    const previewShadow =
      selectedPiece &&
      candidatePlacement &&
      doesShapeBlockSun(selectedPiece.shape)
        ? computePieceShadowFootprint(
            candidatePlacement.gridPos,
            selectedPiece.dims,
            selectedPiece.id,
            selectedPiece.shape
          )
        : null;

    // For hollow Blank Blocks ('pipe-frame'), render golden pass-through light guide ray so players see zero shadow hits!
    let previewBlankPassThroughGeo: THREE.BufferGeometry | null = null;
    if (
      selectedPiece &&
      candidatePlacement &&
      !doesShapeBlockSun(selectedPiece.shape)
    ) {
      const [px, py, pz] = candidatePlacement.gridPos;
      const [w, h, d] = selectedPiece.dims;
      const unitH = spacing * BLOCK_HEIGHT_SCALE;
      const cx = (px + (w - 1) * 0.5) * spacing;
      const cy = FLOOR_Y + (py + h * 0.5) * unitH;
      const cz = (pz + (d - 1) * 0.5) * spacing;
      const dir = new THREE.Vector3(activeSunPos[0], activeSunPos[1], activeSunPos[2]).normalize();
      const startPt = [cx + dir.x * 2.4, cy + dir.y * 2.4, cz + dir.z * 2.4];
      const endPt = [cx - dir.x * 3.0, Math.max(FLOOR_Y + 0.05, cy - dir.y * 3.0), Math.max(WALL_Z + 0.08, cz - dir.z * 3.0)];
      const positions = new Float32Array([
        startPt[0], startPt[1], startPt[2], endPt[0], endPt[1], endPt[2],
        startPt[0] - 0.14, startPt[1], startPt[2], endPt[0] - 0.14, endPt[1], endPt[2],
        startPt[0] + 0.14, startPt[1], startPt[2], endPt[0] + 0.14, endPt[1], endPt[2],
      ]);
      previewBlankPassThroughGeo = new THREE.BufferGeometry();
      previewBlankPassThroughGeo.setAttribute('position', new THREE.BufferAttribute(positions, 3));
    }

    const previewHitMap = new Map<string, 'danger' | 'cool'>();
    if (previewShadow) {
      for (const [wx, wy] of previewShadow.shadedVips) {
        previewHitMap.set(`${wx}-${wy}`, 'danger');
      }
      for (const [wx, wy] of previewShadow.shadedRegulars) {
        previewHitMap.set(`${wx}-${wy}`, 'danger');
      }
      for (const [wx, wy] of previewShadow.cooledShadeSeekers) {
        previewHitMap.set(`${wx}-${wy}`, 'cool');
      }
    }

    return {
      activePieceShadows,
      previewShadow,
      previewBlankPassThroughGeo,
      previewHitMap,
    };
  }, [pieces, selectedPiece, candidatePlacement, windowCoordinates, shadeSeekerSet, vipBalconySet, spacing, activeSunPos]);

  // Cleanly dispose generated shadow BufferGeometries on recompute / unmount
  useEffect(() => {
    return () => {
      projectedShadowData.activePieceShadows.forEach((item) => {
        item.quadGeo.dispose();
        item.edgeGeo.dispose();
        item.rayGeo.dispose();
      });
      if (projectedShadowData.previewShadow) {
        projectedShadowData.previewShadow.quadGeo.dispose();
        projectedShadowData.previewShadow.edgeGeo.dispose();
        projectedShadowData.previewShadow.rayGeo.dispose();
      }
      if (projectedShadowData.previewBlankPassThroughGeo) {
        projectedShadowData.previewBlankPassThroughGeo.dispose();
      }
    };
  }, [projectedShadowData]);

  // Push concise live shadow-trace feedback up to App HUD while aiming a block
  useEffect(() => {
    if (!onHoverShadowFeedback) return;
    if (!selectedPiece || !candidatePlacement) {
      onHoverShadowFeedback(null);
      return;
    }
    if (!doesShapeBlockSun(selectedPiece.shape)) {
      onHoverShadowFeedback({
        kind: 'blank',
        message: 'Blank Block: 100% sunlight passes straight through — ideal stilt!',
      });
      return;
    }
    if (!candidatePlacement.isHoveringNewColumn) {
      onHoverShadowFeedback(null);
      return;
    }
    const ps = projectedShadowData.previewShadow;
    if (!ps) {
      onHoverShadowFeedback(null);
      return;
    }
    if (ps.shadedVips.length > 0) {
      const [vx, vy] = ps.shadedVips[0];
      onHoverShadowFeedback({
        kind: 'danger',
        message: `VIP balcony (${vx}, ${vy}) will yell if placed here!`,
      });
    } else if (ps.shadedRegulars.length > 0) {
      onHoverShadowFeedback({
        kind: 'danger',
        message: `Shadow hits ${ps.shadedRegulars.length} ${ps.shadedRegulars.length > 1 ? 'balconies' : 'balcony'} — neighbors will yell!`,
      });
    } else if (ps.cooledShadeSeekers.length > 0) {
      onHoverShadowFeedback({
        kind: 'cool',
        message: `Perfect! Cools ${ps.cooledShadeSeekers.length} Shade-Seeker balcony!`,
      });
    } else if (candidatePlacement.isValidPad) {
      onHoverShadowFeedback({
        kind: 'safe',
        message: 'Trace clear — shadow misses every sunny balcony.',
      });
    } else {
      onHoverShadowFeedback(null);
    }
  }, [selectedPiece, candidatePlacement, projectedShadowData, onHoverShadowFeedback]);

  useEffect(() => {
    if (hoveredPieceId || (selectedPieceId && hoveredColumn)) {
      document.body.style.cursor = 'pointer';
    } else {
      document.body.style.cursor = 'default';
    }
    return () => {
      document.body.style.cursor = 'default';
    };
  }, [hoveredPieceId, selectedPieceId, hoveredColumn]);

  return (
    <div className="relative w-full h-full bg-[#bae6fd] touch-none">
      <Canvas
        shadows
        orthographic
        dpr={isSoftwareGl ? 1 : [1, 2]}
        camera={{
          position: [12, 10.5, 13],
          zoom: 60,
          near: 0.1,
          far: 1000,
        }}
        gl={{
          antialias: !isSoftwareGl,
          powerPreference: 'high-performance',
          alpha: false,
        }}
        onCreated={({ gl, scene }) => {
          gl.outputColorSpace = THREE.SRGBColorSpace;
          gl.toneMapping = THREE.ACESFilmicToneMapping;
          gl.toneMappingExposure = 1.08;
          gl.shadowMap.enabled = true;
          gl.shadowMap.type = THREE.PCFSoftShadowMap;
          scene.background = new THREE.Color('#bae6fd');
          scene.fog = new THREE.FogExp2('#bae6fd', 0.0045);
        }}
      >
        <color attach="background" args={[sunConfig.skyColor]} />
        <DynamicAtmosphere skyColor={sunConfig.skyColor} fogColor={sunConfig.fogColor} />
        <SoftShadows size={12} samples={16} focus={0.85} />
        <StudioEnvironment />

        {/* High-Contrast Architectural Daylight calibrated per Solar Shift (Morning / Noon / Afternoon) */}
        <ambientLight intensity={0.48} color={sunConfig.ambientColor} />
        <hemisphereLight
          args={[sunConfig.hemiSkyColor, sunConfig.hemiGroundColor, 0.48]}
          position={[0, 20, 0]}
        />

        {/* SINGLE SHADOW-CASTING SUN AT ACTIVE SOLAR AZIMUTH & 40-DEGREE ELEVATION */}
        <directionalLight
          position={activeSunPos}
          intensity={sunConfig.sunIntensity}
          color={sunConfig.sunColor}
          castShadow
          shadow-mapSize={[2048, 2048]}
          shadow-camera-left={-22}
          shadow-camera-right={22}
          shadow-camera-top={22}
          shadow-camera-bottom={-22}
          shadow-camera-near={1}
          shadow-camera-far={60}
          shadow-bias={-0.0004}
        />

        {/* OrbitControls for full 360-degree isometric rotation & touch gestures */}
        <OrbitControls
          ref={controlsRef}
          makeDefault
          enableDamping={!isSoftwareGl}
          dampingFactor={0.07}
          rotateSpeed={0.85}
          zoomSpeed={0.95}
          enablePan={false}
          minZoom={18}
          maxZoom={150}
          target={[0, 0.1, 0.2]}
        />

        <CameraController
          activePreset={activeCameraPreset}
          onUserOrbitStart={onUserOrbitStart}
          controlsRef={controlsRef}
        />

        {/* Realistic Surrounding Environment: Gardens, Parks, Outer Buildings, Roads, Cars, Sky, Clouds & Birds */}
        <RealisticCityEnvironment />

        {/* Neighboring Buildings with Irregular 3D Balconies & Standing People, Limited Concrete Pads & Staging Area */}
        <DualShadowStage
          windowCoordinates={windowCoordinates}
          allowedFloorSet={allowedFloorSet}
          blockedWindowSet={blockedWindowSet}
          angryBalconySet={angryBalconySet}
          vipBalconySet={vipBalconySet}
          shadeSeekerSet={shadeSeekerSet}
          lightTunnelBalconySet={lightTunnelBalconySet}
          previewHitMap={projectedShadowData.previewHitMap}
          maxHeight={maxHeight}
          isExceedingCapPreview={Boolean(
            candidatePlacement?.isHoveringNewColumn && candidatePlacement?.exceedsCap
          )}
          showSunRays={showSunRays}
          sunPosition={activeSunPos}
          wallStencils={wallStencils}
          floorStencils={floorStencils}
          spacing={spacing}
          hasSelectedBlock={selectedPieceId !== null}
          occupiedGroundSet={occupiedGroundSet}
          hoveredColumn={hoveredColumn}
          isCandidateValidCantilever={Boolean(
            candidatePlacement?.isCantilevered
          )}
          onHoverColumn={setHoveredColumn}
          onClickFloorCell={(targetX, targetZ) => {
            onMoveSelectedWithGravity(targetX, targetZ);
            setHoveredColumn(null);
          }}
        />

        {/* =========================================================================== */}
        {/* SUBTLE FLOOR 'TARGET ZONES' (PROJECTED MESH GRIDS) & 40° RAY TRAJECTORIES   */}
        {/* =========================================================================== */}
        <group>
          {/* 1. Balcony Shadow Apron Target-Zone Mesh Grids on the Floor (z = BALCONY_GRID_Z) */}
          {GRID_COORDS.map((x) => {
            const hasBlockedBalconyInCol = Array.from(angryBalconySet).some(
              (key) => Number(key.split('-')[0]) === x
            );
            return (
              <group
                key={`balcony-apron-target-zone-${x}`}
                position={[x * spacing, FLOOR_Y + 0.009, BALCONY_GRID_Z * spacing]}
                scale={[0.92 * spacing, 1, 0.72 * spacing]}
              >
                <mesh
                  rotation={[-Math.PI / 2, 0, 0]}
                  geometry={SHARED_UNIT_PLANE_GEO}
                  castShadow={false}
                  receiveShadow={false}
                  raycast={() => null}
                >
                  <meshBasicMaterial
                    color={hasBlockedBalconyInCol ? '#ef4444' : '#f59e0b'}
                    transparent
                    opacity={hasBlockedBalconyInCol ? 0.26 : 0.12}
                    depthWrite={false}
                  />
                </mesh>
                <lineSegments
                  geometry={SHARED_SUBCELL_GRID_GEO}
                  raycast={() => null}
                >
                  <lineBasicMaterial
                    color={hasBlockedBalconyInCol ? '#dc2626' : '#d97706'}
                    transparent
                    opacity={hasBlockedBalconyInCol ? 0.8 : 0.45}
                  />
                </lineSegments>
              </group>
            );
          })}

          {/* 2. Subtle Floor Target-Zone Sub-Grids on Allowed Buildable Cells */}
          {GRID_COORDS.map((x) =>
            GRID_Z_COORDS.map((z) => {
              if (allowedFloorSet.size > 0 && !allowedFloorSet.has(`${x},${z}`)) {
                return null;
              }
              const isForwardSafeZone = z >= 1;
              return (
                <lineSegments
                  key={`floor-subgrid-${x}-${z}`}
                  position={[x * spacing, FLOOR_Y + 0.007, z * spacing]}
                  scale={[0.92 * spacing, 1, 0.92 * spacing]}
                  geometry={SHARED_SUBCELL_GRID_GEO}
                  raycast={() => null}
                >
                  <lineBasicMaterial
                    color={isForwardSafeZone ? '#0284c7' : '#64748b'}
                    transparent
                    opacity={isForwardSafeZone ? 0.28 : 0.18}
                  />
                </lineSegments>
              );
            })
          )}

          {/* 3. Exact Angled Cast Shadow Parallelograms on the Floor & Grass for Every Placed Solid Block */}
          {projectedShadowData.activePieceShadows.map((item) => {
            const isSelectedBlock = item.pieceId === selectedPieceId;
            return (
              <group key={`cast-shadow-grid-${item.pieceId}`}>
                <mesh
                  geometry={item.quadGeo}
                  castShadow={false}
                  receiveShadow={false}
                  raycast={() => null}
                >
                  <meshBasicMaterial
                    color={
                      item.shadesBalcony
                        ? '#450a0a'
                        : item.coolsOnlyShadeSeekers
                        ? '#083344'
                        : '#090d16'
                    }
                    transparent
                    opacity={
                      item.shadesBalcony
                        ? 0.64
                        : item.coolsOnlyShadeSeekers
                        ? 0.56
                        : isSelectedBlock
                        ? 0.58
                        : 0.46
                    }
                    side={THREE.DoubleSide}
                    depthWrite={false}
                  />
                </mesh>
                <lineSegments geometry={item.edgeGeo} raycast={() => null}>
                  <lineBasicMaterial
                    color={
                      item.shadesBalcony
                        ? '#ef4444'
                        : item.coolsOnlyShadeSeekers
                        ? '#06b6d4'
                        : '#020617'
                    }
                    transparent
                    opacity={
                      item.shadesBalcony
                        ? 0.88
                        : item.coolsOnlyShadeSeekers
                        ? 0.78
                        : isSelectedBlock
                        ? 0.68
                        : 0.42
                    }
                  />
                </lineSegments>

                {/* Solar Ray Trajectory Lines for Placed Blocks */}
                <lineSegments geometry={item.rayGeo} raycast={() => null}>
                  <lineBasicMaterial
                    color={
                      item.shadesBalcony
                        ? '#ef4444'
                        : item.coolsOnlyShadeSeekers
                        ? '#06b6d4'
                        : '#334155'
                    }
                    transparent
                    opacity={
                      item.shadesBalcony
                        ? 0.68
                        : item.coolsOnlyShadeSeekers
                        ? 0.52
                        : isSelectedBlock
                        ? 0.5
                        : 0.22
                    }
                  />
                </lineSegments>
              </group>
            );
          })}

          {/* 4. Pre-Lock Angled Shadow Preview for Solid Blocks OR Sun-Through Ray for Blank Blocks */}
          {selectedPiece &&
            candidatePlacement &&
            projectedShadowData.previewShadow && (() => {
              const ps = projectedShadowData.previewShadow;
              const isDanger = !candidatePlacement.isValidPad || ps.shadesBalcony;
              const isCool = !isDanger && ps.coolsOnlyShadeSeekers;
              const fillColor = isDanger ? '#ef4444' : isCool ? '#06b6d4' : '#10b981';
              const edgeColor = isDanger ? '#b91c1c' : isCool ? '#0891b2' : '#047857';
              return (
                <group>
                  <mesh
                    geometry={ps.quadGeo}
                    position={[0, 0.004, 0]}
                    castShadow={false}
                    receiveShadow={false}
                    raycast={() => null}
                  >
                    <meshBasicMaterial
                      color={fillColor}
                      transparent
                      opacity={0.38}
                      side={THREE.DoubleSide}
                      depthWrite={false}
                    />
                  </mesh>
                  <lineSegments
                    geometry={ps.edgeGeo}
                    position={[0, 0.005, 0]}
                    raycast={() => null}
                  >
                    <lineBasicMaterial color={edgeColor} transparent opacity={0.96} />
                  </lineSegments>
                  <lineSegments geometry={ps.rayGeo} raycast={() => null}>
                    <lineBasicMaterial color={fillColor} transparent opacity={0.92} />
                  </lineSegments>
                </group>
              );
            })()}

          {selectedPiece &&
            candidatePlacement &&
            projectedShadowData.previewBlankPassThroughGeo && (
              <lineSegments
                geometry={projectedShadowData.previewBlankPassThroughGeo}
                raycast={() => null}
              >
                <lineBasicMaterial color="#facc15" transparent opacity={0.92} />
              </lineSegments>
            )}
        </group>

        {/* Under-Construction Building 3D Hammerhead Tower Crane */}
        <TowerCrane craneSpring={craneSpring} />

        {/* Live Gravity Drop Ghost Preview when a Block is Selected and Hovering a Floor/Stack Column */}
        {selectedPiece &&
          candidatePlacement &&
          candidatePlacement.isHoveringNewColumn && (() => {
            const isBlank = !doesShapeBlockSun(selectedPiece.shape);
            const ps = projectedShadowData.previewShadow;
            const isDanger = !candidatePlacement.isValidPad || Boolean(ps?.shadesBalcony);
            const isCool = !isDanger && Boolean(ps?.coolsOnlyShadeSeekers);
            const ghostFill = isDanger
              ? '#ef4444'
              : isBlank
              ? '#fde047'
              : isCool
              ? '#22d3ee'
              : '#10b981';
            const ghostEdge = isDanger
              ? '#dc2626'
              : isBlank
              ? '#eab308'
              : isCool
              ? '#0891b2'
              : '#059669';
            return (
              <mesh
                position={candidatePlacement.worldCenter}
                scale={[
                  selectedPiece.dims[0] * spacing,
                  selectedPiece.dims[1] * spacing * BLOCK_HEIGHT_SCALE,
                  selectedPiece.dims[2] * spacing,
                ]}
                castShadow={false}
                receiveShadow={false}
                raycast={() => null}
              >
                <boxGeometry args={[0.96, 0.96, 0.96]} />
                <meshBasicMaterial
                  color={ghostFill}
                  transparent
                  opacity={isBlank ? 0.16 : 0.26}
                  depthWrite={false}
                />
                <Edges scale={1.0} threshold={15} color={ghostEdge} />
              </mesh>
            );
          })()}

        {/* Batch 4: Visible Glowing Sun Orb aligned with Morning East / Noon / Golden West light vector */}
        <SolarSkyBeacon sunPosition={activeSunPos} sunPreset={sunPreset} />

        {/* Batch 4: Concrete Dust Puff & Shockwave Ring on Crane Drop Landing */}
        <LandingImpactFX fx={landingFx} />

        {/* Batch 2: 3D Blueprint Hint Hologram Ghost when player requests an architectural hint */}
        {activeHint && <BlueprintHintGhost hint={activeHint} spacing={spacing} />}

        {/* Modular Skyscraper Units (Active moving block is driven in 100% lockstep by craneSpring.blockPos) */}
        <group>
          {pieces.map((piece) => {
            const staticWorldCenter = getPieceWorldCenter(
              piece.position,
              piece.dims,
              spacing
            );
            const isTransferredByCrane =
              activeTransferCenters !== null &&
              activeTransferCenters.pieceId === piece.id &&
              releasedTransferOpId !== activeTransferCenters.opId;
            const isLightTunnelActive =
              !doesShapeBlockSun(piece.shape) &&
              Boolean(
                lightTunnelPipeKeys?.has(
                  `${piece.position[0]},${piece.position[1]},${piece.position[2]}`
                )
              );

            return (
              <MovableShapeMesh
                key={piece.id}
                piece={piece}
                animatedPosition={
                  isTransferredByCrane ? craneSpring.blockPos : staticWorldCenter
                }
                isSuspended={isTransferredByCrane}
                isLightTunnelActive={isLightTunnelActive}
                selectedPieceId={selectedPieceId}
                isSelected={selectedPieceId === piece.id}
                isHovered={hoveredPieceId === piece.id}
                spacing={spacing}
                theme={theme}
                onSelect={onSelectPiece}
                onHover={setHoveredPieceId}
                onHoverColumn={setHoveredColumn}
                onMoveSelectedWithGravity={onMoveSelectedWithGravity}
              />
            );
          })}
        </group>
      </Canvas>
    </div>
  );
};

