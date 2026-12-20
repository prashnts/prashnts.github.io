# sound: sound made by code in the browser (Web Audio), nothing recorded. Voices that follow numbers every frame
# (a stepper's full-step tone, a fan's whirr, a nib's scratch) and one-shot hits (a clack, a magnet's snap, a tick).
# Everything is scheduled at a given time, so the same calls play live or render a file (OfflineAudioContext).
#
#   snd = new Sound ctx                       live: new AudioContext() made in a click; or an OfflineAudioContext
#   v = snd.stepper(); every frame: snd.at = t; v.set hz, level
#   snd.hit 'clack'
#
# Notes: note('Eb4') -> Hz; score('@126 Bb2:.5 Eb3:1 | ...', legato) -> [{t, dur, hz}] (s).

HITS =                                          # one-shot recipes: noise bursts (band Hz, s, gain), tones (Hz -> Hz, s, gain)
  # limn's, recorded 2026-12-19 (the desk's mic; levels as there): the dock's clack, the loudest it makes (peak 0 dBFS,
  # ~-6 over 20 ms): a crack to 22 kHz, a knock near 1 kHz, the holder rattling low ~120 ms
  clack: [{noise: 1800, q: 0.35, dur: 0.03, gain: 2.8}, {noise: 5000, q: 1.2, dur: 0.02, gain: 0.9},
          {noise: 12000, q: 0.3, dur: 0.012, gain: 0.6}, {tone: 1000, to: 960, dur: 0.07, gain: 0.5},
          {tone: 160, to: 120, dur: 0.16, gain: 1.2}, {tone: 230, to: 205, dur: 0.11, gain: 0.5}]
  # the head's magnets taking a tool: a sharp tick (peak ~-10, hardly any body)
  snap:   [{noise: 2600, q: 0.5, dur: 0.008, gain: 0.45}, {tone: 300, to: 260, dur: 0.03, gain: 0.04}]
  # K's detent and the plate pressing: small knocks (peak ~-17)
  click:  [{noise: 3300, q: 1.5, dur: 0.008, gain: 0.3}, {tone: 2000, to: 1900, dur: 0.02, gain: 0.05}]
  tick:   [{noise: 6000, q: 3, dur: 0.005, gain: 0.35}]
  # a homing pass stopped dead on its switch (the desk's mic, 12-19: ~14 dB over the move, broad to 2.5 kHz)
  knock:  [{noise: 900, q: 0.6, dur: 0.03, gain: 1.1}, {noise: 2200, q: 0.8, dur: 0.015, gain: 0.4},
           {tone: 170, to: 110, dur: 0.09, gain: 0.5}]
  # not recorded yet: guesses, kept quiet
  thud:   [{tone: 120, to: 70, dur: 0.12, gain: 0.15}, {noise: 700, q: 0.8, dur: 0.04, gain: 0.1}]
  swish:  [{noise: 2500, q: 0.5, dur: 0.45, gain: 0.08, swell: true}]

