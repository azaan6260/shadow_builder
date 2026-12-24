// Zero-dependency Web Audio API Industrial Crane Foley, Cityscape Ambience & Foreman Radio Manager
// Provides:
// 1. Ambient Cityscape Soundscape (distant traffic rumble, passing vehicle whooshes, melodic birds chirping)
// 2. Layered Mechanical Tower Crane Foley (steel grapple latch clunk, trolley-on-rail slew + hydraulic air-brake hiss,
//    braided-cable hoist winch with damped ratchet, weighted concrete landing thud + debris grit)
// 3. Optional Site Foreman Walkie-Talkie Radio Callouts (radio squelch chirp + throttled speech alerts)
// 4. Independent channel toggles (City Ambience, Crane SFX, Foreman Radio Voices) + global Mute

import { mobileBridge } from './capacitorBridge';
import { AudioMixPrefs, loadAudioMixPrefs, saveAudioMixPrefs } from './progressStorage';

type MuteListener = (muted: boolean) => void;
type MixListener = (mix: AudioMixPrefs) => void;

export type RadioCalloutEvent =
  | 'pickup'
  | 'vip-warning'
  | 'shade-cooled'
  | 'height-cap'
  | 'level-clear'
  | 'out-of-moves';

const RADIO_LINES: Record<RadioCalloutEvent, string[]> = {
  pickup: ['Hook latched.', 'Module secure.', 'Hoisting block.'],
  'vip-warning': ['Watch the VIP balcony!', 'Gold VIP in shadow.'],
  'shade-cooled': ['Shade-Seeker cooled.', 'Thermal balcony shaded.'],
  'height-cap': ['Watch the zoning cap!'],
  'level-clear': ['Site certified. Great build!', 'Right to Light approved!'],
  'out-of-moves': ['Crane fuel empty.'],
};

class CityAudioManager {
  private ctx: AudioContext | null = null;
  private masterGain: GainNode | null = null;
  private ambientGain: GainNode | null = null;
  private sfxGain: GainNode | null = null;
  private whiteNoiseBuffer: AudioBuffer | null = null;

  private isAmbientRunning = false;
  private birdTimerId: number | null = null;
  private trafficNodes: AudioNode[] = [];
  private listeners = new Set<MuteListener>();
  private mixListeners = new Set<MixListener>();
  private lastRadioTimestamp = 0;

  public enabled = true;
  public isMuted = false;
  public mixPrefs: AudioMixPrefs = loadAudioMixPrefs();
  private lifecycleBound = false;

  private bindLifecycleListeners(): void {
    if (this.lifecycleBound || typeof window === 'undefined') return;
    this.lifecycleBound = true;

    document.addEventListener('visibilitychange', () => {
      if (document.hidden) {
        this.pauseForBackground();
      } else {
        this.resumeFromBackground();
      }
    });

    window.addEventListener('pagehide', () => {
      this.pauseForBackground();
    });

    window.addEventListener('beforeunload', () => {
      this.pauseForBackground();
    });
  }

  public pauseForBackground(): void {
    this.stopBirdScheduler();
    this.cancelSpeech();
    if (this.ctx && this.ctx.state === 'running') {
      this.ctx.suspend().catch(() => {});
    }
  }

  public resumeFromBackground(): void {
    if (this.isMuted) return;
    if (this.ctx && this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    if (this.isAmbientRunning && this.mixPrefs.ambientEnabled) {
      this.startBirdScheduler();
    }
  }

  private cancelSpeech(): void {
    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      try {
        window.speechSynthesis.cancel();
      } catch {
        // Ignore speech synthesis cancellation errors on restricted WebViews
      }
    }
  }

