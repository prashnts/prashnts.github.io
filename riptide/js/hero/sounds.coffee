# sounds: limn as it sounds, made from how it moves (lib/sound). CoreXY: motor A runs X+Y, B X-Y, a full step every
# 0.16 mm, so a motor sings at its speed / 0.16 (heard best 14-71 mm/s, faint past 80: the 12-08 ear tests); Z, a
# 0.5 mm lead, steps every 0.0025 mm (a whine); K's micro stepper buzzes; the blowers whirr with the vacuum; the nib
# hisses on paper. The dock clacks as a tool goes in, the head's magnets snap one on, the frame's magnets snap it
# down. Tunes are moves, as MOTOR_TUNE plays them: a note runs its motor at the speed that sings it. Methods of Hero.

{smooth} = require 'vec'
{Sound, score, note} = require 'sound'

FULL = 0.16                                     # mm a full step, motors A and B
Z_FULL = 0.0025

ramp = (a, b, v) -> smooth (v - a) / (b - a)
VOLUME = 0.8                                    # the whole at its slider's top (the user: a bit lower than as recorded)

# a note shaken in place (MOTOR_TUNE MODE=shake WAVE=tri): its tone and the motor's body. Not recorded yet: by ear
# AMP 8 is about a slow move's loudest (the full steps at 20 mm/s), the 12-08 tests
shaken = (amp) -> {full: 0.034 * amp, two: 0.008 * amp, half: 0.003 * amp, rumble: 0.003 * amp}

# One motor's lines by its speed (mm/s), dBFS as limn's recording had them (2026-12-19, the Jabra at the desk; X moves
# were both motors: 3 dB taken off; A alone at 30 and 60). limn's frame rings near 125 Hz: the full steps at 20 mm/s
# and their half at 40 are its loudest; the microsteps' whine leads only when slow.
SPEED =  [0,   5,   10,  20,  30,  40,  60,  70,  120, 250]
LINES =
  whine: [-99, -40, -33.5, -47.6, -53.1, -69.6, -56.7, -65.8, -90, -99]
  half:  [-99, -99, -85, -63.4, -67.6, -28.9, -36.6, -36.4, -56.3, -55]
  full:  [-99, -90, -64, -27.5, -35, -30, -41.4, -46.2, -38.1, -45]
  three: [-99, -99, -80.1, -42.8, -48.4, -41.7, -70, -70.9, -70, -80]
  two:   [-99, -99, -57.9, -39.1, -94.6, -79.9, -51.8, -70, -75.6, -80]
  rumble:[-99, -99, -60.8, -46.1, -48.5, -44.2, -44.7, -48.5, -48.2, -50]

lines = (v) ->                                  # amplitudes at speed v, between the measured speeds (log speed)
  out = {}
  if v < 0.5
    out[k] = 0 for k of LINES
    return out
  i = 1
  i += 1 while i < SPEED.length - 1 and SPEED[i] < v
  a = Math.log(Math.max(v, 1))
  lo = Math.log(Math.max(SPEED[i - 1], 1))
  hi = Math.log(SPEED[i])
  w = Math.max(0, Math.min(1, (a - lo) / ((hi - lo) or 1)))
  for k, row of LINES
    db = row[i - 1] + (row[i] - row[i - 1]) * w
    out[k] = 10 ** (db / 20) * Math.min(1, v / 2)
  out

# a MOTOR_TUNE voice as limn's macros write it: 'NAME:MS:GAP,...' (R: a rest; @N: the shakes after it at most N
# microsteps) -> [{t, dur, hz, amp}] (s; amp: the swing against AMP 8's: Klipper drops a step and its reverse at each
# quick turn, so AMP N swings N - 2), oct octaves up
timed = (text, oct = 0, amp = 8) ->
  out = []
  t = 0
  for tok in text.split ','
    if tok[0] is '@'
      amp = Math.min amp, parseFloat tok[1..]
      continue
    [name, ms, gap] = tok.split ':'
    hz = note(name) * 2 ** oct
    out.push {t, dur: ms / 1000, hz, amp: (amp - 2) / 6} if hz
    t += (+ms + +(gap or 0)) / 1000
  out.end = t
  out