class Sound
  constructor: (@ctx, opts = {}) ->
    @at = 0                                     # the time the next calls are for (s, the context's clock)
    @out = @ctx.createGain()
    @out.gain.value = opts.volume ? 1             # the voices' levels: as recorded (dBFS on the desk's mic)
    clip = @ctx.createWaveShaper()             # a soft clip over 0.7 only: no compressor (Web Audio's adds makeup
    curve = new Float32Array 2048              # gain, which put every voice 6-10 dB over its recording)
    for i in [0...2048]
      x = i / 1023.5 - 1
      a = Math.abs x
      curve[i] = Math.sign(x) * (if a < 0.7 then a else 0.7 + 0.3 * Math.tanh((a - 0.7) / 0.3))
    clip.curve = curve
    @chain @out, clip, @ctx.destination
    n = @ctx.sampleRate * 2
    @noiseBuf = @ctx.createBuffer 1, n, @ctx.sampleRate
    d = @noiseBuf.getChannelData 0
    seed = 1
    for i in [0...n]                            # the same noise every time (a rendered file stays the same)
      seed = (seed * 16807) % 2147483647
      d[i] = seed / 1073741823.5 - 1

  noise: ->
    src = @ctx.createBufferSource()
    src.buffer = @noiseBuf
    src.loop = true
    src.start @at
    src

  filter: (type, hz, q = 0.7, gain = 0) ->
    f = @ctx.createBiquadFilter()
    f.type = type
    f.frequency.value = hz
    f.Q.value = q
    f.gain.value = gain
    f

  chain: (nodes...) ->
    nodes[i].connect nodes[i + 1] for i in [0...nodes.length - 1]
    nodes[nodes.length - 1]

  glide: (param, v, tau = 0.012) -> param.setTargetAtTime v, @at, tau

  # a stepper: the lines a stepper sings, each its own sine, plus its rumble (noise, 80-400 Hz). set(hz, a): hz its
  # full steps a second; a: amplitudes (as a sine's peak, the output's full scale 1) of `whine` (16 hz: the
  # microsteps), `half` (hz / 2), `full` (hz), `three` (1.5 hz), `two` (2 hz) and `rumble` (rms); the caller gives
  # them by speed (limn's: recorded, js/hero/sounds.coffee)
  stepper: ->
    parts = {}
    for [name, mult] in [['whine', 16], ['half', 0.5], ['full', 1], ['three', 1.5], ['two', 2]]
      o = @ctx.createOscillator()
      o.type = 'sine'
      g = @ctx.createGain()
      g.gain.value = 0
      @chain o, g, @out
      o.start @at
      parts[name] = {o, g, mult}
    rg = @ctx.createGain()
    rg.gain.value = 0
    @chain @noise(), @filter('highpass', 80, 0.7), @filter('lowpass', 400, 0.7), rg, @out
    rumbleK = 1 / (0.577 * Math.sqrt(340 / (@ctx.sampleRate / 2)))   # white noise's rms in the band -> 1
    set: (hz, a) =>
      for name, p of parts
        f = hz * p.mult
        ok = f > 20 and f < Math.min(17000, @ctx.sampleRate / 2 - 500)
        @glide p.o.frequency, Math.max(20, Math.min(f, 17000))
        @glide p.g.gain, (if ok then a[name] or 0 else 0), 0.02
      @glide rg.gain, (a.rumble or 0) * rumbleK, 0.03

  # a blower: its blades' tones (amplitudes as a sine's peak) and a little air; speed 0..1 (spins up in ~1 s,
  # its tones rising with it)
  whir: (blades = [[1875, 0.0123], [4508, 0.0011]], air = 0.002) ->
    g = @ctx.createGain()
    g.gain.value = 0
    ag = @ctx.createGain()
    ag.gain.value = air / (0.577 * Math.sqrt(800 / (@ctx.sampleRate / 2)))
    @chain @noise(), @filter('bandpass', 700, 0.9), ag, g
    tones = for [hz, amp] in blades
      o = @ctx.createOscillator()
      o.type = 'sine'
      og = @ctx.createGain()
      og.gain.value = amp
      @chain o, og, g
      o.start @at
      [o, hz]
    g.connect @out
    set: (speed, level = 1) =>
      tau = 0.3
      @glide o.frequency, Math.max(20, hz * (0.55 + 0.45 * speed)), tau for [o, hz] in tones
      @glide g.gain, level * Math.min(1, speed * 1.6), tau

  # a nib on paper: a soft hiss, louder with speed
  scratch: ->
    g = @ctx.createGain()
    g.gain.value = 0
    @chain @noise(), @filter('highpass', 1600, 0.6), @filter('peaking', 4200, 1.2, 6), g, @out
    set: (level) => @glide g.gain, level * 0.06, 0.02

  # a piezo buzzer's beep (a square wave, its edges softened by the disc): hz for ms, `delay` s from now
  beep: (hz, ms, gain = 1, delay = 0) ->
    t = @at + delay
    o = @ctx.createOscillator()
    o.type = 'square'
    o.frequency.value = hz
    env = @ctx.createGain()
    env.gain.setValueAtTime 0, t
    env.gain.linearRampToValueAtTime 0.05 * gain, t + 0.002
    env.gain.setValueAtTime 0.05 * gain, t + ms / 1000
    env.gain.linearRampToValueAtTime 0, t + ms / 1000 + 0.004
    o.start t
    o.stop t + ms / 1000 + 0.02
    @chain o, @filter('lowpass', 9000, 0.7), env, @out
    return

  hit: (kind, gain = 1) ->
    for p in HITS[kind] or []
      t = @at + (p.at or 0)
      env = @ctx.createGain()
      env.gain.setValueAtTime 0, t
      if p.swell
        env.gain.linearRampToValueAtTime p.gain * gain, t + p.dur * 0.4
      else
        env.gain.linearRampToValueAtTime p.gain * gain, t + 0.0015
      env.gain.exponentialRampToValueAtTime 0.0001, t + p.dur
      if p.noise
        src = @ctx.createBufferSource()
        src.buffer = @noiseBuf
        src.start t, (t * 7.3) % 1.5
        src.stop t + p.dur + 0.05
        @chain src, @filter('bandpass', p.noise, p.q or 1), env, @out
      else
        o = @ctx.createOscillator()
        o.type = 'sine'
        o.frequency.setValueAtTime p.tone, t
        o.frequency.exponentialRampToValueAtTime p.to or p.tone, t + p.dur
        o.start t
        o.stop t + p.dur + 0.05
        @chain o, env, @out
    return

# ---- notes and scores (as limn's tunes.py writes them) --------------------------------------------------------------

note = (name) ->                                 # 'Eb4', 'Cs5', 'A3' -> Hz; 'R' -> 0
  m = name.match /^([A-G])(s|b|#)?(-?\d)$/
  return 0 unless m
  semis = {C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11}[m[1]] + (if m[2] is 'b' then -1 else if m[2] then 1 else 0)
  midi = 12 * (+m[3] + 1) + semis
  440 * 2 ** ((midi - 69) / 12)

score = (text, legato = 0.85, bpm = 120) ->     # 'NOTE:BEATS[:LEGATO]' tokens, @BPM, | bars -> [{t, dur, hz}]
  out = []
  t = 0
  for tok in text.replace(/\|/g, ' ').split(/\s+/) when tok
    if tok[0] is '@'
      bpm = parseFloat tok[1..]
      continue
    [name, beats, leg] = tok.split ':'
    len = parseFloat(beats) * 60 / bpm
    hz = note name
    out.push {t, dur: len * (if leg then parseFloat(leg) else legato), hz} if hz
    t += len
  out.end = t
  out

module.exports = {Sound, note, score, HITS}