  private getContext(): AudioContext | null {
    if (typeof window === 'undefined') return null;
    this.bindLifecycleListeners();
    if (!this.ctx) {
      const AudioCtx =
        window.AudioContext ||
        (window as unknown as { webkitAudioContext: typeof AudioContext })
          .webkitAudioContext;
      if (AudioCtx) {
        this.ctx = new AudioCtx();
        this.masterGain = this.ctx.createGain();
        this.masterGain.gain.value = this.isMuted ? 0 : 1;
        this.masterGain.connect(this.ctx.destination);

        this.ambientGain = this.ctx.createGain();
        this.ambientGain.gain.value = this.mixPrefs.ambientEnabled ? 0.36 : 0;
        this.ambientGain.connect(this.masterGain);

        this.sfxGain = this.ctx.createGain();
        this.sfxGain.gain.value = this.mixPrefs.craneSfxEnabled ? 0.9 : 0;
        this.sfxGain.connect(this.masterGain);
      }
    }
    if (
      this.ctx &&
      this.ctx.state === 'suspended' &&
      !this.isMuted &&
      typeof document !== 'undefined' &&
      !document.hidden
    ) {
      this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  private getWhiteNoiseBuffer(ctx: AudioContext): AudioBuffer {
    if (this.whiteNoiseBuffer && this.whiteNoiseBuffer.sampleRate === ctx.sampleRate) {
      return this.whiteNoiseBuffer;
    }
    const length = Math.floor(ctx.sampleRate * 1.5);
    const buffer = ctx.createBuffer(1, length, ctx.sampleRate);
    const data = buffer.getChannelData(0);
    for (let i = 0; i < length; i++) {
      data[i] = Math.random() * 2 - 1;
    }
    this.whiteNoiseBuffer = buffer;
    return buffer;
  }

  public subscribe(listener: MuteListener): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  public subscribeMix(listener: MixListener): () => void {
    this.mixListeners.add(listener);
    return () => {
      this.mixListeners.delete(listener);
    };
  }

  private notifyListeners(): void {
    this.listeners.forEach((fn) => fn(this.isMuted));
  }

  private notifyMixListeners(): void {
    const snapshot = { ...this.mixPrefs };
    this.mixListeners.forEach((fn) => fn(snapshot));
  }

  public setMixPrefs(partial: Partial<AudioMixPrefs>): AudioMixPrefs {
    this.mixPrefs = { ...this.mixPrefs, ...partial };
    saveAudioMixPrefs(this.mixPrefs);

    const ctx = this.getContext();
    if (ctx) {
      const now = ctx.currentTime;
      if (this.ambientGain) {
        this.ambientGain.gain.cancelScheduledValues(now);
        this.ambientGain.gain.setTargetAtTime(
          this.mixPrefs.ambientEnabled ? 0.36 : 0,
          now,
          0.05
        );
      }
      if (this.sfxGain) {
        this.sfxGain.gain.cancelScheduledValues(now);
        this.sfxGain.gain.setTargetAtTime(
          this.mixPrefs.craneSfxEnabled ? 0.9 : 0,
          now,
          0.03
        );
      }
    }

    if (!this.mixPrefs.ambientEnabled) {
      this.stopBirdScheduler();
    } else if (!this.isMuted) {
      this.startAmbientCityscape();
    }

    if (!this.mixPrefs.voiceEnabled) {
      this.cancelSpeech();
    }

    this.notifyMixListeners();
    return { ...this.mixPrefs };
  }

  public setMuted(muted: boolean): void {
    this.isMuted = muted;
    this.enabled = !muted;

    const ctx = this.getContext();
    if (ctx && this.masterGain) {
      const now = ctx.currentTime;
      this.masterGain.gain.cancelScheduledValues(now);
      this.masterGain.gain.setTargetAtTime(muted ? 0 : 1, now, 0.04);
    }

    if (!muted) {
      if (this.mixPrefs.ambientEnabled) {
        this.startAmbientCityscape();
      }
    } else {
      this.stopBirdScheduler();
      this.cancelSpeech();
    }

    this.notifyListeners();
  }

  public toggleMute(): boolean {
    this.setMuted(!this.isMuted);
    return this.isMuted;
  }

  public ensureAmbientStarted(): void {
    if (this.isMuted || !this.mixPrefs.ambientEnabled) return;
    this.startAmbientCityscape();
  }

  public startAmbientCityscape(): void {
    if (this.isMuted || !this.mixPrefs.ambientEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.ambientGain) return;

    if (!this.isAmbientRunning) {
      this.isAmbientRunning = true;

      const sampleRate = ctx.sampleRate;
      const bufferLength = sampleRate * 5;
      const noiseBuffer = ctx.createBuffer(1, bufferLength, sampleRate);
      const output = noiseBuffer.getChannelData(0);
      let lastOut = 0.0;
      for (let i = 0; i < bufferLength; i++) {
        const white = Math.random() * 2 - 1;
        output[i] = (lastOut + 0.025 * white) / 1.025;
        lastOut = output[i];
        output[i] *= 0.35;
      }

      const trafficSource = ctx.createBufferSource();
      trafficSource.buffer = noiseBuffer;
      trafficSource.loop = true;

      const lowpass = ctx.createBiquadFilter();
      lowpass.type = 'lowpass';
      lowpass.frequency.value = 175;

      const rumbleGain = ctx.createGain();
      rumbleGain.gain.value = 0.22;

      trafficSource.connect(lowpass);
      lowpass.connect(rumbleGain);
      rumbleGain.connect(this.ambientGain);
      trafficSource.start();

      const whooshSource = ctx.createBufferSource();
      whooshSource.buffer = noiseBuffer;
      whooshSource.loop = true;

      const bandpass = ctx.createBiquadFilter();
      bandpass.type = 'bandpass';
      bandpass.frequency.value = 320;
      bandpass.Q.value = 1.6;

      const whooshGain = ctx.createGain();
      whooshGain.gain.value = 0.08;

      const lfo = ctx.createOscillator();
      lfo.type = 'sine';
      lfo.frequency.value = 0.16;
      const lfoFilterDepth = ctx.createGain();
      lfoFilterDepth.gain.value = 135;
      lfo.connect(lfoFilterDepth);
      lfoFilterDepth.connect(bandpass.frequency);

      const lfoAmpDepth = ctx.createGain();
      lfoAmpDepth.gain.value = 0.05;
      lfo.connect(lfoAmpDepth);
      lfoAmpDepth.connect(whooshGain.gain);

      whooshSource.connect(bandpass);
      bandpass.connect(whooshGain);
      whooshGain.connect(this.ambientGain);

      whooshSource.start();
      lfo.start();

      this.trafficNodes = [
        trafficSource,
        lowpass,
        rumbleGain,
        whooshSource,
        bandpass,
        whooshGain,
        lfo,
      ];
    }

    this.startBirdScheduler();
  }

  private startBirdScheduler(): void {
    if (this.birdTimerId !== null || typeof window === 'undefined') return;
    if (!this.mixPrefs.ambientEnabled) return;

    const scheduleNextChirp = () => {
      const delayMs = 2200 + Math.random() * 2800;
      this.birdTimerId = window.setTimeout(() => {
        this.birdTimerId = null;
        if (!this.isMuted && this.mixPrefs.ambientEnabled) {
          this.playBirdChirpCluster();
          scheduleNextChirp();
        }
      }, delayMs);
    };

    this.birdTimerId = window.setTimeout(() => {
      this.birdTimerId = null;
      if (!this.isMuted && this.mixPrefs.ambientEnabled) {
        this.playBirdChirpCluster();
        scheduleNextChirp();
      }
    }, 800);
  }

  private stopBirdScheduler(): void {
    if (this.birdTimerId !== null && typeof window !== 'undefined') {
      window.clearTimeout(this.birdTimerId);
      this.birdTimerId = null;
    }
  }

  private playBirdChirpCluster(): void {
    if (this.isMuted || !this.mixPrefs.ambientEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.ambientGain) return;

    const syllables = 2 + Math.floor(Math.random() * 3);
    const basePitch = 2500 + Math.random() * 1100;
    const now = ctx.currentTime;

    for (let i = 0; i < syllables; i++) {
      const start = now + i * (0.095 + Math.random() * 0.045);
      const duration = 0.065 + Math.random() * 0.035;

      const osc = ctx.createOscillator();
      const gain = ctx.createGain();

      osc.type = 'sine';
      const f1 = basePitch + (i % 2 === 0 ? 0 : 320);
      const f2 = f1 + 650 + Math.random() * 450;
      const f3 = f1 + 180;

      osc.frequency.setValueAtTime(f1, start);
      osc.frequency.exponentialRampToValueAtTime(f2, start + duration * 0.55);
      osc.frequency.exponentialRampToValueAtTime(f3, start + duration);

      gain.gain.setValueAtTime(0.0005, start);
      gain.gain.linearRampToValueAtTime(0.038, start + duration * 0.25);
      gain.gain.exponentialRampToValueAtTime(0.0005, start + duration);

      osc.connect(gain);
      gain.connect(this.ambientGain);

      osc.start(start);
      osc.stop(start + duration + 0.01);
    }
  }

  /**
   * Heavy Steel Grapple Clamp Latch Clunk when hook grabs a concrete building unit
   */
  public playCraneLatch(): void {
    this.ensureAmbientStarted();
    if (this.isMuted || !this.mixPrefs.craneSfxEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.sfxGain) return;

    const now = ctx.currentTime;

    // Metallic iron clamp resonant strike (two inharmonic partials)
    for (const [freq, decay, vol] of [
      [410, 0.09, 0.09],
      [965, 0.055, 0.055],
    ] as const) {
      const osc = ctx.createOscillator();
      const bp = ctx.createBiquadFilter();
      const gain = ctx.createGain();
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(freq, now);
      osc.frequency.exponentialRampToValueAtTime(freq * 0.68, now + decay);

      bp.type = 'bandpass';
      bp.frequency.value = freq * 1.1;
      bp.Q.value = 3.2;

      gain.gain.setValueAtTime(0.001, now);
      gain.gain.linearRampToValueAtTime(vol, now + 0.006);
      gain.gain.exponentialRampToValueAtTime(0.0006, now + decay);

      osc.connect(bp);
      bp.connect(gain);
      gain.connect(this.sfxGain);
      osc.start(now);
      osc.stop(now + decay + 0.015);
    }

    // Short pneumatic lock burst
    const noise = ctx.createBufferSource();
    noise.buffer = this.getWhiteNoiseBuffer(ctx);
    const hp = ctx.createBiquadFilter();
    hp.type = 'bandpass';
    hp.frequency.value = 1450;
    hp.Q.value = 1.4;
    const nGain = ctx.createGain();
    nGain.gain.setValueAtTime(0.001, now);
    nGain.gain.linearRampToValueAtTime(0.06, now + 0.008);
    nGain.gain.exponentialRampToValueAtTime(0.0008, now + 0.065);
    noise.connect(hp);
    hp.connect(nGain);
    nGain.connect(this.sfxGain);
    noise.start(now);
    noise.stop(now + 0.075);
  }

  /**
   * Layered Tower Crane Slewing Motor, Trolley-on-Rail Roll & Hydraulic Air-Brake Hiss
   */
  public playCraneSlew(durationSec = 0.34): void {
    this.ensureAmbientStarted();
    if (this.isMuted || !this.mixPrefs.craneSfxEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.sfxGain) return;

    const dur = Math.max(0.14, durationSec);
    const now = ctx.currentTime;

    // 1. Deep induction slewing drive motor
    const motorOsc = ctx.createOscillator();
    const subOsc = ctx.createOscillator();
    const motorFilter = ctx.createBiquadFilter();
    const motorGain = ctx.createGain();

    motorOsc.type = 'sawtooth';
    subOsc.type = 'sine';

    motorOsc.frequency.setValueAtTime(76, now);
    motorOsc.frequency.linearRampToValueAtTime(112, now + dur * 0.35);
    motorOsc.frequency.linearRampToValueAtTime(84, now + dur);

    subOsc.frequency.setValueAtTime(52, now);
    subOsc.frequency.linearRampToValueAtTime(68, now + dur * 0.4);
    subOsc.frequency.linearRampToValueAtTime(50, now + dur);

    motorFilter.type = 'lowpass';
    motorFilter.frequency.setValueAtTime(240, now);
    motorFilter.frequency.linearRampToValueAtTime(340, now + dur * 0.4);
    motorFilter.frequency.linearRampToValueAtTime(190, now + dur);

    motorGain.gain.setValueAtTime(0.001, now);
    motorGain.gain.linearRampToValueAtTime(0.07, now + 0.035);
    motorGain.gain.setValueAtTime(0.06, now + Math.max(0.04, dur - 0.05));
    motorGain.gain.exponentialRampToValueAtTime(0.0008, now + dur);

    motorOsc.connect(motorFilter);
    subOsc.connect(motorFilter);
    motorFilter.connect(motorGain);
    motorGain.connect(this.sfxGain);

    motorOsc.start(now);
    subOsc.start(now);
    motorOsc.stop(now + dur + 0.02);
    subOsc.stop(now + dur + 0.02);

    // 2. Rolling steel trolley rail rumble + hydraulic air-brake hiss at the end
    const railNoise = ctx.createBufferSource();
    railNoise.buffer = this.getWhiteNoiseBuffer(ctx);
    const railBp = ctx.createBiquadFilter();
    railBp.type = 'bandpass';
    railBp.frequency.setValueAtTime(380, now);
    railBp.frequency.linearRampToValueAtTime(520, now + dur * 0.5);
    railBp.frequency.linearRampToValueAtTime(1800, now + dur);
    railBp.Q.value = 1.6;

    const railGain = ctx.createGain();
    railGain.gain.setValueAtTime(0.001, now);
    railGain.gain.linearRampToValueAtTime(0.032, now + 0.04);
    railGain.gain.setValueAtTime(0.028, now + Math.max(0.05, dur - 0.06));
    // Air-brake "psshh" puff as trolley halts
    railGain.gain.linearRampToValueAtTime(0.052, now + Math.max(0.06, dur - 0.03));
    railGain.gain.exponentialRampToValueAtTime(0.0006, now + dur + 0.06);

    railNoise.connect(railBp);
    railBp.connect(railGain);
    railGain.connect(this.sfxGain);
    railNoise.start(now);
    railNoise.stop(now + dur + 0.08);
  }

  /**
   * Braided Steel Hoist Cable Winch & Damped Drum Ratchet (replacing raw square clicks)
   */
  public playCraneWinch(direction: 'down' | 'up', durationSec = 0.28): void {
    this.ensureAmbientStarted();
    if (this.isMuted || !this.mixPrefs.craneSfxEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.sfxGain) return;

    const dur = Math.max(0.12, durationSec);
    const now = ctx.currentTime;

    // Smooth electric hoist cable hum
    const winchOsc = ctx.createOscillator();
    const filter = ctx.createBiquadFilter();
    const gain = ctx.createGain();

    winchOsc.type = 'triangle';
    const startFreq = direction === 'up' ? 128 : 210;
    const endFreq = direction === 'up' ? 225 : 132;

    winchOsc.frequency.setValueAtTime(startFreq, now);
    winchOsc.frequency.exponentialRampToValueAtTime(endFreq, now + dur);

    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(360, now);
    filter.Q.value = 1.6;

    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.075, now + 0.025);
    gain.gain.exponentialRampToValueAtTime(0.001, now + dur);

    winchOsc.connect(filter);
    filter.connect(gain);
    gain.connect(this.sfxGain);

    winchOsc.start(now);
    winchOsc.stop(now + dur + 0.02);

    // Filtered metallic cable-sheave ticks (organic, never buzzy)
    const ticks = dur < 0.18 ? 2 : 3;
    const noiseBuf = this.getWhiteNoiseBuffer(ctx);
    for (let i = 0; i < ticks; i++) {
      const tickTime = now + (i * dur) / ticks;
      const tickNoise = ctx.createBufferSource();
      tickNoise.buffer = noiseBuf;
      const tickBp = ctx.createBiquadFilter();
      tickBp.type = 'bandpass';
      tickBp.frequency.value = direction === 'up' ? 1100 + i * 110 : 980 - i * 85;
      tickBp.Q.value = 5.5;
      const tickGain = ctx.createGain();
      tickGain.gain.setValueAtTime(0.001, tickTime);
      tickGain.gain.linearRampToValueAtTime(0.032, tickTime + 0.004);
      tickGain.gain.exponentialRampToValueAtTime(0.0005, tickTime + 0.024);

      tickNoise.connect(tickBp);
      tickBp.connect(tickGain);
      tickGain.connect(this.sfxGain);
      tickNoise.start(tickTime);
      tickNoise.stop(tickTime + 0.03);
    }
  }

  /**
   * Weighted Concrete Slab Landing Thud, Dust Grit Crunch & Steel Grapple Release
   */
  public playCraneDropThud(): void {
    void mobileBridge.impactHeavy();
    this.ensureAmbientStarted();
    if (this.isMuted || !this.mixPrefs.craneSfxEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.sfxGain) return;

    const now = ctx.currentTime;

    // 1. Deep weighted concrete-on-concrete low thud
    const subOsc = ctx.createOscillator();
    const subGain = ctx.createGain();
    subOsc.type = 'sine';
    subOsc.frequency.setValueAtTime(106, now);
    subOsc.frequency.exponentialRampToValueAtTime(32, now + 0.24);

    subGain.gain.setValueAtTime(0.001, now);
    subGain.gain.linearRampToValueAtTime(0.26, now + 0.01);
    subGain.gain.exponentialRampToValueAtTime(0.001, now + 0.26);

    subOsc.connect(subGain);
    subGain.connect(this.sfxGain);
    subOsc.start(now);
    subOsc.stop(now + 0.27);

    // 2. Concrete dust / masonry grit crunch burst on contact
    const gritNoise = ctx.createBufferSource();
    gritNoise.buffer = this.getWhiteNoiseBuffer(ctx);
    const gritLp = ctx.createBiquadFilter();
    gritLp.type = 'lowpass';
    gritLp.frequency.setValueAtTime(920, now);
    gritLp.frequency.exponentialRampToValueAtTime(220, now + 0.14);
    const gritGain = ctx.createGain();
    gritGain.gain.setValueAtTime(0.001, now);
    gritGain.gain.linearRampToValueAtTime(0.11, now + 0.008);
    gritGain.gain.exponentialRampToValueAtTime(0.0008, now + 0.15);
    gritNoise.connect(gritLp);
    gritLp.connect(gritGain);
    gritGain.connect(this.sfxGain);
    gritNoise.start(now);
    gritNoise.stop(now + 0.16);

    // 3. Metallic grapple hook unlatch clank + air-release hiss
    const clankOsc = ctx.createOscillator();
    const clankGain = ctx.createGain();
    clankOsc.type = 'triangle';
    clankOsc.frequency.setValueAtTime(520, now + 0.035);
    clankOsc.frequency.exponentialRampToValueAtTime(260, now + 0.12);

    clankGain.gain.setValueAtTime(0.001, now + 0.035);
    clankGain.gain.linearRampToValueAtTime(0.07, now + 0.045);
    clankGain.gain.exponentialRampToValueAtTime(0.0008, now + 0.13);

    clankOsc.connect(clankGain);
    clankGain.connect(this.sfxGain);
    clankOsc.start(now + 0.035);
    clankOsc.stop(now + 0.14);
  }

  /**
   * Short Walkie-Talkie Radio Squelch Chirp + Optional Construction Foreman Voice Callout
   */
  public playRadioCallout(event: RadioCalloutEvent, probability = 1): void {
    if (this.isMuted || !this.mixPrefs.voiceEnabled) return;
    if (probability < 1 && Math.random() > probability) return;

    const nowMs = Date.now();
    const minCooldown = event === 'level-clear' || event === 'out-of-moves' ? 400 : 2800;
    if (nowMs - this.lastRadioTimestamp < minCooldown) return;
    this.lastRadioTimestamp = nowMs;

    // 1. Authentic short walkie-talkie squelch beep (works on all platforms)
    const ctx = this.getContext();
    if (ctx && this.masterGain) {
      const now = ctx.currentTime;
      const squelchNoise = ctx.createBufferSource();
      squelchNoise.buffer = this.getWhiteNoiseBuffer(ctx);
      const sqBp = ctx.createBiquadFilter();
      sqBp.type = 'bandpass';
      sqBp.frequency.value = 2100;
      sqBp.Q.value = 2.4;
      const sqGain = ctx.createGain();
      sqGain.gain.setValueAtTime(0.001, now);
      sqGain.gain.linearRampToValueAtTime(0.045, now + 0.008);
      sqGain.gain.exponentialRampToValueAtTime(0.0008, now + 0.055);
      squelchNoise.connect(sqBp);
      sqBp.connect(sqGain);
      sqGain.connect(this.masterGain);
      squelchNoise.start(now);
      squelchNoise.stop(now + 0.06);

      const chirp = ctx.createOscillator();
      const chirpGain = ctx.createGain();
      chirp.type = 'sine';
      const isAlert = event === 'vip-warning' || event === 'height-cap' || event === 'out-of-moves';
      chirp.frequency.setValueAtTime(isAlert ? 980 : 1240, now + 0.02);
      chirp.frequency.setValueAtTime(isAlert ? 780 : 1560, now + 0.065);
      chirpGain.gain.setValueAtTime(0.001, now + 0.02);
      chirpGain.gain.linearRampToValueAtTime(0.045, now + 0.028);
      chirpGain.gain.exponentialRampToValueAtTime(0.0008, now + 0.11);
      chirp.connect(chirpGain);
      chirpGain.connect(this.masterGain);
      chirp.start(now + 0.02);
      chirp.stop(now + 0.12);
    }

    // 2. Spoken Foreman Walkie-Talkie Callout via Web Speech API (if supported)
    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      try {
        const lines = RADIO_LINES[event];
        const line = lines[Math.floor(Math.random() * lines.length)];
        window.speechSynthesis.cancel();
        const utter = new SpeechSynthesisUtterance(line);
        utter.lang = 'en-US';
        utter.rate = 1.15;
        utter.pitch = 0.88;
        utter.volume = 0.65;
        window.speechSynthesis.speak(utter);
      } catch {
        // Gracefully fall back to squelch chirp only
      }
    }
  }