# Family Mart's door chime as _SHAKE_FMART plays it (limn klipper/buzzer.cfg, the user's notes; 2026-12-10/11): the
# melody (v1_motor) an octave down shaken in place on A (AMP 8, its end tapering), the bass moved on B and Z, and K,
# the key lock, on the bass too, with no tool on: into its window first, the notes sweep it edge to edge, then back
FM_V1 = 'D5:535:65,D5:535:65,B4:265:5,Cs5:130:5,D5:670:65,Cs5:210:60,Cs5:265:5,D5:174:5,Cs5:84:5,Gs5:174:5,' +
        'Fs5:1164:65,D5:210:60,D5:265:5,Cs5:130:5,D5:400:65,@6,D5:400:5,Cs5:400:5,@4,B4:265:5,A4:1075:5'
FM_V2 = 'D3:270:180,Fs3:270:180,A3:180:120,F3:257:171,A3:257:171,D4:170:114,E3:244:162,Gs3:244:162,' +
        'B3:162:108,Cs4:255:170,Gs3:170:114,F3:170:114,Cs3:85:56,D3:257:171,Fs3:257:171,A3:170:114,' +
        'E3:243:162,Gs3:243:162,R:270,A2:243:162,A2:150:255,A2:80:190'

# K, the key lock's micro stepper: a full step 1/90 of limn's old K unit; fmart's bass ran it 3 -> 8.9 -> 6 units,
# 4.4 mm of rack (12-11). K_LOCK: one speed, no ramp, the whole stroke in 2 s (8 units/s since 12-13, ~720 Hz): the
# drawn rack's 7.54 mm (0: open, 7.54: locked) in 2 s too. fmart's window here 1.9..5 mm, K going there at that speed
K_STEP = 4.4 / 824                              # mm a full step: the bass is 824 of them
K_V = 7.54 / 2                                  # mm/s, the drawn rack
K_WIN = [1.9, 5.0]
K_IN = K_WIN[0] / K_V

# limn's New Year fanfare (ours, 2026-12-10; limn notebooks/motor-music-20261210/tunes.py), its second call:
# the melody on A, the bass on B
TUNES =
  fanfare:
    A: score '@126 Bb2:.5 Eb3:.5 G3:.5 Bb3:1.5 G3:.5 Bb3:.5 | Eb4:1 F4:1 G4:1.5 F4:.5 | Eb4:1 C4:1 D4:1 Bb3:1 | Eb4:3:.95', 0.8
    B: score '@126 Eb3:2 Bb2:2 | Ab2:2 G2:2 | Ab2:2 Bb2:2 | Eb3:3:.95', 0.85
    Z: score '@126 G4:4 | Ab4:2 G4:2 | Ab4:2 F4:2 | G4:3 R:1', 0.9   # v3: Z's descant, kept within +-1 mm
  fmart:
    shake: timed FM_V1, -1
    bass: timed FM_V2
  # the chirps a tool change ends with (MOTOR_CHIRP, shaken on A at AMP 4; limn klipper/buzzer.cfg)
  picked: {chirp: timed 'Bb4:70:10,Eb5:130', 0, 6}     # AMP 4 swings a third of AMP 8: louder here, by the user's ear
  returned: {chirp: timed 'Eb5:70:10,Bb4:130', 0, 6}
  done: {chirp: timed 'Eb5:60', 0, 6}

kSwept = (notes, t) ->                          # K at time t of the bass: swept in its window, edge to edge and back
  run = 0
  for n in notes
    break if t < n.t
    run += K_STEP * n.hz * Math.min(t - n.t, n.dur)
  w = K_WIN[1] - K_WIN[0]
  f = run % (2 * w)
  K_WIN[0] + (if f > w then 2 * w - f else f)

do (T = TUNES.fmart) ->                         # fmart's K: where its sweep ends, and the whole tune's length (s)
  T.end = Math.max T.shake.end, T.bass.end
  T.kEnd = kSwept T.bass, T.end
  T.length = K_IN + T.end + K_IN * T.kEnd / K_WIN[0]

