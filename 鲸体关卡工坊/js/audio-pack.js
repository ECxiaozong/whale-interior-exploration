// The campaign tracks loop over their complete decoded PCM buffers. Opus preskip and
// end trimming are handled by the decoder, without restarting a media element.
export const acts = [
  '01_mouth_daylight',
  '02_stomach_acid_drip',
  '03_lung_wind_chime',
  '04_heart_pulse_chamber',
  '05_brain_mirror_dream',
  '06_requiem_whale_chase',
  '07_morning_shore_epilogue',
];
export const cues = {
  stepBone: 'hippo_step_bone',
  stepFlesh: 'hippo_step_flesh',
  jump: 'hippo_jump',
  land: 'hippo_land',
  push: 'hippo_push_box',
  hurt: 'hippo_hurt',
  death: 'hippo_death',
  orange: 'hippo_eat_orange',
  air: 'shrimp_shoot_air',
  hard: 'shrimp_shoot_hard',
  soft: 'shrimp_shoot_soft_muffled',
  waterShot: 'shrimp_shoot_water',
  crack: 'shrimp_break_rock',
  ignite: 'shrimp_ignite_candle',
  puff: 'puffer_inflate',
  deflate: 'puffer_deflate',
  wind: 'puffer_wind_float',
  poke: 'puffer_spike_poke',
  breach: 'puffer_water_breach',
  hat: 'octo_hat_pop',
  suction: 'octo_suction_attach',
  climb: 'octo_suction_climb',
  slip: 'octo_slip_mucus',
  unplug: 'octo_pull_plug',
  yank: 'octo_k17_heavy_yank',
  snap: 'teeth_snap',
  plate: 'plate_press',
  tick: 'plate_timer_tick',
  gate: 'gate_open',
  dissolve: 'salt_dissolve',
  altar: 'altar_save_chime',
  roar: 'whale_ghost_roar',
};
export class AudioPack {
  constructor() {
    this.enabled = true;
    try {
      this.enabled =
        globalThis.window?.localStorage?.getItem('whaleforge-sound') !== 'off';
    } catch {}
    this.buffers = new Map();
    this.generation = 0;
    this.act = 0;
  }

  unlock() {
    if (
      !this.enabled ||
      globalThis.navigator?.userActivation?.hasBeenActive === false
    )
      return;
    const Audio =
      globalThis.window?.AudioContext ?? globalThis.window?.webkitAudioContext;
    if (!Audio) return;
    try {
      if (!this.context) {
        this.context = new Audio();
        this.master = this.context.createGain();
        this.master.gain.value = 0.75;
        this.master.connect(this.context.destination);
      }
      if (this.context.state === 'suspended')
        this.context
          .resume()
          .then(() => this.syncMusic())
          .catch(() => {});
      else this.syncMusic();
      if (!this.warming) {
        this.warming = true;
        for (const name of Object.values(cues)) this.buffer(name);
      }
    } catch {}
  }

  toggle() {
    this.enabled = !this.enabled;
    try {
      globalThis.window?.localStorage?.setItem(
        'whaleforge-sound',
        this.enabled ? 'on' : 'off',
      );
    } catch {}
    if (this.master) this.master.gain.value = this.enabled ? 0.75 : 0;
    this.stopMusic();
    if (this.enabled) this.unlock();
  }

  buffer(name) {
    if (!this.buffers.has(name)) {
      const pending = fetch('assets/requiem/audio/' + name + '.ogg')
        .then((response) => {
          if (!response.ok) throw Error(response.statusText);
          return response.arrayBuffer();
        })
        .then((bytes) => this.context.decodeAudioData(bytes))
        .catch(() => {
          this.buffers.delete(name);
          return null;
        });
      this.buffers.set(name, pending);
    }
    return this.buffers.get(name);
  }

  voice(buffer, loop, volume) {
    const source = this.context.createBufferSource(),
      gain = this.context.createGain();
    gain.gain.value = volume;
    source.buffer = buffer;
    source.loop = loop;
    source.connect(gain).connect(this.master);
    source.onended = () => {
      source.disconnect();
      gain.disconnect();
    };
    source.start();
    return source;
  }

  async play(cue) {
    const name = cues[cue === 'exit' ? 'gate' : cue];
    if (!name || !this.enabled || this.context?.state !== 'running') return;
    const generation = this.generation;
    const buffer = await this.buffer(name);
    if (
      buffer &&
      this.enabled &&
      this.context.state === 'running' &&
      generation === this.generation
    )
      this.voice(
        buffer,
        false,
        ['stepBone', 'stepFlesh', 'climb', 'wind'].includes(cue) ? 0.36 : 0.8,
      );
  }

  stopMusic() {
    this.generation++;
    this.music?.stop();
    this.music = null;
    this.playingAct = 0;
    this.pending = false;
  }

  setAct(act) {
    if (this.act === act) return;
    // Keep the old track looping until its successor has finished decoding.
    if (!act) this.stopMusic();
    else {
      this.generation++;
      this.pending = false;
    }
    this.act = act;
    this.syncMusic();
  }

  async syncMusic() {
    const name = acts[this.act - 1];
    if (
      !name ||
      this.playingAct === this.act ||
      this.pending ||
      !this.enabled ||
      this.context?.state !== 'running'
    )
      return;
    this.pending = true;
    const generation = this.generation;
    const buffer = await this.buffer(name);
    if (generation !== this.generation) return;
    this.pending = false;
    if (buffer && this.context.state === 'running') {
      const previous = this.music;
      this.music = this.voice(buffer, true, 0.5);
      this.playingAct = this.act;
      previous?.stop();
    }
  }
}