  private lastYellTimestamp = 0;

  /**
   * Playful synthesized multi-formant character yells when a balcony's residents get hit by shadow,
   * overheat in direct sun (Shade-Seekers), or cheer in relief when sunlight returns!
   */
  public playBalconyYell(kind: 'regular' | 'vip' | 'heat' | 'relieved', count = 1): void {
    this.ensureAmbientStarted();
    if (this.isMuted || (!this.mixPrefs.craneSfxEnabled && !this.mixPrefs.voiceEnabled)) return;

    const nowMs = Date.now();
    const minCooldown = kind === 'relieved' ? 420 : 650;
    if (nowMs - this.lastYellTimestamp < minCooldown) return;
    this.lastYellTimestamp = nowMs;

    const ctx = this.getContext();
    if (!ctx || !this.sfxGain) return;

    const now = ctx.currentTime;
    const voices = Math.min(kind === 'vip' ? 2 : 3, Math.max(1, count));

    for (let v = 0; v < voices; v++) {
      const start = now + v * (kind === 'vip' ? 0.14 : 0.085);
      const dur =
        kind === 'relieved' ? 0.24 : kind === 'heat' ? 0.3 : kind === 'vip' ? 0.22 : 0.26;

      // Saw/triangle vocal glottal carrier passed through vowel formant bandpass filters
      const osc = ctx.createOscillator();
      const vib = ctx.createOscillator();
      const vibGain = ctx.createGain();
      const formant1 = ctx.createBiquadFilter();
      const formant2 = ctx.createBiquadFilter();
      const amp = ctx.createGain();

      osc.type = kind === 'relieved' ? 'triangle' : 'sawtooth';
      const basePitch =
        kind === 'vip'
          ? 340 + v * 65
          : kind === 'heat'
          ? 240 - v * 28
          : kind === 'relieved'
          ? 310 + v * 55
          : 215 + v * 58 + Math.random() * 25;

      osc.frequency.setValueAtTime(basePitch, start);
      if (kind === 'relieved') {
        // Cheerful upward "WOO!" contour
        osc.frequency.exponentialRampToValueAtTime(basePitch * 1.48, start + dur * 0.55);
        osc.frequency.exponentialRampToValueAtTime(basePitch * 1.32, start + dur);
      } else if (kind === 'heat') {
        // Overheated drooping groan "UGHH!"
        osc.frequency.exponentialRampToValueAtTime(basePitch * 0.72, start + dur);
      } else if (kind === 'vip') {
        // Sharp indignant double-pitch shout "HEY!"
        osc.frequency.exponentialRampToValueAtTime(basePitch * 1.38, start + dur * 0.28);
        osc.frequency.exponentialRampToValueAtTime(basePitch * 0.92, start + dur);
      } else {
        // Classic cartoon balcony yell "HEY! MOVE IT!"
        osc.frequency.exponentialRampToValueAtTime(basePitch * 1.28, start + dur * 0.22);
        osc.frequency.exponentialRampToValueAtTime(basePitch * 0.84, start + dur);
      }

      vib.type = 'sine';
      vib.frequency.value = kind === 'vip' ? 28 : 19;
      vibGain.gain.value = kind === 'relieved' ? 9 : 14;
      vib.connect(vibGain);
      vibGain.connect(osc.frequency);

      // Vowel formants ("EH/AY" for hey, "AH/UH" for heat, "OO" for relieved cheer)
      formant1.type = 'bandpass';
      formant1.frequency.setValueAtTime(
        kind === 'relieved' ? 520 : kind === 'heat' ? 680 : 780,
        start
      );
      formant1.Q.value = 3.2;

      formant2.type = 'bandpass';
      formant2.frequency.setValueAtTime(
        kind === 'relieved' ? 1120 : kind === 'heat' ? 1240 : 1850,
        start
      );
      formant2.Q.value = 4.0;

      const peakGain = kind === 'vip' ? 0.14 : kind === 'relieved' ? 0.1 : 0.125;
      amp.gain.setValueAtTime(0.0008, start);
      amp.gain.linearRampToValueAtTime(peakGain, start + 0.025);
      amp.gain.exponentialRampToValueAtTime(peakGain * 0.72, start + dur * 0.65);
      amp.gain.exponentialRampToValueAtTime(0.0008, start + dur);

      osc.connect(formant1);
      osc.connect(formant2);
      formant1.connect(amp);
      formant2.connect(amp);
      amp.connect(this.sfxGain);

      osc.start(start);
      vib.start(start);
      osc.stop(start + dur + 0.02);
      vib.stop(start + dur + 0.02);
    }

    // Optional short comic spoken exclamation if Foreman Radio/Voices channel is enabled
    if (
      this.mixPrefs.voiceEnabled &&
      typeof window !== 'undefined' &&
      'speechSynthesis' in window &&
      kind !== 'relieved' &&
      nowMs - this.lastRadioTimestamp > 3200
    ) {
      try {
        this.lastRadioTimestamp = nowMs;
        const phrases =
          kind === 'vip'
            ? ['Hey! VIP balcony here!', 'My golden view! Move it!']
            : kind === 'heat'
            ? ['Too hot! Need shade!', 'We are melting up here!']
            : ['Hey! You blocked my sun!', 'Move that block!', 'Whoa, my balcony!'];
        const utter = new SpeechSynthesisUtterance(
          phrases[Math.floor(Math.random() * phrases.length)]
        );
        utter.lang = 'en-US';
        utter.rate = 1.24;
        utter.pitch = kind === 'vip' ? 1.28 : kind === 'heat' ? 0.92 : 1.08;
        utter.volume = 0.58;
        window.speechSynthesis.speak(utter);
      } catch {
        // Ignore restricted WebView speech errors
      }
    }
  }