moved = (notes, t, full = FULL, reach = Infinity) ->   # a moved voice at time t: mm from where it began (each note
  pos = 0                                       # heads back toward there, as MOTOR_TUNE's do, and turns at its reach)
  for n in notes
    break if t < n.t
    dir = if pos > 0 then -1 else 1
    d = full * n.hz * Math.min(t - n.t, n.dur)
    while d > 0
      room = reach - dir * pos
      step = Math.min d, Math.max(0, room)
      pos += dir * step
      d -= step
      dir = -dir if d > 0
  pos

playing = (notes, t) ->                         # the note sounding at t, if any
  for n in notes
    return null if t < n.t
    return n if t < n.t + n.dur
  null


module.exports =
  kSpeed: K_V
  soundOn: (ctx) ->
    @snd = new Sound ctx, {volume: VOLUME * (@volume ? 0.6)}
    ctx.suspend?() if @runs is false and not (ctx instanceof OfflineAudioContext)   # (paused: silent till it plays)
    @voices =
      A: @snd.stepper()
      B: @snd.stepper()
      Z: @snd.stepper()
      K: @snd.stepper()
      fan: @snd.whir()
      nib: @snd.scratch()
    @heard = null

  setVolume: (v) ->                             # the visitor's level, 0..1
    @volume = v
    @snd?.out.gain.setTargetAtTime VOLUME * v * (@ducked ? 1), @snd.ctx.currentTime, 0.05

  fastForward: -> (@paceK or 1) < 1 or @lapsing or @hurry   # a time-lapse: quieter, no beeps

  running: (going) ->                              # the player: frames come (or not); the sound with them
    @runs = going
    c = @snd?.ctx
    return unless c and not (c instanceof OfflineAudioContext)
    if going then c.resume?() else c.suspend?()

  soundOff: ->
    @snd?.ctx.close?() unless @snd?.ctx instanceof OfflineAudioContext
    @snd = @voices = null

  sfx: (kind, gain) ->                          # a time-lapse: a third as loud (they go through the ducked output:
    return unless @snd and @live                # what it takes off already is given back)
    @snd.hit kind, (gain ? 1) * (if @fastForward() then 0.3 / (@ducked ? 1) else 1)

  beeps: (list) ->                              # LIT's piezo, as M300 plays: each tone, then as long a silence
    return unless @snd and @live and not @fastForward()
    t = 0.08
    for [hz, ms] in list
      @snd.beep hz * @rate, ms / @rate, 1, t
      t += 2 * ms / 1000 / @rate
    return

  hear: (dt) ->                                 # every frame, dt real seconds since the last: voices from the motion
    return unless @snd
    duck = if @fastForward() then 0.2 else 1    # fast-forwarded: the motors and the chirps a fifth as loud
    if duck isnt (@ducked ? 1)
      @ducked = duck
      @snd.out.gain.setTargetAtTime VOLUME * (@volume ? 0.6) * duck, @snd.ctx.currentTime, 0.15
    m = @machine
    now = {X: m.X, Y: m.Y, Z: m.Z + (@zMesh or 0), k: @k}
    h = @heard
    @heard = now
    v = {A: 0, B: 0, Z: 0, K: 0, XY: 0}
    if h and dt > 0
      dX = (now.X - h.X) / dt
      dY = (now.Y - h.Y) / dt
      v.A = Math.abs dX + dY
      v.B = Math.abs dX - dY
      v.Z = Math.abs (now.Z - h.Z) / dt
      v.K = Math.abs (now.k - h.k) / dt
      v.XY = Math.hypot dX, dY
    V = @voices
    if (ts = @tuneSound)                        # a tune played in place: its notes, not what the frames moved (slowed
      r = @rate                                 # down, lower, as the moves are)
      if ts.A then V.A.set ts.A.hz * r, shaken(ts.A.amp) else @motorAt 'A', v.A
      @motorAt 'B', ts.B * FULL * r
      V.Z.set ts.Z * r, (if ts.Z then {whine: 0.003, full: 0.004} else {})
      V.K.set ts.K * r, (if ts.K then {full: 0.007, two: 0.002, whine: 0.001} else {})   # K: quiet (the desk's mic)
    else
      @motorAt 'A', v.A
      @motorAt 'B', v.B
      z = ramp(0.2, 1.5, v.Z)                  # Z: its whine high up (12.8 kHz at 2 mm/s), faint (the matrix's mics)
      V.Z.set v.Z / Z_FULL, {whine: 0.004 * z, full: 0.0015 * z}
      kv = if @kDrive then K_V * @rate else v.K         # a stroke: its note the whole 2 s, slipping at a stop or not
      k = ramp(0.3, 2, kv)                     # K: its stroke's one long note (not measured alone yet)
      V.K.set kv / K_STEP, {full: 0.004 * k, two: 0.0012 * k, whine: 0.0008 * k}   # near silent on the desk's mic (12-19)
    open = 0.6 + 0.4 * (@lid or 0)              # louder with the fan box open
    V.fan.set @vac or 0, open
    V.nib.set 0                                # off until a pen on paper is recorded (a guess was too much)

  motorAt: (name, v) ->                         # motor A or B at v mm/s (B a hair off: two motors beat, never double)
    @voices[name].set v / FULL * (if name is 'B' then 1.003 else 1), lines(v)

  # a tune as moves: its length (film s, the film plays at `pace`) and the head where its motors have taken it
  tuneLength: (name) ->
    T = TUNES[name]
    (T.chirp?.end ? T.length ? Math.max(T.A.end, T.B.end)) * @pace

  tuneAt: (name, u, base) ->
    T = TUNES[name]
    return @inPlace T, u * T.length, base if T.shake
    if T.chirp
      @tuneSound = if u < 1 then {A: playing(T.chirp, u * T.chirp.end), B: 0, Z: 0, K: 0} else null
      return
    t = u * Math.max(T.A.end, T.B.end)          # real seconds into it: the notes' speeds are true on screen
    a = moved T.A, t
    b = moved T.B, t
    @machine.X = base.X + (a + b) / 2
    @machine.Y = base.Y + (a - b) / 2
    @machine.Z = base.Z + moved(T.Z, t, Z_FULL, 1) if T.Z and base.Z?

  inPlace: (T, t, base) ->                      # fmart, t real s in: K in, the tune, K out; the head moved by B only
    tt = t - K_IN
    back = K_IN * T.kEnd / K_WIN[0]
    kHz = K_V / K_STEP                          # K's way in and out, K_LOCK's speed
    if tt < 0
      @k = K_WIN[0] * t / K_IN
      @tuneSound = {B: 0, Z: 0, K: kHz}
    else if tt <= T.end
      @k = kSwept T.bass, tt
      bass = playing T.bass, tt
      @tuneSound = {A: playing(T.shake, tt), B: bass?.hz or 0, Z: bass?.hz or 0, K: bass?.hz or 0}
    else
      @k = Math.max 0, T.kEnd * (1 - (tt - T.end) / back)
      @tuneSound = {B: 0, Z: 0, K: (if @k > 0 then kHz else 0)}
    b = if tt > 0 then moved(T.bass, tt) else 0
    @machine.X = base.X + b / 2                 # B alone runs along X-Y
    @machine.Y = base.Y - b / 2
    @machine.Z = base.Z + (if tt > 0 then moved(T.bass, tt, Z_FULL, 1) else 0)
    @tuneSound = null if t >= T.length

  renderSound: (seconds, rate = 44100) ->       # the film's sound as a file: the same voices, frame by frame
    seconds ?= @film.length() / @pace
    ctx = new OfflineAudioContext 2, Math.ceil(seconds * rate), rate
    @soundOn ctx
    @film.reset()
    fps = 60
    for i in [0..Math.floor(seconds * fps)]
      @snd.at = i / fps
      @live = true
      @film.run i / fps * @pace
      @live = false
      @hear (if i then 1 / fps else 0)
    buf = await ctx.startRendering()
    @soundOff()
    @film.reset()
    buf
