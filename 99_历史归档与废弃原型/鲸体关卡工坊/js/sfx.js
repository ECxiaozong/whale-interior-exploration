const sounds = {
  jump: [['square', 330, 660, 0.09, 0.06]],
  land: [['noise', 480, 140, 0.08, 0.09]],
  air: [
    ['triangle', 620, 190, 0.1, 0.13],
    ['square', 990, 660, 0.04, 0.04],
  ],
  hard: [
    ['square', 120, 42, 0.17, 0.13],
    ['noise', 1800, 220, 0.09, 0.14],
  ],
  soft: [
    ['triangle', 180, 48, 0.12, 0.14],
    ['noise', 260, 90, 0.08, 0.1],
  ],
  crack: [
    ['noise', 2100, 460, 0.15, 0.16],
    ['square', 380, 80, 0.08, 0.07],
  ],
  puff: [
    ['triangle', 170, 560, 0.12, 0.16],
    ['square', 480, 770, 0.04, 0.035, 0.07],
  ],
  suction: [['triangle', 490, 115, 0.085, 0.15]],
  unplug: [
    ['square', 392, 392, 0.12, 0.055],
    ['square', 494, 494, 0.12, 0.055, 0.05],
    ['triangle', 784, 784, 0.24, 0.13, 0.1],
  ],
  dissolve: [
    ['triangle', 260, 470, 0.08, 0.13],
    ['triangle', 400, 650, 0.08, 0.1, 0.08],
    ['triangle', 530, 920, 0.07, 0.08, 0.16],
  ],
  plate: [['square', 230, 380, 0.06, 0.09]],
  tick: [['square', 920, 690, 0.035, 0.035]],
  gate: [
    ['noise', 470, 1200, 0.18, 0.09],
    ['triangle', 160, 480, 0.2, 0.13],
  ],
  death: [
    ['square', 450, 59, 0.24, 0.1],
    ['noise', 1700, 100, 0.15, 0.13],
  ],
  exit: [
    ['triangle', 440, 660, 0.13, 0.11],
    ['triangle', 660, 990, 0.2, 0.1, 0.09],
  ],
};

export class Sfx {
  constructor() {
    this.enabled = true;
    try {
      this.enabled = globalThis.localStorage?.getItem('whaleforge-sound') !== 'off';
    } catch {}
  }

  toggle() {
    this.enabled = !this.enabled;
    try {
      globalThis.localStorage?.setItem('whaleforge-sound', this.enabled ? 'on' : 'off');
    } catch {}
    if (this.enabled) this.unlock();
    if (this.master) this.master.gain.value = this.enabled ? 0.48 : 0;
  }

  unlock() {
    if (!this.enabled) return;
    const Audio = globalThis.window?.AudioContext ?? globalThis.window?.webkitAudioContext;
    if (!Audio) return;
    try {
      if (!this.context) {
        const ctx = new Audio();
        this.context = ctx;
        this.master = ctx.createGain();
        this.master.gain.value = 0.48;
        this.master.connect(ctx.destination);
        this.noise = ctx.createBuffer(1, Math.ceil(ctx.sampleRate * 0.26), ctx.sampleRate);
        const samples = this.noise.getChannelData(0);
        for (let i = 0; i < samples.length; i += 4) {
          samples.fill(Math.random() * 2 - 1, i, i + 4);
        }
      }
      if (this.context.state === 'suspended') this.context.resume().catch(() => {});
    } catch {}
  }

  play(name) {
    const ctx = this.context;
    if (!this.enabled || ctx?.state !== 'running') return;
    for (const [wave, from, to, duration, volume, delay = 0] of sounds[name] ?? []) {
      const start = ctx.currentTime + delay;
      const end = start + duration;
      const gain = ctx.createGain();
      gain.gain.setValueAtTime(0.001, start);
      gain.gain.exponentialRampToValueAtTime(volume, start + 0.008);
      gain.gain.exponentialRampToValueAtTime(0.001, end);
      gain.connect(this.master);
      let voice;
      if (wave === 'noise') {
        voice = ctx.createBufferSource();
        voice.buffer = this.noise;
        const filter = ctx.createBiquadFilter();
        filter.type = 'lowpass';
        filter.frequency.setValueAtTime(from, start);
        filter.frequency.exponentialRampToValueAtTime(to, end);
        voice.connect(filter).connect(gain);
      } else {
        voice = ctx.createOscillator();
        voice.type = wave;
        voice.frequency.setValueAtTime(from, start);
        voice.frequency.exponentialRampToValueAtTime(to, end);
        voice.connect(gain);
      }
      voice.start(start);
      voice.stop(end);
    }
  }
}