  public playToggle(
    isVisibleNow: boolean,
    coords: [number, number, number]
  ): void {
    void mobileBridge.impactMedium();
    this.ensureAmbientStarted();
    if (this.isMuted || !this.mixPrefs.craneSfxEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.sfxGain) return;

    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const harmonic = ctx.createOscillator();
    const gain = ctx.createGain();

    const coordOffset =
      (coords[0] + 1) * 35 + (coords[1] + 1) * 70 + (coords[2] + 1) * 20;
    const baseFreq = isVisibleNow ? 520 + coordOffset : 420 + coordOffset;

    osc.type = 'sine';
    harmonic.type = 'triangle';

    osc.frequency.setValueAtTime(baseFreq, now);
    osc.frequency.exponentialRampToValueAtTime(
      isVisibleNow ? baseFreq * 1.25 : baseFreq * 0.78,
      now + 0.14
    );

    harmonic.frequency.setValueAtTime(baseFreq * 2.0, now);
    harmonic.frequency.exponentialRampToValueAtTime(baseFreq * 1.5, now + 0.12);

    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.085, now + 0.012);
    gain.gain.exponentialRampToValueAtTime(0.0008, now + 0.16);

    osc.connect(gain);
    harmonic.connect(gain);
    gain.connect(this.sfxGain);

    osc.start(now);
    harmonic.start(now);
    osc.stop(now + 0.17);
    harmonic.stop(now + 0.17);
  }

  public playHover(): void {
    void mobileBridge.impactLight();
    this.ensureAmbientStarted();
    if (this.isMuted || !this.mixPrefs.craneSfxEnabled) return;
    const ctx = this.getContext();
    if (!ctx || !this.sfxGain) return;

    const now = ctx.currentTime;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();

    osc.type = 'sine';
    osc.frequency.setValueAtTime(920, now);
    osc.frequency.exponentialRampToValueAtTime(640, now + 0.035);

    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(0.025, now + 0.005);
    gain.gain.exponentialRampToValueAtTime(0.0005, now + 0.04);

    osc.connect(gain);
    gain.connect(this.sfxGain);

    osc.start(now);
    osc.stop(now + 0.045);
  }

  public playPuzzleSolved(): void {
    void mobileBridge.notifySuccess();
    this.ensureAmbientStarted();
    if (this.isMuted) return;
    const ctx = this.getContext();
    if (!ctx || !this.masterGain) return;

    const notes = [523.25, 659.25, 783.99, 1046.5, 1318.5];
    const now = ctx.currentTime;

    notes.forEach((freq, idx) => {
      const start = now + idx * 0.075;
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();

      osc.type = 'triangle';
      osc.frequency.setValueAtTime(freq, start);

      gain.gain.setValueAtTime(0.001, start);
      gain.gain.linearRampToValueAtTime(0.11, start + 0.02);
      gain.gain.exponentialRampToValueAtTime(0.0008, start + 0.65);

      osc.connect(gain);
      gain.connect(this.masterGain!);

      osc.start(start);
      osc.stop(start + 0.68);
    });
  }
}

export const soundFX = new CityAudioManager();
